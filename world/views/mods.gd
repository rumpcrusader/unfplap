extends RefCounted
## The game's mods registry, with the autoload host already bound.

var _host: Node


## One mod's live state section: the Dictionary the registry keeps, read and written in place.
class ModState:
	var rows: Dictionary = {}


func _init(host: Node) -> void:
	_host = host


func _bound() -> Node:
	return _host


## The host as the reader takes it: a freed registry is the same as no registry.
func _host_node() -> Node:
	return _host if is_instance_valid(_host) else null


## True while the game's mods registry autoload is live.
func present() -> bool:
	return _host_node() != null


## One mod's live section, as the registry keeps the dictionary; empty rows without a reader.
func state(id: String) -> ModState:
	var out := ModState.new()
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("state"):
		return out
	var state: Variant = host.call("state", id)
	if state is Dictionary:
		out.rows = state
	return out


## Whether the registry reports one mod installed and enabled.
func active(id: String) -> bool:
	var host := _host_node()
	if not is_instance_valid(host) or id.is_empty() or not host.has_method("is_active"):
		return false
	return bool(host.call("is_active", id))


## Ask the registry to persist its state; nothing is saved without its writer.
func save() -> void:
	var host := _host_node()
	if is_instance_valid(host) and host.has_method("save_changed"):
		host.call("save_changed")


## The registry's installed pack rows, as a typed copy.
func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("list"):
		return out
	var rows: Variant = host.call("list")
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			out.append(row)
	return out
