extends "res://mods/unfplap/debug/action.gd"
## Reload the authored pose base in place; a live act picks it up on its next frame.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var error := ""
	var ctx := host.context()
	if ctx != null and ctx.pose != null:
		var view: Variant = ctx.pose.view()
		error = ctx.pose.debug_reload_authored(str(view.id) if view != null else "")
	else:
		error = host.reload_posed_base()
	if not error.is_empty():
		return "Pose reload failed: %s" % error
	return "Reloaded the active posed base."
