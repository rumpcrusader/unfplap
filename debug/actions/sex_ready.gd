extends "res://mods/unfplap/debug/action.gd"
## Clear the aimed mare's busy state and write the bond record that opens the act gate; the
## helper owns the order and the refusal before any change.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const DEBUG_PONY := preload("res://mods/unfplap/debug/pony.gd")


func run(host: HOST) -> String:
	var target := host.aim()
	if not is_instance_valid(target) or not target is Node3D or not host.is_act_target(target):
		return "No adult mare under the crosshair."
	return DEBUG_PONY.sex_ready(host.owner(), target as Node3D)
