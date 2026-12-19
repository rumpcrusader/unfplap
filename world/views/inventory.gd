extends RefCounted
## The bound inventory node: its briefcase store, world drops, shop scene and quick-slot HUD.

const SHOP_ITEMS := preload("res://world/shop/shop_items.gd")

var _inventory: Node


func _init(inventory: Node) -> void:
	_inventory = inventory


func _bound() -> Node:
	return _inventory


## The inventory's briefcase store; null without one.
func store() -> Object:
	if not is_instance_valid(_inventory):
		return null
	var store: Variant = _inventory.get("inventory")
	if store is Object and is_instance_valid(store):
		return store as Object
	return null


## A typed copy of the store's slot rows.
func slots(store: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_instance_valid(store):
		return out
	var rows: Variant = store.get("slots")
	if not rows is Array:
		return out
	for row: Variant in rows:
		# A non-dictionary row keeps its index but reads as an item the case does not know.
		out.append(row if row is Dictionary else {"id": ""})
	return out


## A typed copy of the store's checked-out loans.
func loans(store: Object) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_instance_valid(store):
		return out
	var loans: Variant = store.get("loans")
	if not loans is Dictionary:
		return out
	for loan: Variant in (loans as Dictionary).values():
		if loan is Dictionary:
			out.append(loan)
	return out


## Whether the store accepts writes.
func writable(store: Object) -> bool:
	if not is_instance_valid(store):
		return false
	return store.get("writable") == true


## The units a slot can give right now; -1 without the op.
func available(store: Object, slot: int) -> int:
	if not is_instance_valid(store) or not store.has_method("available"):
		return -1
	return int(store.call("available", slot))


## Take one unit out; the loan token, empty when it refuses.
func take(store: Object, slot: int) -> String:
	if not is_instance_valid(store) or not store.has_method("take"):
		return ""
	return str(store.call("take", slot))


## Put a loaned token back at a slot, else anywhere; false when it refuses.
func put(store: Object, token: String, slot: int) -> bool:
	if not is_instance_valid(store) or not store.has_method("put"):
		return false
	return bool(store.call("put", token, slot))


## Add units of one item; the slot used, -1 when they do not fit.
func grant(store: Object, id: String, count: int) -> int:
	if not is_instance_valid(store) or not store.has_method("grant"):
		return -1
	return int(store.call("grant", id, count))


## Drop an owned copy of an item into the world at a pose.
func spawn_drop(id: String, pose: Transform3D) -> Node:
	if not is_instance_valid(_inventory) or not _inventory.has_method("spawn_owned_drop"):
		return null
	var item: Variant = _inventory.call("spawn_owned_drop", id, pose)
	if item is Node and is_instance_valid(item):
		return item
	return null


## The shop's packed item scene; null when the shop has no such item.
func item_scene(id: String) -> PackedScene:
	return SHOP_ITEMS.scene(id) as PackedScene


## How many item rows the inventory holds; 0 without one.
func held_count() -> int:
	if not is_instance_valid(_inventory):
		return 0
	var held: Variant = _inventory.get("held")
	return (held as Dictionary).size() if held is Dictionary else 0


## The item id the inventory holds as a case; empty when it holds none.
func holding_case() -> String:
	if not is_instance_valid(_inventory):
		return ""
	var id: Variant = _inventory.get("holding_case")
	return str(id) if id != null else ""


## The inventory's quick-slot bar; null without one.
func hotbar() -> Node:
	if not is_instance_valid(_inventory):
		return null
	var bar: Variant = _inventory.get("hotbar")
	if bar is Node and is_instance_valid(bar):
		return bar
	return null


## Whether a quick-slot bar is on screen: its HUD layer when it has one, else the bar itself.
func hotbar_visible(bar: Node) -> bool:
	if not is_instance_valid(bar):
		return false
	var layer := hotbar_layer(bar)
	if layer != null:
		return layer.visible
	return bar.get("visible") == true


## Show or hide a quick-slot bar. The wrist hotbar's own public switch drives its HUD layer; a
## bar without one (the VR strip) keeps the node's visibility as its only switch.
func set_hotbar_visible(bar: Node, visible: bool) -> void:
	if not is_instance_valid(bar):
		return
	if hotbar_layer(bar) != null and bar.has_method("set_hud_visible"):
		bar.call("set_hud_visible", visible)
	elif bar.get("visible") != null:
		bar.set("visible", visible)


## The canvas layer a quick-slot bar draws on; null without one. The base hotbar exposes no public
## getter for the layer, so this read stays the view's own adapter for saved visibility.
func hotbar_layer(bar: Node) -> CanvasLayer:
	if not is_instance_valid(bar):
		return null
	var layer: Variant = bar.get("_hud")
	if layer is CanvasLayer and is_instance_valid(layer):
		return layer
	return null


## Show or hide a quick-slot bar's own HUD layer.
func set_hotbar_layer_visible(bar: Node, visible: bool) -> void:
	set_hotbar_visible(bar, visible)


## Re-place the inventory's quick slots after its HUD flag changes. The base inventory has no
## public HUD refresh, so this call stays the view's adapter for its own placement pass.
func place_hotbar() -> void:
	if is_instance_valid(_inventory) and _inventory.has_method("_place_hotbar"):
		_inventory.call("_place_hotbar")


## Whether the quick-slot card is currently hidden.
func hud_hidden() -> bool:
	if not is_instance_valid(_inventory):
		return false
	return _inventory.get("hud_hidden") == true


## Hide or restore the inventory's quick-slot card.
func set_hud_hidden(hidden: bool) -> void:
	if is_instance_valid(_inventory) and _inventory.get("hud_hidden") != null:
		_inventory.set("hud_hidden", hidden)
