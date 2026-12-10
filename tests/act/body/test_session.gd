extends "res://mods/unfplap/tests/support/suite.gd"
## The body session: the claim lifecycle's delegation, the live/suspended guards, the same-body
## form refresh, the body-change binding and the graph break. The ops is a recorder; the handles
## are real.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/body/test_session.gd

const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_OPS := preload("res://mods/unfplap/act/body/ops.gd")
const BODY := preload("res://mods/unfplap/body/handle.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const BEAT := preload("res://mods/unfplap/act/face_beat.gd")
const BODY_IMPACT := preload("res://mods/unfplap/act/body/types.gd").BodyImpact

const PONY_ID := "session_mare"


## The injected implementation: every delegated call recorded, every answer scripted.
class FakeOps extends BODY_OPS:
	var calls: Array[String] = []
	var prepare_ok := true
	var suspend_ok := true
	var resume_ok := true
	var resume_node: Node3D = null

	func prepare(_climax_seconds: float) -> bool:
		calls.append("prepare")
		return prepare_ok

	func enter() -> void:
		calls.append("enter")

	func suspend() -> bool:
		calls.append("suspend")
		return suspend_ok

	func resume(_form: BodyForm.BodyForm) -> bool:
		calls.append("resume")
		return resume_ok

	func refresh(previous_scale: float) -> void:
		calls.append("refresh(%.2f)" % previous_scale)

	func release_parts() -> void:
		calls.append("release_parts")

	func release_end() -> void:
		calls.append("release_end")

	func release_graph() -> void:
		calls.append("release_graph")

	func face_beat_context() -> FaceBeat:
		calls.append("face_beat_context")
		return FaceBeat.new()

	func face_enter() -> void:
		calls.append("face_enter")

	func face_update(_dt: float) -> void:
		calls.append("face_update")

	func face_form(_smile: float) -> void:
		calls.append("face_form")

	func face_climax() -> void:
		calls.append("face_climax")

	func face_afterglow(_close_rewarded: bool) -> void:
		calls.append("face_afterglow")

	func face_beat(_moment: String, _context: FaceBeat, _debug: bool) -> void:
		calls.append("face_beat")

	func face_upset(_mood: String) -> void:
		calls.append("face_upset")

	func face_post_act(_context: FaceBeat) -> void:
		calls.append("face_post_act")

	func impact(_event: BodyImpact) -> void:
		calls.append("impact")

	func smack() -> void:
		calls.append("smack")

	func reactions_climax() -> void:
		calls.append("reactions_climax")

	func reactions_update(_dt: float) -> void:
		calls.append("reactions_update")

	func reactions_blush_tick(_dt: float) -> void:
		calls.append("reactions_blush_tick")

	func reactions_hearts_burst() -> void:
		calls.append("reactions_hearts_burst")

	func kiss_begin(_side: float) -> bool:
		calls.append("kiss_begin")
		return true

	func kiss_end() -> void:
		calls.append("kiss_end")

	func kiss_tick(_dt: float) -> void:
		calls.append("kiss_tick")

	func kiss_shown() -> bool:
		calls.append("kiss_shown")
		return true

	func kiss_set_shown(_shown: bool) -> void:
		calls.append("kiss_set_shown")

	func kiss_active() -> bool:
		calls.append("kiss_active")
		return true

	func kiss_amount() -> float:
		calls.append("kiss_amount")
		return 0.5

	func kiss_set_amount(_value: float) -> void:
		calls.append("kiss_set_amount")

	func kiss_side() -> float:
		calls.append("kiss_side")
		return 0.2

	func kiss_reads(_live: bool, _camera: Camera3D, _lean_side: float, _height_scale: float,
			_lean_scale: float) -> void:
		calls.append("kiss_reads")

	func wings_tick(_dt: float, _family: String, _satisfaction: float, _seconds: float,
			_lean_side: float) -> void:
		calls.append("wings_tick")

	func wings_afterglow_tick(_dt: float) -> void:
		calls.append("wings_afterglow_tick")

	func wings_begin_afterglow() -> void:
		calls.append("wings_begin_afterglow")

	func voice_tick(_dt: float, _state: String, _rate: float, _climax: bool) -> void:
		calls.append("voice_tick")

	func voice_climax() -> void:
		calls.append("voice_climax")

	func mouth_kiss() -> void:
		calls.append("mouth_kiss")

	func anatomy_react() -> void:
		calls.append("anatomy_react")

	func debug_face_rows(_context: FaceBeat) -> Array[String]:
		calls.append("debug_face_rows")
		return ["row"]

	func debug_face_force(_face: String) -> bool:
		calls.append("debug_face_force")
		return true

	func debug_face_sync_settings(_debug: bool) -> void:
		calls.append("debug_face_sync_settings")


## The world body-change service: the form store the session reads, and the binding registry.
class FakeService extends BODY_CHANGE_SERVICE:
	var registered: Array = []
	var form: BODY_FORM.BodyForm = null
	var unregistered := 0

	func _init() -> void:
		pass

	func register_binding(binding: RefCounted) -> bool:
		registered.append(binding)
		return true

	func unregister_binding(binding: RefCounted) -> void:
		registered.erase(binding)
		unregistered += 1

	func form_for(_body: Node3D) -> BODY_FORM.BodyForm:
		return form


var _root: Node3D
var _mare_node: Node3D
var _other_node: Node3D
var _mare: BODY
var _player: PLAYER_BODY
var _ops: FakeOps
var _service: FakeService
var _session: SESSION
var _emitted: Array[int] = []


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
	if is_instance_valid(_service):
		_service.free()
		_service = null
	for node: Node in [_other_node, _mare_node, _root]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


func run() -> void:
	_check_delegation()
	_check_presentation_verbs()
	_check_prepare()
	_check_suspend_resume()
	_check_refresh()
	_check_bind()
	_check_registration()
	_check_release_graph()
	_check_freed_service()
	if failures == 0:
		print("ACT_BODY_SESSION_PASS")
	finish()


func _fixture(with_service := false) -> SESSION:
	_ops = FakeOps.new()
	_mare = BODY.new(_mare_node, PONY_ID, null)
	_player = PLAYER_BODY.new()
	if is_instance_valid(_service):
		_service.free()
	_service = FakeService.new() if with_service else null
	_session = SESSION.new(_mare, _player, _ops, _service)
	return _session


func _check_delegation() -> void:
	var session := _fixture()
	check_eq(session.binding_id(), "act_body", "the binding names the act session")
	check(not session._is_live(), "a fresh session is not live")
	check_same(session.mare(), _mare, "the mare handle is the one constructed")
	check_same(session.player(), _player, "the player handle is the one constructed")
	session.enter_act()
	check_empty(_ops.calls, "an unprepared session enters nothing")
	session.exit_end()
	check_eq(_ops.calls, ["release_end"], "the session forwards the end release")
	var beat := session.face_beat_context()
	check_not_null(beat, "the session answers a beat context")
	session.release_graph()


## Every presentation verb the states call delegates to the one implementation, typed and in place.
func _check_presentation_verbs() -> void:
	var session := _fixture()
	session.face_enter()
	session.face_update(0.016)
	session.face_form(0.5)
	session.face_climax()
	session.face_afterglow(true)
	session.face_beat("climax", BEAT.new(), false)
	session.face_upset("annoyed")
	session.face_post_act(BEAT.new())
	session.impact(BODY_IMPACT.new())
	session.smack()
	session.reactions_climax()
	session.reactions_update(0.016)
	session.reactions_blush_tick(0.016)
	session.reactions_hearts_burst()
	check(session.kiss_begin(0.3), "the kiss start answers the implementation")
	check(session.kiss_active(), "the kiss active read answers the implementation")
	check_approx(session.kiss_amount(), 0.5, "the kiss amount reads the implementation")
	check_approx(session.kiss_side(), 0.2, "the kiss side reads the implementation")
	check(session.kiss_shown(), "the kiss shown read answers the implementation")
	session.kiss_set_shown(true)
	session.kiss_set_amount(0.4)
	session.kiss_tick(0.016)
	session.kiss_end()
	session.kiss_reads(true, null, 0.2, 1.0, 0.8)
	session.wings_tick(0.016, "bed", 40.0, 3.0, 0.0)
	session.wings_afterglow_tick(0.016)
	session.wings_begin_afterglow()
	session.voice_tick(0.016, "Progress", 1.0, false)
	session.voice_climax()
	session.mouth_kiss()
	session.anatomy_react()
	check_eq(session.debug_face_rows(BEAT.new()), ["row"] as Array[String],
		"the debug rows answer the implementation")
	check(session.debug_face_force("happy"), "the debug force answers the implementation")
	session.debug_face_sync_settings(true)
	var expected: Array[String] = ["face_enter", "face_update", "face_form", "face_climax",
		"face_afterglow", "face_beat", "face_upset", "face_post_act", "impact", "smack",
		"reactions_climax", "reactions_update", "reactions_blush_tick", "reactions_hearts_burst",
		"kiss_begin", "kiss_active", "kiss_amount", "kiss_side", "kiss_shown", "kiss_set_shown",
		"kiss_set_amount", "kiss_tick", "kiss_end", "kiss_reads", "wings_tick",
		"wings_afterglow_tick", "wings_begin_afterglow", "voice_tick", "voice_climax", "mouth_kiss",
		"anatomy_react", "debug_face_rows", "debug_face_force", "debug_face_sync_settings"]
	check_eq(_ops.calls, expected, "the session delegates every presentation verb once")
	session.release_graph()


func _check_prepare() -> void:
	var session := _fixture()
	_ops.prepare_ok = false
	check(not session.prepare_act(5.0), "a refused build is not live")
	check(not session._is_live(), "a refused build leaves the session not live")
	_ops.calls.clear()
	session.enter_act()
	check_empty(_ops.calls, "a refused build enters nothing")
	_ops.prepare_ok = true
	_ops.calls.clear()
	check(session.prepare_act(5.0), "a successful build is live")
	check(session._is_live(), "a successful build marks the session live")
	check_eq(_ops.calls, ["prepare"], "the build delegates once")
	check(not session.prepare_act(5.0), "a live session is not prepared twice")
	session.release_graph()


func _check_suspend_resume() -> void:
	var session := _fixture()
	check(session.prepare_act(5.0), "the session prepares")
	check(session.suspend_for_swap(), "a live body suspends")
	check_eq(_ops.calls, ["prepare", "suspend"], "the suspend delegates once")
	check(not session.resume_after_swap(null, null), "an invalid body cannot resume")
	_ops.resume_ok = false
	check(not session.resume_after_swap(_other_node, null), "a refused rebuild resumes nothing")
	check(session.mare().presented_is(_other_node),
		"the refused resume still retargeted the handle")
	_ops.resume_ok = true
	_emitted.clear()
	session.form_changed.connect(func(_form: BODY_FORM.BodyForm) -> void: _emitted.append(1))
	check(session.resume_after_swap(_other_node, null), "the new body resumes")
	check_eq(_emitted.size(), 1, "a resume emits the form once")
	check_eq(_ops.calls, ["prepare", "suspend", "resume", "resume"],
		"the session runs the release and resume plans")
	check(not session.resume_after_swap(_other_node, null),
		"a resumed session is not suspended")
	session.begin_exit()
	check(not session._is_live(), "the exit marks the session not live")
	check(session.suspend_for_swap(), "the release plan still runs after the exit")
	session.release_graph()


func _check_refresh() -> void:
	var session := _fixture()
	check(session.prepare_act(5.0), "the refresh fixture prepares")
	var form := BODY_FORM.default_form(_other_node)
	form.body_scale = 1.2
	_emitted.clear()
	session.form_changed.connect(func(_value: BODY_FORM.BodyForm) -> void: _emitted.append(1))
	var previous := session.mare().form()
	BODY.for_id(PONY_ID, _other_node, form)
	session.refresh_body(_other_node, session.mare(), previous)
	check_eq(_ops.calls, ["prepare", "refresh(1.00)"], "the refresh passes the previous scale")
	check_eq(_emitted.size(), 1, "a refresh emits the form once")
	check_approx(session.mare().form().body_scale, 1.2, "the handle carries the new form")
	check(session.suspend_for_swap(), "the refresh fixture suspends")
	_ops.calls.clear()
	var later := BODY_FORM.default_form(_other_node)
	later.body_scale = 1.4
	BODY.for_id(PONY_ID, _other_node, later)
	session.refresh_body(_other_node, session.mare(), form)
	check_empty(_ops.calls, "a suspended session takes no refresh")
	check_approx(session.mare().form().body_scale, 1.4,
		"the form store adopts while the session is suspended")
	session.release_graph()


func _check_bind() -> void:
	var session := _fixture()
	var form := BODY_FORM.default_form(_mare_node)
	form.body_scale = 1.5
	var handle := BODY.for_id(PONY_ID, _mare_node)
	session.bind_body(_other_node, handle, null)
	check(session.mare().presented_is(_mare_node), "a bind for another node is ignored")
	BODY.for_id(PONY_ID, _mare_node, form)
	session.bind_body(_mare_node, handle, form)
	check_approx(session.mare().form().body_scale, 1.5,
		"the handle's form is the session's")
	check_empty(_ops.calls, "a pre-live bind runs no refresh")
	check(session.prepare_act(5.0), "the bind fixture prepares")
	_ops.calls.clear()
	var refreshed := BODY_FORM.default_form(_mare_node)
	refreshed.body_scale = 1.7
	BODY.for_id(PONY_ID, _mare_node, refreshed)
	session.bind_body(_mare_node, handle, form)
	check_eq(_ops.calls, ["refresh(1.50)"], "a live same-node bind runs the one refresh path")
	_ops.calls.clear()
	session.refresh_body(_other_node, handle, refreshed)
	check_empty(_ops.calls, "a refresh for another node is ignored")
	session.release_graph()


func _check_registration() -> void:
	var session := _fixture(true)
	check_eq(_service.registered.size(), 1, "the session registers itself at construction")
	check_same(_service.registered[0], session, "the registered binding is the session")
	session.prepare_act(5.0)
	session.begin_exit()
	check_empty(_service.registered, "the exit unregisters the binding")
	session.exit_parts()
	check_eq(_service.unregistered, 2, "the exit unregisters idempotently")
	session.release_graph()


func _check_release_graph() -> void:
	var session := _fixture()
	session.prepare_act(5.0)
	session.enter_act()
	session.exit_parts()
	session.release_graph()
	check(_ops.calls.has("release_graph"), "the graph break reaches the actions")
	check(_ops.calls.has("release_parts"), "the exit released the parts first")
	check_null(session.mare(), "the graph break nulls the mare handle")
	check_null(session.player(), "the graph break nulls the player handle")
	check(not session.prepare_act(5.0), "a released session builds nothing")
	check(not session.suspend_for_swap(), "a released session suspends nothing")
	var before := _ops.calls.size()
	session.exit_parts()
	check_eq(_ops.calls.size(), before, "a released session's exit is inert")


func _check_freed_service() -> void:
	var session := _fixture(true)
	check(session.prepare_act(5.0), "the freed-service fixture prepares")
	_service.free()
	session.begin_exit()
	session.refresh_body(_mare_node, session.mare(), BODY_FORM.default_form(_mare_node))
	check(not session._is_live(), "a freed body-change service leaves the session not live")
	session.release_graph()
	_service = null
