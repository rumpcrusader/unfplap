extends RefCounted
## The Anatomy Placement debug editor: the placement actions and the text report. The facade hands
## in the anatomy port and the service instance, so this module never preloads the facade.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const PLACEMENT := preload("res://mods/unfplap/config/placement.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")


## The editor handle for one facade and one anatomy port. The service owns the write.
static func make(config, port: TYPES.PlacementPort) -> TYPES.PlacementEditor:
	var out := TYPES.PlacementEditor.new()
	out._debug = func(pony: Node, op: String, value: float, tail_owned: bool) -> String:
		return _action(config, port, pony, op, value, tail_owned)
	out._show = func(pony: Node) -> String:
		return _report(config, port, pony)
	return out


## The placement row's owner: the debug target's `default` scope, else the pony's stable id.
static func _placement_id(config, pony: Node) -> String:
	if config.edit_target == "default":
		return "default"
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.of(pony)


static func _refresh(port: TYPES.PlacementPort) -> void:
	if port.refresh.is_valid():
		port.refresh.call()


## `tail_owned` is the body-change service's answer: a source-owned tail can be moved even when
## the regular seat has no row.
static func _action(config, port: TYPES.PlacementPort, pony: Node, op: String, value: float,
		tail_owned: bool) -> String:
	var id := _placement_id(config, pony)
	if id.is_empty():
		return "No placement pony targeted."
	var fit_id := ""
	if id != "default" and is_instance_valid(pony) and port.body_fit_id.is_valid():
		fit_id = str(port.body_fit_id.call(pony))
	if id != "default" and op.begins_with("dock_"):
		if not port.can_dock.is_valid() or not bool(port.can_dock.call(pony)):
			return "%s: no dock on this tail." % id
	if id != "default" and op.begins_with("tail_"):
		if not tail_owned and (not port.can_seat.is_valid() or not bool(port.can_seat.call(pony))):
			return "%s: tail seat unavailable (no hair tail or dock)." % id
	var draft := PLACEMENT.draft(config, id, fit_id)
	match op:
		"reset":
			draft.reset()
			if id != "default":
				_refresh(port)
			return "%s %s" % [id, draft.text()]
		"text":
			return "%s %s" % [id, draft.text()]
		_:
			if not draft.nudge(op, value):
				return "Unknown placement action."
			draft.save()
			if id != "default":
				_refresh(port)
			return "%s %s" % [id, draft.text()]


static func _report(config, port: TYPES.PlacementPort, pony: Node) -> String:
	var parts := PackedStringArray([_action(config, port, pony, "text", 0.0, false)])
	var report := str(port.tail_report.call()) if port.tail_report.is_valid() else ""
	if not report.is_empty():
		parts.append(report)
	return " | ".join(parts)
