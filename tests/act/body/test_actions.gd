extends "res://mods/unfplap/tests/support/suite.gd"
## The body actions' one ordered implementation: the prepare, enter, suspend, resume, refresh and
## release plans with every optional handle guarded, the pose snapshot before the rebuild, the
## refused rebuild's false answer, the impact fan-out and the climax/afterglow order the states
## expect. The parts and the presentation modules are recording stubs; the session and the handles
## are the real ones.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/body/test_actions.gd

const ACTIONS := preload("res://mods/unfplap/act/body/actions.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const BODY_IMPACT := preload("res://mods/unfplap/act/body/types.gd").BodyImpact
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PT := preload("res://mods/unfplap/act/pose/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const FACE := preload("res://mods/unfplap/act/body/face.gd")
const REACTIONS := preload("res://mods/unfplap/act/body/reactions.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const STOOL := preload("res://mods/unfplap/act/stool.gd")
const PLACEMENT := preload("res://mods/unfplap/act/pose/placement.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const INTEGRATIONS := preload("res://mods/unfplap/act/integrations.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const AFTERGLOW_PRESENTATION := preload("res://mods/unfplap/act/afterglow_presentation.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const AFTERGLOW := preload("res://mods/unfplap/act/states/afterglow.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const BEAT := preload("res://mods/unfplap/act/face_beat.gd")

const MARE_ID := "actions_mare"


class FakePose extends PT.Pose:
	var log: Array[String] = []
	var handle := POSE_VIEW.new()
	var family_name := "standing"
	var pose := CATALOG.STANDING
	var request_ok := true
	var rebuild_ok := true
	var snapshot_node: Node3D = null
	var rebuild_id := "unset"
	var rebuild_look := Vector3.ZERO
	var rebuild_camera_at := Vector3.INF
	var current: Node3D = null
	var start_look := Vector3.ZERO
	var start_camera_at := Vector3.INF
	var tail_handle: Variant = null

	func request(_pose_id: String) -> bool:
		log.append("pose.request")
		return request_ok
	func exit() -> bool:
		return false
	func update(_dt: float) -> void:
		log.append("pose.update")
	func present(_dt: float) -> void:
		log.append("pose.present")
	func steady() -> bool:
		return true
	func idle() -> bool:
		return true
	func view() -> PT.PoseView:
		return handle
	func family() -> String:
		return family_name
	func pose_id() -> String:
		return pose
	func sway_offset() -> Vector3:
		return Vector3.ZERO
	func rebuild(id := "", look := Vector3.ZERO, camera_at := Vector3.INF) -> bool:
		log.append("pose.rebuild")
		rebuild_id = id
		rebuild_look = look
		rebuild_camera_at = camera_at
		return rebuild_ok
	func set_start(look: Vector3, camera_at: Vector3) -> void:
		log.append("pose.set_start")
		start_look = look
		start_camera_at = camera_at
	func bind_body(mare: Node3D) -> void:
		log.append("pose.bind_body")
		current = mare
	func unmount_body() -> void:
		log.append("pose.unmount_body")
	func rebind_contacts(_view: PT.PoseView) -> void:
		log.append("pose.rebind_contacts")
	func bind_ctx(_ctx: T.Context) -> void:
		pass
	func tail() -> PT.PoseTail:
		return tail_handle
	func act_body() -> PT.PoseActBody:
		return null
	func readiness() -> PT.PoseReadiness:
		return null
	func diagnostics() -> PT.PoseDiagnostics:
		return null
	func request_pose(_target_id: String, _trigger := "", _consent := "") -> PT.PoseResult:
		return null
	func request_command(_command_id: String) -> bool:
		return false
	func snapshot_bones() -> void:
		log.append("pose.snapshot_bones")
		snapshot_node = current
	func restore_bones() -> void:
		pass
	func write_render_frame(_body_scale: float) -> void:
		pass
	func follow_space(_family: String) -> void:
		pass
	func set_head_back(_value: float) -> void:
		pass
	func aim_look(_point: Vector3, _climaxing: bool) -> void:
		pass
	func trigger_ear_twitch(_impact: float) -> void:
		pass
	func stance_neck_point() -> Vector3:
		return Vector3.INF
	func settle() -> void:
		log.append("pose.settle")
	func fade_out() -> void:
		pass
	func apply_live_settings() -> void:
		log.append("pose.apply_live_settings")
	func reload_authored(_candidate := "") -> String:
		return ""
	func release_mouth_contact() -> void:
		log.append("pose.release_mouth_contact")
	func pose_changed() -> void:
		log.append("pose.pose_changed")
	func leave_pose_start() -> void:
		pass
	func leave_pose_body() -> void:
		pass
	func release_pose() -> void:
		pass


class FakeCamera extends CAMERA:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func reset_lean_state() -> void:
		log.append("camera.reset_lean_state")
	func pose_changed(_view: POSE_VIEW) -> void:
		log.append("camera.pose_changed")
	func enter(_pose: String) -> void:
		log.append("camera.enter")
		camera_owned = true
	func begin_act(_family: String, _player_pony: bool, _headset: bool) -> bool:
		log.append("camera.begin_act")
		camera_owned = true
		return false
	func restore_shot() -> void:
		log.append("camera.restore_shot")
	func restore_lean() -> void:
		log.append("camera.restore_lean")
	func suspend_act() -> void:
		log.append("camera.suspend_act")
	func reset_visual_for_form() -> void:
		log.append("camera.reset_visual_for_form")
	func reset_shot() -> void:
		log.append("camera.reset_shot")
	func climax(_seconds: float) -> void:
		log.append("camera.climax")
	func afterglow() -> void:
		log.append("camera.afterglow")
	func update(_delta: float, _paused := false) -> void:
		log.append("camera.update")
	func present(_delta: float) -> void:
		log.append("camera.present")
	func exit() -> void:
		log.append("camera.exit")
		camera_owned = false


class FakeHands extends HANDS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func pose_changed(_view: POSE_VIEW) -> void:
		log.append("hands.pose_changed")
	func enter() -> void:
		log.append("hands.enter")
	func exit() -> void:
		log.append("hands.exit")
	func reset() -> void:
		log.append("hands.reset")
	func update(_delta: float) -> void:
		log.append("hands.update")
	func present(_delta: float) -> void:
		log.append("hands.present")
	func set_actionable(_value: bool) -> void:
		pass
	func afterglow() -> void:
		log.append("hands.afterglow")


class FakeFace extends FACE:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func bind(_body: BODY, _host: Node) -> void:
		log.append("face.bind")
	func enter() -> void:
		log.append("face.enter")
	func reset_act_face() -> void:
		log.append("face.reset_act_face")
	func exit() -> void:
		log.append("face.exit")
	func update(_dt: float) -> void:
		log.append("face.update")
	func set_face(_smile: float, _lids: float) -> void:
		log.append("face.set_face")
	func clear_face() -> void:
		log.append("face.clear_face")
	func climax() -> void:
		log.append("face.climax")
	func afterglow(_close_rewarded := false) -> void:
		log.append("face.afterglow")
	func act_beat(_moment: String, _context: BEAT, _debug: bool) -> void:
		log.append("face.act_beat")
	func beat_context() -> BEAT:
		return BEAT.new()
	func start_upset(_mood: String) -> void:
		log.append("face.start_upset")


class FakeReactions extends REACTIONS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func bind_body(_body: BODY) -> void:
		log.append("reactions.bind_body")
	func end_act() -> void:
		log.append("reactions.end_act")
	func enter(_family: String, _span: float) -> void:
		log.append("reactions.enter")
	func exit() -> void:
		log.append("reactions.exit")
	func update(_dt: float) -> void:
		log.append("reactions.update")
	func blush_tick(_dt: float) -> void:
		log.append("reactions.blush_tick")
	func bind_tail(_tail: Variant) -> void:
		log.append("reactions.bind_tail")
	func thrust(_weight: float) -> void:
		log.append("reactions.thrust")
	func tail_thrust(_weight: float) -> void:
		log.append("reactions.tail_thrust")
	func add_blush(_impact: float) -> void:
		log.append("reactions.add_blush")
	func smack() -> void:
		log.append("reactions.smack")
	func schedule_hearts() -> void:
		log.append("reactions.schedule_hearts")
	func hearts_burst_at(_origin: Vector3) -> void:
		log.append("reactions.hearts_burst_at")
	func hearts_burst() -> void:
		log.append("reactions.hearts_burst")
	func dock_point() -> Vector3:
		return Vector3.ZERO
	func rump_point() -> Vector3:
		return Vector3.ZERO


class FakeKiss extends KISS:
	var log: Array[String] = []
	var shown_value := false
	var active_value := false
	var amount_value := 0.0
	var side_value := 0.0
	var start_ok := true
	var last_side := 0.0

	func _init() -> void:
		pass
	func bind_body(_body: BODY) -> void:
		log.append("kiss.bind_body")
	func reset() -> void:
		log.append("kiss.reset")
		shown_value = false
	func start(side: float) -> bool:
		log.append("kiss.start")
		last_side = side
		active_value = start_ok
		return start_ok
	func stop() -> void:
		log.append("kiss.stop")
		active_value = false
	func tick(_dt: float) -> void:
		log.append("kiss.tick")
	func shown() -> bool:
		return shown_value
	func set_shown(value: bool) -> void:
		shown_value = value
	func active() -> bool:
		return active_value
	func amount() -> float:
		return amount_value
	func set_amount(value: float) -> void:
		amount_value = value
	func side() -> float:
		return side_value
	func set_side(value: float) -> void:
		side_value = value
	func apply_reads(_live: bool, _camera: Camera3D, _lean_side: float, _height_scale: float,
			_lean_scale: float) -> void:
		log.append("kiss.apply_reads")


class FakeWings extends WINGS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func reset() -> void:
		log.append("wings.reset")
	func release() -> void:
		log.append("wings.release")
	func tick(_dt: float, _family: String, _satisfaction: float, _seconds: float,
			_lean_side: float) -> void:
		log.append("wings.tick")
	func afterglow_tick(_dt: float) -> void:
		log.append("wings.afterglow_tick")
	func begin_afterglow() -> void:
		log.append("wings.begin_afterglow")
	func on_thrust(_impact: float) -> void:
		log.append("wings.on_thrust")


class FakeHold extends HOLD:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func release_body() -> void:
		log.append("hold.release_body")
	func release_nav() -> void:
		log.append("hold.release_nav")
	func restore_face_turn() -> void:
		log.append("hold.restore_face_turn")
	func rebind(_body: BODY) -> void:
		log.append("hold.rebind")
	func claim_nav(_owner_id: String) -> bool:
		log.append("hold.claim_nav")
		return true
	func pause_face_turn(_force := false) -> void:
		log.append("hold.pause_face_turn")


class FakeStool extends STOOL:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func rebind(_body: BODY, _player: PLAYER_BODY, _anatomy: Variant) -> void:
		log.append("stool.rebind")
	func release() -> void:
		log.append("stool.release")


class FakePlacement extends PLACEMENT:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func place() -> bool:
		log.append("placement.place")
		return true
	func refit() -> bool:
		log.append("placement.refit")
		return true
	func release() -> void:
		log.append("placement.release")


class StubAnonBody extends ANATOMY_CORE.AnonBody:
	var resets := 0

	func _init() -> void:
		pass

	func reset_pelvis() -> void:
		resets += 1


class FakeAnonAnatomy extends ANON:
	var body := StubAnonBody.new()

	func _init() -> void:
		pass

	func enter_act() -> void:
		pass

	func exit_act() -> void:
		pass

	func handle() -> ANATOMY_CORE.AnonBody:
		return body


class FakeStage extends STAGE:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func pose(_view: Variant) -> void:
		log.append("stage.pose")
	func clear_handle() -> void:
		log.append("stage.clear_handle")
	func refresh_body_form() -> void:
		log.append("stage.refresh_body_form")
	func release() -> void:
		log.append("stage.release")


class FakeConsent extends CONSENT:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func set_live(value: bool) -> void:
		log.append("consent.set_live(%s)" % str(value))


class FakeIntegrations extends INTEGRATIONS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin() -> void:
		log.append("integrations.begin")
	func reset() -> void:
		log.append("integrations.reset")
	func afterglow() -> void:
		log.append("integrations.afterglow")
	func tick(_dt: float, _climax := false) -> void:
		log.append("integrations.tick")


class FakeAudio extends AUDIO.ActAudio:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin_act(_pony: Node, _body: BODY, _id: String, _bed: Node3D) -> void:
		log.append("audio.begin_act")
	func end_act() -> void:
		log.append("audio.end_act")
	func impact(_tier: String, _strength: float, _rump: Vector3, _gap: float,
			_sonic: bool) -> void:
		log.append("audio.impact")
	func vocal() -> void:
		log.append("audio.vocal")
	func tick(_delta: float, _state: String, _rate: float, _climax := false) -> void:
		log.append("audio.tick")
	func climax() -> void:
		log.append("audio.climax")
	func mouth_kiss() -> void:
		log.append("audio.mouth_kiss")


class FakePlayer extends PLAYER_BODY:
	var rig_node: Node3D = null
	var camera_node: Camera3D = null

	func _init() -> void:
		pass
	func rig() -> Node3D:
		return rig_node
	func visible_body() -> Node3D:
		return rig_node
	func find_attachment(name: String) -> Node:
		if name.is_empty() or not is_instance_valid(rig_node):
			return null
		return rig_node.get_node_or_null(name)
	func camera() -> Camera3D:
		return camera_node


class FakeReadiness extends READINESS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin_climax(_seconds: float) -> void:
		log.append("readiness.begin_climax")
	func satisfaction() -> float:
		return 40.0
	func climaxes() -> int:
		return 0
	func rate() -> float:
		return 1.0


class FakeHud extends HUD:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func set_state(_name: String) -> void:
		log.append("hud.set_state")


class FakeDialogue extends DIALOGUE:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func end_act(_id: String, _completed := false) -> void:
		log.append("dialogue.end_act")
	func tick() -> void:
		log.append("dialogue.tick")
	func bystander_tick(_dt: float) -> void:
		pass


class FakeAfterglow extends AFTERGLOW_PRESENTATION:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin() -> void:
		log.append("afterglow.begin")
	func close_tick(_dt: float) -> void:
		log.append("afterglow.close_tick")
	func presentation() -> AFTERGLOW_PRESENTATION.Presentation:
		return AFTERGLOW_PRESENTATION.Presentation.new(false)


var _root_rig: Node3D
var _mare_node: Node3D
var _ctx: T.Context
var _pose: FakePose
var _camera: FakeCamera
var _hands: FakeHands
var _face: FakeFace
var _reactions: FakeReactions
var _kiss: FakeKiss
var _wings: FakeWings
var _hold: FakeHold
var _stool: FakeStool
var _placement: FakePlacement
var _anon: FakeAnonAnatomy
var _stage: FakeStage
var _consent: FakeConsent
var _integrations: FakeIntegrations
var _audio: FakeAudio
var _actions: ACTIONS
var _session: SESSION
var _log: Array[String] = []


func before() -> void:
	_root_rig = Node3D.new()
	root.add_child(_root_rig)
	_mare_node = Node3D.new()
	root.add_child(_mare_node)


func teardown() -> void:
	if _session != null:
		_session.release_graph()
		_session = null
	if _ctx != null:
		_ctx.body_session = null
		_ctx.mare = null
		_ctx.player = null
		_ctx.request.mare = null
	for node: Node in [_mare_node, _root_rig]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


func run() -> void:
	_check_prepare()
	_check_enter()
	_check_suspend()
	_check_suspend_freed_body()
	_check_resume()
	_check_anatomy_reset()
	_check_resume_camera_fallback()
	_check_refused_rebuild()
	_check_resume_contact()
	_check_refresh()
	_check_release()
	_check_state_resume()
	_check_impact()
	_check_smack_react()
	_check_kiss_verbs()
	_check_climax_order()
	_check_afterglow_order()
	if failures == 0:
		print("ACT_BODY_ACTIONS_PASS")
	finish()


## One fresh context and one actions implementation over recording parts. A new mare node per case
## keeps the freed-old-body case from poisoning the next fixture. The presentation modules are the
## recording stubs the actions reads through its own private fields.
func _fixture(with_stool := false, with_audio := true) -> ACTIONS:
	if _session != null:
		_session.release_graph()
		_session = null
	if is_instance_valid(_anon):
		_anon.free()
	_anon = FakeAnonAnatomy.new()
	_anon.name = ANON.NODE_NAME
	_root_rig.add_child(_anon)
	_log.clear()
	_pose = FakePose.new()
	_camera = FakeCamera.new()
	_hands = FakeHands.new()
	_face = FakeFace.new()
	_reactions = FakeReactions.new()
	_kiss = FakeKiss.new()
	_wings = FakeWings.new()
	_hold = FakeHold.new()
	_stool = FakeStool.new() if with_stool else null
	_placement = FakePlacement.new()
	_stage = FakeStage.new()
	_consent = FakeConsent.new()
	_integrations = FakeIntegrations.new()
	_audio = FakeAudio.new() if with_audio else null
	var player := FakePlayer.new()
	player.rig_node = _root_rig
	if is_instance_valid(_mare_node):
		_mare_node.free()
	_mare_node = Node3D.new()
	_mare_node.name = "ActionsMare"
	_root_rig.add_child(_mare_node)
	_ctx = T.Context.new()
	_ctx.request = Types.ActStartRequest.new()
	_ctx.request.mare = _mare_node
	_ctx.request.mare_id = MARE_ID
	_ctx.request.pose = CATALOG.STANDING
	_ctx.mare_id = MARE_ID
	_ctx.metrics = Types.ActMetrics.new()
	_ctx.mare = BODY.new(_mare_node, MARE_ID, null)
	_ctx.player = player
	_ctx.pose = _pose
	_ctx.pose_view = _pose.view()
	_ctx.camera = _camera
	_ctx.hands = _hands
	_ctx.hold = _hold
	_ctx.stool = _stool
	_ctx.placement = _placement
	_ctx.anatomy_stage = _stage
	_ctx.consent = _consent
	_ctx.integrations = _integrations
	_pose.handle.family = "standing"
	_pose.handle.contact_kind = "body"
	_actions = ACTIONS.new(_ctx, root, _audio, null)
	_actions._face = _face
	_actions._reactions = _reactions
	_actions._kiss = _kiss
	_actions._wings = _wings
	_session = SESSION.new(_ctx.mare, _ctx.player, _actions)
	_ctx.body_session = _session
	return _actions


func _all_log() -> Array[String]:
	var out: Array[String] = []
	out.append_array(_log)
	return out


## Every part appends to the one ordered log; the helpers below keep the calls in one stream.
func _wire_log() -> void:
	for part: Variant in [_pose, _camera, _hands, _face, _reactions, _kiss, _wings, _hold,
			_placement, _stage, _consent, _integrations, _audio, _stool]:
		if part != null:
			part.log = _log


func _check_prepare() -> void:
	var actions := _fixture()
	_wire_log()
	check(actions.prepare(5.0), "the pose build succeeds")
	check_eq(_all_log(), ["pose.bind_body", "face.bind", "kiss.bind_body",
		"reactions.bind_body", "hold.rebind", "reactions.enter", "camera.reset_lean_state",
		"pose.set_start", "pose.snapshot_bones", "pose.request", "hands.pose_changed",
		"camera.pose_changed"], "prepare rebinds the parts then runs the start's order")
	check_eq(_pose.handle.family, "standing", "the view keeps the request's family")
	check(_pose.start_camera_at.is_finite(), "a null camera still yields a finite camera_at")
	check(_pose.start_camera_at.is_equal_approx(_pose.start_look),
		"a null camera falls back to the measured look point")


func _check_enter() -> void:
	var actions := _fixture(true)
	_wire_log()
	actions.enter()
	check_eq(_all_log(), ["face.enter", "stage.pose", "hands.enter", "camera.enter",
		"placement.place", "wings.reset", "audio.begin_act", "integrations.begin"],
		"enter runs the presentation's order")


func _check_suspend() -> void:
	var actions := _fixture(true)
	_wire_log()
	check(actions.suspend(), "the release plan runs")
	check_eq(_all_log(), ["consent.set_live(false)", "kiss.reset", "hands.reset",
		"wings.release", "reactions.end_act", "stage.clear_handle", "hold.release_body",
		"hold.release_nav", "hold.restore_face_turn", "pose.unmount_body", "camera.suspend_act",
		"audio.end_act"], "suspend runs the release plan's order")


## The old body is already freed: the release plan still runs every guarded step.
func _check_suspend_freed_body() -> void:
	var actions := _fixture()
	_wire_log()
	_mare_node.free()
	check(actions.suspend(), "a freed old body still releases")
	check_contains(_all_log(), "pose.unmount_body", "the freed body still unmounts the pose")
	check_contains(_all_log(), "camera.suspend_act", "the freed body still suspends the camera")
	check(not actions.resume(_ctx.mare.form()), "a freed old body cannot resume")


func _check_resume() -> void:
	var actions := _fixture(true)
	_wire_log()
	check(actions.resume(_ctx.mare.form()), "the new body resumes")
	var log := _all_log()
	check_eq(log, ["pose.bind_body", "face.bind", "kiss.bind_body", "reactions.bind_body",
		"hold.rebind", "stool.rebind", "pose.apply_live_settings", "audio.begin_act",
		"pose.snapshot_bones", "pose.rebuild", "stage.pose", "reactions.bind_tail",
		"camera.begin_act", "camera.restore_shot", "camera.restore_lean", "placement.refit",
		"wings.reset",
		"hold.claim_nav", "hold.pause_face_turn", "face.reset_act_face",
		"pose.pose_changed", "camera.pose_changed", "hands.pose_changed", "stage.pose",
		"integrations.reset", "integrations.begin", "consent.set_live(true)"],
		"resume runs the retarget, snapshot, rebuild and presentation order")
	check(not log.has("placement.place"),
		"a body change re-solves the placement instead of replaying the start")
	check(_index(log, "camera.restore_shot") < _index(log, "camera.restore_lean"),
		"the resume restores the held lean before the view rebase")
	check_same(_pose.snapshot_node, _mare_node, "the snapshot is taken on the new body")
	check(_index(log, "pose.bind_body") < _index(log, "pose.snapshot_bones"),
		"the retarget precedes the new snapshot")
	check(_index(log, "pose.snapshot_bones") < _index(log, "pose.rebuild"),
		"the snapshot precedes the rebuild")
	check(_index(log, "pose.rebuild") < _index(log, "reactions.bind_tail"),
		"the tail waits for the rebuilt pose")
	check(log.rfind("stage.pose") > log.find("camera.restore_shot"),
		"the final anatomy pose follows the restored camera")
	check_eq(log[log.size() - 1], "consent.set_live(true)",
		"the resume reopens consent last")
	check(_index(log, "consent.set_live(false)") < 0, "the resume reopens consent last")


## A new anatomy handle starts with the old body's pelvis handshake cleared.
func _check_anatomy_reset() -> void:
	var actions := _fixture()
	_anon.body.resets = 0
	actions.call("_enter_anatomy", "standing")
	check_eq(_anon.body.resets, 1,
		"entering the anatomy clears the old body's pelvis handshake")


## A missing camera cannot answer a shot point: the measured look is used for both values.
func _check_resume_camera_fallback() -> void:
	var actions := _fixture()
	_wire_log()
	check(actions.resume(_ctx.mare.form()), "a camera-less body resumes")
	check(_pose.rebuild_look.is_equal_approx(_mare_node.position),
		"a missing camera falls back to her position")
	check(_pose.rebuild_camera_at.is_equal_approx(_pose.rebuild_look),
		"a missing camera yields camera_at at the measured look")
	check(_pose.rebuild_camera_at.is_finite(), "the fallback camera_at is finite")

	var live := _fixture()
	_wire_log()
	var view := Camera3D.new()
	root.add_child(view)
	view.global_position = Vector3(1.0, 2.0, 3.0)
	(_ctx.player as FakePlayer).camera_node = view
	check(live.resume(_ctx.mare.form()), "a live camera resumes the body")
	check(_pose.rebuild_look.is_equal_approx(view.global_position),
		"a live camera supplies the measured look")
	check(_pose.rebuild_camera_at.is_equal_approx(_pose.rebuild_look),
		"a live camera's camera_at is the same look point")
	root.remove_child(view)
	view.free()


## A refused rebuild is a false answer, and the new body still has its snapshot.
func _check_refused_rebuild() -> void:
	var actions := _fixture()
	_wire_log()
	_pose.rebuild_ok = false
	check(not actions.resume(_ctx.mare.form()), "a refused rebuild fails the resume")
	check_same(_pose.snapshot_node, _mare_node, "a refused rebuild still snapshots the new body")


## A mouth or face contact re-begins its driver after the rebuild.
func _check_resume_contact() -> void:
	var actions := _fixture()
	_wire_log()
	_pose.handle.contact_kind = "face"
	check(actions.resume(_ctx.mare.form()), "a face contact resumes")
	check_contains(_all_log(), "pose.rebind_contacts", "a face contact re-begins its driver")
	var other := _fixture()
	_wire_log()
	_pose.handle.contact_kind = "body"
	check(other.resume(_ctx.mare.form()), "a body contact resumes")
	check(not _all_log().has("pose.rebind_contacts"), "a body contact starts no driver")


func _check_refresh() -> void:
	var actions := _fixture()
	_wire_log()
	var form := _ctx.mare.form()
	form.body_scale = 1.35
	actions.refresh(1.0)
	var log := _all_log()
	check_contains(log, "pose.apply_live_settings", "a refresh re-reads the live pose settings")
	check_contains(log, "hands.reset", "a form revision resets the hand paths")
	check(_index(log, "hands.reset") < _index(log, "hands.pose_changed"),
		"the path reset precedes the pose fan-out")
	check_contains(log, "stage.refresh_body_form", "a refresh re-poses the live anatomy")
	check_contains(log, "reactions.bind_body", "a refresh re-points the reaction surfaces")
	check_contains(log, "placement.refit", "a form revision re-solves the placement")
	check_contains(log, "camera.reset_visual_for_form", "a scale change resets the shot")
	check(not log.has("pose.rebuild"), "a same-body refresh never rebuilds the pose")
	var same := _fixture()
	_wire_log()
	same.refresh(_ctx.mare.form().body_scale)
	var same_log := _all_log()
	check_contains(same_log, "hands.reset", "a same-scale form revision still resets the hands")
	check_contains(same_log, "placement.refit", "a same-scale form revision still re-solves")
	check(not same_log.has("camera.reset_visual_for_form"),
		"a same-scale form revision keeps the shot's smoothed state")


func _check_release() -> void:
	var actions := _fixture(true)
	_wire_log()
	_camera.camera_owned = true
	actions.release_parts()
	check_eq(_all_log(), ["placement.release", "consent.set_live(false)", "face.exit",
		"kiss.reset", "wings.release", "camera.exit", "reactions.exit", "hands.exit",
		"stage.release", "stool.release"], "release_parts runs the scene's order")
	_log.clear()
	actions.release_end()
	check_eq(_all_log(), ["audio.end_act", "integrations.reset"],
		"release_end runs after the scene give-back")
	_log.clear()
	actions.release_graph()
	check(not actions.suspend(), "a released actions is inert")


## Progress and Afterglow re-assert their own presentation after a resume.
func _check_state_resume() -> void:
	_fixture()
	_wire_log()
	var progress := PROGRESS.new()
	progress.resume_body(_ctx)
	check_contains(_all_log(), "camera.reset_shot", "the active progress re-asserts its shot")
	_log.clear()
	progress.set("_phase", PROGRESS.Phase.CLIMAX)
	progress.set("_span", 3.0)
	progress.resume_body(_ctx)
	var log := _all_log()
	check_contains(log, "camera.climax", "the climax progress re-asserts its shot")
	check_contains(log, "face.climax", "the climax progress re-applies the climax face")
	check(not log.has("camera.reset_shot"), "the climax branch keeps the phase's shot")
	_log.clear()
	var afterglow := AFTERGLOW.new()
	afterglow.resume_body(_ctx)
	check_contains(_all_log(), "integrations.afterglow",
		"the afterglow re-applies its provider presentation")
	check_contains(_all_log(), "face.afterglow", "the afterglow re-applies its close face")


## One stroke event keeps the thrust/tail, blush, wing and voice order; a mouth contact is silent.
func _check_impact() -> void:
	var actions := _fixture()
	_wire_log()
	var hit := BODY_IMPACT.new()
	hit.jiggle = 0.6
	hit.visual = 0.8
	hit.tier = "deep"
	hit.strength = 0.9
	hit.gap = 0.02
	hit.quiet = false
	actions.impact(hit)
	check_eq(_all_log(), ["reactions.thrust", "reactions.tail_thrust", "reactions.add_blush",
		"wings.on_thrust", "audio.impact", "audio.vocal"], "impact runs the live fan-out's order")
	_log.clear()
	hit.quiet = true
	actions.impact(hit)
	check_eq(_all_log(), ["reactions.add_blush", "wings.on_thrust", "audio.impact", "audio.vocal"],
		"a quiet contact skips the thrust and the tail but keeps the wings and the voice")


## The body's smack is its own reaction: the host's readiness touch is the one anatomy react.
func _check_smack_react() -> void:
	var actions := _fixture()
	_wire_log()
	var reacts := [0]
	_ctx.host.on_anatomy_react = func() -> void: reacts[0] += 1
	actions.smack()
	check_contains(_all_log(), "reactions.smack", "the body's smack reaches the reactions")
	check_eq(reacts[0], 0, "the body's smack does not fire the anatomy react")
	_ctx.host.touch("smack")
	check_eq(reacts[0], 1, "the host's smack touch fires the anatomy react once")


## The kiss verbs keep the raw side, the shown latch and the refusal.
func _check_kiss_verbs() -> void:
	var actions := _fixture()
	_wire_log()
	check(actions.kiss_begin(0.4), "a standing kiss starts")
	check_approx(_kiss.last_side, 0.4, "the body's kiss takes the raw side")
	check_approx(_kiss.side_value, 0.4, "the latched side is the raw lean")
	check(actions.kiss_shown(), "the shown latch is set")
	actions.kiss_end()
	check(not actions.kiss_shown(), "the end clears the shown latch")
	_kiss.start_ok = false
	check(not actions.kiss_begin(-0.3), "a refused stock kiss reports false")
	check(not actions.kiss_shown(), "a refused kiss leaves the latch clear")
	_log.clear()
	actions.kiss_reads(true, null, 0.2, 1.0, 0.8)
	check_contains(_all_log(), "kiss.apply_reads", "the reads go through the body's kiss")


## The climax keeps the camera -> reactions -> face -> beat -> dialogue/HUD -> voice order.
func _check_climax_order() -> void:
	var actions := _fixture()
	_wire_log()
	var readiness := FakeReadiness.new()
	readiness.log = _log
	_ctx.readiness = readiness
	var hud := FakeHud.new()
	hud.log = _log
	_ctx.hud = hud
	var dialogue := FakeDialogue.new()
	dialogue.log = _log
	_ctx.dialogue = dialogue
	var progress := PROGRESS.new()
	progress.set("_readiness", readiness)
	progress.call("_begin_climax", _ctx)
	check_eq(_all_log(), ["readiness.begin_climax", "camera.climax",
		"reactions.schedule_hearts", "reactions.hearts_burst_at", "face.climax", "face.act_beat",
		"dialogue.end_act", "hud.set_state", "audio.climax"],
		"the climax keeps the camera, reactions, face, beat, dialogue and voice order")
	_ctx.hud = null
	_ctx.dialogue = null
	hud.free()
	dialogue.free()


## The held afterglow ticks its presentation in the state's order, voice and wings included.
func _check_afterglow_order() -> void:
	var actions := _fixture()
	_wire_log()
	var dialogue := FakeDialogue.new()
	dialogue.log = _log
	_ctx.dialogue = dialogue
	var afterglow := FakeAfterglow.new()
	afterglow.log = _log
	_ctx.afterglow = afterglow
	var state := AFTERGLOW.new()
	state.update(0.016, _ctx)
	check_eq(_all_log(), ["pose.update", "camera.update", "hands.update",
		"reactions.blush_tick", "face.update", "kiss.tick", "dialogue.tick",
		"afterglow.close_tick", "wings.afterglow_tick"],
		"the afterglow keeps the pose, camera, hands, blush, face, kiss, lines, close and wings order")
	_ctx.dialogue = null
	_ctx.afterglow = null
	dialogue.free()


func _index(log: Array[String], needle: String) -> int:
	return log.find(needle)
