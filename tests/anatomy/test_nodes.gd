extends "res://mods/unfplap/tests/support/suite.gd"
## The two anatomy nodes: their names, their delegation to the shared core, and their lifetime on
## the body they belong to. A recording core stands in for the rig.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/anatomy/test_nodes.gd

const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const HEAT := preload("res://mods/unfplap/heat/node.gd")
const PLAYER_HOST := preload("res://mods/unfplap/anatomy/player_host.gd")


## The shared core with every roster/act verb recorded instead of built.
class StubCore extends CORE:
	var presents: Array[Node] = []
	var withdraws: Array[Node] = []
	var begins: Array = []
	var rests: Array = []
	var winks: Array = []
	var coats := 0
	var entrance := Vector3(1.0, 2.0, 3.0)
	var body: CORE.AnonBody = null

	func present(pony: Node3D, _form: BODY_FORM.BodyForm = null) -> void:
		presents.append(pony)

	func withdraw(pony: Node3D) -> void:
		withdraws.append(pony)

	func begin_act(pony: Node3D, view: CORE.PoseView) -> CORE.ActPresentation:
		begins.append({"pony": pony, "view": view})
		return null

	func anon() -> CORE.AnonBody:
		return body

	func entrance_point(_pony: Node3D) -> Vector3:
		return entrance

	func wink(pony: Node3D, beats: int) -> void:
		winks.append({"pony": pony, "beats": beats})

	func rest(pony: Node3D, open: float) -> void:
		rests.append({"pony": pony, "open": open})

	func follow_body_coat(_pony: Node3D, _flank: Node) -> bool:
		coats += 1
		return true


## The heat node's three reads, without a cycle.
class StubHeat extends HEAT:
	var open := 0.4
	var beats := 0
	var wanted := "heat"

	func rest_open() -> float:
		return open

	func take_wink() -> int:
		var value := beats
		beats = 0
		return value

	func phase(_pony_arg: Node) -> String:
		return wanted


## The player host the anon body delegates to; only the encounter edge is recorded.
class FakeHost extends PLAYER_HOST:
	var encounters: Array[bool] = []

	func encounter(on: bool) -> void:
		encounters.append(on)

	func prepare() -> bool:
		return true


class FakeMare extends Node3D:
	pass


class FakePlayer extends Node3D:
	pass


var _mare: FakeMare
var _player: FakePlayer
var _core: StubCore
var _heat: StubHeat
var _host: FakeHost


func before() -> void:
	_mare = FakeMare.new()
	_player = FakePlayer.new()
	root.add_child(_mare)
	root.add_child(_player)
	_core = StubCore.new()
	_heat = StubHeat.new(_mare)
	_host = FakeHost.new()
	_core.body = CORE.AnonBody.new(_host)


func teardown() -> void:
	for node: Node in [_mare, _player]:
		if is_instance_valid(node):
			node.free()
	_core.free()
	_heat.free()


func run() -> void:
	_check_names()
	_check_presentation()
	_check_act_delegation()
	_check_idle_reads()
	_check_no_core()
	_check_player_node()
	if failures == 0:
		print("ANATOMY_NODES_PASS")
	finish()


## The roster parents each node under its own name; the Act finds it by the same constant.
func _check_names() -> void:
	check(not MARE.NODE_NAME.is_empty(), "the mare node has a name")
	check(not ANON.NODE_NAME.is_empty(), "the player node has a name")
	check_ne(MARE.NODE_NAME, ANON.NODE_NAME, "the two anatomy nodes cannot collide")
	var node := MARE.new(_mare, _heat, _core)
	node.name = MARE.NODE_NAME
	_mare.add_child(node)
	check_same(_mare.get_node_or_null(MARE.NODE_NAME), node,
		"the mare node is found under the roster's name")
	_mare.remove_child(node)
	node.free()


## Present, withdraw and the coat hook each reach the one shared core.
func _check_presentation() -> void:
	var presents := _core.presents.size()
	var coats := _core.coats
	var withdraws := _core.withdraws.size()
	var node := MARE.new(_mare, _heat, _core)
	node.present()
	check_eq(_core.presents.size(), presents + 1, "present reaches the core once")
	check_same(_core.presents[presents], _mare, "the core presents the node's own body")
	var flank := Node.new()
	check(node.follow_body_coat(_mare, flank), "the coat hook answers the core's own answer")
	check_eq(_core.coats, coats + 1, "the coat hook reaches the core once")
	flank.free()
	node.withdraw()
	check_eq(_core.withdraws.size(), withdraws + 1, "withdraw reaches the core once")
	check_same(_core.withdraws[withdraws], _mare, "the core withdraws the node's own body")
	# The node's life is the membership: the roster frees it, and the exit withdraws her.
	var leaving := MARE.new(_mare, _heat, _core)
	_mare.add_child(leaving)
	leaving.free()
	check_eq(_core.withdraws.size(), withdraws + 2, "freeing the node withdraws her once")
	check_same(_core.withdraws[withdraws + 1], _mare,
		"the exit withdraws the node's own body")
	node.free()


## The act handles pass the pose family; a null core presentation still tears down safely.
func _check_act_delegation() -> void:
	var node := MARE.new(_mare, _heat, _core)
	node.enter_act(_mare, "standing")
	check_eq(_core.begins.size(), 1, "enter_act reaches the core once")
	var seen: Dictionary = _core.begins[0]
	var view: Variant = seen.get("view")
	check_eq(str(view.family), "standing", "a standing act presents the standing family")
	check_eq(str(view.frame), "standing", "a standing act presents the standing frame")
	node.exit_act()
	check_eq(_core.begins.size(), 1, "a presentation the core refused needs no teardown")
	var bed := MARE.new(_mare, _heat, _core)
	bed.enter_act(_mare, "")
	check_eq(str(_core.begins[1].get("view").family), "bed", "any other mode is the bed family")
	check_eq(node.entrance_point(), _core.entrance, "the entrance point is the core's")
	node.free()
	bed.free()


## The idle frame feeds the core the heat rest and the wink burst, and nothing else.
func _check_idle_reads() -> void:
	var node := MARE.new(_mare, _heat, _core)
	_heat.beats = 2
	node._process(0.016)
	check_eq(_core.rests.size(), 1, "an idle frame rests her once")
	check_approx(float(_core.rests[0].get("open", -1.0)), 0.4,
		"the rest opening is the heat node's own")
	check_eq(_core.winks.size(), 1, "an idle frame presents the queued wink once")
	check_eq(int(_core.winks[0].get("beats", 0)), 2, "the wink count is the heat node's own")
	node._process(0.016)
	check_eq(_core.winks.size(), 1, "a frame with no queued burst presents no wink")
	node.free()


## Without a core every verb is a quiet no-op, so a half-built world never crashes.
func _check_no_core() -> void:
	var node := MARE.new(_mare, null, null)
	node.present()
	node.withdraw()
	node.enter_act(_mare, "standing")
	node.exit_act()
	node._process(0.016)
	check(node.entrance_point() == Vector3.INF, "a missing core's entrance is infinite")
	node.free()


## The player's node lives as the player body's child; its handle is the core's one body view.
func _check_player_node() -> void:
	var node := ANON.new(_player, _core)
	node.name = ANON.NODE_NAME
	_player.add_child(node)
	check_same(_player.get_node_or_null(ANON.NODE_NAME), node,
		"the player node is found under its name on the player body")
	var handle := node.handle()
	check_same(handle, _core.body, "the handle is the core's own body view")
	check_same(node.handle(), handle, "the handle is stable across calls")
	node.enter_act()
	check_eq(_host.encounters, [true], "the entering act shows the player part")
	node.exit_act()
	check_eq(_host.encounters, [true, false], "the ending act hides the player part")
	check(handle.prepare(), "the handle answers the host's readiness")
	check(node.get_parent() == _player, "the node is parented to the player body")
	_player.remove_child(node)
	node.free()
	var orphan := ANON.new(_player, null)
	check_null(orphan.handle(), "a player node without a core has no handle")
	orphan.enter_act()
	orphan.exit_act()
	orphan.free()
