extends "res://mods/unfplap/debug/action.gd"
## The Anatomy tab's dock scale-up nudge; the shared editor owns the seat and dock gates.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var editor := host.placement()
	if editor == null:
		return "Anatomy service unavailable."
	return editor.debug(host.aim(), "dock_scale_up", 0.05)
