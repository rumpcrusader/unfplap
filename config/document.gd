extends RefCounted
## The two player documents: their shapes, the settings/characters split, the shipped base with its
## validation, and the load that reads, migrates, merges and stamps them. The bytes belong to
## `file.gd` and the profile rules to `profile.gd`.

const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("config/document")

## The player data schema version. Bump it when a one-time migration step is added, so an old
## file runs that step exactly once.
const SCHEMA_VERSION := 11

## Whether the shipped documents can be used at all, the first problem found and how many were
## logged. A shipped-data fault is not a player-file fault: it stops the load instead of resetting.
static var _shipped_valid := true
static var _shipped_error := ""
static var _shipped_problems := 0


## Read one dotted path out of a settings dictionary, or `fallback` when it is absent.
static func read_path(data: Dictionary, path: String, fallback: Variant) -> Variant:
	var node: Variant = data
	for key: String in path.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(key):
			return fallback
		node = (node as Dictionary)[key]
	return node


static func write_path(root: Dictionary, path: String, value: Variant) -> void:
	var parts := path.split(".", false)
	if parts.is_empty():
		return
	var node: Dictionary = root
	for index: int in parts.size() - 1:
		var key := parts[index]
		var child: Variant = node.get(key)
		if not child is Dictionary:
			child = {}
			node[key] = child
		node = child
	node[parts[parts.size() - 1]] = value


## Remove one dotted path, leaving the rest of its block.
static func erase_path(data: Dictionary, path: String) -> void:
	var parts := path.split(".", false)
	if parts.is_empty():
		return
	var node: Dictionary = data
	for index: int in parts.size() - 1:
		var key := parts[index]
		var child: Variant = node.get(key)
		if not child is Dictionary:
			return
		node = child
	node.erase(parts[parts.size() - 1])


static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for key: Variant in over:
		var value: Variant = over[key]
		if value is Dictionary and out.get(key) is Dictionary:
			out[key] = merge(out[key], value)
		else:
			out[key] = value
	return out


static func same_set(a: Variant, b: Variant) -> bool:
	var left: Array = a if a is Array else []
	var right: Array = b if b is Array else []
	if left.size() != right.size():
		return false
	var seen: Dictionary = {}
	for item: Variant in left:
		seen[str(item)] = true
	for item: Variant in right:
		if not seen.has(str(item)):
			return false
	return true


## Only the preference keys that differ from `base`. Used both by the settings form and by the
## load-time normalization, so a saved profile never pins fields the player did not edit.
static func preferences_diff(values: Dictionary, base: Dictionary) -> Dictionary:
	var left := PREFERENCES.resolve(values)
	var right := PREFERENCES.resolve(base)
	var out: Dictionary = {}
	for key: String in ["intensity", "pattern", "warmth", "tolerance", "notes", "teat_size"]:
		if str(left.get(key, "")) != str(right.get(key, "")):
			out[key] = left[key]
	for key: String in ["touch", "talk", "dislikes"]:
		if not same_set(left.get(key, []), right.get(key, [])):
			out[key] = (left.get(key, []) as Array).duplicate()
	return out


## Only the keys a sparse block carries are compared. Resolving the whole block would fill the
## keys her template owns with the global default and pin them as player values.
static func preferences_present_diff(values: Dictionary, base: Dictionary) -> Dictionary:
	var left := PREFERENCES.resolve(values)
	var right := PREFERENCES.resolve(base)
	var out: Dictionary = {}
	for key: Variant in values.keys():
		var name := str(key)
		if not name in PREFERENCES.KEYS:
			continue
		if name in ["touch", "talk", "dislikes"]:
			if not same_set(left.get(name, []), right.get(name, [])):
				out[name] = (left.get(name, []) as Array).duplicate()
		elif str(left.get(name, "")) != str(right.get(name, "")):
			out[name] = left[name]
	return out


## The player's differences in the global `default` profile from the shipped one. An empty result
## means the file stores no `default` block at all.
static func default_profile_diff(resolved: Dictionary, shipped: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in resolved.keys():
		var name := str(key)
		var value: Variant = resolved[key]
		if name == "preferences" and value is Dictionary:
			var preference := preferences_diff(value, shipped.get(name, {}))
			if not preference.is_empty():
				out[name] = preference
			continue
		var diff: Variant = dict_diff(value, shipped.get(name, null))
		if diff != null:
			out[name] = diff
	return out


## The subset of `value` that differs from `reference`, or null when nothing does. Dictionaries
## recurse and numbers compare approximately, so a round-tripped default is not a difference.
static func dict_diff(value: Variant, reference: Variant) -> Variant:
	if value is Dictionary:
		var base: Dictionary = reference if reference is Dictionary else {}
		var out: Dictionary = {}
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			var diff: Variant = dict_diff((value as Dictionary)[key], base.get(name, null))
			if diff != null:
				out[name] = diff
		return out if not out.is_empty() else null
	if reference == null:
		return value
	return null if same_leaf(value, reference) else value


static func collect_leaves(value: Variant, prefix: String, out: Dictionary) -> void:
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			collect_leaves((value as Dictionary)[key],
				name if prefix.is_empty() else prefix + "." + name, out)
		return
	if not prefix.is_empty():
		out[prefix] = value


static func same_leaf(a: Variant, b: Variant) -> bool:
	var a_number := a is int or a is float
	var b_number := b is int or b is float
	if a_number or b_number:
		return a_number and b_number and is_equal_approx(float(a), float(b))
	if typeof(a) != typeof(b):
		return false
	return a == b


## A leaf-path diff between two settings documents, sorted and excluding the schema version.
static func migration_diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var old := {}
	var fresh := {}
	collect_leaves(before, "", old)
	collect_leaves(after, "", fresh)
	var changed: Array[String] = []
	var added: Array[String] = []
	var removed: Array[String] = []
	for path: String in fresh:
		if path == "version":
			continue
		if not old.has(path):
			added.append(path)
		elif not same_leaf(old[path], fresh[path]):
			changed.append(path)
	for path: String in old:
		if path == "version":
			continue
		if not fresh.has(path):
			removed.append(path)
	changed.sort()
	added.sort()
	removed.sort()
	return {"changed": changed, "added": added, "removed": removed}


## Move a schema-10 profile and its rows into the character file; a present file wins.
static func import_player(data: Dictionary, characters: Dictionary,
		characters_present: bool) -> Dictionary:
	var split := false
	var recovered := false
	var old_default: Variant = data.get("default")
	var old_characters: Variant = data.get("characters")
	if old_default is Dictionary or old_characters is Dictionary:
		if characters_present:
			recovered = true
		else:
			split = true
			if old_default is Dictionary:
				characters["default"] = (old_default as Dictionary).duplicate(true)
			if old_characters is Dictionary:
				characters["characters"] = (old_characters as Dictionary).duplicate(true)
		data.erase("default")
		data.erase("characters")
	var anatomy: Variant = data.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var kept: Dictionary = {}
			var rows: Dictionary = {}
			for key: Variant in (placement as Dictionary).keys():
				var id := str(key)
				if id == "default" or id == "anon":
					kept[id] = (placement as Dictionary)[key]
				else:
					rows[id] = (placement as Dictionary)[key]
			if not rows.is_empty():
				split = true
				var target: Variant = characters.get("anatomy")
				var target_block: Dictionary = target if target is Dictionary else {}
				var target_placement: Variant = target_block.get("placement")
				var target_rows: Dictionary = target_placement \
					if target_placement is Dictionary else {}
				for id: Variant in rows.keys():
					if not target_rows.has(id):
						target_rows[id] = rows[id]
				target_block["placement"] = target_rows
				characters["anatomy"] = target_block
			if kept.is_empty():
				(anatomy as Dictionary).erase("placement")
			else:
				(anatomy as Dictionary)["placement"] = kept
	drop_prompt_overrides(characters)
	return {"split": split, "recovered": recovered}


## Bring the character document's three blocks into the merged view.
static func attach_characters(data: Dictionary, characters: Dictionary) -> Dictionary:
	var default_block: Variant = characters.get("default")
	if default_block is Dictionary and not (default_block as Dictionary).is_empty():
		data["default"] = (default_block as Dictionary).duplicate(true)
	var roster: Variant = characters.get("characters")
	if roster is Dictionary and not (roster as Dictionary).is_empty():
		data["characters"] = (roster as Dictionary).duplicate(true)
	var anatomy: Variant = characters.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary and not (placement as Dictionary).is_empty():
			var target: Variant = data.get("anatomy")
			var target_block: Dictionary = target if target is Dictionary else {}
			var target_placement: Variant = target_block.get("placement")
			var rows: Dictionary = target_placement if target_placement is Dictionary else {}
			for id: Variant in (placement as Dictionary).keys():
				rows[str(id)] = (placement as Dictionary)[id]
			target_block["placement"] = rows
			data["anatomy"] = target_block
	return data


## Prompt overrides are gone; a block that carried them must not reach the new document.
static func drop_prompt_overrides(document: Dictionary) -> void:
	var default_block: Variant = document.get("default")
	if default_block is Dictionary:
		(default_block as Dictionary).erase("act_prompts")
		(default_block as Dictionary).erase("event_prompts")
	var roster: Variant = document.get("characters")
	if roster is Dictionary:
		for id: Variant in (roster as Dictionary).keys():
			var entry: Variant = (roster as Dictionary)[id]
			if entry is Dictionary:
				(entry as Dictionary).erase("act_prompts")
				(entry as Dictionary).erase("event_prompts")


## The declared values and the section state. The other player file carries the profile.
static func settings_document(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	out.erase("default")
	out.erase("characters")
	var anatomy: Variant = out.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var kept: Dictionary = {}
			for id: String in ["default", "anon"]:
				if (placement as Dictionary).has(id):
					kept[id] = (placement as Dictionary)[id]
			if kept.is_empty():
				(anatomy as Dictionary).erase("placement")
			else:
				(anatomy as Dictionary)["placement"] = kept
		if (anatomy as Dictionary).is_empty():
			out.erase("anatomy")
	out["version"] = SCHEMA_VERSION
	return out


## The player's character document. Empty when there is nothing to save, so no file is written.
static func characters_document(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var resolved: Variant = data.get("default")
	if resolved is Dictionary:
		var diff := default_profile_diff(resolved, SHIPPED_DATA.characters_block("default"))
		if not diff.is_empty():
			out["default"] = diff
	var roster: Variant = data.get("characters")
	if roster is Dictionary and not (roster as Dictionary).is_empty():
		out["characters"] = (roster as Dictionary).duplicate(true)
	var anatomy: Variant = data.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var rows: Dictionary = {}
			for key: Variant in (placement as Dictionary).keys():
				var id := str(key)
				if id == "default" or id == "anon":
					continue
				rows[id] = (placement as Dictionary)[key]
			if not rows.is_empty():
				out["anatomy"] = {"placement": rows}
	if out.is_empty():
		return {}
	out["version"] = SCHEMA_VERSION
	return out


static func fill_pose_defaults(template: Dictionary) -> Dictionary:
	var out: Dictionary = template.duplicate(true)
	var poses: Variant = out.get("poses", {})
	var merged: Dictionary = {}
	for pose_id: String in CATALOG.all():
		var over: Variant = (poses as Dictionary).get(pose_id, {}) if poses is Dictionary else {}
		var base: Dictionary = CATALOG.defaults(pose_id)
		merged[pose_id] = merge(base, over if over is Dictionary else {})
	out["poses"] = merged
	return out


# ---------------------------------------------------------------- the shipped base and the load
## The whole player-document load: both files read, imported and split, the character overrides
## normalised, the legacy placement folded in, the defined moves and version steps run, the
## undeclared keys swept, the migration reported, the shipped base merged and the schema stamped.
## An empty `data` means the shipped documents cannot be used, so no player file is migrated or read
## over them. The caller writes the pair and archives the two legacy paths.
static func load(paths: Dictionary, declarations: Array[TYPES.Declaration]) -> Dictionary:
	var base := shipped_base(declarations)
	if base.is_empty():
		return {"data": {}, "mare_path": "", "anon_path": ""}
	var path := str(paths["settings"])
	var stored := FILE_IO.read_pair(paths, SCHEMA_VERSION)
	var data: Dictionary = stored["settings"]
	var characters: Dictionary = stored["characters"]
	var moved := import_player(data, characters, bool(stored["characters_present"]))
	if bool(moved["split"]):
		characters = PROFILE.normalize_character_overrides(characters)
	if bool(moved["recovered"]):
		L.warning("kept the character data in %s and erased it from %s", [
			str(paths["characters"]), path])
	var file_version := int(stored["settings_version"])
	var before := attach_characters(data.duplicate(true), characters)
	data = attach_characters(data, characters)
	# A current file still imports a legacy placement file that appeared after the schema bump
	# (for example a copied profile); the caller archives the two files once its write succeeds.
	# The undeclared keys are swept last, so every defined move still finds its input.
	var legacy := MIGRATIONS.normalize_anatomy_placement(data, path.get_base_dir(),
		func(prefix: String) -> Dictionary:
			return default_block(declarations, prefix))
	data = legacy["data"]
	data = MIGRATIONS.migrate(data, file_version, declarations)
	log_migration(path, before, data, file_version)
	data = merge(base, data)
	data["version"] = SCHEMA_VERSION
	return {"data": data, "mare_path": legacy["mare_path"], "anon_path": legacy["anon_path"]}


## The default block under a dotted prefix, which the legacy placement import asks for per scope.
static func default_block(declarations: Array[TYPES.Declaration], prefix: String) -> Dictionary:
	var out: Dictionary = {}
	for d: TYPES.Declaration in declarations:
		if d.path.begins_with(prefix):
			write_path(out, d.path.substr(prefix.length()), d.default)
	return out


## The merged base document: the section state the code owns, the shipped settings and the shipped
## global profile. Every declaration's default is resolved from the same shipped settings document,
## so a missing or wrong-typed default is a shipped-data problem; an unusable shipped document
## answers an empty base.
static func shipped_base(declarations: Array[TYPES.Declaration]) -> Dictionary:
	var shipped := _shipped()
	for d: TYPES.Declaration in declarations:
		d.default = _shipped_value(d.path)
		if d.default != null and not _shipped_type_ok(d, d.default):
			_shipped_fail("wrong shipped default type for %s" % d.path)
			d.default = null
	_check_characters()
	if not _shipped_valid:
		return {}
	return merge(merge(_code_defaults(), shipped),
		{"default": SHIPPED_DATA.characters_block("default")})


## Whether the shipped documents can be used at all; the load reports this to its caller.
static func shipped_valid() -> bool:
	return _shipped_valid


## The shipped defaults document, parsed once by the defaults data module. Empty, plus one logged
## error per problem, when the file is missing or malformed; whether it is usable is tracked apart.
static func _shipped() -> Dictionary:
	var document := SHIPPED_DATA.settings()
	if not SHIPPED_DATA.valid():
		_shipped_fail(SHIPPED_DATA.error())
	return document


static func _shipped_value(path: String) -> Variant:
	var document := _shipped()
	if not SHIPPED_DATA.valid():
		return null
	var node: Variant = document
	for part: String in path.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(part):
			_shipped_fail("no shipped default for %s" % path)
			return null
		node = (node as Dictionary)[part]
	return node


## The shipped characters document is content, not settings, but the mod cannot resolve a mare
## without it; whether it parses is part of the shipped-data health.
static func _check_characters() -> void:
	SHIPPED_DATA.characters()
	if not SHIPPED_DATA.characters_valid():
		_shipped_fail(SHIPPED_DATA.characters_error())


## The JSON value must match the declaration kind. The schema test checks the same rules; this
## keeps a hand-edited or stale document from silently coercing at run time.
static func _shipped_type_ok(d: TYPES.Declaration, value: Variant) -> bool:
	match d.kind:
		TYPES.KIND_FLAG:
			return value is bool
		TYPES.KIND_NUM:
			return value is int or value is float
		TYPES.KIND_CHOICE:
			return value is String and d.options.has(value)
		TYPES.KIND_LIST:
			if not value is Array:
				return false
			for item: Variant in value:
				if not item is String or not d.options.has(item):
					return false
			return true
		TYPES.KIND_COLOR:
			return value is String and _is_hex_color(str(value))
	return false


static func _is_hex_color(value: String) -> bool:
	var re := RegEx.new()
	re.compile("^[0-9a-f]{6}([0-9a-f]{2})?$")
	return re.search(value.strip_edges().lstrip("#").to_lower()) != null


static func _shipped_fail(message: String) -> void:
	_shipped_problems += 1
	_shipped_valid = false
	if _shipped_error.is_empty():
		_shipped_error = message
	if _shipped_problems <= 8:
		L.error("%s", [message])
	elif _shipped_problems == 9:
		L.error("further shipped-default problems suppressed")


## The one block that is code rather than shipped data: the section state.
static func _code_defaults() -> Dictionary:
	# Built-in character templates are not materialized here: the profile merge seeds them, and
	# the saved `characters` block holds only the player's real differences. That is what lets a
	# provider pack update a default mare without overwriting a player's edits.
	return {"ui": {"sections": {}}}


## Report a migration only when it actually changed the player document. The merge adds the
## defaults, which is not a migration, so the diff runs on the migrated player data alone.
static func log_migration(path: String, before: Dictionary, after: Dictionary,
		file_version: int) -> void:
	var schema_changed := file_version != SCHEMA_VERSION
	var diff := migration_diff(before, after)
	var changed: Array = diff["changed"]
	var added: Array = diff["added"]
	var removed: Array = diff["removed"]
	var total := changed.size() + added.size() + removed.size()
	# A fresh profile has no player data to migrate; the empty `anatomy` block the structural
	# chain creates is not a migration.
	if before.is_empty():
		return
	if not schema_changed and total == 0:
		return
	if schema_changed:
		L.warning("migrated %s (schema %d -> %d)", [
			path, file_version, SCHEMA_VERSION])
	if total == 0:
		return
	var rows: Array = []
	for key: Variant in changed:
		rows.append("changed %s: %s -> %s" % [str(key), short_leaf(before, str(key)),
			short_leaf(after, str(key))])
	for key: Variant in added:
		rows.append("added %s: %s" % [str(key), short_leaf(after, str(key))])
	for key: Variant in removed:
		rows.append("removed %s: %s" % [str(key), short_leaf(before, str(key))])
	var lines := PackedStringArray()
	for index: int in mini(rows.size(), 12):
		lines.append("\t" + str(rows[index]))
	if rows.size() > 12:
		lines.append("\t… %d more" % (rows.size() - 12))
	L.warning("%d migration change%s (%d changed, %d added, %d removed)\n%s", [
		total, "" if total == 1 else "s", changed.size(), added.size(), removed.size(),
		"\n".join(lines)])


## One leaf value read back out of a document for the migration log.
static func short_leaf(data: Dictionary, path: String) -> String:
	var value: Variant = read_path(data, path, null)
	if value == null:
		return "null"
	var text := JSON.stringify(value)
	return text if text.length() <= 80 else text.substr(0, 79) + "…"
