extends "res://mods/unfplap/debug/action.gd"
## Cycle the standing act's over-the-shoulder glance left, right and off; the lean action owns the
## same camera field.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var ctx := host.context()
	if ctx == null or ctx.camera == null or ctx.camera.pose_family() != "standing":
		return "Only in a standing act."
	var side := str(ctx.camera.forced_glance)
	var next := ""
	if side.is_empty():
		next = "L"
	elif side == "L":
		next = "R"
	ctx.camera.note_forced_glance(next)
	var shown := "off"
	if next == "L":
		shown = "left"
	elif next == "R":
		shown = "right"
	return "Glance %s." % shown
