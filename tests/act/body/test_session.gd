extends "res://mods/unfplap/tests/support/suite.gd"
## The body session: the claim lifecycle's ordered plan over recording parts, the live/suspended
## guards, the pose rebuild on a retarget, the same-body form refresh, the graph break and the
## presentation delegates. The session and the body handles are real; every body-bound part and the
## presentation are recorders.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/body/test_session.gd

const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_TYPES := preload("res://mods/unfplap/act/body/types.gd")
const PRESENTATION := preload("res://mods/unfplap/act/body/presentation.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const STOOL := preload("res://mods/unfplap/act/stool.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const INTEGRATIONS := preload("res://mods/unfplap/act/integrations.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")

const PONY_ID := "session_mare"


class FakePose extends FAKE_POSE.FakePose:
	var log: Array[String] = []
	var rebuild_ok := true
	var snapshot_node: Node3D = null
	var current: Node3D = null
	var start_look := Vector3.ZERO
	var start_camera_at := Vector3.INF
	var rebuild_look := Vector3.ZERO
	var rebuild_camera_at := Vector3.INF

	func request(_pose_id: String) -> bool:
		log.append("pose.request")
		return true
	func bind_body(mare: Node3D) -> void:
		log.append("pose.bind_body")
		current = mare
	func snapshot_bones() -> void:
		log.append("pose.snapshot_bones")
		snapshot_node = current
	func set_start(look: Vector3, camera_at: Vector3) -> void:
		log.append("pose.set_start")
		start_look = look
		start_camera_at = camera_at
	func rebuild(_pose_id := "", look := Vector3.ZERO, camera_at := Vector3.INF) -> bool:
		log.append("pose.rebuild")
		rebuild_look = look
		rebuild_camera_at = camera_at
		return rebuild_ok
	func unmount_body() -> void:
		log.append("pose.unmount_body")
	func rebind_contacts(_view: PT.PoseView) -> void:
		log.append("pose.rebind_contacts")
	func apply_live_settings() -> void:
		log.append("pose.apply_live_settings")
	func pose_changed() -> void:
		log.append("pose.pose_changed")
	func place() -> bool:
		log.append("placement.place")
		return true
	func refit_placement() -> bool:
		log.append("placement.refit")
		return true
	func release_placement() -> void:
		log.append("placement.release")


class FakeHold extends HOLD:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func rebind(_body: BODY) -> void:
		log.append("hold.rebind")
	func release_body() -> void:
		log.append("hold.release_body")
	func release_nav() -> void:
		log.append("hold.release_nav")
	func restore_face_turn() -> void:
		log.append("hold.restore_face_turn")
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


class FakeCamera extends CAMERA:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func reset_lean_state() -> void:
		log.append("camera.reset_lean_state")
	func enter(_pose: String) -> void:
		log.append("camera.enter")
		camera_owned = true
	func suspend_act() -> void:
		log.append("camera.suspend_act")
	func begin_act(_family: String, _pony: bool, _headset: bool) -> bool:
		log.append("camera.begin_act")
		camera_owned = true
		return false
	func restore_shot() -> void:
		log.append("camera.restore_shot")
	func restore_lean() -> void:
		log.append("camera.restore_lean")
	func reset_visual_for_form() -> void:
		log.append("camera.reset_visual_for_form")
	func pose_changed(_view: PT.PoseView) -> void:
		log.append("camera.pose_changed")
	func exit() -> void:
		log.append("camera.exit")
		camera_owned = false


class FakeHands extends HANDS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func enter() -> void:
		log.append("hands.enter")
	func reset() -> void:
		log.append("hands.reset")
	func exit() -> void:
		log.append("hands.exit")
	func pose_changed(_view: PT.PoseView) -> void:
		log.append("hands.pose_changed")


class FakeStage extends STAGE:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func enter(_family: String) -> void:
		log.append("stage.enter")
	func exit(parts: bool) -> void:
		log.append("stage.exit(%s)" % str(parts))
	func pose(_view: Variant) -> void:
		log.append("stage.pose")
	func refresh_body_form() -> void:
		log.append("stage.refresh_body_form")
	func react() -> void:
		log.append("stage.react")


class FakeIntegrations extends INTEGRATIONS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin() -> void:
		log.append("integrations.begin")
	func reset() -> void:
		log.append("integrations.reset")


class FakeAudio extends AUDIO.ActAudio:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func begin_act(_pony: Node, _body: BODY, _id: String, _bed: Node3D) -> void:
		log.append("audio.begin_act")
	func end_act() -> void:
		log.append("audio.end_act")


## The presentation the session delegates to: only the session's own entry points are recorded.
class FakePresentation extends PRESENTATION:
	var log: Array[String] = []
	var shown := false
	var active := false
	var amount := 0.0
	var side := 0.0

	func _init() -> void:
		pass
	func rebind_act() -> void:
		log.append("presentation.rebind_act")
	func begin_act(family: String, climax_seconds: float) -> void:
		log.append("presentation.begin_act(%s,%.1f)" % [family, climax_seconds])
	func face_enter() -> void:
		log.append("presentation.face_enter")
	func reset_wings() -> void:
		log.append("presentation.reset_wings")
	func suspend_act() -> void:
		log.append("presentation.suspend_act")
	func bind_tail() -> void:
		log.append("presentation.bind_tail")
	func reset_face() -> void:
		log.append("presentation.reset_face")
	func refresh_act() -> void:
		log.append("presentation.refresh_act")
	func release_modules() -> void:
		log.append("presentation.release_modules")
	func face_warning(tolerance: String) -> void:
		log.append("presentation.face_warning(%s)" % tolerance)
	func face_upset(mood: String) -> void:
		log.append("presentation.face_upset(%s)" % mood)
	func face_afterglow(close_rewarded: bool) -> void:
		log.append("presentation.face_afterglow(%s)" % str(close_rewarded))
	func face_post_act(_summary: Types.ActSummary, _tolerance: String, _stopped: bool,
			_satisfied: float, _aftercare_min: float) -> void:
		log.append("presentation.face_post_act")
	func reactions_hearts_burst() -> void:
		log.append("presentation.reactions_hearts_burst")
	func kiss_amount() -> float:
		log.append("presentation.kiss_amount")
		return amount
	func kiss_side() -> float:
		log.append("presentation.kiss_side")
		return side
	func kiss_shown() -> bool:
		log.append("presentation.kiss_shown")
		return shown
	func kiss_active() -> bool:
		log.append("presentation.kiss_active")
		return active
	func kiss_set_amount(value: float) -> void:
		log.append("presentation.kiss_set_amount(%.1f)" % value)
	func debug_face_rows() -> Array[String]:
		log.append("presentation.debug_face_rows")
		return ["row"]
	func debug_face_force(face: String) -> bool:
		log.append("presentation.debug_face_force(%s)" % face)
		return face == "happy"


var _root: Node3D
var _mare_node: Node3D
var _other_node: Node3D
var _act: T.Act
var _parts: T.Parts
var _pose: FakePose
var _hold: FakeHold
var _stool: FakeStool
var _camera: FakeCamera
var _hands: FakeHands
var _stage: FakeStage
var _integrations: FakeIntegrations
var _audio: FakeAudio
var _presentation: FakePresentation
var _session: SESSION
var _log: Array[String] = []
var _forms := 0


func before() -> void:
	_root = Node3D.new()
	root.add_child(_root)
	_mare_node = Node3D.new()
	_mare_node.name = "SessionMare"
	_root.add_child(_mare_node)
	_other_node = Node3D.new()
	_other_node.name = "SessionOther"
	_root.add_child(_other_node)


func teardown() -> void:
	if _session != null:
		_session.release_graph()
		_session = null
	for node: Node in [_other_node, _mare_node, _root]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


func run() -> void:
	_check_wiring()
	_check_prepare()
	_check_enter()
	_check_suspend_resume()
	_check_freed_old_body()
	_check_refused_rebuild()
	_check_refresh()
	_check_exit()
	_check_delegation()
	if failures == 0:
		print("ACT_BODY_SESSION_PASS")
	finish()


## One fresh context and one session over recording parts; the presentation is injected after the
## constructor built the real one.
func _fixture(with_stool := true) -> SESSION:
	if _session != null:
		_session.release_graph()
		_session = null
	if not is_instance_valid(_mare_node):
		_mare_node = Node3D.new()
		_mare_node.name = "SessionMare"
		_root.add_child(_mare_node)
	_log.clear()
	_forms = 0
	_pose = FakePose.new()
	_pose.family_name = "standing"
	_pose.pose = CATALOG.STANDING
	_hold = FakeHold.new()
	_stool = FakeStool.new() if with_stool else null
	_camera = FakeCamera.new()
	_hands = FakeHands.new()
	_stage = FakeStage.new()
	_integrations = FakeIntegrations.new()
	_audio = FakeAudio.new()
	_presentation = FakePresentation.new()
	_act = T.Act.new()
	_parts = T.Parts.new()
	_act.request = Types.ActStartRequest.new()
	_act.request.mare = _mare_node
	_act.request.mare_id = PONY_ID
	_act.request.pose = CATALOG.STANDING
	_act.mare_id = PONY_ID
	_act.metrics = Types.ActMetrics.new()
	_act.mare = BODY.new(_mare_node, PONY_ID, null)
	_act.player = PLAYER_BODY.new()
	_parts.pose = _pose
	_parts.pose_view = _pose.view()
	_parts.hold = _hold
	_parts.stool = _stool
	_parts.camera = _camera
	_parts.hands = _hands
	_stage = _stage
	_parts.integrations = _integrations
	_session = SESSION.new(_bindings(), _root)
	_session._presentation = _presentation
	for part: Variant in [_pose, _hold, _stool, _camera, _hands, _stage,
			_integrations, _audio, _presentation]:
		if part != null:
			part.log = _log
	_session.form_changed.connect(func(_form: BODY_FORM.BodyForm) -> void: _forms += 1)
	return _session


## The typed handles the session drives, taken from the case's context: the session itself never
## reads the context.
func _bindings() -> BODY_TYPES.BodyBindings:
	var bindings := BODY_TYPES.BodyBindings.new()
	bindings.pose = _parts.pose
	bindings.camera = _parts.camera
	bindings.hands = _parts.hands
	bindings.anatomy_stage = _stage
	bindings.hold = _parts.hold
	bindings.stool = _parts.stool
	bindings.integrations = _parts.integrations
	bindings.audio = _audio
	bindings.mare = _act.mare
	bindings.player = _act.player
	bindings.mare_id = _act.mare_id
	bindings.pose_id = _act.request.pose
	bindings.bed = _act.request.bed
	return bindings


func _check_wiring() -> void:
	var session := _fixture()
	check(not session._is_live(), "a fresh session is not live")
	check_same(session.mare(), _act.mare, "the mare handle is the context's")
	check_same(session.player(), _act.player, "the player handle is the context's")
	check_same(session.presentation(), _presentation, "the presentation is the injected handle")
	session.enter_act()
	check_empty(_log, "an unprepared session enters nothing")


func _check_prepare() -> void:
	var session := _fixture()
	session._pose = null
	check(not session.prepare_act(5.0), "a session without a pose cannot build")
	session._pose = _pose
	check(session.prepare_act(5.0), "the pose build succeeds")
	check(session._is_live(), "a successful build marks the session live")
	check_eq(_log, ["pose.bind_body", "presentation.rebind_act", "hold.rebind", "stool.rebind",
		"presentation.begin_act(standing,5.0)", "camera.reset_lean_state", "pose.set_start",
		"pose.snapshot_bones", "pose.request"],
		"prepare rebinds the parts then runs the start's order")
	check_same(_pose.snapshot_node, _mare_node, "the snapshot is taken on the presented body")
	check_not_null(_pose.start_camera_at, "a null camera still yields a camera_at")
	check(_pose.start_camera_at.is_finite(), "the fallback camera_at is finite")
	check(_pose.start_camera_at.is_equal_approx(_pose.start_look),
		"a null camera falls back to the measured look point")
	_log.clear()
	check(not session.prepare_act(5.0), "a live session is not prepared twice")
	check_empty(_log, "a repeated prepare writes nothing")


func _check_enter() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	_log.clear()
	session.enter_act()
	check_eq(_log, ["presentation.face_enter", "stage.enter", "stage.pose", "hands.enter",
		"camera.enter", "placement.place", "presentation.reset_wings", "audio.begin_act",
		"integrations.begin"], "enter runs the presentation's order")
	check(_mare_node.has_meta("sex_active"), "the act marks her body active")
	check(_mare_node.has_meta("affection_active"), "the act marks the scene as affection")


func _check_suspend_resume() -> void:
	var session := _fixture()
	check(not session.resume_after_swap(), "an unprepared session cannot resume")
	session.prepare_act(5.0)
	session.enter_act()
	_log.clear()
	check(session.suspend_for_swap(), "the release plan runs")
	check_eq(_log, ["hands.reset", "presentation.suspend_act", "stage.exit(false)",
		"hold.release_body", "hold.release_nav", "hold.restore_face_turn", "pose.unmount_body",
		"camera.suspend_act", "audio.end_act"], "suspend runs the release plan's order")
	_log.clear()
	var form := BODY_FORM.default_form(_other_node)
	_act.mare.begin_transform()
	_act.mare.commit_transform(_other_node, form)
	_pose.handle.contact_kind = "face"
	_log.clear()
	check(session.resume_after_swap(), "the new body resumes")
	var expected: Array[String] = ["pose.bind_body", "presentation.rebind_act", "hold.rebind",
		"stool.rebind", "stage.enter", "pose.apply_live_settings", "audio.begin_act",
		"pose.snapshot_bones", "pose.rebuild", "stage.pose", "pose.rebind_contacts",
		"presentation.bind_tail", "camera.begin_act", "camera.restore_shot",
		"camera.restore_lean", "placement.refit", "presentation.reset_wings",
		"hold.claim_nav", "hold.pause_face_turn", "presentation.reset_face", "pose.pose_changed",
		"camera.pose_changed", "hands.pose_changed", "stage.pose", "integrations.reset",
		"integrations.begin"]
	check_eq(_log, expected, "resume runs the retarget, snapshot, rebuild and presentation order")
	check_same(_pose.snapshot_node, _other_node, "the snapshot is taken on the new body")
	check(_log.find("pose.bind_body") < _log.find("pose.snapshot_bones"),
		"the retarget precedes the new snapshot")
	check(_log.find("pose.snapshot_bones") < _log.find("pose.rebuild"),
		"the snapshot precedes the rebuild")
	check(_log.find("pose.rebuild") < _log.find("presentation.bind_tail"),
		"the tail waits for the rebuilt pose")
	check_eq(_log[_log.size() - 1], "integrations.begin", "the bridge reopens last")
	check_eq(_forms, 1, "a resume emits the form once")
	check(_mare_node.has_meta("sex_active") or _other_node.has_meta("sex_active"),
		"the resumed body is marked active")
	check(_mare_node.has_meta("affection_active") or _other_node.has_meta("affection_active"),
		"the resumed body keeps the scene marked as affection")
	check(not session.resume_after_swap(), "a resumed session is not suspended")


## The old body is gone before the replacement arrives: the session stays suspended and the resume
## is refused instead of rebuilding on a freed node.
func _check_freed_old_body() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	session.enter_act()
	session.suspend_for_swap()
	if _mare_node.get_parent() != null:
		_mare_node.get_parent().remove_child(_mare_node)
	_mare_node.free()
	check(not session.resume_after_swap(), "a freed old body cannot resume")
	check(session._is_live(), "a suspended session is still prepared")
	check(not session.prepare_act(5.0), "a suspended session takes no second build")


## A refused rebuild is a false answer, and the new body still has its snapshot.
func _check_refused_rebuild() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	session.enter_act()
	session.suspend_for_swap()
	var form := BODY_FORM.default_form(_other_node)
	_act.mare.begin_transform()
	_act.mare.commit_transform(_other_node, form)
	_log.clear()
	_pose.rebuild_ok = false
	check(not session.resume_after_swap(), "a refused rebuild fails the resume")
	check_same(_pose.snapshot_node, _other_node, "a refused rebuild still snapshots the new body")
	check_contains(_log, "pose.snapshot_bones", "the refused rebuild ran its snapshot")
	check(not _log.has("presentation.bind_tail"), "the refused rebuild binds no tail")
	check_eq(_forms, 0, "a refused resume emits no form")


func _check_refresh() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	var form := _act.mare.form()
	form.body_scale = 1.35
	_act.mare._set_form(form)
	_log.clear()
	session.refresh_after_form()
	check_eq(_log, ["pose.apply_live_settings", "hands.reset", "hands.pose_changed",
		"stage.refresh_body_form", "presentation.refresh_act", "camera.reset_visual_for_form",
		"placement.refit"], "a form refresh re-reads the parts and the shot")
	check_eq(_forms, 1, "a refresh emits the form once")
	_log.clear()
	session.refresh_after_form()
	check(not _log.has("camera.reset_visual_for_form"),
		"a same-scale form revision keeps the shot's smoothed state")
	check_contains(_log, "placement.refit", "a same-scale form revision still re-solves")
	check(session.suspend_for_swap(), "the refresh fixture suspends")
	_log.clear()
	var later := BODY_FORM.default_form(_mare_node)
	later.body_scale = 1.5
	_act.mare.apply_form(later)
	session.refresh_after_form()
	check_empty(_log, "a suspended session takes no refresh")


func _check_exit() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	session.enter_act()
	_camera.camera_owned = true
	_log.clear()
	session.exit_parts()
	check_eq(_log, ["placement.release", "presentation.release_modules", "camera.exit",
		"hands.exit", "stage.exit(true)", "stool.release"], "exit_parts runs the scene's order")
	check(not _mare_node.has_meta("sex_active"), "the exit drops her act flag")
	check(not _mare_node.has_meta("affection_active"), "the exit drops the affection marker")
	_log.clear()
	session.exit_end()
	check_eq(_log, ["audio.end_act", "integrations.reset"],
		"exit_end runs after the scene give-back")
	_log.clear()
	session.exit_parts()
	session.exit_end()
	check_eq(_log, ["placement.release", "presentation.release_modules", "hands.exit",
		"stage.exit(true)", "stool.release", "audio.end_act", "integrations.reset"],
		"a repeated exit re-runs the guarded release plan safely")
	session.begin_exit()
	check(not session._is_live(), "the exit marks the session not live")
	session.release_graph()
	check_null(session.mare(), "the graph break nulls the mare handle")
	check_null(session.player(), "the graph break nulls the player handle")
	check_null(session.presentation(), "the graph break nulls the presentation")
	check(not session.prepare_act(5.0), "a released session builds nothing")
	check(not session.suspend_for_swap(), "a released session suspends nothing")


## The Act-level callers and the kiss reads forward to the one presentation handle.
func _check_delegation() -> void:
	var session := _fixture()
	_presentation.shown = true
	_presentation.active = true
	_presentation.amount = 0.5
	_presentation.side = 0.2
	session.face_warning("strict")
	session.face_upset("annoyed")
	session.face_afterglow(true)
	session.reactions_hearts_burst()
	session.face_post_act(null, "normal", false, 0.0, 0.0)
	check(session.kiss_shown(), "the shown read answers the presentation")
	check(session.kiss_active(), "the active read answers the presentation")
	check_approx(session.kiss_amount(), 0.5, "the amount reads the presentation")
	check_approx(session.kiss_side(), 0.2, "the side reads the presentation")
	session.kiss_set_amount(0.3)
	check_eq(session.debug_face_rows(), ["row"] as Array[String],
		"the debug rows answer the presentation")
	check(session.debug_face_force("happy"), "the debug force answers the presentation")
	check(not session.debug_face_force("angry"), "a refused debug face answers false")
	check_eq(_log, ["presentation.face_warning(strict)", "presentation.face_upset(annoyed)",
		"presentation.face_afterglow(true)", "presentation.reactions_hearts_burst",
		"presentation.face_post_act", "presentation.kiss_shown", "presentation.kiss_active",
		"presentation.kiss_amount", "presentation.kiss_side",
		"presentation.kiss_set_amount(0.3)", "presentation.debug_face_rows",
		"presentation.debug_face_force(happy)", "presentation.debug_face_force(angry)"],
		"the session forwards every presentation verb once")
	session.release_graph()
	check(not session.kiss_shown(), "a released session's kiss read is false")
	check_approx(session.kiss_amount(), 0.0, "a released session's kiss amount is zero")
