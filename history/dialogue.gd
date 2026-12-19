extends RefCounted
## The director's authored-line cancellation, through the world facade.

const WORLD := preload("res://mods/unfplap/world/api.gd")


static func cancel(game: Node, key: String) -> void:
	if key.is_empty():
		return
	if not is_instance_valid(game) or not game.is_inside_tree():
		return
	if WORLD.director().authored_supported():
		WORLD.director().lines().cancel(key)
