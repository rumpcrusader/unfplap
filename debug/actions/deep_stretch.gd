extends "res://mods/unfplap/debug/action.gd"
## Play Idle Life's deep stretch on the live act's pony, else the aimed mare; the bridge owns the
## idle's forced end.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_STRETCH := preload("res://mods/unfplap/debug/idle_stretch.gd")


func run(host: HOST) -> String:
	var target: Node = host.act_mare_node()
	if not is_instance_valid(target):
		target = host.aim()
	return DEBUG_STRETCH.stretch(host.idle_life, target as Node3D)
