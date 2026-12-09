extends "res://mods/unfplap/tests/support/suite.gd"
## The body's wing view: the typed game wing node and excitement Beat behind one stable handle
## view, its hold and blends, the side fold, the authored tuck rows, the no-op answers and the
## retarget that re-resolves the pair.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_wings.gd

const BODY := preload("res://mods/unfplap/body/handle.gd")
const WINGS := preload("res://mods/unfplap/body/wings.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const EXCITEMENT := preload("res://world/characters/hybrid_mare/excitement.gd")
const WING := preload("res://world/characters/hybrid_mare/hybrid_open_wings.gd")


class FakeIdentity extends Resource:
	func has_wings() -> bool:
		return true


class FakePlainIdentity extends Resource:
	pass


## A body with only the members the wing view reads.
class FakePony extends Node3D:
	var identity: Resource = null
	var excitement: Node = null
	var skeleton: Skeleton3D = null


## The game's excitement Beat, with the stock spread and flutter recorded.
class FakeBeat extends EXCITEMENT:
	var wing_node: Node = null
	var spreads: Array[float] = []
	var flutters := 0

	func _wings() -> Node:
		return wing_node

	func spread(seconds: float = EXCITEMENT.SPREAD_SECONDS) -> bool:
		spreads.append(seconds)
		return true

	func flutter() -> bool:
		flutters += 1
		return true


## The game's open-wing node; the hold, the open switch and its two mesh pairs are the game's.
class FakeWing extends WING:
	var holds: Array[String] = []
	var releases: Array[String] = []
	var hold_value := 0.0
	var opens: Array[bool] = []

	func hold_at(owner: String, value: float = 1.0) -> bool:
		holds.append(owner)
		hold_value = value
		return true

	func release_hold(owner: String) -> void:
		releases.append(owner)

	func set_open(open: bool) -> void:
		opens.append(open)
		opened = open


var _pony: FakePony
var _beat: FakeBeat
var _wing: FakeWing
var _open_l: MeshInstance3D
var _open_r: MeshInstance3D
var _fold_l: MeshInstance3D
var _fold_r: MeshInstance3D


func before() -> void:
	_pony = FakePony.new()
	_pony.name = "WingsMare"
	root.add_child(_pony)
	_pony.identity = FakeIdentity.new()
	_beat = _add_beat(_pony)
	_wing = FakeWing.new()
	_wing.name = "Wings"
	_beat.add_child(_wing)
	_beat.wing_node = _wing
	_open_l = MeshInstance3D.new()
	_open_l.name = "wing open_L"
	_open_r = MeshInstance3D.new()
	_open_r.name = "wing open_R"
	_fold_l = MeshInstance3D.new()
	_fold_l.name = "wing folded_L"
	_fold_l.visible = false
	_fold_r = MeshInstance3D.new()
	_fold_r.name = "wing folded_R"
	_fold_r.visible = false
	for mesh: MeshInstance3D in [_open_l, _open_r, _fold_l, _fold_r]:
		_wing.add_child(mesh)
	_wing.meshes = [_open_l, _open_r]
	_wing.folded = [_fold_l, _fold_r]


func teardown() -> void:
	if is_instance_valid(_pony):
		_pony.free()


func run() -> void:
	_check_stable_view()
	_check_no_op()
	_check_beats_and_blends()
	_check_hold_and_open()
	_check_side_fold()
	_check_missing()
	_check_retarget()
	if failures == 0:
		print("BODY_WINGS_PASS")
	finish()


func _add_beat(pony: FakePony) -> FakeBeat:
	var beat := FakeBeat.new()
	beat.name = "Excitement"
	pony.add_child(beat)
	pony.excitement = beat
	return beat


func _make_pony(pony_name: String) -> FakePony:
	var pony := FakePony.new()
	pony.name = pony_name
	root.add_child(pony)
	pony.identity = FakeIdentity.new()
	return pony


func _check_stable_view() -> void:
	var body := BODY.new(_pony, "wings")
	var view := body.wings()
	check_not_null(view, "a body always exposes a wing view")
	check_same(view, body.wings(), "the body keeps one wing view instance")
	check(view.has_wings(), "her identity carries wings")
	check_same(view.node(), _wing, "the view resolves her wing node off the excitement Beat")
	check(view.live(), "a wing node in the tree is live")
	body._bind(_pony, BODY_FORM.default_form(_pony))
	check_same(view, body.wings(), "a retarget keeps the same wing view")


## A view with no owning body answers every member with its typed zero.
func _check_no_op() -> void:
	var view := WINGS.new(null)
	check(not view.has_wings(), "an unbound view has no wings")
	check_null(view.node(), "an unbound view has no wing node")
	check(not view.live(), "an unbound view is not live")
	check(not view.hold("unfplap", 0.5), "an unbound view refuses the hold")
	view.release_hold("unfplap")
	view.set_open(false)
	view.spread(4.0)
	view.flutter()
	check(not view.opened(), "an unbound view reads closed")
	view.set_opened(true)
	view.set_tuck(0.5)
	view.set_half(0.5)
	view.set_process(true)
	view.set_side_folded(1.0, true)
	check(is_zero_approx(view.tuck()), "an unbound view reads no tuck")
	check(is_zero_approx(view.half()), "an unbound view reads no half")
	var rows := view.tuck_offsets()
	check(not rows.names.is_empty(), "the authored tuck rows load through the view")
	check(rows.names.has("pony_WingBase_L") and rows.names.has("pony_WingBase_R"),
		"the tuck rows cover both wing roots")


func _check_beats_and_blends() -> void:
	var body := BODY.new(_pony, "wings")
	var view := body.wings()
	view.spread(4.0)
	check_eq(_beat.spreads, [4.0], "the stock spread reaches the Beat")
	view.flutter()
	check_eq(_beat.flutters, 1, "the flutter reaches the Beat")
	view.set_opened(true)
	check(_wing.opened and view.opened(), "the open write and read reach the wing node")
	view.set_tuck(0.75)
	view.set_half(0.25)
	check(is_equal_approx(view.tuck(), 0.75) and is_equal_approx(view.half(), 0.25),
		"the fold blends take the writes")
	check(is_equal_approx(_wing.tuck, 0.75) and is_equal_approx(_wing.half, 0.25),
		"the fold blends reach the wing node")
	_wing.set_process(true)
	view.set_process(false)
	check(not _wing.is_processing(), "the process switch parks the wing node")
	view.set_process(true)
	check(_wing.is_processing(), "the process switch gives the wing node back")


func _check_hold_and_open() -> void:
	var body := BODY.new(_pony, "wings")
	var view := body.wings()
	check(view.hold("unfplap", 0.4), "the view takes the wing hold")
	check_eq(_wing.holds, ["unfplap"], "the hold reaches the wing node")
	check(is_equal_approx(_wing.hold_value, 0.4), "the hold value reaches the wing node")
	view.release_hold("unfplap")
	check_eq(_wing.releases, ["unfplap"], "the hold release reaches the wing node")
	view.set_open(false)
	check_eq(_wing.opens, [false], "the open switch reaches the wing node")


func _check_side_fold() -> void:
	var body := BODY.new(_pony, "wings")
	var view := body.wings()
	view.set_side_folded(-1.0, true)
	check(not _open_r.visible and _fold_r.visible, "the right side swaps to its folded mesh")
	check(_open_l.visible and not _fold_l.visible, "the left side keeps its open mesh")
	view.set_side_folded(-1.0, false)
	check(_open_r.visible and not _fold_r.visible, "the right side returns to its open mesh")
	view.set_side_folded(0.0, true)
	check(_open_l.visible and _open_r.visible, "no side leaves both open meshes alone")
	view.set_side_folded(1.0, true)
	check(not _open_l.visible and _fold_l.visible, "the left side swaps to its folded mesh")
	check(_open_r.visible and not _fold_r.visible, "the right side keeps its open mesh")
	view.set_side_folded(1.0, false)


func _check_missing() -> void:
	var pony := _make_pony("PlainWingsMare")
	pony.identity = FakePlainIdentity.new()
	var plain_body := BODY.new(pony, "plain")
	var view := plain_body.wings()
	check(not view.has_wings(), "an identity without wings answers none")
	check_null(view.node(), "a body with no excitement has no wing node")
	check(not view.live(), "a body with no wing node is not live")
	check(not view.hold("unfplap", 0.5), "a body with no wing node refuses the hold")
	view.release_hold("unfplap")
	view.set_open(false)
	view.spread(4.0)
	view.flutter()
	check(is_zero_approx(view.tuck()) and is_zero_approx(view.half()),
		"a body with no wing node reads no blends")
	pony.excitement = Node.new()
	pony.add_child(pony.excitement)
	check_null(view.node(), "an excitement node of another script reads no wing node")
	pony.free()

	var beat_pony := _make_pony("LateWingMare")
	var beat := _add_beat(beat_pony)
	var late_body := BODY.new(beat_pony, "late")
	view = late_body.wings()
	check_null(view.node(), "a Beat before its wing node reads none")
	var late_wing := FakeWing.new()
	beat.add_child(late_wing)
	beat.wing_node = late_wing
	check_same(view.node(), late_wing, "the view resolves the node when it appears")
	check(view.live(), "the late wing node reads live once it is in the tree")
	beat_pony.free()


func _check_retarget() -> void:
	var body := BODY.new(_pony, "wings")
	var view := body.wings()
	check_same(view.node(), _wing, "the view starts on the first body")
	var second := _make_pony("SecondWingsMare")
	var second_beat := _add_beat(second)
	var second_wing := FakeWing.new()
	second_wing.name = "Wings"
	second_beat.add_child(second_wing)
	second_beat.wing_node = second_wing
	body._bind(second, BODY_FORM.default_form(second))
	check_same(view, body.wings(), "a retarget keeps the one wing view")
	check_same(view.node(), second_wing, "a retarget re-resolves the wing node")
	check(view.has_wings(), "the new body's identity answers wings")
	second.free()
