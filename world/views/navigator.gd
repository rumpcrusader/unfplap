extends RefCounted
## One pony's navigator leases, travel and facing, bound to her node or to the navigator itself.
## A travel lease belongs to the caller that claimed it: this view carries that owner's reads and
## writes and never claims, reassigns or releases a lease on its own.

var _pony: Node


func _init(pony: Node) -> void:
	_pony = pony


func _bound() -> Node:
	return _pony


## The navigator child this view speaks for; a view bound to the navigator itself speaks for it.
func _nav() -> Node:
	if not is_instance_valid(_pony):
		return null
	var found: Node = _pony.get_node_or_null("Navigator")
	if found != null:
		return found
	return _pony if _is_navigator(_pony) else null


## Whether a node is the base-game navigator rather than a pony body that owns one.
static func _is_navigator(node: Node) -> bool:
	return is_instance_valid(node) and "command_owner" in node


## The navigator node the lease reads and writes; null on a body without one.
func node() -> Node:
	return _nav()


## True while she has a navigator, or while this view is bound to one.
func present() -> bool:
	return _nav() != null


## The lease holder's name; empty when the navigator is free.
func owner() -> String:
	var nav := _nav()
	if not is_instance_valid(nav):
		return ""
	return str(nav.get("command_owner"))


func reserved() -> String:
	var nav := _nav()
	if not is_instance_valid(nav):
		return ""
	return str(nav.get("reserved_by"))


func wander() -> bool:
	var nav := _nav()
	if not is_instance_valid(nav):
		return false
	return nav.get("wander_enabled") == true


## True while she is walking to a target.
func has_target() -> bool:
	var nav := _nav()
	return is_instance_valid(nav) and nav.get("_has_target") == true


func stay() -> void:
	var nav := _nav()
	if is_instance_valid(nav) and nav.has_method("stay"):
		nav.call("stay")


func set_owner(value: String) -> void:
	var nav := _nav()
	if is_instance_valid(nav):
		nav.set("command_owner", value)


func set_reserved(value: String) -> void:
	var nav := _nav()
	if is_instance_valid(nav):
		nav.set("reserved_by", value)


func set_wander(enabled: bool) -> void:
	var nav := _nav()
	if is_instance_valid(nav):
		nav.set("wander_enabled", enabled)


## The speed override; NAN when the navigator has none.
func speed_limit() -> float:
	var nav := _nav()
	if not is_instance_valid(nav):
		return NAN
	var value: Variant = nav.get("command_speed_limit")
	return float(value) if value != null else NAN


## The pace override; NAN when the navigator has none.
func pace_target() -> float:
	var nav := _nav()
	if not is_instance_valid(nav):
		return NAN
	var value: Variant = nav.get("command_pace_target")
	return float(value) if value != null else NAN


func set_speed_limit(value: float) -> void:
	var nav := _nav()
	if is_instance_valid(nav):
		nav.set("command_speed_limit", value)


func set_pace_target(value: float) -> void:
	var nav := _nav()
	if is_instance_valid(nav):
		nav.set("command_pace_target", value)


## The navigator's own reachable point near `point`; `Vector3.INF` when it cannot answer.
func support(point: Vector3) -> Vector3:
	var nav := _nav()
	if not is_instance_valid(nav) or not nav.has_method("command_support"):
		return Vector3.INF
	var goal: Variant = nav.call("command_support", point)
	if goal is Vector3:
		return goal
	return Vector3.INF


## Walk her to `point`; false when she has no navigator or it refuses the goal.
func walk_to(point: Vector3, gait: String) -> bool:
	var nav := _nav()
	if not is_instance_valid(nav) or not nav.has_method("command_destination"):
		return false
	return bool(nav.call("command_destination", point, gait))


## Clear a travel lease's carried body.
func clear_travel(travel: Node) -> void:
	if is_instance_valid(travel) and travel.has_method("clear"):
		travel.call("clear", _pony)


## Keep `target` as her conversation aim; the hold keeps it across ticks.
func set_conversation_target(target: Node3D, hold: bool) -> void:
	if is_instance_valid(_pony) and _pony.has_method("set_conversation_target"):
		_pony.call("set_conversation_target", target, hold)


## Drop the navigator's conversation facing.
func clear_conversation_target() -> void:
	var nav := _nav()
	if is_instance_valid(nav) and nav.has_method("set_conversation_target"):
		nav.call("set_conversation_target", null, false)


## Turn her through the navigator's own face point.
func set_face_point(point: Vector3) -> void:
	var nav := _nav()
	if is_instance_valid(nav) and "face_point" in nav:
		nav.set("face_point", point)


## Turn her own locomotion facing; a body without the turn is left alone.
func set_facing(direction: Vector3) -> void:
	if is_instance_valid(_pony) and _pony.has_method("face_direction"):
		_pony.call("face_direction", direction)


## Drop both stale navigator writes that would face her away.
func clear_facing() -> void:
	var nav := _nav()
	if nav == null:
		return
	if "face_point" in nav:
		nav.set("face_point", Vector3.INF)
	if nav.has_method("set_conversation_target"):
		nav.call("set_conversation_target", null, false)
