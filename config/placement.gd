extends RefCounted
## The anatomy placement chain over the player document: the resolved row, the sparse save and the
## debug draft. The facade passes itself in, and the one write still runs through its funnel.

const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const SHIPPED := preload("res://mods/unfplap/shared/anatomy_placement.gd")

## The ten declared default-placement declarations, keyed by their block key.
const KEYS: Array[String] = ["offset_x", "offset_y", "offset_z", "pitch_deg", "scale",
	"tail_y", "tail_z", "dock_y", "dock_scale", "tail_tilt_deg"]


## The placement a mare gets before her player override; the `anon` scope is the player-part block,
## which is one global block and never per-mare.
static func default_for(config, id: String, fit_id: String = "") -> Dictionary:
	if id == "anon":
		return PROFILE.anon_placement(anon_values(config), anon_declared(config))
	return PROFILE.placement_default(id, fit_id, values(config), declared(config))


## The placement a mare actually uses. A record's `placement` and `placement_for(fit_id)` both read
## through here, so the `anon` scope resolves its own fields.
static func anatomy(config, id: String, fit_id: String = "") -> Dictionary:
	if id == "anon":
		return PROFILE.anon_placement(anon_values(config), anon_declared(config))
	return PROFILE.placement(id, fit_id, config._read(), values(config), declared(config))


static func has_override(config, id: String, fit_id: String = "") -> bool:
	if id == "anon":
		return false
	return PROFILE.placement_has_override(id, fit_id, config._read(), values(config),
		declared(config))


## Store only the keys that differ from the mare's default. An empty diff removes the override.
static func save(config, id: String, placement_values: Dictionary, fit_id: String = "") -> void:
	config._commit(PROFILE.save_placement(id, placement_values, fit_id, config._draft(),
		values(config), declared(config)))


## Persist the global default from one placement action.
static func save_default(config, placement_values: Dictionary) -> void:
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
