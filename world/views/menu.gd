extends RefCounted
## The bound world root's named menu panels, its HUD toast line and the stock UI cue.

const INTERACTION_SOUNDS := preload("res://world/audio/interaction_sounds.gd")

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


## One line in the HUD's own toast slot.
func show_toast(instance: Node, text: String, seconds: float) -> void:
	if not is_instance_valid(instance) or not instance.has_method("_show_toast"):
		return
	instance.call("_show_toast", text, seconds)


## One stock UI cue at a world point, sourced by a live scene node.
func sound(kind: String, source: Node3D, at: Vector3) -> void:
	if is_instance_valid(source):
		INTERACTION_SOUNDS.play_at(source, kind, at)
