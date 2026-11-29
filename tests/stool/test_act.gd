extends "res://mods/unfplap/tests/support/suite.gd"
## The per-act footstool handle: the reach rule, the case loans, the placed stack and the release.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/stool/test_act.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const ACT := preload("res://mods/unfplap/act/stool.gd")
const ITEM := preload("res://mods/unfplap/stool/item.gd")
const PROP := preload("res://mods/unfplap/stool/prop.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const STORE := preload("res://world/inventory/inventory_store.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const PLAYER_HOST := preload("res://mods/unfplap/anatomy/player_host.gd")



class FakeFacade extends "res://mods/unfplap/stool/api.gd":
	var gap_value := 0.40
	var need := 2
	var threshold := 0.20
	var height := 0.20
	var built: Array = []
	var freed: Array = []

	func gap(_opening: float, _hoof: float, _root: float, _foot: float) -> float:
		return gap_value

	func needed_count(_gap: float) -> int:
		return need

	func threshold_m() -> float:
		return threshold

	func height_m() -> float:
		return height

	func writable(_store: Object) -> bool:
		return true

	func case_slot(store: Object) -> int:
		return ITEM.case_slot(store)

	func case_count(store: Object) -> int:
		return ITEM.case_count(store)

	func owned_count(_store: Object) -> int:
		return 2

	func free_slots(_store: Object) -> int:
		return 1

	func build_prop(_host: Node, at: Vector3, _yaw: float, _count: int = 1, _step: float = 0.20,
			_ignore: PhysicsBody3D = null) -> PROP.Stack:
		var node := Node3D.new()
		node.name = "FakeStool"
		built.append(node)
		return PROP.Stack.new(node, 0.4, 2, 0.2)

	func free_prop(prop: PROP.Stack) -> void:
		var node: Node3D = prop.node if prop != null else null
		freed.append(node)
		if node is Node:
			(node as Node).queue_free()

	func floor_y_at(_at: Vector3, _body: Node3D) -> float:
		return 0.0


class FakeAnonHost extends PLAYER_HOST:
	var root_y := 0.9

	func prepare() -> bool:
		return true

	func showing() -> bool:
		return true

	func root_now() -> Vector3:
		return Vector3(0.0, root_y, 0.0)


class FakeService extends ANATOMY:
	var opening_y := 1.30
	var entrance_calls := 0
	var host := FakeAnonHost.new()

	func anon() -> ANATOMY.AnonBody:
		return ANATOMY.AnonBody.new(host)

	func entrance_point(_pony: Node3D) -> Vector3:
		entrance_calls += 1
		return Vector3(0.0, opening_y, 0.0)


class FakeGame extends Node:
	var inventory: Variant = null
	var headset_view := false


class FakeInventory extends Node:
	var inventory: Variant = null


class FakeMain extends Node:
	var player: Variant = null
	var game: Variant = null
	var anatomy: Variant = null


func _fixture() -> Dictionary:
	C._set_value("anatomy_mode", "always")
	C._set_value("standing_stool", true)
	var facade := FakeFacade.new()
	var pony := Node3D.new()
	var player := Node3D.new()
	var main := FakeMain.new()
	var game := FakeGame.new()
	var inventory := FakeInventory.new()
	var store = STORE.new()
	inventory.inventory = store
	game.inventory = inventory
	main.player = player
	WORLD.bind_player(main.player)
	main.game = game
	WORLD.bind_world(main.game)
	main.anatomy = FakeService.new()
	root.add_child(main)
	root.add_child(pony)
	root.add_child(player)
	root.add_child(game)
	root.add_child(inventory)
	var act: RefCounted = ACT.new()
	act.bind(facade, pony, player, main.anatomy)
	return {
		"act": act, "facade": facade, "pony": pony, "player": player, "main": main,
		"game": game, "inventory": inventory, "store": store, "anatomy": main.anatomy,
	}


func _free(made: Dictionary) -> void:
	C._set_value("anatomy_mode", "never")
	var pony: Node3D = made["pony"]
	var player: Node3D = made["player"]
	var main: FakeMain = made["main"]
	var game: FakeGame = made["game"]
	var inventory: FakeInventory = made["inventory"]
	(made["facade"] as Node).free()
	root.remove_child(pony)
	pony.free()
	root.remove_child(player)
	player.free()
	game.free()
	inventory.free()
	main.anatomy.free()
	root.remove_child(main)
	main.free()


func run() -> void:
	_check_rule()
	_check_items()
	_check_place_release()
	_check_blocks()

	if failures == 0:
		print("STOOL_ACT_PASS")
	finish()


func _check_rule() -> void:
	var made := _fixture()
	var act: RefCounted = made["act"]
	check(bool(act.call("applies")), "the rule applies with anatomy and a human player")
	check(is_equal_approx(float(act.call("gap_m")), 0.40), "the fake facade gap reaches the handle")
	var anatomy: FakeService = made["anatomy"]
	check(anatomy.entrance_calls == 1,
		"the reach reads the anatomy's cached entrance point")
	check(int(act.call("needed_count")) == 2, "the facade step count reaches the handle")
	check(bool(act.call("required")), "a positive step count is required")
	var text := str(act.call("state_text"))
	check(text.contains("need=2") and text.contains("active=false"),
		"the debug row reports the need and the inactive stack")
	var no_anatomy := _fixture()
	(no_anatomy["act"] as RefCounted).anatomy = null
	check(not bool((no_anatomy["act"] as RefCounted).call("applies")),
		"a missing anatomy API makes the rule inapplicable")
	_free(no_anatomy)
	(made["facade"] as FakeFacade).gap_value = 0.1
	(made["facade"] as FakeFacade).need = 0
	check(not bool(act.call("required")), "a below-threshold gap needs no stool")
	_free(made)


func _check_items() -> void:
	var made := _fixture()
	var act: RefCounted = made["act"]
	var store = made["store"]
	check(int(act.call("case_slot")) == -1, "an empty case has no slot")
	check(int(act.call("case_count")) == 0, "an empty case has no footstool")
	store.slots[0] = {"id": ITEM.ID, "count": 1}
	store.slots[1] = {"id": ITEM.ID, "count": 1}
	check(int(act.call("case_count")) == 2, "two case footstools are counted")
	check(int(act.call("case_slot")) == 0, "the first footstool slot is found")
	check(bool(act.call("take_items", 2)), "two units are checked out")
	check(bool(act.get("active")) and int(act.get("count")) == 2,
		"the act marks the stack active and counted")
	check((act.get("tokens") as Array).size() == 2, "every unit keeps its token")
	check(int(act.call("case_count")) == 0, "the checked-out units leave the case")
	act.call("release")
	check(int(act.call("case_count")) == 2, "the release puts both units back")
	check(not bool(act.get("active")), "the release ends the stack")
	check(not bool(act.call("take_items", 3)), "a short case cannot take three units")
	check((act.get("tokens") as Array).is_empty(), "a failed take gives back what it took")
	_free(made)


func _check_place_release() -> void:
	var made := _fixture()
	var act: RefCounted = made["act"]
	var store = made["store"]
	var player: Node3D = made["player"]
	store.slots[0] = {"id": ITEM.ID, "count": 1}
	store.slots[1] = {"id": ITEM.ID, "count": 1}
	check(bool(act.call("take_items", 2)), "the placement fixture takes two units")
	var target := Vector3(1.0, 0.5, 2.0)
	var raised: Vector3 = act.call("place", target, 0.0, 0.0)
	check(is_equal_approx(raised.y, 0.405), "placing the stack raises the player target")
	check(int(act.call("case_count")) == 0, "placing keeps the checked-out units")
	check(is_instance_valid(act.get("node")), "the placed prop is kept")
	check(bool(act.get("lifted")), "placing raises the stack")
	check((act.get("tokens") as Array).size() == 2, "placing keeps both checked-out tokens")
	check((act.get("slots") as Array).size() == 2, "placing keeps both case slots")
	check((made["facade"] as FakeFacade).built.size() == 1, "the facade built one stack")
	player.global_position = Vector3(1.0, 0.4, 2.0)
	act.call("release")
	check((made["facade"] as FakeFacade).freed.size() == 1, "the release frees the stack")
	check(act.get("node") == null, "the release drops the prop handle")
	check(not bool(act.get("lifted")), "the release lowers the stack")
	check(is_equal_approx(player.global_position.y, 0.002), "the release lowers the player")
	check(int(act.call("case_count")) == 2, "the release returns the units")
	check((act.get("tokens") as Array).is_empty(), "the release returns every token")
	check((act.get("slots") as Array).is_empty(), "the release forgets every slot")
	check(not bool(act.get("active")), "the release ends the stack")
	check(not bool(act.get("failed")), "a good release clears the failure flag")
	act.call("take_items", 1)
	act.call("reset")
	check(not bool(act.get("active")) and int(act.get("count")) == 0,
		"the reset clears a half-started act")
	check(int(act.call("case_count")) == 2, "the reset returns a half-started loan")
	_free(made)


func _check_blocks() -> void:
	var made := _fixture()
	var act: RefCounted = made["act"]
	var store = made["store"]
	store.slots[0] = {"id": ITEM.ID, "count": 1}
	check(bool(act.call("blocks_start", PackedStringArray(["needs_stool"]))),
		"a missing stool with a need blocks")
	(made["facade"] as FakeFacade).need = 0
	check(not bool(act.call("blocks_start", PackedStringArray(["needs_stool"]))),
		"no required stack never blocks")
	(made["facade"] as FakeFacade).need = 2
	check(not bool(act.call("blocks_start",
		PackedStringArray(["needs_stool", "player"]))),
		"another failing reason owns the block")
	check(not bool(act.call("blocks_start", PackedStringArray())),
		"no failing reasons never blocks on the stool")
	store.slots[1] = {"id": ITEM.ID, "count": 1}
	check(not bool(act.call("blocks_start", PackedStringArray(["needs_stool"]))),
		"enough case stools do not block")
	_free(made)
