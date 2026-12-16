extends "res://mods/unfplap/debug/action.gd"
## Cycle the standing act's over-the-shoulder glance left, right and off; the lean action owns the
## same camera field.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var live := host.live_act()
	if not is_instance_valid(live) or not live.debug_glance_available():
		return "Only in a standing act."
	var next := live.debug_cycle_glance()
	var shown := "off"
	if next == "L":
		shown = "left"
	elif next == "R":
		shown = "right"
	return "Glance %s." % shown
