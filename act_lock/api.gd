extends RefCounted
## ACT_LOCK -- world service. The one live act: ownership, serial and lifetime. It is a plain
## object, not a Node: it needs no tree, callback or per-frame work, and main owns it.
##
## The lock itself holds a handle and a number: no pose, no consent, no mare rule — those live in the
## Act and in the services that gate it. Whoever holds the handle is the live act, and the serial is
## minted only inside `acquire`, above the process floor so a world close cannot repeat one. Two
## mares can have concurrent proposals; only the first acquire wins.

const Types := preload("../shared/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const SERIAL_KEY := "unfplap.serial"

var _act: Node = null
## The entry's factory: called with the start request, returns the new act node.
var _act_factory: Callable
## The process floor under the stored serial, so no act repeats after a world close.
var _serial_issued := 0


func _init(act_factory: Callable) -> void:
	_act_factory = act_factory


func locked() -> bool:
	return is_instance_valid(_act)


## The live Act node, or null. The entry's prompt-note forward reads it.
func active() -> Node:
	return _act if is_instance_valid(_act) else null


## If free, allocate the act's serial and ask the factory for a fresh act. Null when an act is
## live or no factory is bound.
func acquire(request: Types.ActStartRequest) -> Node:
	if locked() or not _act_factory.is_valid():
		return null
	request.serial = _allocate_serial()
	request.event_id = "intimacy_%s_%d" % [request.mare_id, request.serial]
	var act: Variant = _act_factory.call(request)
	if not act is Node:
		return null
	_act = act
	return _act


## Called by the Act node in _exit_tree; only the holder releases.
func release(act: Node) -> void:
	if not is_instance_valid(_act):
		_act = null
		return
	if act == _act:
		_act = null


## The next serial for a new act. The process's last value outranks a stale store.
func _allocate_serial() -> int:
	var stored := 0
	var rows := WORLD.mods().state("unfplap").rows
	var value: Variant = rows.get(SERIAL_KEY, 0)
	if value is int or value is float:
		stored = int(value)
	_serial_issued = maxi(_serial_issued, stored) + 1
	rows[SERIAL_KEY] = _serial_issued
	WORLD.mods().save()
	return _serial_issued
