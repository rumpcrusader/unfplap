extends "res://mods/unfplap/tests/support/suite.gd"
## The world facade's game-menu composition: the panels, chat, inventory and
## placement ops the facade drives on the game's own owners.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/world/test_world_menu.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_world_fixture.gd")


## The population catalogue: one scene path per shape id.
class FakePopulation extends Node:
	var available: Dictionary = {}


class FakePanel extends Node:
	var opened := false
	var active := false


class FakeCase extends Control:
	pass


class FakeInventory extends Node:
	var case: Variant = null
	var customizer: Variant = null
	var inspector: Variant = null
	var held: Dictionary = {}
	var holding_case := ""


## The briefcase store: the slot rows, the loans and the three write ops the inventory view calls.
class FakeStore extends RefCounted:
	var slots: Array = []
	var loans: Dictionary = {}
	var writable := true
	var taken: Array = []
	var put_back: Array = []
	var granted: Array = []

	func available(slot: int) -> int:
		var row: Dictionary = slots[slot] if slot < slots.size() else {}
		return int(row.get("count", 0))

	func take(slot: int) -> String:
		taken.append(slot)
		return "token-%d" % slot

	func put(token: String, slot: int) -> bool:
		put_back.append([token, slot])
		return true

	func grant(id: String, count: int) -> int:
		granted.append([id, count])
		return 3


## The inventory node: its store, the quick-slot bar, the HUD flag and its own world drops.
class FakeInventoryNode extends Node:
	var inventory: Variant = null
	var hotbar: Variant = null
	var hud_hidden := false
	var held: Dictionary = {}
	var holding_case := ""
	var placed := 0
	var dropped: Array = []

	func spawn_owned_drop(id: String, pose: Transform3D) -> Node:
		dropped.append([id, pose])
		return Node3D.new()

	func _place_hotbar() -> void:
		placed += 1


## The quick-slot bar: its visibility and the canvas layer it draws on.
class FakeHotbar extends Control:
	var _hud: CanvasLayer = null
	var hud_calls: Array = []

	func set_hud_visible(on: bool) -> void:
		hud_calls.append(on)


## The HUD's toast slot: the lines the menu view hands it.
class FakeToast extends Node:
	var shown: Array = []

	func _show_toast(text: String, seconds: float) -> void:
		shown.append([text, seconds])


class FakeChat extends Node:
	var opened := false
	var saw_unlocked := false
	var watcher: Variant = null
	var _lock_owned := true

	func _open() -> bool:
		opened = true
		if watcher != null:
			saw_unlocked = not bool(watcher.get("controls_locked"))
		return opened


## A house interior with the one bed builder the facade calls.
class FakeHouse extends Node3D:
	var bed: Variant = null
	var kinds: Array = []

	func ensure_bed(kind: String) -> Variant:
		kinds.append(kind)
		return bed


## A body the facade's velocity write reaches.
class FakeMoving extends Node3D:
	var velocity := Vector3.ZERO


func run() -> void:
	_check_menu_and_headset()
	_check_open_chat()
	_check_place_and_ops()
	_check_inventory_and_menu()
	if failures == 0:
		print("WORLD_MENU_PASS")
	finish()


func _check_menu_and_headset() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	check(not WORLD.menu_panel_open(), "an empty world has no open panel")
	var save_menu := FakePanel.new()
	save_menu.opened = true
	game.save_menu = save_menu
	check(WORLD.menu_panel_open(), "an opened save menu owns the mouse")
	save_menu.opened = false
	check(not WORLD.menu_panel_open(), "a closed save menu does not")
	var inventory := FakeInventory.new()
	var case := FakeCase.new()
	case.visible = true
	inventory.case = case
	root.add_child(inventory)
	game.inventory = inventory
	check(WORLD.menu_panel_open(), "a visible briefcase owns the mouse")
	case.visible = false
	check(not WORLD.menu_panel_open(), "a hidden briefcase does not")
	check(WORLD.menu_open() == (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED),
		"menu_open adds the visible cursor to the panel test")
	game.headset_view = true
	check(WORLD.headset_view(), "the world's headset flag is the headset view")
	paused = true
	check(WORLD.paused(), "the live world's paused tree is the paused read")
	check(WORLD.menu_panel_open(), "a paused tree is an open panel")
	paused = false
	check(not WORLD.paused(), "an unpaused tree is not paused")
	var presentation := Node.new()
	game.desktop_presentation = presentation
	check(WORLD.presentation() == presentation, "the game's desktop presentation is read")
	var population := FakePopulation.new()
	population.available = {"rarity": "res://rarity.tscn", "": "res://skip.tscn"}
	root.add_child(population)
	game.population = population
	check(WORLD.shape_ids() == ["rarity"],
		"the population catalogue is copied by non-empty shape id")
	check(WORLD.shape_scene("missing") == null, "a shape the catalogue does not hold has no scene")
	game.queue_free()
	inventory.queue_free()
	population.queue_free()
	save_menu.free()
	case.free()
	presentation.free()
	WORLD.unbind()


func _check_open_chat() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	var chat := FakeChat.new()
	chat.name = "ChatBox"
	game.add_child(chat)
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	player.controls_locked = true
	check(WORLD.open_chat(), "the act chat opens past the controls lock")
	check(chat.opened, "the game's chat box was opened")
	check(player.controls_locked, "the controls lock is restored")
	check(not bool(chat._lock_owned), "the opened chat takes its lock back")
	chat.queue_free()
	var bare := FIXTURE.BareGame.new()
	root.add_child(bare)
	WORLD.bind_world(bare)
	check(not WORLD.open_chat(), "a world without a chat box opens nothing")
	bare.queue_free()
	game.queue_free()
	player.queue_free()
	WORLD.unbind()


## The place reads and the ops the facade composes: a house's bed, the shop's item and
## a body's velocity.
func _check_place_and_ops() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)

	var bed := Node3D.new()
	root.add_child(bed)
	var house := FakeHouse.new()
	house.bed = bed
	root.add_child(house)
	check(WORLD.ensure_bed(house) == bed, "a house's bed is read through its builder")
	check(house.kinds == [""], "the facade asks for the house's unnamed bed")
	var plain := Node.new()
	root.add_child(plain)
	check(WORLD.ensure_bed(plain) == null, "a node that is no house has no bed")

	var moving := FakeMoving.new()
	root.add_child(moving)
	WORLD.set_velocity(moving, Vector3(1.0, 2.0, 3.0))
	check(moving.velocity == Vector3(1.0, 2.0, 3.0), "a body's velocity is written")
	WORLD.set_velocity(null, Vector3.ONE)
	check(WORLD.shop_item("") == null, "the shop has no item without an id")

	plain.queue_free()
	house.queue_free()
	bed.queue_free()
	moving.queue_free()
	game.queue_free()
	WORLD.unbind()


## The inventory and menu views: one cached handle each, the live answers and the typed zeroes.
func _check_inventory_and_menu() -> void:
	WORLD.unbind()
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	var store := FakeStore.new()
	store.slots = [{"id": "goods:footstool", "count": 2}, {}]
	var bar := FakeHotbar.new()
	root.add_child(bar)
	var layer := CanvasLayer.new()
	bar.add_child(layer)
	bar._hud = layer
	var inventory := FakeInventoryNode.new()
	root.add_child(inventory)
	inventory.inventory = store
	inventory.hotbar = bar
	game.inventory = inventory
	WORLD.bind_world(game)

	var view := WORLD.inventory()
	check(view == WORLD.inventory(), "an inventory view is cached for the bound world")
	check(view.store() == store, "the view reads the briefcase store")
	check(view.slots(store).size() == 2, "the view copies the store's slot rows")
	inventory.held = {"right": "goods:footstool"}
	inventory.holding_case = "goods:footstool"
	check(view.held_count() == 1, "the view counts the held item rows")
	check(view.holding_case() == "goods:footstool", "the view reads the held case id")
	check(view.loans(store).is_empty(), "a store with no loans answers empty")
	check(view.available(store, 0) == 2, "the view reads a slot's availability")
	check(view.writable(store), "the view reads the store's writable flag")
	check(view.take(store, 0) == "token-0" and store.taken == [0], "the take reaches the store")
	check(view.put(store, "token-0", 0) and store.put_back == [["token-0", 0]],
		"the put reaches the store")
	check(view.grant(store, "goods:footstool", 1) == 3
		and store.granted == [["goods:footstool", 1]], "the grant reaches the store")
	var drop := view.spawn_drop("goods:footstool", Transform3D.IDENTITY)
	check(is_instance_valid(drop) and inventory.dropped.size() == 1,
		"the view drops an owned item through the inventory")
	if is_instance_valid(drop):
		drop.free()
	check(view.hotbar() == bar, "the view reads the inventory's quick-slot bar")
	check(view.hotbar_visible(bar), "the bar reads visible")
	view.set_hotbar_visible(bar, false)
	check(not bar.visible, "the visible write reaches the bar")
	check(view.hotbar_layer(bar) == layer, "the view reads the bar's HUD layer")
	view.set_hotbar_layer_visible(bar, false)
	check(bar.hud_calls == [false], "the bar's own HUD switch is called")
	check(not view.hud_hidden(), "a fresh inventory's card is not hidden")
	view.set_hud_hidden(true)
	check(inventory.hud_hidden, "the hidden flag reaches the inventory")
	view.place_hotbar()
	check(inventory.placed == 1, "the inventory's own hotbar placement is called")

	var menu := WORLD.menu()
	check(menu == WORLD.menu(), "a menu view is cached for the bound world")
	var panel := FakePanel.new()
	panel.opened = true
	panel.name = "pause_menu"
	game.pause_menu = panel
	root.add_child(panel)
	check(menu.panel("pause_menu") == panel, "the view reads a named panel")
	check(menu.panel("save_menu") == null, "an absent panel reads null")
	var sink := FakeToast.new()
	root.add_child(sink)
	menu.show_toast(sink, "hello", 1.5)
	check(sink.shown == [["hello", 1.5]], "the toast reaches its sink")
	menu.show_toast(null, "nobody", 1.0)
	check(sink.shown.size() == 1, "no sink is a quiet no-op")
	menu.sound("prop_ui_confirm", null, Vector3.ZERO)

	WORLD.bind_world(null)
	check(WORLD.inventory() != view and WORLD.menu() != menu,
		"a bind drops the cached inventory and menu views")
	var gone := WORLD.inventory()
	check(gone.store() == null and gone.hotbar() == null, "an unbound inventory has no store or bar")
	check(not gone.hud_hidden() and gone.slots(store).size() == 2,
		"an unbound inventory answers the store's own rows")
	check(gone.held_count() == 0 and gone.holding_case().is_empty(),
		"an unbound inventory holds nothing")
	var gone_menu := WORLD.menu()
	check(gone_menu.panel("pause_menu") == null, "an unbound menu has no panel")

	root.remove_child(bar)
	bar.queue_free()
	inventory.queue_free()
	panel.queue_free()
	sink.queue_free()
	game.queue_free()
