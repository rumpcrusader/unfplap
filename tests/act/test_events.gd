extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's two cross-mod signals: one progress record per change, the RESTORE word when Finish is
## entered by a state step, no result for an aborted or skipped act, one result for the committed
## verdict with the presented forms, and the closing IDLE with no pose.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_events.gd

const STUB_POSES := preload("res://mods/unfplap/tests/support/fakes/stub_poses.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_EVENTS := preload("res://mods/unfplap/shared/act_events.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const MARE_ID := "events_mare"


## The roster's two predicates and the live body, scripted for the form rebinds and the loss.
class StubMares extends MARES:
	var current: Node3D = null
	var swap_to: Node3D = null

	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func reconciled(handle: BODY) -> bool:
		return swap_to == null or handle.presented_is(swap_to)


## The HUD calls the states make, harmless outside a canvas.
class StubHud extends HUD:
	func _init() -> void:
		pass

	func hint(_text: String, _key_label: String) -> void:
		pass

	func toast(_text: String, _seconds := 4.0) -> void:
		pass

	func act_inventory(_hidden: bool) -> void:
		pass

	func hide_prompt() -> void:
		pass

	func card(_facts: Variant) -> void:
		pass

	func hide_act() -> void:
		pass

	func hide_all() -> void:
		pass


## The dialogue calls the states make, harmless without a director.
class StubDialogue extends DIALOGUE:
	func _init() -> void:
		pass

	func reset(_now: float, _gap: float) -> void:
		pass

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func last_spoken_at() -> float:
		return 0.0

	func end_act(_event_id: String, _keep_speaking := true) -> void:
		pass

	func history_note(_pony_id: String) -> String:
		return ""


## History's one write, counted so a skipped act can prove it wrote nothing.
class StubHistory extends HISTORY:
	var commits := 0

	func _init() -> void:
		pass

	func commit_summary(_summary: Types.ActSummary) -> void:
		commits += 1


## A state that hands the next step a fresh one and never ends the act itself.
class Counter extends T.State:
	func name() -> String:
		return "Counter"

	func enter(_act: T.Act, _parts: T.Parts) -> void:
		pass

	func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
		pass

	func update(_dt: float, _act: T.Act, _parts: T.Parts) -> T.State:
		return Counter.new()

	func exit(_act: T.Act, _parts: T.Parts) -> void:
		pass


## The entry's factory stand-in: it builds the Act with the two signals the suite records.
class Harness extends RefCounted:
	var lock: LOCK
	var mares: MARES
	var history: HISTORY
	var hud: HUD
	var dialogue: DIALOGUE
	var poses := STUB_POSES.new()

	func build(request: Types.ActStartRequest) -> Node:
		return ACT.new(request, lock, mares, history, hud, dialogue, null, null, null, poses)


class FakeWorld extends Node:
	pass


var _world: FakeWorld
var _player: Node3D
var _mare: Node3D
var _new_mare: Node3D
var _third_mare: Node3D
var _harness: Harness
var _mares: StubMares
var _hud: StubHud
var _dialogue: StubDialogue
var _history: StubHistory
var _lock: LOCK
var _progress: Array = []
var _results: Array = []
var _detached: Array[Node3D] = []


func before() -> void:
	_world = FakeWorld.new()
	root.add_child(_world)
	_player = Node3D.new()
	root.add_child(_player)
	_mare = _make_mare("EventsMare")
	_new_mare = _make_mare("EventsShapeB")
	_third_mare = _make_mare("EventsShapeB2")
	_mares = StubMares.new()
	_mares.current = _mare
	_hud = StubHud.new()
	_dialogue = StubDialogue.new()
	_history = StubHistory.new()
	_harness = Harness.new()
	_harness.mares = _mares
	_harness.history = _history
	_harness.hud = _hud
	_harness.dialogue = _dialogue
	_lock = LOCK.new(_harness.build)
	_harness.lock = _lock
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	if _harness != null and is_instance_valid(_harness.poses):
		_harness.poses.free()
	_harness.lock = null
	_lock._act_factory = Callable()
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in _detached:
		if is_instance_valid(node):
			node.free()
	_detached.clear()
	var candidates: Array = [_mares, _hud, _dialogue, _history, _new_mare,
		_third_mare, _mare, _player, _world]
	var all: Array = []
	for value: Variant in candidates:
		if is_instance_valid(value):
			all.append(value)
	for value: Variant in all:
		var node := value as Node
		if node.is_inside_tree():
			root.remove_child(node)
		node.free()


func run() -> void:
	_check_aborted_progress()
	_check_skipped_result()
	_check_committed_result()
	if failures == 0:
		print("ACT_EVENTS_PASS")
	finish()


func _make_mare(node_name: String) -> Node3D:
	var mare := Node3D.new()
	mare.name = node_name
	root.add_child(mare)
	return mare


func _request() -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = _mares.current
	request.mare_id = MARE_ID
	request.pose = CATALOG.MISSIONARY
	request.source = "bed_side"
	request.is_private = true
	return request


func _form(form_id: String) -> BODY_FORM.BodyForm:
	var form := BODY_FORM.BodyForm.new()
	form.form_id = form_id
	return form


## Release an act through its own exit; the teardown breaks the handover pair itself.
func _drop_act(act: Node) -> void:
	if not is_instance_valid(act):
		return
	if act.is_inside_tree():
		root.remove_child(act)
	act.free()


## A new act with the two signals recorded.
func _acquire() -> Node:
	_progress.clear()
	_results.clear()
	var act: Node = _lock.acquire(_request())
	if act == null:
		fail("the lock built no act")
		return null
	act.progress.connect(_on_progress)
	act.result.connect(_on_result)
	root.add_child(act)
	return act


func _detach(body: Node3D) -> void:
	_mares.current = null
	_mares.swap_to = null
	if is_instance_valid(body) and body.is_inside_tree():
		root.remove_child(body)
		_detached.append(body)


func _on_progress(report: ACT_EVENTS.Progress) -> void:
	_progress.append(report)


func _on_result(report: ACT_EVENTS.Result) -> void:
	_results.append(report)


## A start that cannot place runs Start and Finish inside one step: the state change reports
## Start then Finish(ABORTED), the next step closes with IDLE, and an aborted act has no result.
func _check_aborted_progress() -> void:
	var act := _acquire()
	if act == null:
		return
	var data: T.Act = act._act
	var serial := data.metrics.serial
	act._physics_process(0.016)
	check_eq(_states(), ["Start", "Finish(ABORTED)"],
		"the start and Finish report one progress record each")
	check_empty(_results, "an aborted act emits no result")
	act._physics_process(0.016)
	check_eq(_states(), ["Start", "Finish(ABORTED)", "IDLE"],
		"the closing IDLE follows the finish")
	check_eq(_progress[0].act_id, serial, "the progress carries the act's serial")
	check_eq(_progress[0].pony_id, MARE_ID, "the progress carries the identity")
	check(not _progress[0].climax, "the start reports no climax phase")
	check_eq(_progress[1].state, "Finish(ABORTED)", "the teardown reports its state name")
	check_eq(_progress[2].pose, "", "the closing record carries no pose")
	check_eq(_history.commits, 0, "an aborted act writes no history")
	_drop_act(act)


## A live act that loses her body before the short-act grace grades as skipped: the closing IDLE
## still lands, and no result is emitted.
func _check_skipped_result() -> void:
	var act := _acquire()
	if act == null:
		return
	var data: T.Act = act._act
	act._state = Counter.new()
	act._physics_process(0.016)
	check_empty(_results, "a live act emits no result before its verdict")
	_detach(_mare)
	act._physics_process(0.016)
	check(data.verdict != null and data.verdict.skipped, "the early end grades as skipped")
	check_empty(_results, "a skipped act emits no result")
	check_eq(_states()[-1], "IDLE", "the skipped act still closes with IDLE")
	check_eq(_history.commits, 0, "a skipped act writes no history")
	_mare = _make_mare("EventsMare")
	_mares.current = _mare
	_drop_act(act)


## One committed verdict: the result carries the grade, the outcome and the forms the act
## presented, in order and without a repeat for a retarget onto the same form.
func _check_committed_result() -> void:
	_mares.current = _mare
	var handle := BODY.for_id(MARE_ID, _mare, _form("shape_a"))
	var act := _acquire()
	if act == null:
		return
	var data: T.Act = act._act
	act._state = Counter.new()
	act._physics_process(0.016)
	check_eq(data.metrics.forms, ["shape_a"], "the start notes the presented form")
	_mares.swap_to = _new_mare
	handle.begin_transform()
	handle.commit_transform(_new_mare, _form("shape_b"))
	act._physics_process(0.016)
	check_eq(data.metrics.forms, ["shape_a", "shape_b"],
		"a retarget onto a new form extends the sequence")
	_mares.swap_to = _third_mare
	handle.begin_transform()
	handle.commit_transform(_third_mare, _form("shape_b"))
	act._physics_process(0.016)
	check_eq(data.metrics.forms, ["shape_a", "shape_b"],
		"a retarget onto the same form does not repeat it")
	data.clock = 400.0
	data.metrics.meter.thrusts = 60
	_detach(_third_mare)
	act._physics_process(0.016)
	check_eq(_results.size(), 1, "a committed verdict emits one result")
	if _results.size() == 1:
		var result: ACT_EVENTS.Result = _results[0]
		check_eq(result.act_id, data.metrics.serial, "the result carries the act's serial")
		check_eq(result.pony_id, MARE_ID, "the result carries the identity")
		check_eq(result.form_id, "shape_b", "the result carries the final form")
		check_eq(result.forms, ["shape_a", "shape_b"], "the result keeps the forms sequence")
		check_eq(result.pose, CATALOG.MISSIONARY, "the result carries the pose")
		check_ne(result.grade, "", "the result carries the committed grade")
		check(result.outcome.has("romance"), "the result carries the romance outcome")
		check(result.outcome.has("mood"), "the result carries the mood outcome")
		check(result.duration_s > 0.0, "the result carries the act clock")
	check_eq(_states()[-1], "IDLE", "the committed act closes with IDLE")
	check_eq(_progress[-1].pose, "", "the committed close carries no pose")
	check_eq(_history.commits, 1, "the committed verdict is written once")
	_mares.swap_to = null
	_mare = _make_mare("EventsMare")
	_mares.current = _mare
	_drop_act(act)


func _states() -> Array[String]:
	var out: Array[String] = []
	for report: ACT_EVENTS.Progress in _progress:
		out.append(report.state)
	return out
