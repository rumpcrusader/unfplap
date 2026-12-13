extends "res://mods/unfplap/debug/action.gd"
## Add the stool item to Anon's briefcase; the inventory owns the free slot and the refusal.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")


func run(_host: HOST) -> String:
	if not is_instance_valid(WORLD.world_root()):
		return "Act system not ready."
	var briefcase := WORLD.inventory()
	var store := briefcase.store()
	if store == null:
		return "No briefcase."
	var slot := briefcase.grant(store, STOOL.ID, 1)
	if slot < 0:
		return "No room in the briefcase."
	return "Footstool added."
