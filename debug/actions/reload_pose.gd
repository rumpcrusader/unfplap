extends "res://mods/unfplap/debug/action.gd"
## Reload the live act's authored pose base in place; the act picks it up on its next frame.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var ctx := host.context()
	if ctx == null or ctx.pose == null:
		return "Reload needs a live act."
	var view: Variant = ctx.pose.view()
	var error := ctx.pose.debug_reload_authored(str(view.id) if view != null else "")
	if not error.is_empty():
		return "Pose reload failed: %s" % error
	return "Reloaded the active posed base."
