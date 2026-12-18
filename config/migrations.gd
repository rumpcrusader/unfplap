extends RefCounted
## The player settings document's migration: the value-carrying moves, the undeclared-key sweep,
## the one-time structural steps and the legacy placement import. Every step runs on a detached
## document and returns it; the caller owns the write.

const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const DEPRECATIONS := preload("res://mods/unfplap/config/deprecations.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("config/migrations")

## The one placement block whose non-scoped children are per-mare rows, owned by the character
## document rather than the settings document.
const PLACEMENT_BLOCK := "anatomy.placement"


## The defined moves first, then the sweep: every value-carrying rename, the schema-gated structural
## steps, and only then the removal of every key no declaration owns. Retiring a setting is
## deleting its declaration; no list names it.
static func migrate(data: Dictionary, version: int,
		declarations: Array[TYPES.Declaration]) -> Dictionary:
	for rule: DEPRECATIONS.Rule in DEPRECATIONS.rules():
		var value: Variant = DOCUMENT.read_path(data, rule.path, null)
		# A dictionary at a retired leaf is the new nested block that shares its name, not a value
		# to convert; leave it for the declarations that own it.
		if value == null or value is Dictionary:
			continue
		var mapped := rule.apply(value)
		for key: Variant in mapped.keys():
			DOCUMENT.write_path(data, str(key), mapped[key])
	# The id step runs before the profile normalization so an override under a game spelling is
	# normalized against the template of the stable id it belongs to.
	if version < 13:
		data = migrate_to_13(data)
	if version < 11:
		data = migrate_to_11(data)
	return drop_undeclared(data, declarations)


## Drop every key the declarations do not own, and the block each removal empties. The profile and
## the roster are open-ended layers, and a per-mare placement row belongs to the character document,
## so those subtrees stay whole; the two scoped placement rows are settings and are swept.
static func drop_undeclared(data: Dictionary,
		declarations: Array[TYPES.Declaration]) -> Dictionary:
	var known: Dictionary = {"version": true, "ui.sections": true, "default": true,
		"characters": true}
	for d: TYPES.Declaration in declarations:
		known[d.path] = true
	return _keep(data, "", known)


## One block trimmed to the known paths. A block left empty is not carried into the result, so the
## parents the sweep empties disappear with it.
static func _keep(block: Dictionary, prefix: String, known: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in block.keys():
		var name := str(key)
		var path := name if prefix.is_empty() else prefix + "." + name
		var value: Variant = block[key]
		var per_mare := prefix == PLACEMENT_BLOCK and name != "default" and name != "anon"
		if known.has(path) or per_mare:
			out[name] = value
		elif value is Dictionary:
			var kept := _keep(value, path, known)
			if not kept.is_empty():
				out[name] = kept
	return out


## Schema 13: a player file written under the game's 0.4 spellings comes back to the mod's stable
## ids, leaving every value and a stable key in place. Older files already carry stable keys and
## pass through unchanged.
static func migrate_to_13(data: Dictionary) -> Dictionary:
	var roster: Variant = data.get("characters")
	if roster is Dictionary:
		data["characters"] = _rekey_ids(roster)
	_rekey_placement(data)
	return data


## The anatomy placement map of a player document, keyed by stable pony id.
static func _rekey_placement(data: Dictionary) -> void:
	var anatomy: Variant = data.get("anatomy")
	if not anatomy is Dictionary:
		return
	var placement: Variant = (anatomy as Dictionary).get("placement")
	if placement is Dictionary:
		(anatomy as Dictionary)["placement"] = _rekey_ids(placement)


## Rename only the keys that map, preserving every value. A map that already carries the stable
## spelling keeps that entry and drops the game spelling.
static func _rekey_ids(block: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in block.keys():
		if not key is String:
			out[key] = block[key]
			continue
		var name := str(key)
		var renamed := PONY_ID.original_id(name)
		if renamed != name and block.has(renamed):
			continue
		out[renamed] = block[key]
	return out


## Schema 11: the player's profile moves to the character document and the prompt overrides go.
static func migrate_to_11(data: Dictionary) -> Dictionary:
	DOCUMENT.drop_prompt_overrides(data)
	data = PROFILE.normalize_character_overrides(data)
	return data


## Move the retired global tail/dock trims and `anatomy.tail_seat.<id>` rows into the one
## anatomy.placement block, then remove the old keys.
static func migrate_tail_seat_placement(data: Dictionary) -> void:
	var anatomy: Variant = data.get("anatomy")
	if not anatomy is Dictionary:
		return
	var block: Dictionary = anatomy
	var has_seats := block.has("tail_seat")
	var has_globals := block.has("tail_offset_mm") or block.has("tail_forward_mm") \
		or block.has("dock_offset_mm")
	if not has_seats and not has_globals:
		return
	var placement: Variant = block.get("placement")
	if not placement is Dictionary:
		placement = {}
	var rows: Dictionary = placement
	var default: Variant = rows.get("default")
	if not default is Dictionary:
		default = {}
	var default_block: Dictionary = default
	if block.has("tail_offset_mm"):
		default_block["tail_y"] = float(block.get("tail_offset_mm", 0.0)) / 1000.0
	if block.has("tail_forward_mm"):
		default_block["tail_z"] = -float(block.get("tail_forward_mm", 0.0)) / 1000.0
	if block.has("dock_offset_mm"):
		default_block["dock_y"] = float(block.get("dock_offset_mm", 0.0)) / 1000.0
	if not default_block.has("dock_scale"):
		default_block["dock_scale"] = 1.0
	rows["default"] = default_block
	var seats: Variant = block.get("tail_seat")
	if seats is Dictionary:
		for id: Variant in (seats as Dictionary).keys():
			var name := str(id)
			if name == "default" or name == "anon":
				continue
			var seat: Variant = (seats as Dictionary)[id]
			if not seat is Dictionary:
				continue
			var over: Variant = rows.get(name)
			if not over is Dictionary:
				over = {}
			var over_block: Dictionary = over
			for pair: Array in [["tail_y", "offset_y", 0.0], ["tail_z", "offset_z", 0.0],
					["dock_y", "dock_y", 0.0], ["dock_scale", "dock_scale", 1.0]]:
				var key := str(pair[0])
				if not over_block.has(key):
					over_block[key] = float(seat.get(str(pair[1]), float(pair[2])))
			rows[name] = over_block
	block["placement"] = rows
	block.erase("tail_seat")
	block.erase("tail_offset_mm")
	block.erase("tail_forward_mm")
	block.erase("dock_offset_mm")
	data["anatomy"] = block


## Move the old anatomy place and anon place rows into the one placement block. A row that already
## equals the resolved default is skipped, so only real overrides survive.
static func normalize_anatomy_placement(data: Dictionary, folder: String,
		default_block: Callable) -> Dictionary:
	migrate_tail_seat_placement(data)
	var mare_path := folder.path_join("anatomy_place.json")
	var anon_path := folder.path_join("anon_place.json")
	var imported_mare := ""
	var imported_anon := ""
	if FileAccess.file_exists(mare_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(mare_path))
		if parsed is Dictionary:
			var legacy := _rekey_ids(PLACEMENT.migrate_legacy(parsed))
			var base := legacy_placement_default(data, "anatomy.placement.default", default_block)
			for id: Variant in legacy.keys():
				var name := str(id)
				if name == "version":
					continue
				var row: Variant = legacy[id]
				if not row is Dictionary:
					continue
				var expected := PLACEMENT.merge(base,
					SHIPPED_DATA.characters_block("anatomy.placement." + name))
				var values := PLACEMENT.row_to_placement(row)
				var over := PLACEMENT.diff(PLACEMENT.sanitize(values, expected), expected)
				if over.is_empty():
					continue
				var existing: Variant = DOCUMENT.read_path(data, "anatomy.placement." + name, {})
				var merged := PLACEMENT.merge(expected, over)
				merged = PLACEMENT.merge(merged, existing)
				var final_over := PLACEMENT.diff(merged, expected)
				if not final_over.is_empty():
					DOCUMENT.write_path(data, "anatomy.placement." + name, final_over)
			imported_mare = mare_path
	if FileAccess.file_exists(anon_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(anon_path))
		if parsed is Dictionary:
			var base := legacy_placement_default(data, "anatomy.placement.anon", default_block)
			var values := PLACEMENT.row_to_placement(parsed)
			var over := PLACEMENT.diff(PLACEMENT.sanitize(values, base), base)
			if not over.is_empty():
				var existing: Variant = DOCUMENT.read_path(data, "anatomy.placement.anon", {})
				var merged := PLACEMENT.merge(base, over)
				merged = PLACEMENT.merge(merged, existing)
				var final_over := PLACEMENT.diff(merged, base)
				if not final_over.is_empty():
					DOCUMENT.write_path(data, "anatomy.placement.anon", final_over)
			imported_anon = anon_path
	# The player part has no X or pitch offset; drop keys an older save carried.
	var anon: Variant = DOCUMENT.read_path(data, "anatomy.placement.anon", null)
	if anon is Dictionary:
		(anon as Dictionary).erase("offset_x")
		(anon as Dictionary).erase("pitch_deg")
	return {"data": data, "mare_path": imported_mare, "anon_path": imported_anon}


static func legacy_placement_default(data: Dictionary, path: String,
		default_block: Callable) -> Dictionary:
	var base: Dictionary = default_block.call(path + ".")
	var raw: Variant = DOCUMENT.read_path(data, path, null)
	if raw is Dictionary:
		base = PLACEMENT.merge(base, raw)
	return base


static func archive(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var target := path + ".migrated"
	var index := 1
	while FileAccess.file_exists(target):
		index += 1
		target = "%s.migrated%d" % [path, index]
	var source_global := ProjectSettings.globalize_path(path)
	var target_global := ProjectSettings.globalize_path(target)
	if DirAccess.rename_absolute(source_global, target_global) != OK:
		L.warning("could not archive %s", [path])
		return
