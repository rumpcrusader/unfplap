extends "res://mods/unfplap/debug/action.gd"
## Reset the selected placement row to its resolved default; the shared editor owns the target and
## the live refresh.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var editor := host.placement()
	if editor == null:
		return "Anatomy service unavailable."
	return editor.debug(host.aim(), "reset", 0.0)
