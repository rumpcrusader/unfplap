extends "res://mods/unfplap/debug/action.gd"
## Toggle the internal bed face-sit on its live pair; the pose part owns the refusal and the act
## never ends here.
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
	if active != CATALOG.MISSIONARY and active != CATALOG.BED_FACESIT:
		return "Only in a missionary act."
	var target := CATALOG.BED_FACESIT if active == CATALOG.MISSIONARY else CATALOG.MISSIONARY
	return host.request_pose(target)
