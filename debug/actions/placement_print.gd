extends "res://mods/unfplap/debug/action.gd"
## Print the selected placement row, the tails rows and every source-owned tail; the shared
## editor owns the target rule and the report, while the surface gets one confirmation line.
const HOST := preload("res://mods/unfplap/debug/host.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("debug/actions/placement_print")


func run(host: HOST) -> String:
	var editor := host.placement()
	if editor == null:
		return "Anatomy service unavailable."
	L.debug(editor.report(host.aim()))
	return "Placement printed to the log."
