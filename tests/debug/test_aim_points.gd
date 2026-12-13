extends "res://mods/unfplap/tests/support/suite.gd"
## The debug aim-point view: the switch starts inert, a tick without a host or act context clears
## the markers without an error, and the switch clears an already-freed marker. The marker
## placement needs a live act and anatomy, so it stays out of this pure suite.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/debug/test_aim_points.gd

const AIM_POINTS := preload("res://mods/unfplap/debug/aim_points.gd")
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run() -> void:
	var aim := AIM_POINTS.new()
	root.add_child(aim)
	check(not aim.is_processing(), "the view starts with no process tick")
	aim.set_enabled(false)
	check(not aim.is_processing(), "a disabled switch leaves the tick off")
	aim.call("_tick")
	check_null(aim.get("_opening"), "a tick without a host leaves no opening marker")
	check_null(aim.get("_tip"), "a tick without a host leaves no tip marker")

	var host := HOST.new()
	aim.host = host
	aim.call("_tick")
	check_null(aim.get("_opening"), "a host without an act context leaves no opening marker")
	check_null(aim.get("_tip"), "a host without an act context leaves no tip marker")
	aim.host = null

	var opening := MeshInstance3D.new()
	var tip := MeshInstance3D.new()
	aim.add_child(opening)
	aim.add_child(tip)
	aim.set("_opening", opening)
	aim.set("_tip", tip)
	opening.free()
	aim.set_enabled(false)
	check(not aim.is_processing(), "a disable after a tick keeps the tick off")
	check_null(aim.get("_opening"), "the switch drops an already-freed opening marker")
	check_null(aim.get("_tip"), "the switch drops the tip marker")

	root.remove_child(aim)
	aim.free()
	if failures == 0:
		print("DEBUG_AIM_POINTS_PASS")
	finish()
