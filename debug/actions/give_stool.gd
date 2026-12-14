extends "res://mods/unfplap/debug/action.gd"
## Add the stool item to Anon's briefcase; the inventory owns the free slot and the refusal.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")


func run(host: HOST) -> String:
	if not is_instance_valid(host.game_root()):
		return "Act system not ready."
	var inventory := host.inventory()
	if not is_instance_valid(inventory):
		return "No briefcase."
	var store: Variant = inventory.get("inventory")
	if not store is Object or not is_instance_valid(store):
		return "No briefcase."
	var briefcase := store as Object
	if not briefcase.has_method("grant"):
		return "No briefcase."
	var slot := int(briefcase.call("grant", STOOL.ID, 1))
	if slot < 0:
		return "No room in the briefcase."
	return "Footstool added."
