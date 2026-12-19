extends "res://mods/unfplap/shared/service.gd"
## The cross-mod extension registry: owner-scoped member presentation, mare anatomy overrides and
## the live act's external depth hold and climax-face request. The cross-mod facade validates and
## delegates here; feature systems read this facade without reaching into each other. Every owner
## record leaves when its Node leaves the tree, and act-scoped state clears at the act's end.

const ACT_CONTROL := preload("res://mods/unfplap/shared/act_control.gd")


## One mutation result: whether the write landed and why it did not.
class Result extends RefCounted:
	var ok := false
	var errors: Array[String] = []

	func _init(ok_in := false, errors_in: Array[String] = []) -> void:
		ok = ok_in
		errors = errors_in

	func to_dict() -> Dictionary:
		return {"ok": ok, "errors": errors.duplicate()}


## Owner instance id -> true, for the auto-release on tree exit.
var _owners: Dictionary = {}
## Owner instance id -> its bound tree-exiting callable, so shutdown disconnects it cleanly.
var _owner_signals: Dictionary = {}
## Owner id -> {shown: bool, throb: float}, in registration order; the last record wins.
var _member_owners: Dictionary = {}
## Owner id -> mare id -> {wink: float, clench: float}; later owner layers win per key.
var _anatomy_owners: Dictionary = {}
## Mare id -> winning override value; both are rebuilt on every accepted edit.
var _wink_override: Dictionary = {}
var _clench_override: Dictionary = {}
var _anatomy_revision := 0

## The effective outside-act member layer, recomputed on every accepted edit.
var _member_shown := false
var _member_throb := 1.0

## The one active depth hold. The owner id is zero while released.
var _hold_active := false
var _hold_owner := 0
var _hold_act := 0
var _hold_depth := 0.0

## The one pending climax-face request, consumed by the act's next Progress step.
var _face_pending := false
var _face_act := 0
var _face_hold_s := 0.0


# --------------------------------------------------------------------------- member

## Set one owner's member visibility, creating its record if absent. Returns {ok, errors}.
func toggle_member(owner: Node, shown: bool) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	_watch_owner(owner)
	var owner_id := owner.get_instance_id()
	var row: Dictionary = _member_owners.get(owner_id, {"shown": false, "throb": 1.0})
	row["shown"] = shown
	_member_owners[owner_id] = row
	_recompute_member()
	return _ok()


## Set one owner's member throb multiplier, creating its record if absent. Returns {ok, errors}.
func set_member_throb(owner: Node, throb: float) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	if not is_finite(throb) or throb < 0.0:
		return _failure("throb: must be a finite non-negative number")
	_watch_owner(owner)
	var owner_id := owner.get_instance_id()
	var row: Dictionary = _member_owners.get(owner_id, {"shown": false, "throb": 1.0})
	row["throb"] = throb
	_member_owners[owner_id] = row
	_recompute_member()
	return _ok()


## True while the effective owner layer asks for the member outside an act.
func member_shown() -> bool:
	return _member_shown


## The effective outside-act throb multiplier; 1 when no owner layer exists.
func member_throb() -> float:
	return _member_throb


# --------------------------------------------------------------------------- mare anatomy

## Set or clear one owner's wink override for a mare. A negative value clears it. Returns
## {ok, errors}.
func set_mare_wink(owner: Node, mare_id: String, wink: float) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	error = _override_error("wink", wink)
	if not error.is_empty():
		return _failure(error)
	error = _set_anatomy_override(owner, mare_id, "wink", wink)
	return _failure(error) if not error.is_empty() else _ok()


## Set or clear one owner's clench override for a mare. A negative value clears it. Returns
## {ok, errors}.
func set_mare_clench(owner: Node, mare_id: String, clench: float) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	error = _override_error("clench", clench)
	if not error.is_empty():
		return _failure(error)
	error = _set_anatomy_override(owner, mare_id, "clench", clench)
	return _failure(error) if not error.is_empty() else _ok()


## The winning wink override for a mare, or -1 when none is set.
func wink_override(mare_id: String) -> float:
	return float(_wink_override.get(mare_id, -1.0))


## The winning clench override for a mare, or -1 when none is set.
func clench_override(mare_id: String) -> float:
	return float(_clench_override.get(mare_id, -1.0))


## A counter bumped on every anatomy override change, so live nodes refresh once per change.
func anatomy_revision() -> int:
	return _anatomy_revision


# --------------------------------------------------------------------------- act control

## Hold the live act's depth at `depth_m` for one owner. A second owner is refused while held.
## Returns {ok, errors}.
func hold_depth(owner: Node, act_id: int, depth_m: float) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	if not is_finite(depth_m):
		return _failure("depth_m: must be a finite number")
	var owner_id := owner.get_instance_id()
	if _hold_active and _hold_owner != owner_id:
		return _failure("depth: held by another owner")
	_watch_owner(owner)
	_hold_active = true
	_hold_owner = owner_id
	_hold_act = act_id
	_hold_depth = depth_m
	return _ok()


## Release the depth hold when the caller owns it. Returns {ok, errors}.
func release_depth(owner: Node, act_id: int) -> Result:
	var error := _owner_error(owner)
	if not error.is_empty():
		return _failure(error)
	if _hold_active and _hold_act == act_id:
		if _hold_owner != owner.get_instance_id():
			return _failure("depth: held by another owner")
		_clear_hold()
	return _ok()


## The depth target held for one act, or NAN when none is held for it.
func held_depth(act_id: int) -> float:
	if not _hold_active or _hold_act != act_id:
		return NAN
	return _hold_depth


## Queue one transient climax-face request for one act. Returns {ok, errors}.
func request_climax_face(act_id: int, hold_s: float) -> Result:
	if not is_finite(hold_s) or hold_s <= 0.0:
		return _failure("hold_s: must be a positive finite number")
	_face_pending = true
	_face_act = act_id
	_face_hold_s = hold_s
	return _ok()


## Take the pending climax-face hold for one act, or zero when none is queued for it.
func take_climax_face(act_id: int) -> float:
	if not _face_pending or _face_act != act_id:
		return 0.0
	var hold := _face_hold_s
	_face_pending = false
	_face_act = 0
	_face_hold_s = 0.0
	return hold


## Drop every act-scoped claim for one finished act.
func clear_act(act_id: int) -> void:
	if _hold_active and _hold_act == act_id:
		_clear_hold()
	if _face_pending and _face_act == act_id:
		_face_pending = false
		_face_act = 0
		_face_hold_s = 0.0


# --------------------------------------------------------------------------- lifecycle

## A world close drops act-scoped state; owner layers follow their own owner Nodes.
func on_world_closed() -> void:
	_clear_hold()
	_face_pending = false
	_face_act = 0
	_face_hold_s = 0.0


## The process exit drops every record and stops watching owners.
func shutdown() -> void:
	for owner_id: int in _owners.keys():
		var owner := instance_from_id(owner_id) as Node
		var signal_row: Variant = _owner_signals.get(owner_id)
		if is_instance_valid(owner) and signal_row is Callable \
				and owner.tree_exiting.is_connected(signal_row):
			owner.tree_exiting.disconnect(signal_row)
	_owners.clear()
	_owner_signals.clear()
	_member_owners.clear()
	_anatomy_owners.clear()
	_wink_override.clear()
	_clench_override.clear()
	_anatomy_revision += 1
	_member_shown = false
	_member_throb = 1.0
	_clear_hold()
	_face_pending = false
	_face_act = 0
	_face_hold_s = 0.0


# --------------------------------------------------------------------------- internals

func _set_anatomy_override(owner: Node, mare_id: String, key: String, value: float) -> String:
	var id := mare_id.strip_edges()
	if id.is_empty():
		return "id: must not be empty"
	_watch_owner(owner)
	var owner_id := owner.get_instance_id()
	var rows: Dictionary = _anatomy_owners.get(owner_id, {})
	var row: Dictionary = rows.get(id, {})
	if value < 0.0:
		row.erase(key)
	else:
		row[key] = value
	if row.is_empty():
		rows.erase(id)
	else:
		rows[id] = row
	if rows.is_empty():
		_anatomy_owners.erase(owner_id)
	else:
		_anatomy_owners[owner_id] = rows
	_recompute_anatomy()
	return ""


func _recompute_anatomy() -> void:
	_wink_override.clear()
	_clench_override.clear()
	for rows: Variant in _anatomy_owners.values():
		if not rows is Dictionary:
			continue
		for id: String in (rows as Dictionary).keys():
			var row: Variant = (rows as Dictionary)[id]
			if not row is Dictionary:
				continue
			if (row as Dictionary).has("wink"):
				_wink_override[id] = float((row as Dictionary)["wink"])
			if (row as Dictionary).has("clench"):
				_clench_override[id] = float((row as Dictionary)["clench"])
	_anatomy_revision += 1


func _recompute_member() -> void:
	_member_shown = false
	_member_throb = 1.0
	for row: Variant in _member_owners.values():
		if row is Dictionary:
			_member_shown = bool((row as Dictionary).get("shown", false))
			_member_throb = float((row as Dictionary).get("throb", 1.0))


func _clear_hold() -> void:
	_hold_active = false
	_hold_owner = 0
	_hold_act = 0
	_hold_depth = 0.0


func _watch_owner(owner: Node) -> void:
	var owner_id := owner.get_instance_id()
	if _owners.has(owner_id):
		return
	_owners[owner_id] = true
	var signal_row := _on_owner_exit.bind(owner_id)
	_owner_signals[owner_id] = signal_row
	owner.tree_exiting.connect(signal_row)


func _on_owner_exit(owner_id: int) -> void:
	_owners.erase(owner_id)
	_owner_signals.erase(owner_id)
	var member_changed := _member_owners.erase(owner_id)
	if member_changed:
		_recompute_member()
	if _anatomy_owners.erase(owner_id):
		_recompute_anatomy()
	if _hold_active and _hold_owner == owner_id:
		_clear_hold()


static func _owner_error(owner: Node) -> String:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return "owner: must be a valid Node inside the scene tree"
	return ""


static func _override_error(key: String, value: float) -> String:
	if not is_finite(value):
		return "%s: must be a finite number" % key
	if value > 1.0:
		return "%s: must be between 0 and 1, or negative to clear" % key
	return ""


static func _ok() -> Result:
	return Result.new(true)


static func _failure(error: String) -> Result:
	return Result.new(false, [error])
