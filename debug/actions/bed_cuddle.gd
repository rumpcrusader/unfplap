extends "res://mods/unfplap/debug/action.gd"
## The wheel's bed cuddle: prepare the bed, Anon's recline and the mare's approach before handing
## her to the stock invite path.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const DEBUG_BED := preload("res://mods/unfplap/debug/bed.gd")


func run(host: HOST) -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := host.aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	if not is_instance_valid(DEBUG_BED.find_bed()):
		return "No bed found in this house."
	_sequence(host, aimed.pony)
	return "Bed cuddle started for %s." % str(aimed.pony.name)


func _sequence(host: HOST, target: Node) -> void:
	var result: String = await DEBUG_BED.invite(host.tree(), target)
