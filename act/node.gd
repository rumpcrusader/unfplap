extends Node
## The Act: one per act, constructed by `act_lock`'s factory from a start request. It holds the
## mare's stable body handle and her id, never a raw body node, fills the shared context and runs
## exactly one state at a time: Start, Progress, Afterglow, Finish. It has no offer logic, no serial
## and no say in whether an act may run.
##
## Lifetime: `main` adds the node to the tree, then `_ready` runs `Start.enter`. `_physics_process`
## runs the body-change step, the optional VR step and one state update with at most one
## transition; `_process` presents; `_exit_tree` is the one lock release and the abort path.
##
## Process priority: the pose write and the camera shot must land after the game's own writers
## (character, camera and input, at Godot's default priority), so presentation runs at
## `PRESENT_PRIORITY` — a higher priority value runs later within the frame.

const T := preload("types.gd")
const Types := preload("../shared/types.gd")
const Live := preload("../shared/act_live.gd")
const ACT_EVENTS := preload("../shared/act_events.gd")
const PoseView := preload("../shared/pose_view.gd")
const CATALOG := preload("../shared/pose_catalog.gd")
const PoseSession := preload("pose/session.gd")
const PoseTypes := preload("pose/types.gd")
const StandingAnon := preload("pose/standing_anon.gd")
const CameraPart := preload("camera/camera.gd")
const Hands := preload("hands/hands.gd")
const ActInput := preload("input.gd")
const Hold := preload("hold.gd")
const Integrations := preload("integrations.gd")
const ConsentPart := preload("consent.gd")
const AfterglowPresentation := preload("afterglow_presentation.gd")
const ACT_COMMANDS := preload("../shared/act_commands.gd")
const Stool := preload("stool.gd")
const Placement := preload("pose/placement.gd")
const StoolService := preload("../stool/api.gd")
const Anatomy := preload("../anatomy/api.gd")
const Readiness := preload("readiness/part.gd")
const Start := preload("states/start.gd")
const Finish := preload("states/finish.gd")
const ShapeTalk := preload("shape_talk.gd")
const Vr := preload("vr.gd")
const AnatomyStage := preload("anatomy_stage.gd")
const MareNode := preload("../anatomy/mare/node.gd")
const AnonAnatomy := preload("../anatomy/anon/node.gd")
const Heat := preload("../heat/node.gd")
const CYCLE := preload("../shared/cycle.gd")
const ActLock := preload("../act_lock/api.gd")
const Mares := preload("../mares/api.gd")
const History := preload("../history/api.gd")
const Hud := preload("../hud/api.gd")
const Dialogue := preload("../dialogue/api.gd")
const AudioService := preload("../audio/api.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const BodySession := preload("body/session.gd")
const BodyTypes := preload("body/types.gd")
const BodyForm := preload("../body/form.gd")
static var L := preload("../shared/log.gd").L("act/node")
const PERF := preload("../shared/perf.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Presentation priority; see the header.
const PRESENT_PRIORITY := 100

## The frame's view states the optional VR part runs in: the live act and its close.
const VR_STATES: Array[String] = ["Progress", "Afterglow"]

## One live snapshot per change, in the shared event format. The entry forwards it to the
## cross-mod API; the Act never reads the API and a suite that never subscribes emits into nothing.
signal progress(report: ACT_EVENTS.Progress)
## The successful start, once per act. The entry forwards it to the world integrations, whose pack
## hooks run their act-start work from it; an aborted start emits none.
signal started(body: Body)
## The one committed result; a skipped or aborted act emits none.
signal result(report: ACT_EVENTS.Result)

var _ctx: T.Context
## The one frame record the Act rewrites each fixed step and passes to the state and the parts.
var _tick := T.Tick.new()
## The typed handles the pose package reads, filled once every body-bound part exists. The pose
## session keeps the same record, so a part built before a later handle sees it appear.
var _pose_bindings: PoseTypes.PoseBindings = null
var _state: T.State
var _act_lock: ActLock
var _live: Live
var _stool_service: StoolService
var _anatomy: Anatomy
var _mare_id := ""
var _lock_released := false
## The last emitted progress change key, so an unchanged frame emits nothing.
var _progress_primed := false
var _progress_state := ""
var _progress_climax := false
var _progress_mood := ""
var _progress_climaxes := -1
var _progress_heat := false
var _progress_pose := ""
var _progress_form := ""
## The one teardown call emits the closing progress once; the result is emitted on the step the
## summary is written, not at the end of the pose exit.
var _finished := false
var _result_sent := false
## The heat and player-anatomy attachments resolved for the presented body. Both follow a retarget
## by token; neither changes within one fixed step.
var _heat_token := -1
var _heat_node: Heat = null
var _anon_token := -1
var _anon_node: AnonAnatomy = null


## The body events the session queued, applied at the next fixed step so the presentation order
## never runs from a provider's frame.
var _swap_began := false
var _swap_finished := false
var _form_refreshed := false
var _swap_aborted := false
var _body_lost := false
## A live swap is waiting for the roster's per-body scene nodes before the resume.
var _resume_pending := false
var _resume_wait := 0.0
## True when the act entered the swap with a mare anatomy attachment; the resume waits for the
## replacement body's node so the anatomy stage can enter with it.
var _wait_anatomy := false
## The auto stroke's state across a suspended change.
var _auto_was_on := false

## The roster is allowed one scan to place the new body's anatomy and heat nodes before the act
## resumes; a body that never reaches the roster is resumed on anyway.
const RESUME_ROSTER_GRACE_S := 1.5


## The act's start request comes from `act_lock`; the collaborator handles are bound by main's
## factory. `audio` is the per-act handle from the audio service, or null when audio is off.
func _init(request: Types.ActStartRequest, act_lock: ActLock, mares: Mares, history: History,
		hud: Hud, dialogue: Dialogue, audio: AudioService.ActAudio, stool_service: StoolService,
		anatomy: Anatomy) -> void:
	process_priority = PRESENT_PRIORITY
	_act_lock = act_lock
	_stool_service = stool_service
	_anatomy = anatomy
	_mare_id = request.mare_id
	_live = Live.new()
	_ctx = T.Context.new()
	_ctx.request = request
	_ctx.mare_id = request.mare_id
	var mare_node := request.mare as Node3D
	_ctx.mare = Body.for_id(request.mare_id, mare_node)
	_ctx.player = PlayerBody.new(World.player_rig(), World.player_body())
	# The frame carries the stable handles, not the raw nodes: a retarget re-points them in place.
	_tick.body = _ctx.mare
	_tick.player = _ctx.player
	_ctx.metrics = Types.ActMetrics.new()
	_ctx.metrics.pony_id = request.mare_id
	_ctx.metrics.event_id = request.event_id
	_ctx.metrics.serial = request.serial
	_ctx.metrics.form_id = request.mare_id
	_ctx.metrics.meter = Types.ActMeter.new()
	_ctx.hud = hud
	_ctx.dialogue = dialogue
	_ctx.mares = mares
	_ctx.history = history
	_ctx.live = _live
	_build_parts()
	_build_body(audio)
	_build_shape_talk()
	_sync_frame()
	_publish_live()


## Start runs only once the node is in the tree: a failed start still has a tree to release.
func _ready() -> void:
	_ctx.input.bind_viewport(get_viewport())
	_state = Start.new()
	_state.enter(_ctx)
	# The successful start is announced before the first frame sync, so the entry's world
	# integrations see the act exactly once and only when Start settled.
	_emit_started()
	# Publish the entrance now, so the first frame's HUD and caption already read Start.
	_sync_frame()
	_publish_live()
	_api_note_form()


func _process(dt: float) -> void:
	if _ctx == null or _ctx.done or _ctx.suspended or not World.ready():
		return
	PERF.begin("act_render")
	# The snapshot is a product of the render boundary: it is taken before the state presents the
	# pose and the camera, so a consumer outside the act reads this frame's values, not the last
	# physics step's.
	_publish_live()
	_state.present(dt, _ctx, _tick)
	PERF.end("act_render")


func _physics_process(dt: float) -> void:
	if _ctx == null or _ctx.done:
		return
	PERF.begin("act_physics")
	_ctx.clock += dt
	_sync_frame()
	_emit_progress(_state_name(), _pose_id())
	_ctx.input.set_phase(_state_name())
	_ctx.input.set_climaxes(_ctx.readiness.climaxes() if _ctx.readiness != null else 0)
	_ctx.input.set_suspended(_ctx.suspended)
	# A body change is its own step: the act is suspended for it and no state work runs on a
	# handle that still points at the old body.
	var spent := _take_body_change(dt)
	var stepping := not spent and not _ctx.suspended and World.ready()
	if stepping:
		_vr_step()
		if _ctx.camera != null:
			var look := _ctx.input.take_look()
			if look != Vector2.ZERO:
				_ctx.camera.look_input(look)
		_anatomy_command()
		# The step's frame: the Act's header and cleared events first, then the state and its parts
		# fill their own groups.
		_tick.begin(dt, _ctx.clock, _state_name())
		# `begin` cleared the input verbs, so the input part fills them into the fresh record; the
		# state and the hands below read the same instance.
		_ctx.input.tick(_tick)
		var next: T.State = _state.update(dt, _ctx, _tick)
		if next != null:
			_transition(next)
			# The step that changes the word reports it, so a short exit still reports Finish.
			_emit_progress(_state_name(), _pose_id())
		# The state can move the phase inside this step (a climax opens, a transition changes the
		# word), so the frame's phase words follow before the anatomy aims with them.
		_sync_tick_phase()
		_anatomy_step(dt)
	# A spent frame and a live frame each reach the one end check; the suspended and not-ready
	# frames fall through to the chunk close without one.
	if spent or stepping:
		if _ctx.verdict != null and not _result_sent:
			_result_sent = true
			_emit_result()
		# A spent route (lost body, restore interruption) can enter Finish itself, so the word is
		# reported here as well as after a state update.
		_emit_progress(_state_name(), _pose_id())
		_finish_if_done()
	PERF.end("act_physics")


func _input(event: InputEvent) -> void:
	if _ctx == null or _ctx.done or _ctx.suspended or not World.ready():
		return
	PERF.begin("act_input")
	_ctx.input.event(event)
	PERF.end("act_input")


## The discrete commands read before the state consumes its own verbs: the Z pose cycle, then the
## anatomy stage's hole/oral commands.
func _anatomy_command() -> void:
	if _ctx.input != null and _ctx.input.take_pose_cycle():
		_cycle_pose()
	if _ctx.anatomy_stage != null:
		_ctx.anatomy_stage.command(_state_name(), _ctx.climax)


## Advance the internal bed cycle on Z. A pose edge in flight, a non-bed family or an unavailable
## target simply leaves the live pose where it is; the refusal reason goes to the anatomy status.
func _cycle_pose() -> void:
	if _ctx.pose == null:
		return
	var view := _ctx.pose.view()
	if view == null or int(view.pose_state) != PoseView.STEADY:
		return
	if str(view.family) != "bed":
		return
	var target := CATALOG.next_bed_cycle(str(view.id))
	if target.is_empty():
		return
	var result: PoseTypes.PoseResult = _ctx.pose.request_pose(target)
	if result == null or result.ok or _ctx.hud == null:
		return
	_ctx.hud.anatomy_status(result.reason)


## The anatomy stage's fixed step, after the state update: this step's phase, stroke and shot size
## are what the anatomy aims with, so a finished act does not step it again. The stage's values are
## fresh only after its step, which is the point the frame takes them.
func _anatomy_step(dt: float) -> void:
	if _ctx.anatomy_stage == null or _ctx.done:
		return
	var stage: AnatomyStage = _ctx.anatomy_stage
	stage.step(dt, _ctx.pose.view(), _state_name(), _ctx.climax)
	stage.fill_tick(_tick)


## The Act node is destroyed without Finish (world close, a lost body): the abort path runs the
## one teardown, then the lock goes. This is the only lock release. When the game tree is already
## gone there is no relationship store left to reach, so the exit stays ABORTED; a body that
## vanished while the game still lives ends EARLY.
func _exit_tree() -> void:
	set_process(false)
	set_physics_process(false)
	_release_vr()
	# The last-resort unregister: the service holds bindings strongly, so a node freed without
	# Finish must still drop the act's body-change binding before the graph goes.
	if _ctx != null and _ctx.body_session != null:
		_ctx.body_session.begin_exit()
	if _ctx != null and not _ctx.done:
		var reason := Types.FinishReason.ABORTED \
			if _state is Start or not World.ready() else Types.FinishReason.EARLY
		var finish := Finish.new(reason)
		_transition(finish)
		PERF.begin("act_exit")
		finish.flush(_ctx)
		PERF.end("act_exit")
	if _lock_released:
		return
	_lock_released = true
	if _act_lock != null:
		_act_lock.release(self)


## The typed context, for the debug panel and the suites. Nothing in the act reads it back.
func context() -> T.Context:
	return _ctx


## The game's normal dialogue prompt note for this live act. The line channel owns the wording.
func prompt_note(id: String) -> String:
	if id != _mare_id or _ctx == null or _ctx.dialogue == null:
		return ""
	return _ctx.dialogue.history_note(id)


## Build the parts this act owns. Main supplies the process services (dialog, HUD, history, the
## roster, the serial and the form service); every per-act part is constructed here.
func _build_parts() -> void:
	# The pose package reads one typed record. It is built with the handles the Act already has and
	# filled as each later part appears; the pose session holds the same object, so the fill needs no
	# copy, and `bind` re-points the engine's contact drivers once the record is whole.
	_pose_bindings = PoseTypes.PoseBindings.new()
	_pose_bindings.body = _ctx.mare
	_pose_bindings.player = _ctx.player
	_pose_bindings.request = _ctx.request
	_pose_bindings.mare_id = _ctx.mare_id
	_pose_bindings.dialogue = _ctx.dialogue
	# The body-bound parts take the current node; the body session re-points them on a body change.
	_ctx.pose = PoseSession.new(_ctx.mare.node(), _pose_bindings, self)
	_ctx.pose_view = _ctx.pose.view()
	_pose_bindings.pose_view = _ctx.pose_view
	_ctx.hands = Hands.new(_ctx.mare, _ctx.player, _ctx.pose, _ctx.profile)
	_ctx.camera = CameraPart.new(_ctx.player, _ctx.mare, _ctx.pose, _ctx.pose_view)
	_pose_bindings.camera = _ctx.camera
	# The camera drives the standing Anon body by phase; the body part gates itself to a standing
	# family and leaves a bed act, an AnonPony or a headset alone.
	_ctx.camera.standing_anon = StandingAnon.new(_pose_bindings)
	_ctx.anatomy_stage = AnatomyStage.new()
	_ctx.anatomy_stage.bind_anatomy(_anatomy)
	_pose_bindings.anatomy_stage = _ctx.anatomy_stage
	_ctx.input = ActInput.new(_ctx.player)
	_ctx.input.bind(_ctx.pose.view(), _ctx.camera, _ctx.anatomy_stage)
	_pose_bindings.input = _ctx.input
	_ctx.hold = Hold.new(_ctx.mare, _ctx.player)
	_ctx.act_lock = _act_lock
	_ctx.placement = Placement.new()
	_ctx.placement.bind(_pose_bindings)
	_pose_bindings.placement = _ctx.placement
	_ctx.integrations = Integrations.new()
	_ctx.readiness = Readiness.new()
	_pose_bindings.readiness = _ctx.readiness
	# The bridge reads the meter and the scene lease, so it binds once both exist.
	_ctx.integrations.bind(_ctx.readiness, _ctx.mare, _ctx.hold)
	if _stool_service != null:
		var stool_part := Stool.new()
		stool_part.bind(_stool_service, _ctx.mare, _ctx.player, _anatomy)
		_ctx.stool = stool_part
		_pose_bindings.stool = stool_part
	_ctx.pose.bind(_pose_bindings)
	_open_vr()


## The body part and the parts that take it: the session the states and the body events call, the
## presentation it owns, the consent policy and the afterglow presentation. The session exists
## before the shape talk and before the first frame sync.
func _build_body(audio: AudioService.ActAudio) -> void:
	_ctx.body_session = BodySession.new(_body_bindings(audio), self)
	_ctx.body_session.form_changed.connect(_on_body_form_changed)
	_ctx.mare.will_transform.connect(_on_swap_began)
	_ctx.mare.transformed.connect(_on_swap_finished)
	_ctx.mare.form_revised.connect(_on_form_refreshed)
	_ctx.mare.transform_failed.connect(_on_swap_aborted)
	_ctx.mare.lost.connect(_on_body_lost)
	_ctx.consent = ConsentPart.new(_ctx.body_session, self, _ctx.mare_id, _ctx.request.event_id,
		_ctx.dialogue, _ctx.history)
	_ctx.afterglow = AfterglowPresentation.new()
	_ctx.afterglow.wire(_ctx.body_session, _ctx.history)
	_ctx.afterglow.set_act(_ctx.mare_id, _ctx.request.event_id)
	_ctx.afterglow.bind_view(_ctx.pose_view)
	_ctx.afterglow.caress_active = Callable(_ctx.hands, "any_active")
	# The two parts built with the body-free handles take the rest once the body and the consent
	# policy exist; the session's grip on them is the same instance.
	_ctx.anatomy_stage.bind_act(_ctx.mare, _ctx.player, _ctx.pose, _ctx.readiness, _ctx.camera,
		_ctx.input, _ctx.consent, _ctx.hud)
	_ctx.input.bind_body(_ctx.body_session)
	_ctx.camera.bind_session(_ctx.body_session)


## The typed handles the body session drives: the stable mare and player handles, every body-bound
## part this act built, and the request values the plan reads.
func _body_bindings(audio: AudioService.ActAudio) -> BodyTypes.BodyBindings:
	var bindings := BodyTypes.BodyBindings.new()
	bindings.pose = _ctx.pose
	bindings.camera = _ctx.camera
	bindings.hands = _ctx.hands
	bindings.anatomy_stage = _ctx.anatomy_stage
	bindings.hold = _ctx.hold
	bindings.stool = _ctx.stool
	bindings.placement = _ctx.placement
	bindings.integrations = _ctx.integrations
	bindings.anatomy = _anatomy
	bindings.audio = audio
	bindings.mare = _ctx.mare
	bindings.player = _ctx.player
	bindings.mare_id = _ctx.mare_id
	bindings.pose_id = _ctx.request.pose
	bindings.bed = _ctx.request.bed as Node3D
	return bindings


## The shape conversation: one read record the Act fills each step. The body change itself and
## its record stay in the service and the body component.
func _build_shape_talk() -> void:
	var read := ShapeTalk.Reads.new()
	read.set_face = Callable(self, "_form_face")
	read.add_heat = Callable(self, "_form_heat")
	read.set_cue = Callable(self, "_form_cue")
	read.set_status = Callable(self, "_form_status")
	read.score_talk = Callable(_ctx.readiness, "talk")
	read.dialogue = _ctx.dialogue
	read.history = _ctx.history
	_ctx.shape_talk = ShapeTalk.new(_ctx.mare, read)


## The shape talk's read side: the same values the meter and the line channel read.
func _fill_shape_talk() -> void:
	if _ctx.shape_talk == null:
		return
	var read := _ctx.shape_talk.reads
	read.mare_id = _mare_id
	read.event_id = _ctx.request.event_id
	read.active = _state_name() == "Progress" and not _ctx.climax
	read.climaxes = _ctx.readiness.climaxes() if _ctx.readiness != null else 0
	read.max_climaxes = int(C.max_pony_climaxes)
	read.satisfaction = _ctx.readiness.satisfaction() if _ctx.readiness != null else 0.0
	read.cue = _ctx.readiness.cue_text() if _ctx.readiness != null else ""
	read.now = _ctx.clock


## The form sequence and the published form id follow every retarget and refresh once.
func _on_body_form_changed(_form: BodyForm.BodyForm) -> void:
	_api_note_form()
	_sync_frame()


## One state step: leave, swap, enter. Never two in one physics frame.
func _transition(next: T.State) -> void:
	if _ctx.done:
		return
	_state.exit(_ctx)
	_state = next
	_state.enter(_ctx)


func _finish_if_done() -> void:
	if not _ctx.done or _finished:
		return
	_finished = true
	if not _result_sent:
		_result_sent = true
		_emit_result()
	# Finish is the teardown; one IDLE with no pose closes the live sequence.
	_emit_progress("IDLE", "")
	_release_vr()
	set_process(false)
	set_physics_process(false)
	queue_free()


## The body events queued by the session, applied at this fixed step. One change is one suspend,
## then one resume; a same-body revision refreshes without a suspend. The state work runs only
## after the release/rebuild has settled.
func _take_body_change(dt: float) -> bool:
	if _body_lost:
		_body_lost = false
		_lost_body()
		return true
	if _swap_aborted:
		_swap_aborted = false
		if _ctx.shape_talk != null:
			_ctx.shape_talk.abort_change()
		if _ctx.suspended and _resume_body():
			# The failed change left the old body standing; the act resumes on it.
			_wait_anatomy = false
			_ctx.suspended = false
			_ctx.input.set_suspended(false)
			_resume_auto()
			_sync_hud()
			if _state != null:
				_state.resume_body(_ctx)
			return true
		_lost_body()
		return true
	if _swap_began:
		_swap_began = false
		_resume_pending = false
		_resume_wait = 0.0
		if _state_name().begins_with("Finish"):
			_restore_interrupted()
			return true
		if not _ctx.suspended and _ctx.body_session._is_live():
			_suspend_for_body_change()
			if _ctx.done:
				return true
	if _swap_finished:
		_swap_finished = false
		if _ctx.suspended:
			return _try_resume_body(dt)
		# A body that changed before the session was live is already the handle's body; the
		# act only has to note the form it now presents. The frame is spent like any transition.
		_api_note_form()
		_sync_frame()
		if _ctx.shape_talk != null:
			_ctx.shape_talk.complete_change()
		return true
	if _resume_pending:
		return _try_resume_body(dt)
	if _form_refreshed:
		_form_refreshed = false
		if not _ctx.suspended:
			_ctx.body_session.refresh_after_form()
			if _ctx.shape_talk != null:
				_ctx.shape_talk.complete_change()
		return false
	if _ctx.suspended:
		return false
	if _state_name() == "Progress" and not _ctx.climax:
		_fill_shape_talk()
		_ctx.shape_talk.player_line_tick(_director())
		_ctx.shape_talk.offer_tick()
	return false


## The new body is presented; wait for the roster to place its per-body scene nodes, then
## rebuild. A body that never reaches the roster is resumed on after the grace.
func _try_resume_body(dt: float) -> bool:
	if not _ctx.suspended:
		_resume_pending = false
		return false
	var anatomy_ready := not _wait_anatomy or _mare_anatomy() != null
	if (not _roster_reconciled() or not anatomy_ready) \
			and _resume_wait < RESUME_ROSTER_GRACE_S:
		_resume_wait += dt
		_resume_pending = true
		return true
	if not _resume_body():
		_resume_pending = false
		_wait_anatomy = false
		_lost_body()
		return true
	_resume_pending = false
	_resume_wait = 0.0
	_wait_anatomy = false
	_ctx.suspended = false
	_ctx.input.set_suspended(false)
	_resume_auto()
	_sync_hud()
	if _state != null:
		_state.resume_body(_ctx)
	if _ctx.shape_talk != null:
		_ctx.shape_talk.complete_change()
	_open_vr()
	L.debug("resume body pony=%s state=%s", [_mare_id, _state_name()])
	return true


## True when the roster has reconciled the body this handle presents, or when there is no roster
## answer to wait for.
func _roster_reconciled() -> bool:
	if _ctx == null or _ctx.mares == null or _ctx.mare == null:
		return true
	return _ctx.mares.reconciled(_ctx.mare)


## Release the old body for a change. The act keeps its state; a failed plan routes the act to its
## one exit instead of letting it run half-released. The consent part stops being live before the
## body parts are released, so no stop can land on a body the act has already let go.
func _suspend_for_body_change() -> void:
	_wait_anatomy = _mare_anatomy() != null
	if _ctx.mare != null and _ctx.mare.is_held():
		_release_carry()
	_remember_auto()
	if _ctx.consent != null:
		_ctx.consent.set_live(false)
	if not _ctx.body_session.suspend_for_swap():
		_lost_body()
		return
	_ctx.suspended = true
	_ctx.input.set_suspended(true)
	L.debug("suspend body pony=%s state=%s", [_mare_id, _state_name()])


## The one resume seam: the session re-points every body-bound part, then the live phases reopen the
## consent part. A refused rebuild leaves consent closed for the one exit.
func _resume_body() -> bool:
	if not _ctx.body_session.resume_after_swap():
		return false
	if _ctx.consent != null:
		_ctx.consent.set_live(true)
	return true


## The session's opaque events. They only queue; the fixed step applies them in order.
func _on_swap_began() -> void:
	_swap_began = true


func _on_swap_finished() -> void:
	_swap_finished = true


func _on_form_refreshed() -> void:
	_form_refreshed = true


func _on_swap_aborted() -> void:
	_swap_aborted = true


func _on_body_lost() -> void:
	_body_lost = true


func _lost_body() -> void:
	_wait_anatomy = false
	L.debug("lost body pony=%s state=%s", [_mare_id, _state_name()])
	# A start that never reached Progress writes no history; a live act ends as an early end.
	var reason := Types.FinishReason.EARLY
	if _state is Start:
		reason = Types.FinishReason.ABORTED
	var finish := Finish.new(reason)
	_transition(finish)
	# There is no body left to pose: the teardown runs now instead of waiting for an idle pose.
	finish.flush(_ctx)


## A change her AI starts inside the restore window can free the body under the act before the one
## exit has returned its state: the act is already ending, so finish the flush now.
func _restore_interrupted() -> void:
	var finish := _state as Finish
	if finish != null:
		finish.flush(_ctx)
		return
	_lost_body()


## The carry release: the act was holding her and the change must take the body.
func _release_carry() -> bool:
	return _ctx.hold != null and bool(_ctx.hold.release_carry())


## The auto stroke is hers across the swap: the generator stops so no move lands on the body that
## is being released, and the resume switches it back on.
func _remember_auto() -> void:
	if _ctx.input == null:
		return
	_auto_was_on = bool(_ctx.input.auto_readout().on)
	if _auto_was_on:
		_ctx.input.toggle_auto()


func _resume_auto() -> void:
	if _auto_was_on and _ctx.input != null and _state_name() == "Progress":
		_ctx.input.toggle_auto()
	_auto_was_on = false


func _sync_hud() -> void:
	if _ctx.hud != null:
		_ctx.hud.card(_ctx.live)


## The optional room-scale part: a headset in the standing act, with the anatomy it drives both
## live. Desktop, a bed act and a missing rig build nothing at all.
func _open_vr() -> void:
	_release_vr()
	if _ctx == null or not World.ready() or not World.headset_view():
		return
	if str(_ctx.request.pose) != "standing":
		return
	if _ctx.player == null or _ctx.mare == null or _ctx.player.is_pony():
		return
	if not is_instance_valid(_mare_anatomy()) or not is_instance_valid(_anon_anatomy()):
		return
	var part: Vr = Vr.attach(_ctx.player)
	if part == null:
		return
	# The two face buttons and the oral gate need the anatomy stage's command path and the input
	# part's command sink; the Act exposes neither, so they stay unbound and the part no-ops them
	# rather than growing a second path into the anatomy.
	part.bind(Callable(self, "_vr_forward"), Callable(self, "_vr_depth"),
		Callable(self, "_vr_command").bind(ACT_COMMANDS.HOLE),
		Callable(self, "_vr_oral_ready"),
		Callable(_ctx.readiness, "touch").bind("caress"), Callable(self, "_pony_value"),
		Callable(self, "_vr_command"))
	_ctx.vr = part


## The act is leaving the live states: the part drops its scene handles. Safe to repeat.
func _release_vr() -> void:
	if _ctx == null or _ctx.vr == null:
		return
	_ctx.vr.exit()
	_ctx.vr = null


## One optional fixed step. The part runs while the act presents (Progress and Afterglow) and its
## right-hand hold feeds the same act key the desktop reads.
func _vr_step() -> void:
	var part: Vr = _ctx.vr
	if part == null:
		_ctx.input.set_vr_hold(false)
		return
	# Finish has begun: the restore is not a live act, so the part goes with the rest of the scene.
	if _state_name().begins_with("Finish"):
		_release_vr()
		_ctx.input.set_vr_hold(false)
		return
	if _state_name() in VR_STATES:
		part.update()
	_ctx.input.set_vr_hold(part.y_held)


## The VR part's discrete forward: the same command queue the desktop keys fill, so the hole and
## oral buttons take the live state's one path.
func _vr_command(command_id: String) -> bool:
	return _ctx.input != null and _ctx.input.request_command(command_id)


func _vr_oral_ready() -> bool:
	return _ctx.anatomy_stage != null and _ctx.anatomy_stage.oral_ready()


## The travel axis for the tracked hips: her facing projected onto the floor plane, normalized, so
## a pitched or leaning body cannot tilt the stroke. The anatomy side the act holds answers the
## entrance point alone, never which way she faces, so this axis is her posed body; a released body
## falls back to world forward.
func _vr_forward() -> Vector3:
	if _ctx.mare != null and _ctx.mare.live():
		var forward := -_ctx.mare.basis().z
		forward.y = 0.0
		if forward.length_squared() > 0.001:
			return forward.normalized()
	return Vector3.FORWARD


## The tracked hips' penetration share, scored only while a live state owns the meter. The events
## it hands back are dropped on purpose: the act's one impact presentation runs in the progress
## state, which owns the input verb, and nothing on this node can reach it, so a hip-driven stroke
## moves the meter and presents nothing.
func _vr_depth(value: float) -> void:
	if _state_name() != "Progress":
		return
	var readiness: Readiness = _ctx.readiness
	if readiness == null:
		return
	readiness.set_penetration(value * readiness.reach_m())


## The pony the VR part reads a live touch body from, as the stable body handle.
func _pony_value() -> Body:
	return _ctx.mare


## The form beat's presentation writes, read at use so a config edit lands without a restart.
func _form_face(smile: float) -> void:
	if _ctx.body_session != null:
		_ctx.body_session.presentation().face_form(smile)


func _form_heat(amount: float) -> void:
	_ctx.readiness.heat(amount)


func _form_cue(text: String) -> void:
	_ctx.readiness.cue(text, Readiness.CUE_OVERRIDE_SECONDS)


func _form_status(text: String) -> void:
	if _ctx.hud != null:
		_ctx.hud.anatomy_status(text)


## The frame values every part shares. The context keeps its existing copies for the parts that
## still read them; the tick record is the per-step frame the states and parts are moving to.
func _sync_frame() -> void:
	_ctx.profile = C.char(_mare_id).raw()
	_ctx.physics_delta = get_physics_process_delta_time()
	if _pose_bindings != null:
		_pose_bindings.physics_delta = _ctx.physics_delta
	_ctx.headset_view = World.headset_view()
	var viewport := get_viewport()
	if viewport != null:
		_ctx.viewport = viewport
	_ctx.metrics.heat = _in_heat()
	_tick.clock = _ctx.clock
	_tick.physics_delta = _ctx.physics_delta
	_tick.headset = _ctx.headset_view
	_tick.player_pony = bool(_ctx.metrics.player_pony)
	_sync_tick_phase()
	_tick.heat = _ctx.metrics.heat
	_tick.shaft_length = _shaft_length()
	_tick.body = _ctx.mare
	_tick.player = _ctx.player
	# The hands read her character rows through their own handle, so the read-only copy follows
	# the frame the Act already rebuilds them for.
	if _ctx.hands != null:
		_ctx.hands.set_profile(_ctx.profile)
	_sync_kiss()


## The phase words the states and the parts read. The Act is the one writer: the running state's
## name and whether the live act or its close owns the frame. It follows the state update, because
## a climax or a transition can move the phase inside the step.
func _sync_tick_phase() -> void:
	var state_name := _state_name()
	_tick.state = state_name
	_tick.climax = state_name == "Progress" and _ctx.climax
	_tick.afterglow = state_name == "Afterglow"


## Fill the outward view after the fixed-step owners have settled and before the render pass reads
## it. The act never reads this view back; only consumers outside the act do.
func _publish_live() -> void:
	var live := _live
	live.pony = _ctx.mare.node()
	live.body = _ctx.mare
	live.pony_id = _mare_id
	live.display_name = _ctx.display_name()
	live.event_id = _ctx.request.event_id
	live.state = _state_name()
	live.climax = _state_name() == "Progress" and _ctx.climax
	live.act_seconds = _ctx.clock
	live.cycle_heat = _ctx.metrics.heat
	live.max_pony_climaxes = int(C.max_pony_climaxes)
	live.pose_view = _ctx.pose_view
	var anatomy_stage: AnatomyStage = _ctx.anatomy_stage
	var anon := anatomy_stage.anon() if anatomy_stage != null else null
	live.anon = anon if anon != null else null
	live.hole_ready = anatomy_stage != null and anatomy_stage.hole_ready()
	live.oral_ready = anatomy_stage != null and anatomy_stage.oral_ready()
	var auto: Variant = _ctx.input.auto_readout() if _ctx.input != null else null
	if auto != null:
		live.auto_on = auto.on
		live.auto_layer_open = auto.panel_open
		live.auto_pace = auto.pace
		live.auto_min_depth = auto.min_depth
		live.auto_max_depth = auto.max_depth
		live.auto_shape = auto.shape
	var afterglow: AfterglowPresentation = _ctx.afterglow
	live.close_hint = afterglow.hint() if afterglow != null else ""
	live.close_earned = afterglow != null and afterglow.close_caress_earned
	live.hud_readouts = bool(C.hud_readouts)
	live.form_hint = _ctx.shape_talk.form_hint() if _ctx.shape_talk != null else ""
	var readiness: Readiness = _ctx.readiness
	if readiness == null:
		return
	live.preferences = readiness.preferences()
	live.cue = readiness.cue_text()
	live.cue_override = readiness.cue_override()
	live.mood = readiness.mood()
	live.pony_climaxes = readiness.climaxes()
	live.last_intensity = readiness.last_intensity()
	live.last_pattern = readiness.last_pattern()
	live.last_touch = readiness.last_touch()
	live.last_talk = readiness.last_talk()
	live.thrust_pace = readiness.rate()


## The kiss part's live reads. The standing kiss is the game's; the bed kiss is the face's, so the
## Act keeps the body's kiss fed and the context carries whether a kiss owns the face this frame.
## The shown latch is Progress's alone.
func _sync_kiss() -> void:
	if _ctx.body_session == null:
		return
	var camera: CameraPart = _ctx.camera
	_ctx.body_session.presentation().kiss_reads(_state_name() == "Progress",
		_ctx.player.camera() if _ctx.player != null else null,
		camera.lean_view_side if camera != null else 0.0,
		camera.anon_height_scale if camera != null else 1.0,
		camera.standing_lean_scale if camera != null else 1.0)


## The act's presented form id: a borrowed form keeps its provider id, her own body reads as the
## identity. The handle is the one form read, refreshed on the start and on a body change.
func _form_id() -> String:
	var form_id := _ctx.mare.form_id() if _ctx.mare != null else ""
	return form_id if not form_id.is_empty() else _mare_id


## The running state's own name; no state before `_ready` is idle.
func _state_name() -> String:
	return _state.name() if _state != null else "IDLE"


## The live pose id, or the requested pose while the view has not built yet.
func _pose_id() -> String:
	var view: PoseView = _ctx.pose.view() if _ctx.pose != null else null
	var pose_id := str(view.id) if view != null else ""
	return pose_id if not pose_id.is_empty() else str(_ctx.request.pose)


## The live climax count, or zero before the readiness part exists.
func _climaxes() -> int:
	var readiness: Readiness = _ctx.readiness
	return readiness.climaxes() if readiness != null else 0


## The one act-start announcement: Start flags its settled entrance and the Act emits the one signal
## the entry connects to the world integrations' pack hooks. An aborted start announces nothing.
func _emit_started() -> void:
	var start := _state as Start
	if start == null or not start.committed():
		return
	started.emit(_ctx.mare)


## One live snapshot when its change key differs from the last emission. `duration_s` is a
## snapshot, so time alone never emits.
func _emit_progress(state: String, pose_id: String) -> void:
	var readiness: Readiness = _ctx.readiness
	var mood := readiness.mood() if readiness != null else ""
	var climaxes := _climaxes()
	var heat := _ctx.metrics.heat
	var form_id := _form_id()
	var climax := state == "Progress" and _ctx.climax
	if _progress_primed and state == _progress_state and climax == _progress_climax \
			and mood == _progress_mood and climaxes == _progress_climaxes \
			and heat == _progress_heat and pose_id == _progress_pose and form_id == _progress_form:
		return
	_progress_primed = true
	_progress_state = state
	_progress_climax = climax
	_progress_mood = mood
	_progress_climaxes = climaxes
	_progress_heat = heat
	_progress_pose = pose_id
	_progress_form = form_id
	var report := ACT_EVENTS.Progress.new()
	report.act_id = _ctx.metrics.serial
	report.state = state
	report.climax = climax
	report.pony_id = _mare_id
	report.form_id = form_id
	report.pose = pose_id
	report.duration_s = _ctx.clock
	report.mood = mood
	report.climaxes = {"current": climaxes, "limit": int(C.max_pony_climaxes)}
	report.heat = heat
	progress.emit(report)


## The one committed result, on the step Finish writes its summary. A skipped act emits none.
func _emit_result() -> void:
	var verdict: Types.ActSummary = _ctx.verdict
	if verdict == null or verdict.skipped:
		return
	var report := ACT_EVENTS.Result.new()
	report.act_id = _ctx.metrics.serial
	report.pony_id = _mare_id
	report.form_id = _form_id()
	report.forms.assign(_ctx.metrics.forms)
	report.pose = _pose_id()
	report.duration_s = _ctx.clock
	report.thrusts = int(_ctx.metrics.meter.thrusts)
	report.climaxes = {"current": _climaxes(), "limit": int(C.max_pony_climaxes)}
	report.grade = verdict.grade
	report.stop_reasons.assign(verdict.reasons)
	report.outcome = {"romance": verdict.romance, "mood": verdict.mood}
	result.emit(report)


## One form per presented body: the start's bind and a body transition, never a frame. A repeat
## of the previous entry is dropped so a rebind onto the same form does not double the sequence.
func _api_note_form() -> void:
	if _ctx == null or _ctx.shape_talk == null:
		return
	_fill_shape_talk()
	var form_id := _form_id()
	_ctx.metrics.form_id = form_id
	var forms := _ctx.metrics.forms
	if forms.is_empty() or forms[forms.size() - 1] != form_id:
		forms.append(form_id)


## His visible shaft length, written into the frame's header for the readiness and input parts;
## zero when the anatomy is off.
func _shaft_length() -> float:
	var stage: AnatomyStage = _ctx.anatomy_stage if _ctx != null else null
	var anon := stage.anon() if stage != null else null
	if anon == null:
		anon = _anon_anatomy()
	if anon == null:
		return 0.0
	return anon.shaft_length_m()


## Whether she is in heat right now; the readiness part's stroke boost reads it.
func _in_heat() -> bool:
	var heat := _mare_heat()
	return heat != null and heat.phase() == CYCLE.HEAT


## Her anatomy node, resolved from the presented body; null when the anatomy is off.
func _mare_anatomy() -> MareNode:
	if _ctx == null or _ctx.mare == null:
		return null
	return _ctx.mare.find_attachment(MareNode.NODE_NAME) as MareNode


## His anatomy node, resolved from the player's rig; null when the anatomy is off. The act does not
## watch a mid-act player body change, so the node is cached by the presented token.
func _anon_anatomy() -> AnonAnatomy:
	if _ctx == null or _ctx.player == null:
		return null
	var token := _ctx.player.presented_id()
	if token != _anon_token or not is_instance_valid(_anon_node):
		_anon_token = token
		_anon_node = _ctx.player.find_attachment(AnonAnatomy.NODE_NAME) as AnonAnatomy
	return _anon_node


## Her per-mare cycle node, resolved from the presented body; null when the roster has none.
func _mare_heat() -> Heat:
	if _ctx == null or _ctx.mare == null:
		return null
	var token := _ctx.mare.presented_id()
	if token != _heat_token or not is_instance_valid(_heat_node):
		_heat_token = token
		_heat_node = _ctx.mare.find_attachment(Heat.NODE_NAME) as Heat
	return _heat_node


## The live conversation director, or null outside a scene; the shape talk's player line ticks on it.
func _director() -> Node:
	return get_tree().get_first_node_in_group("conversation_director") if is_inside_tree() else null
