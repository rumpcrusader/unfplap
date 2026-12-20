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
const POSES := preload("../poses/api.gd")
const DEFINITIONS := preload("../poses/definitions.gd")
const POSE_HOST := preload("../poses/host.gd")
const PoseTypes := preload("../poses/types.gd")
const CATALOG := preload("../shared/pose_catalog.gd")
const CameraPart := preload("camera/camera.gd")
const Hands := preload("hands/hands.gd")
const ActInput := preload("input.gd")
const External := preload("external.gd")
const ACT_CONTROL := preload("../shared/act_control.gd")
const EXTENSIONS := preload("res://mods/unfplap/extensions/api.gd")
const Hold := preload("hold.gd")
const Integrations := preload("integrations.gd")
const ConsentPart := preload("consent.gd")
const AfterglowPresentation := preload("afterglow_presentation.gd")
const ACT_COMMANDS := preload("../shared/act_commands.gd")
const Stool := preload("stool.gd")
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

## The shape conversation's slow poll: its offer and director turn are not frame deadlines.
const SHAPE_TALK_POLL_S := 0.25
## The heat phase's slow poll: it moves at day rolls, setting edits and debug overrides.
const HEAT_POLL_S := 0.25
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

## The act's own data and its typed handles. The node is the one writer of the data and the one
## composer of the handles; the states drive both and the parts read their owners.
var _act: T.Act
var _parts: T.Parts
## The typed handles the pose package reads, filled once every body-bound part exists. The pose
## session keeps the same record, so a part built before a later handle sees it appear.
var _pose_bindings: POSE_HOST = null
var _state: T.State
var _act_lock: ActLock
var _poses: POSES
var _stool_service: StoolService
var _anatomy: Anatomy
## The cross-mod extension registry the act reads its external controls from, or null without one.
var _extensions: EXTENSIONS = null
## The parts only the node drives: the anatomy stage, the optional VR part, the roster and the
## frame's scene values. No state reads them.
var _anatomy_stage: AnatomyStage
var _vr: Vr
## Debug test override; production reads the world's live headset state at the debug gate.
var _headset_view := false
## The shape conversation's slow poll countdown.
var _shape_talk_left := 0.0
## The heat phase's slow poll countdown.
var _heat_left := 0.0
## The kiss read feed's last written values, so a steady step skips the record write.
var _kiss_synced := false
var _kiss_live := false
var _kiss_camera: Camera3D = null
var _kiss_side := 0.0
var _kiss_height_scale := 1.0
var _kiss_lean_scale := 1.0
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
		anatomy: Anatomy, poses: POSES, extensions: EXTENSIONS = null) -> void:
	process_priority = PRESENT_PRIORITY
	_act_lock = act_lock
	_poses = poses
	_stool_service = stool_service
	_anatomy = anatomy
	_extensions = extensions
	_act = T.Act.new()
	_parts = T.Parts.new()
	_parts.mares = mares
	_act.request = request
	_act.mare_id = request.mare_id
	var mare_node := request.mare as Node3D
	_act.mare = Body.for_id(request.mare_id, mare_node)
	_act.player = PlayerBody.new(World.player_rig(), World.player_body())
	_act.metrics = Types.ActMetrics.new()
	_act.metrics.pony_id = request.mare_id
	_act.metrics.event_id = request.event_id
	_act.metrics.serial = request.serial
	_act.metrics.form_id = request.mare_id
	_act.metrics.meter = Types.ActMeter.new()
	_parts.hud = hud
	_parts.dialogue = dialogue
	_parts.history = history
	_parts.live = Live.new()
	_build_parts()
	_build_body(audio)
	_build_shape_talk()
	_sync_scene()
	_publish_live()


## Start runs only once the node is in the tree: a failed start still has a tree to release.
func _ready() -> void:
	_parts.input.bind_viewport(get_viewport())
	_state = Start.new()
	_state.enter(_act, _parts)
	# The successful start is announced before the first frame sync, so the entry's world
	# integrations see the act exactly once and only when Start settled.
	_emit_started()
	# Publish the entrance now, so the first frame's HUD and caption already read Start.
	_sync_scene()
	_publish_live()
	_api_note_form()


func _process(dt: float) -> void:
	if _act.done or _act.suspended or not World.ready():
		return
	PERF.begin("act_render")
	# The snapshot is a product of the render boundary: it is taken before the pose and the camera
	# present, so a consumer outside the act reads this frame's values, not the last physics step's.
	PERF.begin("act_render_publish")
	_publish_live()
	PERF.end("act_render_publish")
	# The render-order prefix exists once: the pose bone write, then the camera shot, then the
	# state's own render work, then the frame's one skeleton advance.
	PERF.begin("act_render_pose")
	_parts.pose.present()
	PERF.end("act_render_pose")
	PERF.begin("act_render_camera")
	_parts.camera.present(dt)
	PERF.end("act_render_camera")
	PERF.begin("act_render_state")
	_state.present(dt, _act, _parts)
	PERF.end("act_render_state")
	# The pass is queued after every act render writer, so the deferred modifier run reads the pose
	# they all left behind and the frame gets exactly one.
	PERF.begin("act_render_advance")
	_parts.pose.advance_render(dt)
	PERF.end("act_render_advance")
	PERF.end("act_render")


func _physics_process(dt: float) -> void:
	if _act.done:
		return
	PERF.begin("act_physics")
	_act.clock += dt
	if _pose_bindings != null:
		_pose_bindings.physics_delta = dt
	PERF.begin("act_fixed_prelude")
	_sync_scene(dt)
	_emit_progress(_state_name(), _pose_id())
	_parts.input.set_phase(_state_name())
	_parts.input.set_climaxes(_parts.readiness.climaxes())
	_parts.input.set_suspended(_act.suspended)
	_parts.external.poll()
	_parts.input.set_depth_hold(_parts.external.has_hold())
	var spent := _take_body_change(dt)
	PERF.end("act_fixed_prelude")
	var stepping := not spent and not _act.suspended and World.ready()
	if stepping:
		_vr_step()
		var look := _parts.input.take_look()
		if look != Vector2.ZERO:
			_parts.camera.look_input(look)
		_anatomy_command()
		PERF.begin("act_input_step")
		_parts.input.step(dt, _act.climax, _act.shaft_length, _pose_family())
		PERF.end("act_input_step")
		PERF.begin("act_state_update")
		var next: T.State = _state.update(dt, _act, _parts)
		PERF.end("act_state_update")
		if next != null:
			_transition(next)
			# The step that changes the word reports it, so a short exit still reports Finish.
			_emit_progress(_state_name(), _pose_id())
		PERF.begin("act_anatomy_step")
		_anatomy_step(dt)
		PERF.end("act_anatomy_step")
	# A spent frame and a live frame each reach the one end check; the suspended and not-ready
	# frames fall through to the chunk close without one.
	if spent or stepping:
		if _act.verdict != null and not _result_sent:
			_result_sent = true
			_emit_result()
		# A spent route (lost body, restore interruption) can enter Finish itself, so the word is
		# reported here as well as after a state update.
		_emit_progress(_state_name(), _pose_id())
		_finish_if_done()
	PERF.end("act_physics")


func _input(event: InputEvent) -> void:
	if _act.done or _act.suspended or not World.ready():
		return
	_parts.input.event(event)


## The discrete commands read before the state consumes its own verbs: the Z pose cycle, then the
## anatomy stage's hole/oral commands.
func _anatomy_command() -> void:
	if _parts.input.take_pose_cycle():
		_cycle_pose()
	_anatomy_stage.command(_state_name(), _act.climax)


## Advance the internal bed cycle on Z. A pose edge in flight, a non-bed family or an unavailable
## target simply leaves the live pose where it is; the refusal reason goes to the anatomy status.
func _cycle_pose() -> void:
	var view := _parts.pose.view()
	if view == null or int(view.pose_state) != PoseView.STEADY:
		return
	if str(view.family) != "bed":
		return
	var target := DEFINITIONS.next_cycle(str(view.id))
	if target.is_empty():
		return
	var result: PoseTypes.PoseResult = _parts.pose.request_pose(target)
	if result == null or result.ok:
		return
	_parts.hud.anatomy_status(result.reason)


## The anatomy stage's fixed step, after the state update: this step's phase, stroke and shot size
## are what the anatomy aims with, so a finished act does not step it again. The stage's values are
## fresh only after its step, which is the point the frame takes them.
func _anatomy_step(dt: float) -> void:
	if _act.done:
		return
	_anatomy_stage.step(dt, _parts.pose.view(), _state_name(), _act.climax)


## The Act node is destroyed without Finish (world close, a lost body): the abort path runs the
## one teardown, then the lock goes. This is the only lock release. When the game tree is already
## gone there is no relationship store left to reach, so the exit stays ABORTED; a body that
## vanished while the game still lives ends EARLY.
func _exit_tree() -> void:
	set_process(false)
	set_physics_process(false)
	if _extensions != null:
		_extensions.clear_act(_act.metrics.serial)
	_release_vr()
	# The last-resort unregister: the service holds bindings strongly, so a node freed without
	# Finish must still drop the act's body-change binding before the graph goes.
	if _parts.body_session != null:
		_parts.body_session.begin_exit()
	if not _act.done:
		var reason := Types.FinishReason.ABORTED \
			if _state is Start or not World.ready() else Types.FinishReason.EARLY
		var finish := Finish.new(reason)
		_transition(finish)
		PERF.begin("act_exit")
		finish.flush(_act, _parts)
		PERF.end("act_exit")
	if _lock_released:
		return
	_lock_released = true
	if _act_lock != null:
		_act_lock.release(self)


## The live mare's stable body handle, for the aim markers and the Show data collector.
func debug_mare() -> Body:
	return _act.mare


## The player's stable handle, for the aim markers.
func debug_player() -> PlayerBody:
	return _act.player


## The presented mare node, for the stock idle API and the wheel's act target.
func debug_mare_node() -> Node3D:
	if not _act.mare.live():
		return null
	return _act.mare.node()


## Her id, the running state's own name and the display word the debug actions print.
func mare_id() -> String:
	return _act.mare_id


## The act's serial, the id the cross-mod API and its live record are keyed by.
func serial() -> int:
	return _act.metrics.serial


## The act's live opening geometry and member depths as plain data for the cross-mod API.
func api_live_record() -> Dictionary:
	var in_use := "none"
	var vulva := Vector3.INF
	var anus := Vector3.INF
	var mouth := Vector3.INF
	var stage: AnatomyStage = _anatomy_stage
	if stage != null:
		in_use = stage.api_in_use()
		vulva = stage.api_vulva_point()
		anus = stage.api_anus_point()
		mouth = stage.api_mouth_point()
	var max_depth := 0.0
	var depth := 0.0
	var min_depth := 0.0
	var readiness: Readiness = _parts.readiness
	if readiness != null:
		max_depth = readiness.reach_m()
		depth = readiness.penetration_m()
		if max_depth > 0.0:
			min_depth = -minf(ACT_CONTROL.STANDOFF_M, max_depth)
	var anon: AnonAnatomy = null
	if stage != null:
		anon = stage.anon()
	if anon == null:
		anon = _anon_anatomy()
	var shown := anon != null and anon.showing()
	var base := Vector3.INF
	var tip := Vector3.INF
	if shown:
		base = anon.root_now()
		tip = anon.tip_world()
	return {
		"act_id": _act.metrics.serial,
		"openings": {
			"in_use": in_use,
			"vulva": vulva,
			"anus": anus,
			"mouth": mouth,
		},
		"member": {
			"shown": shown,
			"base": base,
			"tip": tip,
			"depth_m": depth,
			"min_depth_m": min_depth,
			"max_depth_m": max_depth,
		},
	}


func state_label() -> String:
	return _state_name()


## The readiness part's own climax force; the part refuses outside its scoring window.
func debug_force_climax() -> String:
	if _parts.readiness == null:
		return "No act is active."
	if _act.climax:
		return "She is already climaxing."
	if not _parts.readiness.debug_force_climax():
		return "She cannot climax now."
	return "Climax triggered for %s." % _act.display_name()


## Queue one neglect warning or stop on the consent part.
func debug_force_tolerance(kind: String) -> String:
	if not _parts.consent.debug_force(kind):
		return "Neglect forcing is only available during a live act."
	return "Neglect %s queued." % kind


## Ask the live shape conversation for one form change; its own answer is the action's line.
func debug_form_change(true_form: bool, shape_id: String) -> String:
	var answer: Variant = _parts.shape_talk.request(true_form, shape_id, true)
	var message := str(answer.message)
	return message if not message.is_empty() else "Form change refused."


## A pose cut: the hands drop their holds and rebind to the target path, and the kiss latch ends,
## so no source-pose hand or mouth state survives into the new pose.
func _reset_pose_scope(view: PoseView) -> void:
	_parts.hands.reset()
	_parts.hands.pose_changed(view)
	if _parts.body_session != null:
		_parts.body_session.presentation().kiss_end()


## The oral turn's idle soft kiss: the game's own kiss at her snout, through the presentation's
## audio handle. A released session is silent.
func _oral_kiss() -> void:
	if _parts.body_session != null:
		_parts.body_session.presentation().oral_kiss()


## The body session's face force; false when a spoken line owns the face.
func debug_force_act_face(face: String) -> bool:
	return _parts.body_session.debug_face_force(face)


## The live pose id, for the debug pair toggles and Show data.
func debug_pose_id() -> String:
	return _pose_id()


## Cycle the standing glance left, right and off. An empty answer means the act is not standing.
func debug_cycle_glance() -> String:
	if _parts.camera.pose_family() != "standing":
		return ""
	var side := str(_parts.camera.forced_glance)
	var next := ""
	if side.is_empty():
		next = "L"
	elif side == "L":
		next = "R"
	_parts.camera.note_forced_glance(next)
	return next


## Reload the live authored pose base. The empty answer is success.
func debug_reload_pose() -> String:
	var view: PoseView = _parts.pose.view()
	return _parts.pose.debug_reload_authored(str(view.id) if view != null else "")


func debug_request_pose(target: String) -> String:
	var result: PoseTypes.PoseResult = _parts.pose.request_pose(target)
	if result == null:
		return "Pose request failed."
	if not result.ok:
		return "Pose refused: %s." % result.reason
	return "Pose %s: %s." % [target, result.code]


## The two debug pair edges' wheel gates: the live view is one side of the pair, and the cowgirl
## also needs a desktop human act with both authored verdicts green.
func debug_facesit_available() -> bool:
	var view: PoseView = _parts.pose.view()
	var id := str(view.id) if view != null else ""
	return id == CATALOG.MISSIONARY or id == CATALOG.BED_FACESIT


func debug_cowgirl_available() -> bool:
	if bool(_act.metrics.player_pony) or _headset_view or World.headset_view():
		return false
	var view: PoseView = _parts.pose.view()
	var id := str(view.id) if view != null else ""
	if id != CATALOG.MISSIONARY and id != CATALOG.COWGIRL:
		return false
	var readiness: Variant = _parts.pose.readiness()
	if readiness == null:
		return false
	return readiness.asset_verdict(CATALOG.COWGIRL).ok \
		and readiness.rig_verdict(CATALOG.COWGIRL).ok


func debug_glance_available() -> bool:
	return _parts.camera.pose_family() == "standing"


## The stool part's own rows, or the one line that says it was not built.
func debug_stool_text() -> String:
	return _parts.stool.debug_state_text()


## The live act's Show data rows: its state, the meter, the body presentation, the pose
## diagnostics and the anatomy shell. The debug collector prints them under one section.
func debug_act_rows() -> Array[String]:
	var rows: Array[String] = []
	var view: PoseView = _parts.pose.view()
	rows.append("state=%s pose=%s" % [_state_name(), str(view.id) if view != null else ""])
	rows.append("climaxes=%d satisfaction=%.2f" % [
		_parts.readiness.climaxes(), _parts.readiness.satisfaction()])
	if _parts.body_session != null:
		rows.append("face:")
		for row: Variant in _parts.body_session.debug_face_rows():
			rows.append("  " + str(row))
		for row: Variant in _parts.body_session.debug_impact_rows():
			rows.append("  " + str(row))
	if view != null:
		var diagnostics: Variant = _parts.pose.debug_diagnostics()
		rows.append("pose state:")
		for row: Variant in diagnostics.debug_state_rows(int(view.pose_state)):
			rows.append("  " + str(row))
		rows.append("contact:")
		for row: Variant in diagnostics.debug_contact_rows():
			rows.append("  " + str(row))
		rows.append("gaze:")
		for row: Variant in diagnostics.debug_gaze_rows():
			rows.append("  " + str(row))
		var act_body: Variant = _parts.pose.act_body()
		if act_body != null and bool(act_body.live()):
			rows.append("anon eye=%s mouth=%s body=%s" % [
				str(act_body.eye_transform()), str(act_body.mouth_point()),
				str(act_body.transform())])
	rows.append("shell:")
	for row: Variant in _anatomy_stage.debug_shape_rows():
		rows.append("  " + str(row))
	return rows


## Build the parts this act owns. Main supplies the live services (dialogue, HUD, history, the
## roster, the serial and the form service); every per-act part is constructed here.
func _build_parts() -> void:
	# The pose package reads one typed record. It is built with the handles the Act already has and
	# filled as each later part appears; the pose session holds the same object, so the fill needs no
	# copy, and `bind` re-points the engine's contact drivers once the record is whole.
	_pose_bindings = POSE_HOST.new()
	_pose_bindings.body = _act.mare
	_pose_bindings.player = _act.player
	_pose_bindings.request = _act.request
	_pose_bindings.mare_id = _act.mare_id
	_pose_bindings.dialogue = _parts.dialogue
	_pose_bindings.pose_scope_reset = Callable(self, "_reset_pose_scope")
	_pose_bindings.mouth_kiss = Callable(self, "_oral_kiss")
	# The body-bound parts take the current node; the body session re-points them on a body change.
	_parts.pose = _poses.begin(_act.mare.node(), _pose_bindings, self)
	_parts.pose_view = _parts.pose.view()
	_pose_bindings.pose_view = _parts.pose_view
	_parts.hands = Hands.new(_act.mare, _act.player, _parts.pose, {})
	_parts.camera = CameraPart.new(_act.player, _act.mare, _parts.pose, _parts.pose_view)
	_pose_bindings.camera = _parts.camera
	# The camera drives the standing Anon body by phase; the body part gates itself to a standing
	# family and leaves a bed act, an AnonPony or a headset alone.
	_anatomy_stage = AnatomyStage.new()
	_anatomy_stage.bind_anatomy(_anatomy)
	_pose_bindings.anatomy_stage = _anatomy_stage
	_parts.input = ActInput.new(_act.player)
	_parts.input.bind(_parts.pose.view(), _parts.camera, _anatomy_stage)
	_parts.external = External.new(_extensions, _act.metrics.serial)
	_pose_bindings.input = _parts.input
	# The hands read the camera's live outputs and the step's verbs; the late bind breaks the
	# construction cycle without a frame record.
	_parts.hands.bind_frame(_parts.camera, _parts.input)
	_parts.hold = Hold.new(_act.mare, _act.player)
	_parts.act_lock = _act_lock
	_parts.integrations = Integrations.new()
	_parts.readiness = Readiness.new()
	_pose_bindings.readiness = _parts.readiness
	_parts.camera.bind_frame(_parts.hands, _parts.input, _parts.readiness, _anatomy_stage)
	# The bridge reads the meter, the scene lease and the pose, so it binds once all exist.
	_parts.integrations.bind(_parts.readiness, _act.mare, _parts.hold, _parts.pose)
	var stool_part := Stool.new()
	stool_part.bind(_stool_service, _act.mare, _act.player, _anatomy)
	_parts.stool = stool_part
	_pose_bindings.stool = stool_part
	_parts.pose.bind(_pose_bindings)
	_open_vr()


## The body part and the parts that take it: the session the states and the body events call, the
## presentation it owns, the consent policy and the afterglow presentation. The session exists
## before the shape talk and before the first frame sync.
func _build_body(audio: AudioService.ActAudio) -> void:
	_parts.body_session = BodySession.new(_body_bindings(audio), self)
	_parts.body_session.form_changed.connect(_on_body_form_changed)
	_act.mare.will_transform.connect(_on_swap_began)
	_act.mare.transformed.connect(_on_swap_finished)
	_act.mare.form_revised.connect(_on_form_refreshed)
	_act.mare.transform_failed.connect(_on_swap_aborted)
	_act.mare.lost.connect(_on_body_lost)
	_parts.consent = ConsentPart.new(_parts.body_session, self, _act.mare_id, _act.request.event_id,
		_parts.dialogue, _parts.history)
	_parts.afterglow = AfterglowPresentation.new()
	_parts.afterglow.wire(_parts.body_session, _parts.history)
	_parts.afterglow.set_act(_act.mare_id, _act.request.event_id)
	_parts.afterglow.bind_view(_parts.pose_view)
	_parts.afterglow.caress_active = Callable(_parts.hands, "any_active")
	# The two parts built with the body-free handles take the rest once the body and the consent
	# policy exist; the session's grip on them is the same instance.
	_anatomy_stage.bind_act(_act.mare, _act.player, _parts.pose, _parts.readiness, _parts.camera,
		_parts.input, _parts.consent, _parts.hud)
	_parts.input.bind_body(_parts.body_session)
	_parts.camera.bind_session(_parts.body_session)


## The typed handles the body session drives: the stable mare and player handles, every body-bound
## part this act built, and the request values the plan reads.
func _body_bindings(audio: AudioService.ActAudio) -> BodyTypes.BodyBindings:
	var bindings := BodyTypes.BodyBindings.new()
	bindings.pose = _parts.pose
	bindings.camera = _parts.camera
	bindings.hands = _parts.hands
	bindings.anatomy_stage = _anatomy_stage
	bindings.hold = _parts.hold
	bindings.stool = _parts.stool
	bindings.integrations = _parts.integrations
	bindings.anatomy = _anatomy
	bindings.audio = audio
	bindings.mare = _act.mare
	bindings.player = _act.player
	bindings.mare_id = _act.mare_id
	bindings.pose_id = _act.request.pose
	bindings.bed = _act.request.bed as Node3D
	return bindings


## The shape conversation: one read record the Act fills each step. The body change itself and
## its record stay in the service and the body component.
func _build_shape_talk() -> void:
	var read := ShapeTalk.Reads.new()
	read.set_face = Callable(self, "_form_face")
	read.add_heat = Callable(self, "_form_heat")
	read.set_cue = Callable(self, "_form_cue")
	read.set_status = Callable(self, "_form_status")
	read.score_talk = Callable(_parts.readiness, "talk")
	read.dialogue = _parts.dialogue
	read.history = _parts.history
	_parts.shape_talk = ShapeTalk.new(_act.mare, read)


## The shape talk's read side: the same values the meter and the line channel read.
func _fill_shape_talk() -> void:
	if _parts.shape_talk == null:
		return
	var read := _parts.shape_talk.reads
	read.mare_id = _act.mare_id
	read.event_id = _act.request.event_id
	read.active = _state_name() == "Progress" and not _act.climax
	read.climaxes = _parts.readiness.climaxes()
	read.max_climaxes = int(C.max_pony_climaxes)
	read.satisfaction = _parts.readiness.satisfaction()
	read.cue = _parts.readiness.cue_text()
	read.now = _act.clock


## The form sequence and the published form id follow every retarget and refresh once.
func _on_body_form_changed(_form: BodyForm.BodyForm) -> void:
	_api_note_form()
	_sync_scene()


## One state step: leave, swap, enter. Never two in one physics frame.
func _transition(next: T.State) -> void:
	if _act.done:
		return
	_state.exit(_act, _parts)
	_state = next
	_state.enter(_act, _parts)


func _finish_if_done() -> void:
	if not _act.done or _finished:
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
		if _parts.shape_talk != null:
			_parts.shape_talk.abort_change()
		if _act.suspended and _resume_body():
			# The failed change left the old body standing; the act resumes on it.
			_wait_anatomy = false
			_act.suspended = false
			_parts.input.set_suspended(false)
			_resume_auto()
			_sync_hud()
			if _state != null:
				_state.resume_body(_act, _parts)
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
		if not _act.suspended and _parts.body_session._is_live():
			_suspend_for_body_change()
			if _act.done:
				return true
	if _swap_finished:
		_swap_finished = false
		if _act.suspended:
			return _try_resume_body(dt)
		# A body that changed before the session was live is already the handle's body; the
		# act only has to note the form it now presents. The frame is spent like any transition.
		_api_note_form()
		_sync_scene()
		if _parts.shape_talk != null:
			_parts.shape_talk.complete_change()
		return true
	if _resume_pending:
		return _try_resume_body(dt)
	if _form_refreshed:
		_form_refreshed = false
		if not _act.suspended:
			_parts.body_session.refresh_after_form()
			if _parts.shape_talk != null:
				_parts.shape_talk.complete_change()
		return false
	if _act.suspended:
		return false
	if _state_name() == "Progress" and not _act.climax:
		_fill_shape_talk()
		_shape_talk_left -= dt
		if _shape_talk_left <= 0.0:
			_shape_talk_left = SHAPE_TALK_POLL_S
			_parts.shape_talk.player_line_tick(World.director())
			_parts.shape_talk.offer_tick()
	return false


## The new body is presented; wait for the roster to place its per-body scene nodes, then
## rebuild. A body that never reaches the roster is resumed on after the grace.
func _try_resume_body(dt: float) -> bool:
	if not _act.suspended:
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
	_act.suspended = false
	_parts.input.set_suspended(false)
	_resume_auto()
	_sync_hud()
	if _state != null:
		_state.resume_body(_act, _parts)
	if _parts.shape_talk != null:
		_parts.shape_talk.complete_change()
	_open_vr()
	L.debug("resume body pony=%s state=%s", [_act.mare_id, _state_name()])
	return true


## True when the roster has reconciled the body this handle presents, or when there is no roster
## answer to wait for.
func _roster_reconciled() -> bool:
	return _parts.mares.reconciled(_act.mare)


## Release the old body for a change. The act keeps its state; a failed plan routes the act to its
## one exit instead of letting it run half-released. The consent part stops being live before the
## body parts are released, so no stop can land on a body the act has already let go.
func _suspend_for_body_change() -> void:
	_wait_anatomy = _mare_anatomy() != null
	if _act.mare.is_held():
		_release_carry()
	_remember_auto()
	_parts.consent.set_live(false)
	if not _parts.body_session.suspend_for_swap():
		_lost_body()
		return
	_act.suspended = true
	_parts.input.set_suspended(true)
	L.debug("suspend body pony=%s state=%s", [_act.mare_id, _state_name()])


## The one resume seam: the session re-points every body-bound part, then the live phases reopen the
## consent part. A refused rebuild leaves consent closed for the one exit.
func _resume_body() -> bool:
	if not _parts.body_session.resume_after_swap():
		return false
	_parts.consent.set_live(true)
	# The new body may bring a fresh heat and anatomy node; re-read the frame's scene values on
	# the next step rather than waiting out the slow poll.
	_heat_left = 0.0
	_kiss_synced = false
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
	L.debug("lost body pony=%s state=%s", [_act.mare_id, _state_name()])
	# A start that never reached Progress writes no history; a live act ends as an early end.
	var reason := Types.FinishReason.EARLY
	if _state is Start:
		reason = Types.FinishReason.ABORTED
	var finish := Finish.new(reason)
	_transition(finish)
	# There is no body left to pose: the teardown runs now instead of waiting for an idle pose.
	finish.flush(_act, _parts)


## A change her AI starts inside the restore window can free the body under the act before the one
## exit has returned its state: the act is already ending, so finish the flush now.
func _restore_interrupted() -> void:
	var finish := _state as Finish
	if finish != null:
		finish.flush(_act, _parts)
		return
	_lost_body()


## The carry release: the act was holding her and the change must take the body.
func _release_carry() -> bool:
	return bool(_parts.hold.release_carry())


## The auto stroke is hers across the swap: the generator stops so no move lands on the body that
## is being released, and the resume switches it back on.
func _remember_auto() -> void:
	_auto_was_on = bool(_parts.input.auto_readout().on)
	if _auto_was_on:
		_parts.input.toggle_auto()


func _resume_auto() -> void:
	if _auto_was_on and _state_name() == "Progress":
		_parts.input.toggle_auto()
	_auto_was_on = false


func _sync_hud() -> void:
	_parts.hud.card(_parts.live)


## The optional room-scale part: a headset in the standing act, with the anatomy it drives both
## live. Desktop, a bed act and a missing rig build nothing at all.
func _open_vr() -> void:
	_release_vr()
	if not World.ready() or not World.headset_view():
		return
	if str(_act.request.pose) != "standing":
		return
	if _act.player.is_pony():
		return
	if not is_instance_valid(_mare_anatomy()) or not is_instance_valid(_anon_anatomy()):
		return
	var part: Vr = Vr.attach(_act.player)
	if part == null:
		return
	# The two face buttons and the oral gate need the anatomy stage's command path and the input
	# part's command sink; the Act exposes neither, so they stay unbound and the part no-ops them
	# rather than growing a second path into the anatomy.
	part.bind(Callable(self, "_vr_forward"), Callable(self, "_vr_depth"),
		Callable(self, "_vr_command").bind(ACT_COMMANDS.HOLE),
		Callable(self, "_vr_oral_ready"),
		Callable(_parts.readiness, "touch").bind("caress"), Callable(self, "_pony_value"),
		Callable(self, "_vr_command"))
	_vr = part


## The act is leaving the live states: the part drops its scene handles. Safe to repeat.
func _release_vr() -> void:
	if _vr == null:
		return
	_vr.exit()
	_vr = null


## One optional fixed step. The part runs while the act presents (Progress and Afterglow) and its
## right-hand hold feeds the same act key the desktop reads.
func _vr_step() -> void:
	var part: Vr = _vr
	if part == null:
		_parts.input.set_vr_hold(false)
		return
	# Finish has begun: the restore is not a live act, so the part goes with the rest of the scene.
	if _state_name().begins_with("Finish"):
		_release_vr()
		_parts.input.set_vr_hold(false)
		return
	if _state_name() in VR_STATES:
		part.update()
	_parts.input.set_vr_hold(part.y_held)


## The VR part's discrete forward: the same command queue the desktop keys fill, so the hole and
## oral buttons take the live state's one path.
func _vr_command(command_id: String) -> bool:
	return _parts.input.request_command(command_id)


func _vr_oral_ready() -> bool:
	return _anatomy_stage != null and _anatomy_stage.oral_ready()


## The travel axis for the tracked hips: her facing projected onto the floor plane, normalized, so
## a pitched or leaning body cannot tilt the stroke. The anatomy side the act holds answers the
## entrance point alone, never which way she faces, so this axis is her posed body; a released body
## falls back to world forward.
func _vr_forward() -> Vector3:
	if _act.mare != null and _act.mare.live():
		var forward := -_act.mare.basis().z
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
	var readiness: Readiness = _parts.readiness
	if readiness == null:
		return
	readiness.set_penetration(value * readiness.reach_m())


## The pony the VR part reads a live touch body from, as the stable body handle.
func _pony_value() -> Body:
	return _act.mare


## The form beat's presentation writes, read at use so a config edit lands without a restart.
func _form_face(smile: float) -> void:
	if _parts.body_session != null:
		_parts.body_session.presentation().face_form(smile)


func _form_heat(amount: float) -> void:
	_parts.readiness.heat(amount)


func _form_cue(text: String) -> void:
	_parts.readiness.cue(text, Readiness.CUE_OVERRIDE_SECONDS)


func _form_status(text: String) -> void:
	_parts.hud.anatomy_status(text)


## The scene values the node owns and the parts read at use: whether she is in heat, the visible
## shaft length, and the kiss part's live reads. A negative step means a start or a body change:
## the heat phase is re-read at once, while the fixed step polls it at the slow cadence.
func _sync_scene(step: float = -1.0) -> void:
	if step < 0.0 or _heat_left <= 0.0:
		_heat_left = HEAT_POLL_S
		_act.heat = _in_heat()
	else:
		_heat_left = maxf(0.0, _heat_left - step)
	_act.shaft_length = _shaft_length()
	_sync_kiss(step < 0.0)


## Fill the outward view after the fixed-step owners have settled and before the render pass reads
## it. The act never reads this view back; only consumers outside the act do.
func _publish_live() -> void:
	var live := _parts.live
	live.pony = _act.mare.node()
	live.body = _act.mare
	live.pony_id = _act.mare_id
	live.display_name = _act.display_name()
	live.event_id = _act.request.event_id
	live.state = _state_name()
	live.climax = _state_name() == "Progress" and _act.climax
	live.act_seconds = _act.clock
	live.cycle_heat = _act.heat
	live.max_pony_climaxes = int(C.max_pony_climaxes)
	live.pose_view = _parts.pose_view
	var anatomy_stage: AnatomyStage = _anatomy_stage
	var anon := anatomy_stage.anon() if anatomy_stage != null else null
	live.anon = anon if anon != null else null
	live.hole_ready = anatomy_stage != null and anatomy_stage.hole_ready()
	live.oral_ready = anatomy_stage != null and anatomy_stage.oral_ready()
	var auto: Variant = _parts.input.auto_readout()
	if auto != null:
		live.auto_on = auto.on
		live.auto_layer_open = auto.panel_open
		live.auto_pace = auto.pace
		live.auto_min_depth = auto.min_depth
		live.auto_max_depth = auto.max_depth
		live.auto_shape = auto.shape
	var afterglow: AfterglowPresentation = _parts.afterglow
	live.close_hint = afterglow.hint() if afterglow != null else ""
	live.close_earned = afterglow != null and afterglow.close_caress_earned
	live.hud_readouts = bool(C.hud_readouts)
	var readiness: Readiness = _parts.readiness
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
func _sync_kiss(force := false) -> void:
	if _parts.body_session == null:
		return
	var camera: CameraPart = _parts.camera
	var live := _state_name() == "Progress"
	var cam := _act.player.camera()
	var side := camera.lean_view_side if camera != null else 0.0
	var height := camera.anon_height_scale if camera != null else 1.0
	var scale := camera.standing_lean_scale if camera != null else 1.0
	if not force and _kiss_synced and live == _kiss_live and cam == _kiss_camera \
			and side == _kiss_side and height == _kiss_height_scale \
			and scale == _kiss_lean_scale:
		return
	_kiss_synced = true
	_kiss_live = live
	_kiss_camera = cam
	_kiss_side = side
	_kiss_height_scale = height
	_kiss_lean_scale = scale
	_parts.body_session.presentation().kiss_reads(live, cam, side, height, scale)


## The act's presented form id: a borrowed form keeps its provider id, her own body reads as the
## identity. The handle is the one form read, refreshed on the start and on a body change.
func _form_id() -> String:
	var form_id := _act.mare.form_id()
	return form_id if not form_id.is_empty() else _act.mare_id


## The running state's own name; no state before `_ready` is idle.
func _state_name() -> String:
	return _state.name() if _state != null else "IDLE"


## The live pose family, or "" before the view has built.
func _pose_family() -> String:
	var view: PoseView = _parts.pose.view()
	return str(view.family) if view != null else ""


## The live pose id, or the requested pose while the view has not built yet.
func _pose_id() -> String:
	var view: PoseView = _parts.pose.view()
	var pose_id := str(view.id) if view != null else ""
	return pose_id if not pose_id.is_empty() else str(_act.request.pose)


## The live climax count, or zero before the readiness part exists.
func _climaxes() -> int:
	var readiness: Readiness = _parts.readiness
	return readiness.climaxes() if readiness != null else 0


## The one act-start announcement: Start flags its settled entrance and the Act emits the one signal
## the entry connects to the world integrations' pack hooks. An aborted start announces nothing.
func _emit_started() -> void:
	var start := _state as Start
	if start == null or not start.committed():
		return
	started.emit(_act.mare)


## One live snapshot when its change key differs from the last emission. `duration_s` is a
## snapshot, so time alone never emits.
func _emit_progress(state: String, pose_id: String) -> void:
	var readiness: Readiness = _parts.readiness
	var mood := readiness.mood() if readiness != null else ""
	var climaxes := _climaxes()
	var heat := _act.heat
	var form_id := _form_id()
	var climax := state == "Progress" and _act.climax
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
	report.act_id = _act.metrics.serial
	report.state = state
	report.climax = climax
	report.pony_id = _act.mare_id
	report.form_id = form_id
	report.pose = pose_id
	report.duration_s = _act.clock
	report.mood = mood
	report.climaxes = {"current": climaxes, "limit": int(C.max_pony_climaxes)}
	report.heat = heat
	progress.emit(report)


## The one committed result, on the step Finish writes its summary. A skipped act emits none.
func _emit_result() -> void:
	var verdict: Types.ActSummary = _act.verdict
	if verdict == null or verdict.skipped:
		return
	var report := ACT_EVENTS.Result.new()
	report.act_id = _act.metrics.serial
	report.pony_id = _act.mare_id
	report.form_id = _form_id()
	report.forms.assign(_act.metrics.forms)
	report.pose = _pose_id()
	report.duration_s = _act.clock
	report.thrusts = int(_act.metrics.meter.thrusts)
	report.climaxes = {"current": _climaxes(), "limit": int(C.max_pony_climaxes)}
	report.grade = verdict.grade
	report.stop_reasons.assign(verdict.reasons)
	report.outcome = {"romance": verdict.romance, "mood": verdict.mood}
	result.emit(report)


## One form per presented body: the start's bind and a body transition, never a frame. A repeat
## of the previous entry is dropped so a rebind onto the same form does not double the sequence.
func _api_note_form() -> void:
	if _parts.shape_talk == null:
		return
	_fill_shape_talk()
	var form_id := _form_id()
	_act.metrics.form_id = form_id
	var forms := _act.metrics.forms
	if forms.is_empty() or forms[forms.size() - 1] != form_id:
		forms.append(form_id)


## His visible shaft length, written into the frame's header for the readiness and input parts;
## zero when the anatomy is off.
func _shaft_length() -> float:
	var stage: AnatomyStage = _anatomy_stage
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
	return _act.mare.find_attachment(MareNode.NODE_NAME) as MareNode


## His anatomy node, resolved from the player's rig; null when the anatomy is off. The act does not
## watch a mid-act player body change, so the node is cached by the presented token.
func _anon_anatomy() -> AnonAnatomy:
	var token := _act.player.presented_id()
	if token != _anon_token or not is_instance_valid(_anon_node):
		_anon_token = token
		_anon_node = _act.player.find_attachment(AnonAnatomy.NODE_NAME) as AnonAnatomy
	return _anon_node


## Her per-mare cycle node, resolved from the presented body; null when the roster has none.
func _mare_heat() -> Heat:
	var token := _act.mare.presented_id()
	if token != _heat_token or not is_instance_valid(_heat_node):
		_heat_token = token
		_heat_node = _act.mare.find_attachment(Heat.NODE_NAME) as Heat
	return _heat_node
