extends "res://mods/unfplap/debug/action.gd"
## Report the selected placement row, the tails rows and every source-owned tail; the shared
## editor owns the target rule.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var editor := host.placement()
	if editor == null:
		return "Anatomy service unavailable."
	return editor.show(host.aim())
