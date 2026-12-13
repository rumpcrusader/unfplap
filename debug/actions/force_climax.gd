extends "res://mods/unfplap/debug/action.gd"
## Fill the live act's meter so Progress opens her normal climax on its next step; the readiness
## part refuses outside its scoring window.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var ctx := host.context()
	if ctx == null or ctx.readiness == null:
		return "No act is active."
	if ctx.climax:
		return "She is already climaxing."
	if not ctx.readiness.debug_force_climax():
		return "She cannot climax now."
	return "Climax triggered for %s." % ctx.display_name()
