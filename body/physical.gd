extends RefCounted
## A passive sub-view of the current body's physical parts. It holds a weak parent reference, reads
## the owning handle's node at use and keeps one typed view per raw child; it never caches the body
## node, so it follows a retarget without a rebind.

const BodyFlank := preload("flank.gd")

var _owner_ref: WeakRef = null
## One typed view per raw child, rebuilt when the present body's child changes so a retarget never
## answers through the old patch or touch body.
var _flank_view: BodyFlank = null
var _touch_view: BodyFlank = null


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


## The body's flank-contact control, or null when absent. The view is the body's own typed read of
## the raw patch; a missing patch answers null instead of a view.
func flank() -> BodyFlank:
	var raw := flank_node()
	if raw == null:
		_drop_flank()
		return null
	if _flank_view == null or _flank_view.node() != raw:
		_drop_flank()
		_flank_view = BodyFlank.new(raw)
	return _flank_view


## Give a replaced view's radius override back before dropping it. The old body may still be alive
## after a retarget, and its materials are the only place the override exists.
func _drop_flank() -> void:
	if _flank_view == null:
		return
	_flank_view.clear_jiggle_radius()
	_flank_view = null


## The raw FlankTouch node for the hands that write its surface; null when absent.
func flank_node() -> Node:
	var body := _node()
	if body == null:
		return null
	return body.get_node_or_null("FlankTouch")


## The game's touch-body controller on the current node; null when absent.
func touch_body() -> Node:
	return _property("touch_body")


## True while the game's touch body reports a real hand petting her.
func petting() -> bool:
	var body := touch_body()
	return body != null and bool(body.get("petting"))


## The typed touch-body view; null when absent. The hands use this for touch_nearest,
## so they never need a world view on a raw node. Guard touch_body() first.
func touch() -> BodyFlank:
	var raw := touch_body()
	if raw == null:
		_touch_view = null
		return null
	if _touch_view == null or _touch_view.node() != raw:
		_touch_view = BodyFlank.new(raw)
	return _touch_view


## The body's excitement node, or null when absent.
func excitement() -> Node:
	return _property("excitement")


## The excitement Beat timer on the current body, or null when it has none.
func excitement_beat() -> Timer:
	var excitement_node := excitement()
	if excitement_node == null:
		return null
	return excitement_node.get_node_or_null("Beat") as Timer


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
	var child := body.get_node_or_null("CuddleSession")
	if child != null:
		return child
	if not body.has_meta("cuddle_session"):
		return null
	var session: Variant = body.get_meta("cuddle_session")
	return session as Node if session is Node and is_instance_valid(session) else null


## True while the game marks the cuddle active on the current body, or the live cuddle session
## reports itself enabled or still blending in or out.
func cuddle_active() -> bool:
	var body := _node()
	if body == null:
		return false
	if body.has_meta("cuddle_active"):
		return true
	var session := cuddle_session()
	if session == null:
		return false
	if bool(session.get("enabled")):
		return true
	var blend: Variant = session.get("blend")
	return blend != null and float(blend) > 0.01


## Clear the cuddle marker on the current body; the Hold owns the session end.
func clear_cuddle() -> void:
	var body := _node()
	if body != null and body.has_meta("cuddle_active"):
		body.remove_meta("cuddle_active")
