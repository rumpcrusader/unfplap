extends RefCounted
## The body's typed view of the stock flank patch and touch body. `BodyPhysical` owns it and reads
## the raw node at use, so the reaction part asks her body for the jiggle, the coat fold and the
## hull query instead of caching a game node itself. It reads the stock scripts as their own types;
## another script's patch, touch body or surface answers as absent.

const GameFlank := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")
const GameTouch := preload("res://world/characters/hybrid_mare/pony_touch_body.gd")
const GameSurface := preload("res://world/characters/hybrid_mare/flank_surface.gd")

var _node: Node


func _init(node: Node) -> void:
	_node = node


## The raw patch or touch body this view reads; null once it was freed.
func node() -> Node:
	return _node if is_instance_valid(_node) else null


## Re-sync one of her touch body's rigs after the act moved the hulls.
func sync(rig: int) -> void:
	var touch := _touch()
	if touch != null:
		touch._unprofiled_sync(rig, true)


## Skin the patch on `surface` to the act skeleton before its faces are read.
func update_surface(surface: GameSurface, skeleton: Skeleton3D, frame: Transform3D) -> void:
	if surface != null:
		surface.update_pose(skeleton, frame)


## The flank patch's contact query at a local point; empty when it has no query.
func surface_contact(surface: GameSurface, point: Vector3, palm: Vector3,
		reach: float) -> Dictionary:
	return surface.contact(point, point, palm, reach) if surface != null else {}


## The touch body's nearest hull at a world point; empty when it keeps no query.
func touch_nearest(point: Vector3) -> Dictionary:
	var touch := _touch()
	return touch.nearest(point) if touch != null else {}


## The touch body's own hull entry table, for a query that filters by region; empty without one.
## It is the body's live table: read it while filtering, never write it.
func touch_entries() -> Array:
	var touch := _touch()
	return touch._entries if touch != null else []


func impact(index: int, at: Vector3, strength: float) -> void:
	var flank := _flank()
	if flank != null:
		flank.impact(index, at, strength)


func wake_tick() -> void:
	var flank := _flank()
	if flank != null:
		flank.wake_tick()


func start_jiggle(index: int, strength: float) -> bool:
	var flank := _flank()
	if flank == null:
		return false
	flank._start_jiggle(index, strength)
	return true


func process(delta: float) -> void:
	var flank := _flank()
	if flank != null:
		flank._process(delta)


func jiggle_amount() -> float:
	var flank := _flank()
	return flank._jiggle_amount if flank != null else NAN


func set_jiggle_amount(amount: float) -> void:
	var flank := _flank()
	if flank != null:
		flank._jiggle_amount = amount


## The stock rump blush texture; null until the game has built it.
func rump_blush_texture() -> Texture2D:
	return GameFlank.texture


## The raw node as the stock patch, or null for another script or an absent node.
func _flank() -> GameFlank:
	return _node as GameFlank if is_instance_valid(_node) else null


## The raw node as the stock touch body, or null for another script or an absent node.
func _touch() -> GameTouch:
	return _node as GameTouch if is_instance_valid(_node) else null
