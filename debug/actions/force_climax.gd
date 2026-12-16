extends "res://mods/unfplap/debug/action.gd"
## Fill the live act's meter so Progress opens her normal climax on its next step; the readiness
## part refuses outside its scoring window.
const HOST := preload("res://mods/unfplap/debug/host.gd")


func run(host: HOST) -> String:
	var live := host.live_act()
	if not is_instance_valid(live):
		return "No act is active."
	return live.debug_force_climax()
