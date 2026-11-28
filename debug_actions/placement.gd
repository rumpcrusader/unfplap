extends RefCounted
## The Anatomy Placement editor: the placement actions and the text report. The debug executor
## passes the anatomy facade, and the caller names the pony.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const ANATOMY := preload("res://mods/unfplap/anatomy/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")

## The anatomy facade, handed in by the debug executor.
var _anatomy: ANATOMY


func _init(anatomy: ANATOMY) -> void:
	_anatomy = anatomy


func placement_id(pony: Node) -> String:
	if C.edit_target == "default":
		return "default"
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.of(pony)


func placement_values(id: String, fit_id: String = "") -> Dictionary:
	return C.placement_draft(id, fit_id).values()


func placement_refresh() -> void:
	if _anatomy != null:
		_anatomy.debug_placement_refresh()


## `tail_owned` is the body-change service's answer: a source-owned tail can be moved even when
## the regular seat has no row.
func placement_debug(pony: Node, op: String, value := 0.0, tail_owned := false) -> String:
	var id := placement_id(pony)
	if id.is_empty():
		return "No placement pony targeted."
	var fit_id := ""
	if id != "default" and is_instance_valid(pony) and _anatomy != null:
		fit_id = _anatomy.debug_body_fit_id(pony)
	if id != "default" and op.begins_with("dock_"):
		if _anatomy == null or not _anatomy.debug_can_dock(pony):
			return "%s: no dock on this tail." % id
	if id != "default" and op.begins_with("tail_"):
		if not tail_owned and (_anatomy == null or not _anatomy.debug_can_seat(pony)):
			return "%s: tail seat unavailable (no hair tail or dock)." % id
	var draft := C.placement_draft(id, fit_id)
	match op:
		"reset":
			draft.reset()
			if id != "default":
				placement_refresh()
			return "%s %s" % [id, draft.text()]
		"text":
			return "%s %s" % [id, draft.text()]
		_:
			if not draft.nudge(op, value):
				return "Unknown placement action."
			draft.save()
			if id != "default":
				placement_refresh()
			return "%s %s" % [id, draft.text()]


func placement_show(pony: Node) -> String:
	var parts_out := PackedStringArray([placement_debug(pony, "text")])
	var report := _anatomy.debug_tail_report() if _anatomy != null else ""
	if not report.is_empty():
		parts_out.append(report)
	return " | ".join(parts_out)

