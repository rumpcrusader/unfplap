extends RefCounted
## The director's authored-line cancellation, through the world facade.

const WORLD := preload("res://mods/unfplap/world/api.gd")


static func cancel(game: Node, key: String) -> void:
	if key.is_empty():
		return
	var director := _line_director(game)
	if director != null:
		WORLD.director().lines().cancel(key)


static func _line_director(game: Node) -> Node:
	if not is_instance_valid(game) or not game.is_inside_tree():
		return null
	var found: Node = game.get_tree().get_first_node_in_group("conversation_director")
	if found == null or not found.has_method("cancel_authored_line"):
		return null
	return found
