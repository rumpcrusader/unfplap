extends "res://mods/unfplap/debug/action.gd"
## The Anatomy tab's placement scale-down nudge; the shared editor owns the target and tail gates.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var editor := host.placement()
	if editor == null:
		return "Anatomy service unavailable."
	return editor.debug(host.aim(), "scale", -0.02)
