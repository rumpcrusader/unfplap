extends RefCounted
## The act-part debug requests two actions share. The part owns the state and the next-tick consume;
## this file only turns its answer into the action's one line.

const HOST := preload("host.gd")


## Queue one neglect warning or stop on the live act; only a started act can take it.
static func force_tolerance(host: HOST, kind: String) -> String:
	var live := host.live_act()
	if not is_instance_valid(live):
		return "No act is active."
	return live.debug_force_tolerance(kind)
