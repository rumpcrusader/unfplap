extends RefCounted
## The mod's own state section in the game's registry. Per-mare rows live here, so a node rebuilt
## after a body swap finds its pacing again.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const MOD_ID := "unfplap"


static func section() -> Dictionary:
	return WORLD.mods().state(MOD_ID).rows


static func save() -> void:
	WORLD.mods().save()
