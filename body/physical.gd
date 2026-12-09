extends RefCounted
## A passive sub-view of the current body's physical parts. It holds a weak parent reference, reads
## the owning handle's node at use and never caches one, so it follows a retarget without a rebind.

const World := preload("../world/api.gd")

var _owner_ref: WeakRef = null


## `body` is the owning Body/PlayerBody; stored weakly so the pair can collect.
func _init(body: RefCounted) -> void:
	_owner_ref = weakref(body)


## The owning handle, or null once it was collected. The public members stay typed; this internal
## read is the only Variant the view keeps.
func _owner() -> Variant:
	return _owner_ref.get_ref() if _owner_ref != null else null


## The current body node, or null when the handle is gone or unbound.
func _node() -> Node3D:
	var body: Variant = _owner()
	if body == null:
		return null
	return body.node() as Node3D


## One member node read off the current body, or null when it is absent or not a node.
func _property(key: String) -> Node:
	var body := _node()
	if body == null:
		return null
	var value: Variant = body.get(key)
	return value as Node


## The body's flank-contact control, or null when absent. Return null when the raw
## FlankTouch is invalid; World.flank() alone always returns a view.
func flank() -> World.Flank:
	var raw := flank_node()
	if raw == null:
		return null
	return World.flank(raw)


## The raw FlankTouch node for the hands that write its surface; null when absent.
func flank_node() -> Node:
	var body := _node()
	if body == null:
		return null
	return body.get_node_or_null("FlankTouch")


## The game's touch-body controller on the current node; null when absent.
func touch_body() -> Node:
	return _property("touch_body")


## The smack sound the flank patch carries, or null when it has none.
func flank_sound() -> AudioStreamPlayer3D:
	var raw := flank_node()
	if raw == null:
		return null
	var value: Variant = raw.get("sound")
	if not value is AudioStreamPlayer3D:
		value = raw.get_node_or_null("sound")
	return value as AudioStreamPlayer3D if value is AudioStreamPlayer3D else null


## The typed touch-body view; null when absent. The hands use this for touch_nearest,
## so they never need World.flank on a raw node. Guard touch_body() first.
func touch() -> World.Flank:
	var raw := touch_body()
	if raw == null:
		return null
	return World.flank(raw)


## The body's excitement node for the hold/kiss/wing parts; null when absent.
func excitement() -> Node:
	return _property("excitement")


## The body's secondary gaze object for the camera; null when absent.
func secondary() -> Object:
	var body := _node()
	if body == null:
		return null
	var value: Variant = body.get("secondary")
	return value as Object


## The game's cuddle session child, or null.
func cuddle_session() -> Node:
	var body := _node()
	if body == null:
		return null
	return body.get_node_or_null("CuddleSession")


## True while the game marks the cuddle active on the current body.
func cuddle_active() -> bool:
	var body := _node()
	return body != null and body.has_meta("cuddle_active")


## Clear the cuddle marker on the current body; the Hold owns the session end.
func clear_cuddle() -> void:
	var body := _node()
	if body != null and body.has_meta("cuddle_active"):
		body.remove_meta("cuddle_active")
