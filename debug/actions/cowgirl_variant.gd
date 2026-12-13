extends "res://mods/unfplap/debug/action.gd"
## Toggle the internal bed cowgirl on its live pair. The pose part answers the refusal, so a
## closed blend or a missing asset never stops the act from this button.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")


func run(host: HOST) -> String:
	var ctx := host.context()
	if ctx == null or ctx.pose == null:
		return "No act."
	var view: Variant = ctx.pose.view()
	var active := str(view.id) if view != null else ""
	if active.is_empty():
		return "No act."
	if active != CATALOG.MISSIONARY and active != CATALOG.COWGIRL:
		return "Only in a missionary act."
	var target := CATALOG.COWGIRL if active == CATALOG.MISSIONARY else CATALOG.MISSIONARY
	return host.request_pose(target)
