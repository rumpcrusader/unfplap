extends RefCounted
## The anatomy placement debug editor: one target rule, the tail gates and the text report shared
## by every placement action. The config service owns the write through its `debug_placement_*`
## methods; this file owns the action's decisions and the live refresh.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const BODY := preload("res://mods/unfplap/body/body.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const SHIPPED := preload("res://mods/unfplap/shared/anatomy_placement.gd")

var _anatomy: Anatomy = null
var _tails: TAILS = null
var _body_change: BODY_CHANGE_SERVICE = null
var _live_bodies := Callable()


## Set by the debug host: the locator, the tail reads and the body-change tail answer.
func wire(anatomy: Anatomy, tails: TAILS, body_change: BODY_CHANGE_SERVICE,
		live_bodies: Callable) -> void:
	_anatomy = anatomy
	_tails = tails
	_body_change = body_change
	_live_bodies = live_bodies


## One placement action on the aimed pony; `tail_owned` is the body-change answer for a
## source-owned tail, and every saved edit re-applies that provider's placement.
func debug(pony: Node, op: String, value: float) -> String:
	if _anatomy == null:
		return "Anatomy service unavailable."
	var target := pony as Node3D
	if not is_instance_valid(target):
		return "No placement pony targeted."
	var tail_owned := is_instance_valid(_body_change) \
		and _body_change.debug_has_tail_placement(target)
	var report := _action(target, op, value, tail_owned)
	if op != "text" and is_instance_valid(_body_change):
		_body_change.apply_tail_placement(target)
	return report


## The placement text plus the tails report and every source-owned tail line.
func report(pony: Node) -> String:
	if _anatomy == null:
		return "Anatomy service unavailable."
	var parts := PackedStringArray([_action(pony, "text", 0.0, false)])
	if is_instance_valid(_tails):
		var tails_report := _tails.report()
		if not tails_report.is_empty():
			parts.append(tails_report)
	if is_instance_valid(_body_change):
		var custom := _body_change.debug_tail_placement_report()
		if not custom.is_empty():
			parts.append(custom)
	return " | ".join(parts)


## The placement row's owner: the debug target's `default` scope, else the pony's stable id.
func _placement_id(pony: Node) -> String:
	if C.edit_target == "default":
		return "default"
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.of(pony)


## The body fit a placement row is keyed by, from the pointed pony's own mare node.
func _body_fit_id(pony: Node) -> String:
	if _anatomy == null or not is_instance_valid(pony):
		return ""
	var mare := _anatomy.mare(BODY.of(pony))
	return mare.debug_body_fit_id() if mare != null else ""


## `tail_owned` lets a source-owned tail move even when the regular seat has no row.
func _action(pony: Node, op: String, value: float, tail_owned: bool) -> String:
	var id := _placement_id(pony)
	if id.is_empty():
		return "No placement pony targeted."
	var fit_id := ""
	if id != "default" and is_instance_valid(pony):
		fit_id = _body_fit_id(pony)
	if id != "default" and op.begins_with("dock_"):
		if not is_instance_valid(_tails) or not _tails.can_dock(pony):
			return "%s: no dock on this tail." % id
	if id != "default" and op.begins_with("tail_"):
		if not tail_owned and (not is_instance_valid(_tails) or not _tails.can_seat(pony)):
			return "%s: tail seat unavailable (no hair tail or dock)." % id
	var values := C.debug_placement_values(id, fit_id)
	match op:
		"reset":
			C.debug_placement_reset(id, fit_id)
			if id != "default":
				_refresh()
			return "%s %s" % [id, _text(C.debug_placement_values(id, fit_id))]
		"text":
			return "%s %s" % [id, _text(values)]
		_:
			if not _nudge(values, op, value):
				return "Unknown placement action."
			C.debug_placement_save(id, fit_id, values)
			if id != "default":
				_refresh()
			return "%s %s" % [id, _text(values)]


## Re-apply the edited placement on every presented mare's own node and the tails rows.
func _refresh() -> void:
	if _anatomy != null:
		for pony: Variant in _bodies():
			var mare := _anatomy.mare(BODY.of(pony))
			if mare != null:
				mare.debug_placement_refresh()
	if is_instance_valid(_tails):
		_tails.refresh_all()


func _bodies() -> Array:
	if not _live_bodies.is_valid():
		return []
	var list: Variant = _live_bodies.call()
	return list if list is Array else []


## The placement text from the fixed key order the config service returns.
func _text(values: PackedFloat64Array) -> String:
	var row := {}
	for index: int in SHIPPED.KEYS.size():
		row[SHIPPED.KEYS[index]] = values[index]
	return SHIPPED.text(row)


## Apply one named nudge to the resolved values; false when the op is not one this editor knows.
func _nudge(values: PackedFloat64Array, op: String, value: float) -> bool:
	var key := ""
	var signed := value
	match op:
		"x":
			key = "offset_x"
		"y":
			key = "offset_y"
		"z":
			key = "offset_z"
		"pitch":
			key = "pitch_deg"
		"scale":
			key = "scale"
		"tail_up":
			key = "tail_y"
		"tail_down":
			key = "tail_y"
			signed = -value
		"tail_forward":
			key = "tail_z"
			signed = -value
		"tail_back":
			key = "tail_z"
		"dock_up":
			key = "dock_y"
		"dock_down":
			key = "dock_y"
			signed = -value
		"dock_scale_up":
			key = "dock_scale"
		"dock_scale_down":
			key = "dock_scale"
			signed = -value
		"tail_tilt_left":
			key = "tail_tilt_deg"
		"tail_tilt_right":
			key = "tail_tilt_deg"
			signed = -value
		_:
			return false
	var index := SHIPPED.KEYS.find(key)
	if index < 0:
		return false
	var next := values[index] + signed
	if op == "scale":
		next = maxf(0.05, next)
	elif op == "dock_scale_up":
		next = minf(next, 4.0)
	elif op == "dock_scale_down":
		next = maxf(next, 0.05)
	values[index] = next
	return true
