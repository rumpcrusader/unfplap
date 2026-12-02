extends Node
## The Act: one per act, constructed by `act_lock`'s factory from a start request. It holds the
## mare's id, not her body, fills the shared context and runs exactly one state at a time:
## Start, Progress, Afterglow, Finish. It has no offer logic, no serial and no say in whether an
## act may run.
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
const Host := preload("host.gd")
const ACT_EVENTS := preload("../shared/act_events.gd")
const PoseView := preload("../shared/pose_view.gd")
const PoseSession := preload("pose/session.gd")
const StandingAnon := preload("pose/standing_anon.gd")
const CameraPart := preload("camera/camera.gd")
const Hands := preload("hands/hands.gd")
const Face := preload("face/face.gd")
const Reactions := preload("reactions/reactions.gd")
const ActInput := preload("input.gd")
const Hold := preload("hold.gd")
const Integrations := preload("integrations.gd")
const ConsentPart := preload("consent.gd")
const AfterglowPresentation := preload("afterglow_presentation.gd")
const Kiss := preload("kiss.gd")
const Wing := preload("pose/wing_control.gd")
const ACT_COMMANDS := preload("../shared/act_commands.gd")
const ACT_METER := preload("../shared/act_meter.gd")
const Stool := preload("stool.gd")
const Placement := preload("pose/placement.gd")
const StoolService := preload("../stool/api.gd")
const AnatomyCore := preload("../anatomy/core.gd")
const Readiness := preload("readiness/part.gd")
const Start := preload("states/start.gd")
const Finish := preload("states/finish.gd")
const Handover := preload("handover.gd")
const HandoverTypes := preload("handover/types.gd")
const Vr := preload("vr.gd")
const Anatomy := preload("../anatomy/mare/node.gd")
const AnatomyStage := preload("anatomy_stage.gd")
const AnonAnatomy := preload("../anatomy/anon/node.gd")
const Heat := preload("../heat/node.gd")
const ActLock := preload("../act_lock/api.gd")
const Mares := preload("../mares/api.gd")
const History := preload("../history/api.gd")
const Hud := preload("../hud/api.gd")
const Dialogue := preload("../dialogue/api.gd")
const AudioService := preload("../audio/api.gd")
const BodyChangeService := preload("../body_change/api.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const Cycle := preload("../shared/cycle.gd")
static var L := preload("../shared/log.gd").L("act/node")
const SELF := preload("res://mods/unfplap/act/node.gd")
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
signal started(pony: Node3D)
## The one committed result; a skipped or aborted act emits none.
signal result(report: ACT_EVENTS.Result)

var _ctx: T.Context
var _state: T.State
var _act_lock: ActLock
var _live: Live
var _host: Host
var _heat: Heat
var _stool_service: StoolService
var _anatomy_core: AnatomyCore
var _body_change: BodyChangeService
var _kiss: Kiss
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


## The Act's side of the body-change handover: the ordered release and resume seams applied to the
## one Act, in the order the part asks for them. The node owns the frame order and the flags; this
## class only reaches the parts.
class ActSwap extends HandoverTypes.Swap:
	var ctx: T.Context
	var part: Handover
	## The Act's own body re-bind and VR build; the seams that change the presented body call back
	## into the node rather than rebuilding a second bind here.
	var bind_body := Callable()
	var open_vr := Callable()

	func release_graph() -> void:
		ctx = null
		part = null
		bind_body = Callable()
		open_vr = Callable()

	## The act node is a child of the mod entry, not of her body, so the old body can be freed
	## without re-parenting anything.
	func attach_to_world() -> void:
		pass

	func release_carry() -> bool:
		return ctx.hold != null and bool(ctx.hold.release_carry())

	func release_contacts() -> void:
		if ctx.kiss != null:
			ctx.kiss.reset()
		if ctx.hands != null:
			ctx.hands.reset()

	## The auto stroke is hers across the swap; the generator stops so no move lands on the body
	## that is being released, and the resume switches it back on.
	func remember_auto() -> void:
		if part == null or ctx.input == null:
			return
		var on := bool(ctx.input.auto_readout().on)
		part.remember_auto(on)
		if on:
			ctx.input.toggle_auto()

	func release_act_body() -> void:
		if ctx.wings != null:
			ctx.wings.release()
		if is_instance_valid(ctx.anatomy):
			ctx.anatomy.exit_act()
		# The handle was closed with the old body; the resume enters the new one.
		ctx.anatomy_act = null
		if is_instance_valid(ctx.anon_anatomy):
			ctx.anon_anatomy.exit_act()

	func release_scene() -> void:
		if ctx.hold == null:
			return
		ctx.hold.release_nav()
		ctx.hold.restore_face_turn()

	## The bone restore alone: the pose part owns the ledger the old runtime kept beside it.
	func release_swap_pose() -> void:
		if ctx.pose != null:
			ctx.pose.restore_bones()

	func restore_camera() -> void:
		if ctx.camera != null and ctx.camera.camera_owned:
			ctx.camera.finish_act()

	## The act's sound closes with the old body: its breath loop is driven by the tick that the
	## suspension stops, so leaving it open would hold the last rate. The resume reopens it.
	func stop_breath() -> void:
		if ctx.audio != null:
			ctx.audio.end_act()

	func resume_body() -> void:
		if bind_body.is_valid():
			bind_body.call()
		var body := ctx.mare
		if not is_instance_valid(body):
			return
		# The game marks sleep with a plain property on her body, and not every body carries it,
		# so the existence read stays the guard the write cannot.
		if body.get("sleeping") != null:
			body.sleeping = false
		body.set_meta("sex_active", true)

	## The anatomy handle was closed with the old body; the new one enters the act in the same
	## family, because the pose is rebuilt after this.
	func prepare_anatomy_act() -> void:
		var family := _family()
		if is_instance_valid(ctx.anatomy):
			ctx.anatomy_act = ctx.anatomy.enter_act(ctx.mare, family)
		if is_instance_valid(ctx.anon_anatomy):
			ctx.anon_anatomy.enter_act()

	## The live reads again on the new body: the pose's config, and the act's sound, whose handle
	## the release closed.
	func apply_resume_settings() -> void:
		if ctx.pose != null:
			ctx.pose.apply_live_settings()
		if ctx.audio != null:
			ctx.audio.begin_act(ctx.mare, ctx.mare_id, ctx.request.bed as Node3D)

	func rebind_reactions() -> void:
		if ctx.reactions == null:
			return
		ctx.reactions.bind_scene(ctx.mare)
		if ctx.pose != null:
			ctx.reactions.bind_tail(ctx.pose.tail())

	## Rebuild the pose the act was in on the new skeleton; the entrance ramp is skipped because
	## the act is continuing, not entering.
	func rebuild_act_pose() -> void:
		var pose_id := part.pose if part != null else ""
		if ctx.pose == null or pose_id.is_empty():
			return
		var camera := World.camera()
		var look := Vector3.ZERO
		var camera_at := Vector3.INF
		if is_instance_valid(ctx.mare):
			look = ctx.mare.global_position
		if is_instance_valid(camera):
			look = camera.global_position
			camera_at = look
		if not ctx.pose.rebuild(pose_id, look, camera_at):
			SELF.L.debug("body swap: the new body has no pose to rebuild pony=%s", [ctx.mare_id])
			return
		if ctx.reactions != null:
			ctx.reactions.bind_tail(ctx.pose.tail())

	func reset_visual_for_form() -> void:
		if ctx.camera == null:
			return
		ctx.camera.reset_shot()
		ctx.camera.camera_basis_ready = false

	## The old body's Hips handshake must not survive; the player's anatomy owns the value.
	func reset_pelvis() -> void:
		if not is_instance_valid(ctx.anon_anatomy):
			return
		var handle: Variant = ctx.anon_anatomy.handle()
		if handle != null:
			handle.reset_pelvis()

	func reset_lean() -> void:
		if ctx.camera != null:
			ctx.camera.reset_lean_state()

	## The shot opens again; a standing headset act is the one case that starts the VR part.
	func open_camera() -> void:
		if ctx.camera == null:
			return
		var started := ctx.camera.begin_act(_family(), bool(ctx.metrics.player_pony),
			World.headset_view())
		if started and open_vr.is_valid():
			open_vr.call()

	func reset_wings() -> void:
		if ctx.wings != null:
			ctx.wings.reset()

	func claim_nav() -> void:
		if ctx.hold == null:
			return
		ctx.hold.claim_nav(ctx.mare_id)

	func pause_face_turn() -> void:
		if ctx.hold != null:
			ctx.hold.pause_face_turn(true)

	func reset_face() -> void:
		if ctx.face == null:
			return
		ctx.face.clear_face()
		ctx.face.set_face(0.45, Face.ACT_LIDS)

	## The pose-change fan-out in the order the start uses: the pose, then the camera and hands.
	func apply_pose_change() -> void:
		if ctx.pose == null:
			return
		var view := ctx.pose.view()
		ctx.pose.pose_changed()
		if ctx.camera != null:
			ctx.camera.pose_changed(view)
		if ctx.hands != null:
			ctx.hands.pose_changed(view)
		if ctx.anatomy_stage != null:
			ctx.anatomy_stage.pose(view)

	func begin_integrations() -> void:
		if ctx.integrations != null:
			ctx.integrations.begin()

	func sync_hud() -> void:
		if ctx.hud != null:
			ctx.hud.card(ctx.live)

	## `part.auto_on` is the state the release kept; the meter is a fresh part after a swap, so
	## the resume restarts the stroke from the hand's current depth.
	func resume_auto() -> void:
		if part == null:
			return
		var live := str(ctx.live.state) == "Progress"
		if part.auto_on and live and ctx.input != null:
			ctx.input.toggle_auto()
		part.clear_auto()

	## A revised form on the same presented body: the same bind as a resume with none of the
	## resume's scene work and no second Act.
	func rebind_body() -> void:
		if bind_body.is_valid():
			bind_body.call()
		if ctx.pose != null and ctx.hands != null:
			ctx.hands.pose_changed(ctx.pose.view())

	## The source reports a body the roster already lists: adopt it, so the watcher's next tick
	## finds a body to resume on instead of waiting for the watchdog.
	func adopt_pending_body(body: Node) -> bool:
		if ctx == null or not is_instance_valid(body) or not body is Node3D:
			return false
		var listed: Node3D = ctx.mares.body(ctx.mare_id) if ctx.mares != null else null
		if listed != body:
			return false
		ctx.mare = body as Node3D
		if part != null:
			part.adopt(body)
		return true

	## The pose family the resume rebuilds and the camera opens on.
	func _family() -> String:
		var view := ctx.pose.view() if ctx.pose != null else null
		if view != null and not str(view.family).is_empty():
			return str(view.family)
		return "bed"


## The act's start request comes from `act_lock`; the collaborator handles are bound by main's
## factory. `audio` is the per-act handle from the audio service, or null when audio is off;
## `body_change` is the world form service the handover reads, and null in a suite.
func _init(request: Types.ActStartRequest, act_lock: ActLock, mares: Mares, history: History,
		hud: Hud, dialogue: Dialogue, audio: AudioService.ActAudio, stool_service: StoolService,
		anatomy_core: AnatomyCore, body_change: BodyChangeService = null) -> void:
	process_priority = PRESENT_PRIORITY
	_act_lock = act_lock
	_stool_service = stool_service
	_anatomy_core = anatomy_core
	_body_change = body_change
	_mare_id = request.mare_id
	_live = Live.new()
	_host = Host.new()
	_ctx = T.Context.new()
	_ctx.request = request
	_ctx.mare_id = request.mare_id
	_ctx.mare = request.mare as Node3D
	_ctx.player = World.player_body()
	_ctx.metrics = Types.ActMetrics.new()
	_ctx.metrics.pony_id = request.mare_id
	_ctx.metrics.event_id = request.event_id
	_ctx.metrics.serial = request.serial
	_ctx.metrics.form_id = request.mare_id
	_ctx.metrics.meter = ACT_METER.new()
	_ctx.hud = hud
	_ctx.dialogue = dialogue
	_ctx.mares = mares
	_ctx.history = history
	_ctx.live = _live
	_ctx.host = _host
	_build_parts(audio)
	_sync_frame()


## Start runs only once the node is in the tree: a failed start still has a tree to release.
func _ready() -> void:
	_ctx.input.bind_viewport(get_viewport())
	_state = Start.new()
	_state.enter(_ctx)
	# Publish the entrance now, so the first frame's HUD and caption already read Start.
	_sync_frame()
	_api_note_form()


func _process(dt: float) -> void:
	if _ctx == null or _ctx.done or _ctx.suspended or not World.ready():
		return
	PERF.begin("act_render")
	_state.present(dt, _ctx)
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
	var spent := _take_handover(dt)
	var stepping := not spent and not _ctx.suspended and World.ready()
	if stepping:
		_vr_step(dt)
		_ctx.input.poll(dt)
		if _ctx.camera != null:
			var look := _ctx.input.take_look()
			if look != Vector2.ZERO:
				_ctx.camera.look_input(look)
		_anatomy_command()
		var next: T.State = _state.update(dt, _ctx)
		if next != null:
			_transition(next)
			# The step that changes the word reports it, so a short exit still reports Finish.
			_emit_progress(_state_name(), _pose_id())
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


## The anatomy part's one discrete command, read before the state consumes its own verbs.
func _anatomy_command() -> void:
	if _ctx.anatomy_stage != null:
		_ctx.anatomy_stage.command(_state_name(), _ctx.climax)


## The anatomy part's fixed step, after the state update: this step's phase, stroke and shot size
## are what the anatomy aims with, so a finished act does not step it again.
func _anatomy_step(dt: float) -> void:
	if _ctx.anatomy_stage == null or _ctx.done:
		return
	_ctx.anatomy_stage.step(dt, _ctx.pose.view(), _state_name(), _ctx.climax)


## The Act node is destroyed without Finish (world close, a lost body): the abort path runs the
## one teardown, then the lock goes. This is the only lock release. When the game tree is already
## gone there is no relationship store left to reach, so the exit stays ABORTED; a body that
## vanished while the game still lives ends EARLY.
func _exit_tree() -> void:
	set_process(false)
	set_physics_process(false)
	_release_vr()
	if _ctx != null and not _ctx.done:
		var reason := Types.FinishReason.ABORTED \
			if _state is Start or not World.ready() else Types.FinishReason.EARLY
		var finish := Finish.new(reason)
		_transition(finish)
		finish.flush(_ctx)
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
func _build_parts(audio: AudioService.ActAudio) -> void:
	_ctx.pose = PoseSession.new(_ctx.mare, _ctx.player, _ctx, self)
	_ctx.pose_view = _ctx.pose.view()
	_ctx.hands = Hands.new(_ctx)
	_ctx.camera = CameraPart.new(_ctx, _ctx.hands)
	# The camera drives the standing Anon body by phase; the body part gates itself to a standing
	# family and leaves a bed act, an AnonPony or a headset alone.
	_ctx.camera.standing_anon = StandingAnon.new(_ctx)
	_ctx.anatomy = _node(_ctx.mare, Anatomy.NODE_NAME) as Anatomy
	_ctx.anatomy_stage = AnatomyStage.new()
	_ctx.anatomy_stage.bind(_ctx)
	_ctx.anon_anatomy = _node(_ctx.player, AnonAnatomy.NODE_NAME) as AnonAnatomy
	_ctx.face = Face.new(_ctx)
	_ctx.face.bind(_ctx.mare, self)
	_ctx.reactions = Reactions.new(_ctx.mare, _ctx.anatomy)
	_ctx.input = ActInput.new()
	_ctx.input.bind(_ctx.pose.view(), _ctx)
	_ctx.hold = Hold.new(_ctx.mare)
	_ctx.act_lock = _act_lock
	_ctx.placement = Placement.new()
	_ctx.placement.bind(_ctx)
	_ctx.integrations = Integrations.new(_ctx)
	_ctx.audio = audio
	_ctx.readiness = Readiness.new(_shaft_length, _pose_family, _in_heat)
	_ctx.consent = ConsentPart.new(_ctx.mare, self, _ctx.mare_id, _ctx.request.event_id,
		_ctx.face, _ctx.dialogue, _ctx.history)
	_ctx.afterglow = AfterglowPresentation.new()
	_ctx.afterglow.wire(_ctx.face, _ctx.reactions, _ctx.history)
	_ctx.afterglow.set_act(_ctx.mare_id, _ctx.request.event_id)
	_ctx.afterglow.bind_view(_ctx.pose_view)
	_ctx.wings = Wing.new(_ctx)
	_kiss = Kiss.new(_ctx.mare, _ctx.mare_id, _ctx.pose, _ctx.hold as Hold)
	_ctx.kiss = _kiss
	if _stool_service != null:
		var stool_part := Stool.new()
		stool_part.bind(_stool_service, _ctx.mare,
			World.player_rig() as Node3D, _anatomy_core)
		_ctx.stool = stool_part
	# The hands part reaches the meter through the host callbacks, so a real caress, kiss or smack
	# is one readiness touch; a smack's impact is the reaction part's own fan-out.
	_host.on_caress = Callable(self, "_on_caress")
	_host.on_kiss = Callable(self, "_on_kiss")
	_host.on_smack = Callable(self, "_on_smack")
	_host.on_anatomy_react = Callable(self, "_on_anatomy_react")
	_host.on_smack_hit = Callable(self, "_on_smack_hit")
	_host.now = Callable(self, "_now")
	# The input layer's live panel state and the shared Beat holds are parts the presentation reads
	# through the host; the mod gate is the world's own registry.
	_host.auto_panel_open = Callable(_ctx.input, "auto_panel_open")
	_host.hold_excitement = Callable(_ctx.hold, "hold_beat")
	_host.release_excitement = Callable(_ctx.hold, "release_beat")
	_host.mod_enabled = Callable(World.mods(), "active")
	_host.on_act_started = Callable(self, "_announce_started")
	# The authored oral visemes are letters for her mouth rig; an empty letter releases it.
	_host.set_mouth_viseme = Callable(self, "_set_viseme")
	# The stare and lock timings run on the act's processed clock, and the stay-close reward reads
	# the hands' live caress.
	_ctx.face.clock = Callable(self, "_now")
	_ctx.afterglow.caress_active = Callable(_ctx.hands, "any_active")
	# The bed view and the bed hands read his posed body through the pose part, and the kiss lean
	# reads her face point through the camera part.
	_host.missionary_anon = Callable(_ctx.pose, "act_body")
	_host.missionary_face_point = Callable(_ctx.camera, "missionary_face_point")
	_host.set_look = Callable(self, "_set_look")
	_host.set_forced_glance = Callable(self, "_set_glance")
	_host.set_camera_basis_ready = Callable(self, "_set_camera_ready")
	_host.set_head_back = Callable(_ctx.pose, "set_head_back")
	_host.aim_look = Callable(_ctx.pose, "aim_look")
	_host.director = Callable(self, "_director")
	_host.speech_stop = Callable(self, "_speech_stop")
	# The standing hands and the Anon thrust wrapper share the player's live desktop driver; a bed
	# act reads its act body instead, and a body without a driver answers null.
	_host.desktop_pose_driver = Callable(self, "_pose_driver")
	if _ctx.audio != null:
		_host.play_mouth_kiss = Callable(_ctx.audio, "mouth_kiss")
	_heat = _node(_ctx.mare, Heat.NODE_NAME) as Heat
	_build_handover()
	_open_vr()


## The body-change part: one read record, the Act's own swap adapter and the world form service.
## The presentation writes are bound once, so the per-step fill allocates nothing.
func _build_handover() -> void:
	var read := HandoverTypes.Reads.new()
	read.set_face = Callable(self, "_form_face")
	read.add_heat = Callable(self, "_form_heat")
	read.set_cue = Callable(self, "_form_cue")
	read.set_status = Callable(self, "_form_status")
	read.score_talk = Callable(_ctx.readiness, "talk")
	var swap := ActSwap.new()
	swap.ctx = _ctx
	swap.bind_body = Callable(self, "_adopt_swap_body")
	swap.open_vr = Callable(self, "_open_vr")
	var handover := Handover.new(read, swap, _ctx.history, _body_change)
	swap.part = handover
	_ctx.handover = handover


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


## The body-change step before the act's own work: the handover decides, the Act applies one
## action, and the roster watch stays the fallback for a body that changed without a record.
## True means this frame is spent (suspended, rebound or ended).
func _take_handover(dt: float) -> bool:
	var handover: Handover = _ctx.handover
	if handover == null:
		return _watch_body()
	_fill_handover(handover)
	match handover.tick(dt):
		HandoverTypes.Action.SUSPEND:
			if not handover.release(handover.candidate):
				return _watch_body()
			_ctx.suspended = true
			_ctx.input.set_suspended(true)
			L.debug("suspend body pony=%s state=%s", [_mare_id, _state_name()])
			return true
		HandoverTypes.Action.RESUME:
			if not handover.resume():
				_lost_body()
				return true
			_ctx.suspended = false
			_ctx.input.set_suspended(false)
			L.debug("resume body pony=%s state=%s", [_mare_id, _state_name()])
			return true
		HandoverTypes.Action.FAIL:
			L.debug("body swap failed pony=%s reason=%s", [_mare_id, handover.fail_reason])
			_lost_body()
			return true
		HandoverTypes.Action.END_RESTORE:
			_restore_interrupted()
			return true
	# A suspended act rebinds only through its one resume; nothing else may move under it.
	if _ctx.suspended:
		return false
	# Her live form beats: the same talk turn the meter reads, and the once-per-act offer.
	if _state_name() == "Progress" and not _ctx.climax:
		handover.player_line_tick(_director())
		handover.offer_tick()
		handover.hint_tick()
	return _watch_body()


## Fill the handover's reused read record from the live act: the roster's body, the live pose id,
## the phase flags, the meter and the line channel. Every field is a read.
func _fill_handover(handover: Handover) -> void:
	var read := handover.reads
	var body: Node3D = _ctx.mare
	if _ctx.mares != null:
		var listed := _ctx.mares.body(_mare_id)
		if is_instance_valid(listed):
			body = listed
	read.pony = body
	read.mare_id = _mare_id
	read.event_id = _ctx.request.event_id
	var view: PoseView = _ctx.pose.view() if _ctx.pose != null else null
	var pose_id := str(view.id) if view != null else ""
	read.pose_id = pose_id if not pose_id.is_empty() else str(_ctx.request.pose)
	read.live = not _ctx.done and not _ctx.suspended and not _state_name().begins_with("Finish")
	read.restoring = _state_name().begins_with("Finish")
	read.active = _state_name() == "Progress" and not _ctx.climax
	var readiness: Readiness = _ctx.readiness
	read.depth = readiness.depth() if readiness != null else 0.0
	read.climaxes = readiness.climaxes() if readiness != null else 0
	read.max_climaxes = int(C.max_pony_climaxes)
	read.satisfaction = readiness.satisfaction() if readiness != null else 0.0
	read.cue = readiness.cue_text() if readiness != null else ""
	read.now = _ctx.clock
	read.reaction_max_age = C.reaction_max_age_seconds
	read.dialogue = _ctx.dialogue
	handover.set_form_hint_debug(C.debug_mode)


## The roster read, with the Act's own handle as the fallback: a scan that has not listed her yet
## must not read as a lost body, so only a really gone body ends the act. A really different body
## re-binds the handles and keeps the state, so a form change never restarts it.
func _watch_body() -> bool:
	var body: Node3D = _ctx.mares.body(_mare_id) if _ctx.mares != null else null
	if is_instance_valid(body):
		if body == _ctx.mare:
			return false
		_rebind(body)
		return true
	if is_instance_valid(_ctx.mare) and _ctx.mare.is_inside_tree():
		return false
	_lost_body()
	return true


func _lost_body() -> void:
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
	L.debug("restore interrupted by a body change pony=%s", [_mare_id])
	var finish := _state as Finish
	if finish != null:
		finish.flush(_ctx)
		return
	_lost_body()


## The resume's body: the read the handover selected, re-checked against the roster by id. The
## suspension flag stays the handover's until the node clears it after the resume.
func _adopt_swap_body() -> void:
	var handover: Handover = _ctx.handover
	if handover == null:
		return
	var body: Node3D = handover.reads.pony
	if _ctx.mares != null:
		var listed := _ctx.mares.body(_mare_id)
		if is_instance_valid(listed):
			body = listed
	if not is_instance_valid(body):
		return
	_rebind(body)


## Re-point every body handle at `body`. The act's state, serial and history survive; the caller
## owns the suspension flag and the scene work that follows.
func _rebind(body: Node3D) -> void:
	L.debug("rebind body pony=%s state=%s", [_mare_id, _state_name()])
	_ctx.mare = body
	_ctx.anatomy = _node(body, Anatomy.NODE_NAME) as Anatomy
	# The old body's anatomy handle is closed with it; a resumed act enters the new body's own.
	_ctx.anatomy_act = null
	_heat = _node(body, Heat.NODE_NAME) as Heat
	_ctx.face.bind(body, self)
	_ctx.reactions.bind_scene(body)
	_ctx.pose.bind_body(body)
	if _ctx.hold != null:
		_ctx.hold.rebind(body)
	if _ctx.consent != null:
		_ctx.consent.rebind(body)
	if _ctx.stool != null:
		_ctx.stool.rebind(body, World.player_rig(), _anatomy_core)
	if _ctx.audio != null:
		_ctx.audio.rebind_body(body, _mare_id, _ctx.request.bed as Node3D)
	_sync_frame()
	_api_note_form()


## The optional room-scale part: a headset in the standing act, with the anatomy it drives both
## live. Desktop, a bed act and a missing rig build nothing at all.
func _open_vr() -> void:
	_release_vr()
	if _ctx == null or not World.ready() or not World.headset_view():
		return
	if str(_ctx.request.pose) != "standing":
		return
	if not is_instance_valid(_ctx.anatomy) or not is_instance_valid(_ctx.anon_anatomy):
		return
	var part: Vr = Vr.attach(World.player_rig())
	if part == null:
		return
	# The two face buttons and the oral gate need the anatomy act handle and the input part's
	# command sink; the Act exposes neither, so they stay unbound and the part no-ops them rather
	# than growing a second path into the anatomy.
	part.bind(Callable(self, "_vr_forward"), Callable(self, "_vr_depth"),
		Callable(self, "_vr_command").bind(ACT_COMMANDS.HOLE),
		Callable(self, "_vr_oral_ready"),
		Callable(_host, "touch").bind("caress"), Callable(self, "_pony_value"),
		Callable(self, "_vr_command"))
	_ctx.vr = part
	L.debug("vr attached pose=%s pony=%s", [_ctx.request.pose, _mare_id])


## The act is leaving the live states: the part drops its scene handles. Safe to repeat.
func _release_vr() -> void:
	if _ctx == null or _ctx.vr == null:
		return
	_ctx.vr.exit()
	_ctx.vr = null


## One optional fixed step. The part runs while the act presents (Progress and Afterglow) and its
## right-hand hold feeds the same act key the desktop reads.
func _vr_step(dt: float) -> void:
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
		part.update(dt)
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
	if is_instance_valid(_ctx.mare):
		var forward := -_ctx.mare.global_basis.z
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


## The pony the VR part reads a live touch body from.
func _pony_value() -> Node:
	return _ctx.mare


## The player's live desktop pose driver: the standing hands and the thrust wrapper install on it.
## A bed act reads its act body instead, and a rig without a driver answers null.
func _pose_driver() -> Node:
	return World.anon().pose_driver()


## The form beat's presentation writes, read at use so a config edit lands without a restart.
func _form_face(smile: float) -> void:
	_ctx.face.set_face(smile, Face.ACT_LIDS)


func _form_heat(amount: float) -> void:
	_ctx.readiness.heat(amount)


func _form_cue(text: String) -> void:
	_ctx.readiness.cue(text, C.override_seconds)


func _form_status(text: String) -> void:
	if _ctx.hud != null:
		_ctx.hud.anatomy_status(text)


## The frame values every part shares: the act's context keeps the state, the profile, the fixed
## step and the scene, so nothing here is copied into a second record.
func _sync_frame() -> void:
	_ctx.profile = C.char(_mare_id).raw()
	_ctx.physics_delta = get_physics_process_delta_time()
	_ctx.headset_view = World.headset_view()
	var viewport := get_viewport()
	if viewport != null:
		_ctx.viewport = viewport
	_ctx.metrics.heat = _in_heat()
	_sync_kiss()
	_publish_live()


## The snapshot consumers outside the act read, written once per fixed step from the parts that own
## each value. It is a read-only view for them: nothing here is read back inside the act.
func _publish_live() -> void:
	var live := _live
	live.pony = _ctx.mare
	live.pony_id = _mare_id
	live.display_name = _ctx.display_name()
	live.event_id = _ctx.request.event_id
	live.state = _state_name()
	live.climax = _state_name() == "Progress" and _ctx.climax
	live.act_seconds = _ctx.clock
	live.cycle_heat = _ctx.metrics.heat
	live.max_pony_climaxes = int(C.max_pony_climaxes)
	live.pose_view = _ctx.pose_view
	live.anon = _ctx.anon_anatomy.handle() if _ctx.anon_anatomy != null else null
	var anatomy_stage: AnatomyStage = _ctx.anatomy_stage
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
	live.form_hint = _ctx.handover.form_hint() if _ctx.handover != null else ""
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
## Act keeps the part fed and the context carrying whether a kiss owns the face this frame. The
## shown latch is Progress's alone.
func _sync_kiss() -> void:
	if _kiss == null:
		return
	_kiss.reads.live = _state_name() == "Progress"
	_kiss.reads.camera = World.camera()
	var camera: CameraPart = _ctx.camera
	_kiss.reads.lean_view_side = camera.lean_view_side if camera != null else 0.0
	_kiss.reads.anon_height_scale = camera.anon_height_scale if camera != null else 1.0
	_kiss.reads.standing_lean_scale = camera.standing_lean_scale if camera != null else 1.0


## The act's presented form id: a borrowed form keeps its provider id, her own body reads as the
## identity. The read record is refreshed here because the start and a rebind run outside the
## handover step.
func _form_id() -> String:
	if _ctx.handover != null:
		var form: Variant = _ctx.handover.form()
		if form != null:
			var form_id := str(form.form_id).strip_edges()
			return form_id if not form_id.is_empty() else _mare_id
	var stored := str(_ctx.metrics.form_id).strip_edges()
	return stored if not stored.is_empty() else _mare_id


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


## The one act-start announcement: the start state calls the host after the presentation is in
## place, and the entry connects this signal to the world integrations' pack hooks.
func _announce_started(pony: Node3D) -> void:
	started.emit(pony)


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


## One form per presented body: the start's bind and a handover rebind, never a frame. A repeat of
## the previous entry is dropped so a rebind onto the same form does not double the sequence.
func _api_note_form() -> void:
	if _ctx == null or _ctx.handover == null:
		return
	_fill_handover(_ctx.handover)
	var form_id := _form_id()
	_ctx.metrics.form_id = form_id
	var forms := _ctx.metrics.forms
	if forms.is_empty() or forms[forms.size() - 1] != form_id:
		forms.append(form_id)


## His visible shaft length, read by the readiness part; zero when the anatomy is off.
func _shaft_length() -> float:
	var anon: AnonAnatomy = _ctx.anon_anatomy
	if anon == null:
		return 0.0
	var handle: Variant = anon.handle()
	if handle == null or not handle.has_method("shaft_length_m"):
		return 0.0
	return float(handle.shaft_length_m())


## The pose family the live view reports, or "" before the pose has a view.
func _pose_family() -> String:
	var view: Variant = _ctx.pose.view() if _ctx.pose != null else null
	return str(view.family) if view != null else ""


## Whether she is in heat right now; the readiness part's stroke boost reads it.
func _in_heat() -> bool:
	if _heat == null or not is_instance_valid(_ctx.mare):
		return false
	return _heat.phase(_ctx.mare) == Cycle.HEAT


func _on_caress() -> void:
	_ctx.readiness.touch("caress")


func _on_kiss() -> void:
	_ctx.readiness.touch("kiss")


func _on_smack() -> void:
	_ctx.readiness.touch("smack")


func _on_smack_hit(strength: float) -> void:
	_ctx.reactions.smack(strength)


## A kiss or a smack makes the presented anatomy react. The handle is live only while an act's
## anatomy is open, and a body swap closes and reopens it, so this reads the current handle.
func _on_anatomy_react() -> void:
	if _ctx.anatomy_act != null:
		_ctx.anatomy_act.react()


func _set_look(yaw: float, pitch: float) -> void:
	if _ctx.camera != null:
		_ctx.camera.note_look(yaw, pitch)


func _set_glance(side: String) -> void:
	if _ctx.camera != null:
		_ctx.camera.note_forced_glance(side)


func _set_camera_ready() -> void:
	if _ctx.camera != null:
		_ctx.camera.camera_basis_ready = true


func _director() -> Node:
	return get_tree().get_first_node_in_group("conversation_director") if is_inside_tree() else null


func _speech_stop() -> void:
	if _ctx.dialogue != null:
		_ctx.dialogue.end_act(_ctx.request.event_id, false)
		_ctx.dialogue.stop_oral_turn(_ctx.mare_id)
	if not is_instance_valid(_ctx.mare):
		return
	var view := World.pony(_ctx.mare)
	if not view.speaking():
		return
	view.stop_speaking()
	if _ctx.anatomy_act != null:
		_ctx.anatomy_act.hold_mouth()


## One authored oral viseme on her mouth rig; the empty letter releases it. The anatomy provider
## owns the held shape, so it is the one route: it stores the letter and re-applies it after a
## speech stop.
func _set_viseme(letter: String) -> void:
	if _ctx.anatomy_act != null:
		_ctx.anatomy_act.set_mouth_viseme(letter)


## The act's processed-time clock, for the parts that pace a line or a sound.
func _now() -> float:
	return _ctx.clock


## The named part node on one body, or null when the optional part is off.
func _node(host: Node, node_name: String) -> Node:
	if not is_instance_valid(host):
		return null
	return host.get_node_or_null(node_name)
