extends RefCounted
## The anatomy placement chain over the player document: the resolved row, the sparse save and the
## debug draft. The facade passes itself in, and the one write still runs through its funnel.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const SHIPPED := preload("res://mods/unfplap/shared/anatomy_placement.gd")

## The ten declared default-placement declarations, keyed by their block key.
const KEYS: Array[String] = ["offset_x", "offset_y", "offset_z", "pitch_deg", "scale",
	"tail_y", "tail_z", "dock_y", "dock_scale", "tail_tilt_deg"]


## The placement a mare gets before her player override; the `anon` scope is the player-part block,
## which is one global block and never per-mare.
static func default_for(config, id: String, fit_id: String = "") -> TYPES.Block:
	if id == "anon":
		return PROFILE.anon_placement(anon_values(config), anon_declared(config))
	return PROFILE.placement_default(id, fit_id, values(config), declared(config))


## The placement a mare actually uses. A record's `placement` and `placement_for(fit_id)` both read
## through here, so the `anon` scope resolves its own fields.
static func anatomy(config, id: String, fit_id: String = "") -> TYPES.Block:
	if id == "anon":
		return PROFILE.anon_placement(anon_values(config), anon_declared(config))
	return PROFILE.placement(id, fit_id, config._read(), values(config), declared(config))


static func has_override(config, id: String, fit_id: String = "") -> bool:
	if id == "anon":
		return false
	return PROFILE.placement_has_override(id, fit_id, config._read(), values(config),
		declared(config))


## Store only the keys that differ from the mare's default. An empty diff removes the override.
static func save(config, id: String, placement_values: TYPES.Block, fit_id: String = "") -> void:
	config._commit(PROFILE.save_placement(id, placement_values, fit_id, config._draft(),
		values(config), declared(config)))


## Persist the global default from one placement action.
static func save_default(config, placement_values: TYPES.Block) -> void:
	config._commit(PROFILE.save_placement_default(placement_values, config._draft(),
		paths(config), declared(config)))


## Restore the shipped placement defaults.
static func reset_default(config) -> void:
	config._commit(PROFILE.reset_placement_default(config._draft(), paths(config),
		declared(config)))


static func values(config) -> Dictionary:
	return {
		"offset_x": config.offset_x, "offset_y": config.offset_y, "offset_z": config.offset_z,
		"pitch_deg": config.pitch_deg, "scale": config.scale,
		"tail_y": config.tail_y, "tail_z": config.tail_z,
		"dock_y": config.dock_y, "dock_scale": config.dock_scale,
		"tail_tilt_deg": config.tail_tilt_deg,
	}


static func declared(config) -> Dictionary:
	var out := {}
	for key: String in KEYS:
		out[key] = float(config._decl(key).default)
	return out


static func paths(config) -> Dictionary:
	var out := {}
	for key: String in KEYS:
		out[key] = config._decl(key).path
	return out


static func anon_values(config) -> Dictionary:
	return {"offset_y": config.anon_offset_y, "offset_z": config.anon_offset_z,
		"scale": config.anon_scale}


static func anon_declared(config) -> Dictionary:
	return {
		"offset_y": float(config._decl("anon_offset_y").default),
		"offset_z": float(config._decl("anon_offset_z").default),
		"scale": float(config._decl("anon_scale").default),
	}


## The debug editor's one typed handle: the resolved values, a nudge, the save and the reset.
static func draft(config, id: String, fit_id: String = "") -> PlacementDraft:
	var made := PlacementDraft.new()
	made._id = id
	made._fit_id = fit_id
	made._values = (default_for(config, "", fit_id) if id == "default"
		else anatomy(config, id, fit_id)).raw()
	made._save = func(block: TYPES.Block) -> void:
		if id == "default":
			save_default(config, block)
		else:
			save(config, id, block, fit_id)
	made._reset = func() -> void:
		if id == "default":
			reset_default(config)
		else:
			save(config, id, default_for(config, id, fit_id), fit_id)
	made._has_override = func() -> bool:
		return id != "default" and has_override(config, id, fit_id)
	return made


## One debug placement edit: the resolved values, the typed nudge ops and the one save handle.
## The editor holds it for one action; the service owns the write.
class PlacementDraft extends RefCounted:

	var _id := ""
	var _fit_id := ""
	var _values: Dictionary = {}
	var _save: Callable
	var _reset: Callable
	var _has_override: Callable

	func values() -> Dictionary:
		return _values


	func text() -> String:
		return SHIPPED.text(_values)


	func has_override() -> bool:
		return bool(_has_override.call()) if _has_override.is_valid() else false


	## Apply one named nudge to the values; false when the op is not one this editor knows.
	func nudge(op: String, value: float) -> bool:
		match op:
			"x":
				_values["offset_x"] = float(_values.get("offset_x", 0.0)) + value
			"y":
				_values["offset_y"] = float(_values.get("offset_y", 0.0)) + value
			"z":
				_values["offset_z"] = float(_values.get("offset_z", 0.0)) + value
			"pitch":
				_values["pitch_deg"] = float(_values.get("pitch_deg", 0.0)) + value
			"scale":
				_values["scale"] = maxf(0.05, float(_values.get("scale", 1.0)) + value)
			"tail_up":
				_values["tail_y"] = float(_values.get("tail_y", 0.0)) + value
			"tail_down":
				_values["tail_y"] = float(_values.get("tail_y", 0.0)) - value
			"tail_forward":
				_values["tail_z"] = float(_values.get("tail_z", 0.0)) - value
			"tail_back":
				_values["tail_z"] = float(_values.get("tail_z", 0.0)) + value
			"dock_up":
				_values["dock_y"] = float(_values.get("dock_y", 0.0)) + value
			"dock_down":
				_values["dock_y"] = float(_values.get("dock_y", 0.0)) - value
			"dock_scale_up":
				_values["dock_scale"] = minf(float(_values.get("dock_scale", 1.0)) + value, 4.0)
			"dock_scale_down":
				_values["dock_scale"] = maxf(float(_values.get("dock_scale", 1.0)) - value, 0.05)
			"tail_tilt_left":
				_values["tail_tilt_deg"] = float(_values.get("tail_tilt_deg", 0.0)) + value
			"tail_tilt_right":
				_values["tail_tilt_deg"] = float(_values.get("tail_tilt_deg", 0.0)) - value
			_:
				return false
		return true


	func save() -> void:
		if _save.is_valid():
			_save.call(TYPES.Block.of(_values))


	func reset() -> void:
		if _reset.is_valid():
			_reset.call()
