extends RefCounted
## Scope: world
## The bound world and player, the shared scene rules and the typed views around them.

const HOUSE := preload("res://world/buildings/house_interior.gd")
const AWARENESS := preload("res://world/ai/pony_awareness.gd")
const MATTRESS := preload("res://world/life/couch/mattress.gd")
const HYBRID_DOCK := preload("res://world/characters/hybrid_mare/hybrid_dock.gd")
const NAVIGATOR_VIEW := preload("res://mods/unfplap/world/views/navigator.gd")
const BED_VIEW := preload("res://mods/unfplap/world/views/bed.gd")
const DIRECTOR_VIEW := preload("res://mods/unfplap/world/views/director.gd")
const STORY_VIEW := preload("res://mods/unfplap/world/views/story.gd")
const INVENTORY_VIEW := preload("res://mods/unfplap/world/views/inventory.gd")
const MENU_VIEW := preload("res://mods/unfplap/world/views/menu.gd")
const RELATIONSHIP_VIEW := preload("res://mods/unfplap/world/views/relationship.gd")
const MODS_VIEW := preload("res://mods/unfplap/world/views/mods.gd")
const AFFECTION_VIEW := preload("res://mods/unfplap/world/views/affection.gd")
const PRIVACY_RULES := preload("res://mods/unfplap/world/privacy_rules.gd")
const INTERACTOR_PATH := "res://player/interactor.gd"

## One pony's navigator leases, travel and facing, bound to her node.
class Navigator extends NAVIGATOR_VIEW:
	func _init(n: Node) -> void:
		super(n)

## A bed, its couch/rest, one of its seats or the seating system: the rest family's rows, bound.
class Bed extends BED_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The scene's conversation director with the world context it belongs to: the routing, the voice,
## the impressions and the authored-line host, plus the subsystem and audio nodes its members take.
class Director extends DIRECTOR_VIEW:
	func _init(n: Node, world: Node) -> void:
		super(n, world)

## The world context's story journal, its line store and its recent events, bound by the facade.
class Story extends STORY_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The bound inventory node's briefcase store, world drops, shop item scene and quick-slot HUD.
class Inventory extends INVENTORY_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The bound world root's named panels, HUD toast line and stock UI cue.
class Menu extends MENU_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The scene's relationship runtime and bond store, bound by the facade; the pony-keyed members
## still take her node because the store she carries is not the receiver.
class Relationship extends RELATIONSHIP_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The game's mods registry, bound to its autoload host: one mod's live state, its rows and folder.
class ModRegistry extends MODS_VIEW:
	func _init(n: Node) -> void:
		super(n)

## The scene's kisser, plus the affection, cuddle and carry writes the act makes; each write takes
## its own node because it is not the kisser.
class Affection extends AFFECTION_VIEW:
	func _init(n: Node) -> void:
		super(n)

## One cached world-context bond row: whether the cache holds her, and its love level.
class BondLevel:
	var found := false
	var love := -1


## The live world root; null outside a world. Only the binds write it.
static var _game: Node = null
## Anon's body; null before the player rig arrives and after a world close.
static var _player: Node3D = null
## Handles resolved once for the current world and player.
static var _interactor: Node = null
static var _desktop: Node = null
static var _camera_cache: Camera3D = null
static var _camera_cache_at := 0.0
## One view per bound node, dropped by every bind so no old body survives.
static var _navigators: Dictionary = {}
static var _beds: Dictionary = {}
static var _directors: Dictionary = {}
static var _stories: Dictionary = {}
static var _inventory_view: Inventory = null
static var _menu_view: Menu = null
static var _relationship_view: Relationship = null
static var _mods_view: ModRegistry = null
static var _affection_view: Affection = null


## The world entered. The resolved handles belong to the old one.
static func bind_world(host: Node) -> void:
	_game = host
	_clear_handles()


## The player rig arrived.
static func bind_player(body: Node3D) -> void:
	_player = body
	_clear_handles()


## The world closed: every read falls back to the unbound answers.
static func unbind() -> void:
	_game = null
	_player = null
	_clear_handles()


## True while both bound handles are live and in the scene tree; false outside a world, in the
## tree-exiting gap before the unbind, and after a close.
static func ready() -> bool:
	return is_instance_valid(_game) and _game.is_inside_tree() \
		and is_instance_valid(_player) and _player.is_inside_tree()


static func _clear_handles() -> void:
	_interactor = null
	_desktop = null
	_camera_cache = null
	_camera_cache_at = 0.0
	_navigators.clear()
	_beds.clear()
	_directors.clear()
	_stories.clear()
	_inventory_view = null
	_menu_view = null
	_relationship_view = null
	_mods_view = null
	_affection_view = null


static func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func _root_viewport() -> Viewport:
	var tree := _tree()
	return tree.root if tree != null else null


## Anon's view camera: his own handle, else the game's found camera (cached for a second), else the
## active 3D camera. Every scan and frame reads it, so the lookup is cached.
static func camera() -> Camera3D:
	if not is_instance_valid(_player):
		return null
	var direct := _player_camera()
	if direct != null:
		return direct
	var now := Time.get_ticks_msec() * 0.001
	if is_instance_valid(_camera_cache) and now - _camera_cache_at < 1.0:
		return _camera_cache
	var found := _find_camera() if is_instance_valid(_game) else null
	if found != null:
		_camera_cache = found
		_camera_cache_at = now
		return found
	var viewport := _root_viewport()
	var current: Camera3D = viewport.get_camera_3d() if viewport != null else null
	_camera_cache = current
	_camera_cache_at = now
	return current


## The rig's reach node, cached per body.
static func interactor() -> Node:
	if is_instance_valid(_interactor):
		return _interactor
	if not is_instance_valid(_player):
		return null
	for node: Node in _player.find_children("*", "", true, false):
		var script: Variant = node.get_script()
		if script != null and str(script.resource_path) == INTERACTOR_PATH:
			_interactor = node
			return node
	return null


static func desktop() -> Node:
	if is_instance_valid(_desktop):
		return _desktop
	var tree := _tree()
	_desktop = tree.get_first_node_in_group("desktop_interactions") if tree != null else null
	return _desktop


## The rig body the game shows: the AnonPony avatar, else the rig's Body child, else the rig.
static func player_body() -> Node3D:
	if not is_instance_valid(_player):
		return null
	var avatar := _player_avatar()
	if avatar != null:
		return avatar
	var body := _player_body_node()
	if body != null:
		return body
	return _player


## The game's desktop presentation node, or null.
static func presentation() -> Node:
	if not is_instance_valid(_game):
		return null
	return _desktop_presentation()


## The game's player property, read defensively so a rename returns null.
## The entry uses this when the rig arrives before `bind_player()`.
static func game_player() -> Node3D:
	if not is_instance_valid(_game):
		return null
	return _game_player()


## The bound rig itself, not the body the game shows for him.
static func player_rig() -> Node3D:
	return _player


## The bound world root, for the body-swap reparent; null outside a world.
static func world_root() -> Node:
	return _game if is_instance_valid(_game) else null


## The scene privacy predicate for a target. `cuddle` selects the stricter rule. The target is
## excluded from the other-mare checks; an unreadable scene reads public.
static func is_private(target: Node, cuddle := false) -> bool:
	var node: Node3D = player_rig()
	if not is_instance_valid(node):
		return false
	var house := house_at(node.global_position)
	var indoors := house != null
	var house_alone := house != null
	var others_near := false
	for actor: Node3D in mares():
		if not is_instance_valid(actor) or actor == target:
			continue
		if house != null and house_at(actor.global_position) == house:
			house_alone = false
		if actor.global_position.distance_to(node.global_position) <= 30.0:
			others_near = true
	if cuddle:
		return PRIVACY_RULES.cuddle_private(indoors, house_alone, others_near)
	return PRIVACY_RULES.offer_private(house_alone, others_near)


## The mares as node handles, rebuilt on every read; scan cadence only.
static func mares() -> Array[Node3D]:
	if not is_instance_valid(_game):
		return []
	return _mares()


## One world point's house, resolved through the house group.
static func house_at(at: Vector3) -> Node3D:
	return _house_at(at)


## The region id the witness rows record for a point; empty outside every region.
static func place_at(at: Vector3) -> String:
	return _place_at(at)


## The house interior a node belongs to; null for any other node.
static func house_of(n: Node) -> Node3D:
	return _house_of(n)


## True when an idle scan may run: a live tree that is not paused, and a captured desktop cursor or
## a headset. The player and game handles are the scan's own guard.
static func can_interact() -> bool:
	var tree := _tree()
	if tree == null or tree.paused:
		return false
	if DisplayServer.get_name() != "headless" and not headset_view() \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	return true


## The bed or couch under a point, from the world's own support collision.
static func bed_under(point: Vector3, exclude: RID = RID()) -> Node3D:
	var world: World3D = null
	if is_instance_valid(_player):
		world = _player.get_world_3d()
	if world == null:
		var viewport := _root_viewport()
		world = viewport.world_3d if viewport != null else null
	if world == null:
		return null
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	if space == null:
		return null
	for lift: float in [0.6, 0.35, 0.15]:
		var from := point + Vector3.UP * lift
		var query := PhysicsRayQueryParameters3D.create(from, point + Vector3.DOWN * 2.5, 1)
		if exclude.is_valid():
			query.exclude = [exclude]
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var bed := _bed_of(hit.get("collider"))
		if bed != null:
			var real := real_bed(bed)
			if real != null:
				return real
	return null


## The real bed behind a physics hit; a `SharedTorsoSupport` is a temporary child of it.
## Returning the support instead would leave the act with a freed node.
static func real_bed(node: Node) -> Node3D:
	if not is_instance_valid(node):
		return null
	if node.has_meta("shared_rest_support"):
		var parent := node.get_parent() as Node3D
		if is_instance_valid(parent):
			return parent
	var walk: Node = node
	while walk != null:
		if walk is Node3D and walk.has_meta("mattress_top"):
			return walk as Node3D
		walk = walk.get_parent()
	if node is Node3D and node.has_meta("soft_support"):
		return node as Node3D
	return null


static func bed_for_cradle(pony: Node3D) -> Node3D:
	if not is_instance_valid(pony):
		return null
	var exclude: RID = (pony as CollisionObject3D).get_rid() if pony is CollisionObject3D else RID()
	var down: Node3D = bed_under(pony.global_position, exclude)
	if down != null:
		return down
	var view: Camera3D = camera()
	if view == null:
		return null
	var space: PhysicsDirectSpaceState3D = view.get_world_3d().direct_space_state
	if space == null:
		return null
	var from := view.global_position
	var to := from - view.global_basis.z * 3.2
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	if exclude.is_valid():
		query.exclude = [exclude]
	var hit: Dictionary = space.intersect_ray(query)
	if hit.is_empty():
		return null
	return real_bed(_bed_of(hit.get("collider")))


## Whether another mare (not the target) already lies on the mattress.
static func bed_occupied(bed: Node3D, target: Node) -> bool:
	if not is_instance_valid(bed):
		return false
	var top := float(bed.get_meta("mattress_top", 0.6))
	var at := bed.to_global(Vector3(0.0, top, 0.0))
	for node: Node3D in mares():
		if not is_instance_valid(node) or node == target:
			continue
		if not node.has_method("posture_status"):
			continue
		var status: Dictionary = node.posture_status()
		if str(status.get("requested", "")) != "lie_down":
			continue
		if absf(node.global_position.y - at.y) > 0.55:
			continue
		if Vector2(node.global_position.x - at.x, node.global_position.z - at.z).length() > 1.3:
			continue
		return true
	return false


## True while Anon is seated on the bed or couch.
static func player_beside_bed(bed: Node3D) -> bool:
	if not is_instance_valid(_player):
		return false
	var seat := _seat_of()
	if seat == null:
		return true
	if not is_instance_valid(bed):
		return true
	if seat is Node3D and (seat as Node3D).get_parent() == bed:
		return true
	if seat is Node3D and (seat as Node3D).has_meta("couch"):
		var couch: Variant = (seat as Node3D).get_meta("couch")
		if is_instance_valid(couch):
			var bed_node: Variant = couch.get("_bed") if couch.get("_bed") != null else couch.get("bed_node")
			if bed_node == bed:
				return true
			if is_instance_valid(bed_node) and (bed_node as Node3D).is_ancestor_of(seat):
				return true
	return false


## A bed the house creates on demand, not one a probe found.
static func ensure_bed(house: Node, kind: String = "") -> Node3D:
	return _ensure_bed(house as Node3D, kind)


## Release a managed bed or couch rest without standing her. Her seating entry goes first, then the
## couch guest, then the occupant list, because a seated entry whose owner no longer matches the
## navigator stands her on the next tick. True when there was nothing to release; false while she is
## asleep or mid-climb, mid-approach.
static func release_rest(pony: Node3D) -> bool:
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		return true
	var tree: SceneTree = pony.get_tree()
	if tree == null:
		return true
	if _in_sleep_rest(pony):
		return false
	var id := pony.get_instance_id()
	var seating: Node = tree.get_first_node_in_group("pony_seating")
	if _seating_has_entry(seating, id):
		var phase := _seating_phase(seating, id)
		if phase == "climbing" or phase == "approach":
			return false
		_seating_release_entry(seating, id)
	for node: Node in _couches(tree):
		if _couch_guest_is(node, pony):
			_couch_finish_guest(node)
			return true
	for node: Node in _couches(tree):
		if _couch_has_pony(node, id):
			_couch_release_pony(node, id)
			return true
	return true


## The shop's packed item scene; null when the shop has no such item.
static func shop_item(id: String) -> PackedScene:
	return inventory().item_scene(id)


## The shape ids the changelings note and the offline identity lookup walk; a copy, never the
## game's own map.
static func shape_ids() -> Array[String]:
	if not is_instance_valid(_game):
		return []
	return _shape_ids()


## Loads the catalogue's scene for one shape id; null when it has no entry.
static func shape_scene(id: String) -> PackedScene:
	if not is_instance_valid(_game):
		return null
	return _shape_scene(id)


## True while a menu or panel owns the mouse: the tree paused or a known panel open.
## "Mouse is visible" is deliberately excluded: a closed menu would leave input dead.
static func menu_panel_open() -> bool:
	var tree := _tree()
	if tree != null and tree.paused:
		return true
	if not is_instance_valid(_game):
		return false
	for key: String in ["save_menu", "settings_menu", "pause_menu"]:
		var panel := menu().panel(key)
		if is_instance_valid(panel) and bool(panel.get("opened")):
			return true
	var inventory := _inventory_node()
	if inventory == null:
		return false
	if _map_open(inventory):
		return true
	if _case_visible(inventory):
		return true
	if _customizer_opened(inventory):
		return true
	return _inspector_active(inventory)


## True when the player should not interact with the world right now. Adds the mouse state to
## menu_panel_open(): the base game leaves the cursor visible while a menu owns the mouse.
static func menu_open() -> bool:
	if menu_panel_open():
		return true
	return Input.mouse_mode != Input.MOUSE_MODE_CAPTURED


## Only a live world answers; the idle scans read it before queuing a line.
static func paused() -> bool:
	if not is_instance_valid(_game):
		return false
	var tree := _tree()
	return tree != null and tree.paused


## The eye is in a headset. There is no desktop cursor to capture, and the stock game leaves the
## mouse visible, so the "cursor is visible" gates must not read that as a menu owning the input.
static func headset_view() -> bool:
	if not is_instance_valid(_game):
		return false
	return _headset_view()


## The game's per-pony love level from the world context, with the cache's own -1 kept distinct
## from a row the cache does not hold.
static func bond_level(id: String) -> BondLevel:
	if not is_instance_valid(_game):
		return BondLevel.new()
	return _bond_level(id)


## The dock rump height for one body name and vertex height; NAN for an unknown body name.
static func dock_rump_z(body_name: String, y: float) -> float:
	return _dock_rump_z(body_name, y)


## A body's velocity; anything that is not a live Node3D is left alone.
static func set_velocity(body: Node, value: Vector3) -> void:
	_set_velocity(body as Node3D, value)


## The chat box refuses while the act holds the controls; open it past that lock.
static func open_chat() -> bool:
	if not is_instance_valid(_game) or not is_instance_valid(_player):
		return false
	return _open_chat()


## Her navigator lease surface, cached per bound node.
static func navigator(n: Node) -> Navigator:
	var live := is_instance_valid(n)
	var key := n.get_instance_id() if live else 0
	var found: Variant = _navigators.get(key)
	if found is Navigator and (not live or found._bound() == n):
		return found
	var view := Navigator.new(n if live else null)
	_navigators[key] = view
	return view


## A bed, its couch/rest, one of its seats or the seating system, cached per bound node.
static func bed(n: Node) -> Bed:
	var live := is_instance_valid(n)
	var key := n.get_instance_id() if live else 0
	var found: Variant = _beds.get(key)
	if found is Bed and (not live or found._bound() == n):
		return found
	var view := Bed.new(n if live else null)
	_beds[key] = view
	return view


## The scene's conversation director, cached per scene director. It belongs to the bound world, so
## the world context and the impressions it reads are that world's own.
static func director() -> Director:
	var node := _director_node()
	var live := is_instance_valid(node)
	var key := node.get_instance_id() if live else 0
	var found: Variant = _directors.get(key)
	if found is Director and (not live or found._bound() == node):
		return found
	var view := Director.new(node if live else null, _game if is_instance_valid(_game) else null)
	_directors[key] = view
	return view


## The world context's story journal, cached per bound context node.
static func story() -> Story:
	var context: Node = _world_context() if is_instance_valid(_game) else null
	var live := is_instance_valid(context)
	var key := context.get_instance_id() if live else 0
	var found: Variant = _stories.get(key)
	if found is Story and (not live or found._bound() == context):
		return found
	var view := Story.new(context if live else null)
	_stories[key] = view
	return view


## The inventory node's briefcase and quick-slot HUD, resolved from the bound world and cached.
static func inventory() -> Inventory:
	var node: Node = _inventory_node() if is_instance_valid(_game) else null
	var live := is_instance_valid(node)
	if _inventory_view is Inventory and (not live or _inventory_view._bound() == node):
		return _inventory_view
	_inventory_view = Inventory.new(node if live else null)
	return _inventory_view


## The bound world root's menu and toast surface, cached for that root.
static func menu() -> Menu:
	var live := is_instance_valid(_game)
	if _menu_view is Menu and (not live or _menu_view._bound() == _game):
		return _menu_view
	_menu_view = Menu.new(_game if live else null)
	return _menu_view


## The scene's relationship runtime, resolved from the bound world and cached for it.
static func relationship() -> Relationship:
	var node: Node = _relationship_runtime() if is_instance_valid(_game) else null
	var live := is_instance_valid(node)
	if _relationship_view is Relationship and (not live or _relationship_view._bound() == node):
		return _relationship_view
	_relationship_view = Relationship.new(node if live else null)
	return _relationship_view


## The game's mods registry, cached for its autoload host; one registry serves every world.
static func mods() -> ModRegistry:
	var node := _mods_host()
	var live := is_instance_valid(node)
	if _mods_view is ModRegistry and (not live or _mods_view._bound() == node):
		return _mods_view
	_mods_view = ModRegistry.new(node if live else null)
	return _mods_view


## The scene's stock kisser, resolved from the bound world and cached for it.
static func affection() -> Affection:
	var node: Node = _kisser_of() if is_instance_valid(_game) else null
	var live := is_instance_valid(node)
	if _affection_view is Affection and (not live or _affection_view._bound() == node):
		return _affection_view
	_affection_view = Affection.new(node if live else null)
	return _affection_view


## The rig's own camera; null without one.
static func _player_camera() -> Camera3D:
	if not is_instance_valid(_player):
		return null
	var view: Variant = _player.get("camera")
	if view is Camera3D and is_instance_valid(view):
		return view
	return null


## The scene's own camera search, read only while the scene still exposes it.
static func _find_camera() -> Camera3D:
	if not is_instance_valid(_game) or not is_instance_valid(_player):
		return null
	if not _game.has_method("_find_camera"):
		return null
	var found: Variant = _game.call("_find_camera", _player)
	if found is Camera3D and is_instance_valid(found):
		return found
	return null


## The AnonPony avatar the form driver shows; null for a rig without one.
static func _player_avatar() -> Node3D:
	if not is_instance_valid(_player):
		return null
	var form: Variant = _player.get("form_driver")
	if form == null or not is_instance_valid(form):
		return null
	var avatar: Variant = form.get("avatar")
	if avatar is Node3D and is_instance_valid(avatar):
		return avatar
	return null


## The rig's Body child, wherever it sits; null without one.
static func _player_body_node() -> Node3D:
	if not is_instance_valid(_player):
		return null
	var body: Variant = _player.find_child("Body", true, false)
	if body is Node3D and is_instance_valid(body):
		return body
	return null


## The game's desktop presentation node; null when absent.
static func _desktop_presentation() -> Node:
	if not is_instance_valid(_game):
		return null
	var node: Variant = _game.get("desktop_presentation")
	if node is Node and is_instance_valid(node):
		return node
	return null


## The game's player property; null when absent or not a body.
static func _game_player() -> Node3D:
	if not is_instance_valid(_game):
		return null
	var body: Variant = _game.get("player")
	if body is Node3D and is_instance_valid(body):
		return body
	return null


## A typed copy of the live mare list; rebuilds on every call, so scan only.
static func _mares() -> Array[Node3D]:
	var copy: Array[Node3D] = []
	if not is_instance_valid(_game):
		return copy
	var list: Variant = _game.get("mares")
	if not list is Array:
		return copy
	for node: Variant in list:
		if node is Node3D and is_instance_valid(node):
			copy.append(node)
	return copy


## The house group's own point lookup; a missing tree or an outdoor point is null.
static func _house_at(at: Vector3) -> Node3D:
	var tree := _tree()
	if tree == null:
		return null
	return HOUSE.at(tree, at)


## The place directory's own region id for a point; empty outside every region.
static func _place_at(at: Vector3) -> String:
	return str(AWARENESS.place_at(at).get("id", ""))


## A house interior the way the game groups it; null for any other node.
static func _house_of(node: Node) -> Node3D:
	if not is_instance_valid(node):
		return null
	return node as HOUSE


## The bed a physics hit belongs to; off a bed it answers null.
static func _bed_of(collider: Object) -> Node3D:
	var bed: Variant = MATTRESS.bed_of(collider)
	if bed is Node3D and is_instance_valid(bed):
		return bed
	return null


## The seat Anon's rig is held on; null when he stands.
static func _seat_of() -> Node:
	if not is_instance_valid(_player):
		return null
	var seat: Variant = _player.get("seat")
	if seat is Node and is_instance_valid(seat):
		return seat
	return null


## A house's guest or unnamed bed through its own builder; null when it cannot answer.
static func _ensure_bed(house: Node3D, kind: String) -> Node3D:
	if not is_instance_valid(house) or not house.has_method("ensure_bed"):
		return null
	var bed: Variant = house.call("ensure_bed", kind)
	return bed as Node3D if bed is Node3D and is_instance_valid(bed) else null


## Whether she is asleep somewhere a rest release must not disturb.
static func _in_sleep_rest(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return true
	if pony.get("sleeping") == true:
		return true
	var rest: Node = pony.get_node_or_null("CradleRest")
	return rest != null and rest.get("asleep") == true


## Whether the seating system holds a seating entry for this pony id.
static func _seating_has_entry(seating: Node, id: int) -> bool:
	if not is_instance_valid(seating):
		return false
	var users: Variant = seating.get("_users")
	return users is Dictionary and (users as Dictionary).has(id)


## The seating system's phase for this pony; empty when it has no entry.
static func _seating_phase(seating: Node, id: int) -> String:
	if not is_instance_valid(seating):
		return ""
	var users: Variant = seating.get("_users")
	if not users is Dictionary:
		return ""
	var entry: Variant = (users as Dictionary).get(id)
	if not entry is Dictionary:
		return ""
	return str((entry as Dictionary).get("phase", ""))


## Release this pony's seating entry; nothing happens without one.
static func _seating_release_entry(seating: Node, id: int) -> void:
	if not is_instance_valid(seating) or not seating.has_method("_release"):
		return
	var users: Variant = seating.get("_users")
	if not users is Dictionary:
		return
	var entry: Variant = (users as Dictionary).get(id)
	if entry is Dictionary:
		seating.call("_release", entry)


## The couch rest nodes a live tree holds, as a typed copy.
static func _couches(tree: SceneTree) -> Array[Node]:
	var out: Array[Node] = []
	if tree == null:
		return out
	for node: Node in tree.get_nodes_in_group("couches"):
		if is_instance_valid(node):
			out.append(node)
	return out


## Whether this couch's guest row is this pony, by the row's own actor.
static func _couch_guest_is(couch: Node, pony: Node3D) -> bool:
	if not is_instance_valid(couch) or not is_instance_valid(pony):
		return false
	var guest: Variant = couch.get("_guest")
	if not guest is Dictionary or (guest as Dictionary).is_empty():
		return false
	return (guest as Dictionary).get("actor") == pony


## Whether this couch's occupant list holds this pony id.
static func _couch_has_pony(couch: Node, id: int) -> bool:
	if not is_instance_valid(couch):
		return false
	var ponies: Variant = couch.get("_ponies")
	return ponies is Dictionary and (ponies as Dictionary).has(id)


## End a couch's guest stay; a rest without the private op is left alone.
static func _couch_finish_guest(node: Node3D) -> void:
	if is_instance_valid(node) and node.has_method("_finish_guest"):
		node.call("_finish_guest")


## Release a pony from a couch's occupant list.
static func _couch_release_pony(node: Node3D, id: int) -> void:
	if is_instance_valid(node) and node.has_method("_release_pony"):
		node.call("_release_pony", id, false)


## Only catalogue entries with a non-empty scene path are kept.
static func _shape_ids() -> Array[String]:
	var ids: Array[String] = []
	if not is_instance_valid(_game):
		return ids
	var population: Variant = _game.get("population")
	if not population is Node or not is_instance_valid(population):
		return ids
	var available: Variant = (population as Node).get("available")
	if not available is Dictionary:
		return ids
	for raw: Variant in (available as Dictionary).keys():
		var id := str(raw).strip_edges()
		if not id.is_empty() and not str((available as Dictionary).get(raw, "")).is_empty():
			ids.append(id)
	return ids


## Loads the catalogue entry's scene; null when there is no entry.
static func _shape_scene(id: String) -> PackedScene:
	if not is_instance_valid(_game) or id.is_empty():
		return null
	var population: Variant = _game.get("population")
	if not population is Node or not is_instance_valid(population):
		return null
	var available: Variant = (population as Node).get("available")
	if not available is Dictionary:
		return null
	var path := str((available as Dictionary).get(id, ""))
	return load(path) as PackedScene if not path.is_empty() else null


## The game's inventory node; null when the scene has none.
static func _inventory_node() -> Node:
	if not is_instance_valid(_game):
		return null
	var node: Variant = _game.get("inventory")
	if node is Node and is_instance_valid(node):
		return node
	return null


## Whether the inventory has its map open; its own private test when it has one.
static func _map_open(inventory: Node) -> bool:
	if not is_instance_valid(inventory) or not inventory.has_method("_map_open"):
		return false
	return bool(inventory.call("_map_open"))


## Whether the inventory's briefcase is on screen.
static func _case_visible(inventory: Node) -> bool:
	if not is_instance_valid(inventory):
		return false
	var briefcase: Variant = inventory.get("case")
	if not briefcase is Node or not is_instance_valid(briefcase):
		return false
	return briefcase.get("visible") == true


## Whether the inventory's customizer panel is open.
static func _customizer_opened(inventory: Node) -> bool:
	if not is_instance_valid(inventory):
		return false
	var customizer: Variant = inventory.get("customizer")
	if not customizer is Node or not is_instance_valid(customizer):
		return false
	return customizer.get("opened") == true


## Whether the inventory's inspector panel is active.
static func _inspector_active(inventory: Node) -> bool:
	if not is_instance_valid(inventory):
		return false
	var inspector: Variant = inventory.get("inspector")
	if not inspector is Node or not is_instance_valid(inspector):
		return false
	return inspector.get("active") == true


## The eye is in a headset; absent reads as false.
static func _headset_view() -> bool:
	if not is_instance_valid(_game):
		return false
	return _game.get("headset_view") == true


## Her cached bond row in the world context; an absent row reads unfound.
static func _bond_level(id: String) -> BondLevel:
	var out := BondLevel.new()
	var context := _world_context()
	if not is_instance_valid(context) or id.is_empty():
		return out
	var state: Variant = context.get("state")
	if not state is Dictionary:
		return out
	var levels: Variant = (state as Dictionary).get("bond_levels")
	if not levels is Dictionary:
		return out
	var cached: Variant = (levels as Dictionary).get(id)
	if cached is Dictionary:
		out.found = true
		out.love = int((cached as Dictionary).get("love", -1))
	return out


## The game's rump surface height for a body name; NAN for a name the table does not know.
static func _dock_rump_z(body_name: String, y: float) -> float:
	if not HYBRID_DOCK.RUMP_Z.has(body_name):
		return NAN
	return HYBRID_DOCK.rump_z(body_name, y)


## Set a body's velocity; a body without the member is left alone.
static func _set_velocity(body: Node3D, velocity: Vector3) -> void:
	if is_instance_valid(body):
		body.set("velocity", velocity)


## The world's chat box; null when the scene has none.
static func _chat_box() -> Node:
	if not is_instance_valid(_game):
		return null
	return _game.get_node_or_null("ChatBox") as Node


## Open the chat box with a held control released, then hand the held value back.
static func _open_chat() -> bool:
	var chat := _chat_box()
	if not is_instance_valid(chat) or not is_instance_valid(_player):
		return false
	if not chat.has_method("_open"):
		return false
	var held: Variant = _player.get("controls_locked")
	_player.set("controls_locked", false)
	var opened := bool(chat.call("_open"))
	_player.set("controls_locked", held)
	if opened:
		chat.set("_lock_owned", false)
	return opened


## The scene's world-context node; null when the scene has none.
static func _world_context() -> Node:
	if not is_instance_valid(_game):
		return null
	var context: Variant = _game.get("world_context")
	if context is Node and is_instance_valid(context):
		return context
	return null


## The scene's relationship runtime; null when the scene has none.
static func _relationship_runtime() -> Node:
	if not is_instance_valid(_game):
		return null
	var runtime: Variant = _game.get("relationship_runtime")
	if runtime is Node and is_instance_valid(runtime):
		return runtime
	return null


## The game's pony kisser; null when the scene has none.
static func _kisser_of() -> Node:
	if not is_instance_valid(_game):
		return null
	var kisser: Variant = _game.get("kisser")
	if kisser is Node and is_instance_valid(kisser):
		return kisser
	return null


## The mods autoload is the registry the game installs at the root, so the facade resolves it.
static func _mods_host() -> Node:
	var tree := _tree()
	return tree.root.get_node_or_null("Mods") if tree != null else null


## The scene's director is a group node, so the facade resolves it here rather than each caller.
static func _director_node() -> Node:
	var tree := _tree()
	return tree.get_first_node_in_group("conversation_director") if tree != null else null
