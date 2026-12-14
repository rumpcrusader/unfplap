extends RefCounted
## The bound world root's named menu panels.

var _root: Node


func _init(root: Node) -> void:
	_root = root


func _bound() -> Node:
	return _root


## One of the game's named menu panels; null when absent.
func panel(key: StringName) -> Node:
	if not is_instance_valid(_root):
		return null
	var panel: Variant = _root.get(key)
	if panel is Node and is_instance_valid(panel):
		return panel
	return null
