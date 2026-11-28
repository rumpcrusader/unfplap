extends "res://mods/unfplap/tests/support/suite.gd"
## The two player documents as shapes: the settings/characters split, the sparse differences, the
## shipped characters schema, the schema-version diff and the load-time recovery of a bad file.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_document.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const DEFAULTS := preload("res://mods/unfplap/shared/defaults_data.gd")
const POSE_CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const CHARACTERS := preload("res://mods/unfplap/config/roster.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")


func run() -> void:
	_check_shipped_settings()
	_check_characters()
	_check_player_document()
	_check_import()
	_check_typed_rows()
	_check_migration_diff()
	_check_player_file_recovery()
	_check_player_split()
	_check_player_recovery()
	if failures == 0:
		print("CONFIG_DOCUMENT_PASS")
	finish()


## The shipped settings document is the declared value set: no profile and no character block,
## and the loader reads the same file the schema test does.
func _check_shipped_settings() -> void:
	var text := FileAccess.get_file_as_string("res://mods/unfplap/config/settings.json")
	check(not text.is_empty(), "the shipped settings document exists")
	var parsed: Variant = JSON.parse_string(text)
	check(parsed is Dictionary, "the shipped settings document is a JSON object")
	var document: Dictionary = parsed if parsed is Dictionary else {}
	check(not document.has("default"),
		"the shipped settings document holds no profile block")
	check(not document.has("characters"),
		"the shipped settings document holds no character block")
	check(_flatten_paths(DEFAULTS.document()) == _flatten_paths(document),
		"the settings loader reads the shipped settings document")


## The global `default` profile: three timing numbers, the preference schema and the pose schema.
## It never asserts a value.
func _check_default_profile(profile: Variant) -> void:
	check(profile is Dictionary, "the characters document has a global default profile")
	if not profile is Dictionary:
		return
	var block: Dictionary = profile
	for key: String in ["smack_zone_radius", "aftercare_min", "cue_gap"]:
		check(block.get(key) is int or block.get(key) is float,
			"default.%s is a number" % key)
	var preferences: Variant = block.get("preferences")
	check(preferences is Dictionary, "default.preferences is a block")
	if preferences is Dictionary:
		# The shipped profile carries the fields a player file inherits. A field whose neutral
		# value is the resolver's own fallback (the teat size's `auto`) may be absent; it still
		# resolves, so the schema check runs on the resolver's output.
		for key: Variant in (preferences as Dictionary).keys():
			check(str(key) in PREFERENCES.KEYS,
				"default.preferences has no unknown field: %s" % str(key))
		var resolved: Dictionary = PREFERENCES.resolve({})
		for key: String in PREFERENCES.KEYS:
			check(resolved.has(key), "the profile resolver fills %s" % key)
		check(str(resolved.get("teat_size", "")) == "auto",
			"an unsaved profile keeps the automatic teat size")
		check(str((preferences as Dictionary).get("intensity", ""))
			in PREFERENCES.INTENSITIES, "default.preferences.intensity is an option")
		check(str((preferences as Dictionary).get("pattern", ""))
			in PREFERENCES.PATTERNS, "default.preferences.pattern is an option")
		check(str((preferences as Dictionary).get("warmth", ""))
			in PREFERENCES.WARMTHS, "default.preferences.warmth is an option")
		check(str((preferences as Dictionary).get("tolerance", ""))
			in PREFERENCES.TOLERANCES, "default.preferences.tolerance is an option")
		for key: String in ["touch", "dislikes", "talk"]:
			check((preferences as Dictionary).get(key) is Array,
				"default.preferences.%s is a list" % key)
		check((preferences as Dictionary).get("notes") is String,
			"default.preferences.notes is text")
	var poses: Variant = block.get("poses")
	check(poses is Dictionary, "default.poses is a block")
	if poses is Dictionary:
		var pose_ids: Array = (poses as Dictionary).keys()
		pose_ids.sort()
		var expected_poses: Array = POSE_CATALOG.all().duplicate()
		expected_poses.sort()
		check(pose_ids == expected_poses, "default.poses has exactly the catalog poses")
		for pose_id: String in POSE_CATALOG.all():
			var row: Variant = (poses as Dictionary).get(pose_id, {})
			check(row is Dictionary, "default.poses.%s is a block" % pose_id)
			if not row is Dictionary:
				continue
			var row_keys: Array = (row as Dictionary).keys()
			row_keys.sort()
			var expected_keys: Array = POSE_CATALOG.POSE_KEYS[pose_id].duplicate()
			expected_keys.sort()
			check(row_keys == expected_keys, "default.poses.%s has the pose schema" % pose_id)
			for key: Variant in (row as Dictionary).keys():
				if str(key) == "gaps":
					continue
				var value: Variant = (row as Dictionary)[key]
				check(value is int or value is float,
					"default.poses.%s.%s is a number" % [pose_id, str(key)])
			if pose_id == POSE_CATALOG.STANDING:
				var gaps: Variant = (row as Dictionary).get("gaps")
				check(gaps is Dictionary, "default.poses.standing.gaps is a block")
				if gaps is Dictionary:
					var gap_keys: Array = (gaps as Dictionary).keys()
					gap_keys.sort()
					var expected_gaps: Array = POSE_CATALOG.GAP_KEYS.duplicate()
					expected_gaps.sort()
					check(gap_keys == expected_gaps,
						"the standing gaps hold exactly the four sizes")


## The characters document holds the global profile, the per-mare templates and the placement
## rows. It is validated here and must never appear in the settings document or the player file.
func _check_characters() -> void:
	var characters := DEFAULTS.characters()
	check(not characters.is_empty(), "the shipped characters document exists")
	check(DEFAULTS.characters_valid(), "the shipped characters document parses")
	check(not characters.has("act_prompts"), "the characters document has no prompt catalog")
	check(not characters.has("event_prompts"), "the characters document has no event prompts")
	check(not characters.has("character_templates"),
		"the characters document has no template catalog")
	var settings_document := DEFAULTS.document()
	check(not settings_document.has("act_prompts"),
		"the settings document has no prompt catalog")
	check(not settings_document.has("characters"),
		"the settings document has no character block")
	check(not DOCUMENT.settings_document(C._read()).has("characters"),
		"the player document has no character block")
	_check_default_profile(characters.get("default"))

	var templates: Variant = characters.get("characters")
	check(templates is Dictionary, "the characters document has a characters block")
	if templates is Dictionary:
		var ids: Array = (templates as Dictionary).keys()
		ids.sort()
		var expected_ids: Array = CHARACTERS.ORDER.duplicate()
		expected_ids.sort()
		check(ids == expected_ids, "the characters block covers the whole roster")
		var bad_blocks: Array = []
		var bad_fields: Array = []
		var bad_preferences: Array = []
		var bad_preference_fields: Array = []
		var bad_pose_blocks: Array = []
		var bad_pose_ids: Array = []
		for id: Variant in ids:
			var entry: Variant = (templates as Dictionary)[id]
			if not entry is Dictionary:
				bad_blocks.append(str(id))
				continue
			for key: Variant in (entry as Dictionary).keys():
				if not str(key) in PROVIDERS.TEMPLATE_KEYS:
					bad_fields.append("%s.%s" % [str(id), str(key)])
			var preferences: Variant = (entry as Dictionary).get("preferences")
			if not preferences is Dictionary:
				bad_preferences.append(str(id))
			else:
				for key: Variant in (preferences as Dictionary).keys():
					if not str(key) in PREFERENCES.KEYS:
						bad_preference_fields.append("%s.preferences.%s"
							% [str(id), str(key)])
			var poses: Variant = (entry as Dictionary).get("poses", {})
			if not poses is Dictionary:
				bad_pose_blocks.append(str(id))
			else:
				for pose_id: Variant in (poses as Dictionary).keys():
					if not str(pose_id) in POSE_CATALOG.all():
						bad_pose_ids.append("%s.poses.%s" % [str(id), str(pose_id)])
		check(bad_blocks.is_empty(), "every character template is a block: %s"
			% str(bad_blocks))
		check(bad_fields.is_empty(), "every template key is a template field: %s"
			% str(bad_fields))
		check(bad_preferences.is_empty(), "every template has preferences: %s"
			% str(bad_preferences))
		check(bad_preference_fields.is_empty(), "every preference key is a profile field: %s"
			% str(bad_preference_fields))
		check(bad_pose_blocks.is_empty(), "every template poses block is a block: %s"
			% str(bad_pose_blocks))
		check(bad_pose_ids.is_empty(), "every template pose is a catalog pose: %s"
			% str(bad_pose_ids))

	var anatomy: Variant = characters.get("anatomy", {})
	var placement: Variant = (anatomy as Dictionary).get("placement") \
		if anatomy is Dictionary else null
	check(placement is Dictionary, "the characters document has a placement block")
	if placement is Dictionary:
		var reserved_ids: Array = []
		var bad_blocks: Array = []
		var bad_keys: Array = []
		var bad_values: Array = []
		for id: Variant in (placement as Dictionary).keys():
			if str(id) in PROVIDERS.RESERVED_IDS:
				reserved_ids.append(str(id))
			var row: Variant = (placement as Dictionary)[id]
			if not row is Dictionary:
				bad_blocks.append(str(id))
				continue
			for key: Variant in (row as Dictionary).keys():
				if not str(key) in PLACEMENT.KEYS:
					bad_keys.append("%s.%s" % [str(id), str(key)])
				var value: Variant = (row as Dictionary)[key]
				if not (value is int or value is float):
					bad_values.append("%s.%s" % [str(id), str(key)])
		check(reserved_ids.is_empty(), "no placement row is a reserved id: %s"
			% str(reserved_ids))
		check(bad_blocks.is_empty(), "every placement row is a block: %s" % str(bad_blocks))
		check(bad_keys.is_empty(), "every placement key is a placement key: %s"
			% str(bad_keys))
		check(bad_values.is_empty(), "every placement value is a number: %s"
			% str(bad_values))


## The player files split by kind: declared settings in `settings.json`, the profile differences
## and the per-mare rows in `characters.json`. An untouched profile writes no character file.
func _check_player_document() -> void:
	var shipped: Dictionary = C._defaults()
	var untouched := DOCUMENT.settings_document(shipped)
	check(not untouched.has("default"), "an untouched profile stores no default block")
	check(int(untouched.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the settings document carries the current schema")
	check(untouched.has("debug_mode"), "declared settings stay materialised")
	check(not untouched.has("characters"), "the settings document has no character block")
	check(DOCUMENT.characters_document(shipped).is_empty(),
		"an untouched profile writes no character document")

	var changed := shipped.duplicate(true)
	var profile: Dictionary = changed["default"]
	(profile["preferences"] as Dictionary)["intensity"] = "rough"
	(profile["poses"]["standing"] as Dictionary)["bow"] = 3.5
	var settings_doc := DOCUMENT.settings_document(changed)
	check(not settings_doc.has("default"), "a changed profile stays out of the settings document")
	var characters := DOCUMENT.characters_document(changed)
	check(int(characters.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the character document carries the current schema")
	var diff: Dictionary = characters.get("default", {})
	var preference: Dictionary = diff.get("preferences", {})
	check(str(preference.get("intensity", "")) == "rough",
		"a changed preference is stored in the character document")
	check(not preference.has("notes"), "an untouched preference key is not pinned")
	var standing: Dictionary = (diff.get("poses", {}) as Dictionary).get("standing", {})
	check(near(float(standing.get("bow", 0.0)), 3.5), "a changed pose value is stored")
	check(not standing.has("foreleg"), "an untouched pose key is not pinned")

	var merged := DOCUMENT.merge(shipped, DOCUMENT.attach_characters(settings_doc, characters))
	check(near(float((merged["default"]["poses"]["standing"] as Dictionary)["bow"]), 3.5),
		"the sparse default merges back to the resolved value")
	check(str((merged["default"]["preferences"] as Dictionary).get("notes", ""))
		== str((shipped["default"]["preferences"] as Dictionary).get("notes", "")),
		"the sparse default keeps the shipped preference it did not change")

	var placed := changed.duplicate(true)
	var anatomy: Dictionary = placed["anatomy"]
	var rows: Dictionary = anatomy["placement"]
	rows["fluttershy"] = {"tail_y": 0.021}
	var split_settings := DOCUMENT.settings_document(placed)
	var kept: Dictionary = (split_settings.get("anatomy", {}) as Dictionary).get("placement", {})
	check(kept.has("default") and kept.has("anon"),
		"the declared placement rows stay in the settings document")
	check(not kept.has("fluttershy"), "a per-mare placement row leaves the settings document")
	var split_characters := DOCUMENT.characters_document(placed)
	var moved: Dictionary = (split_characters.get("anatomy", {}) as Dictionary).get("placement", {})
	check(moved.has("fluttershy") and not moved.has("default") and not moved.has("anon"),
		"the character document holds only the per-mare placement rows")


## A schema-10 character block moves into the character document and normalizes once; a current
## character document is not normalized a second time.
func _check_import() -> void:
	var full: Dictionary = CHARACTERS.TEMPLATES["fluttershy"].duplicate(true)
	var moved: Dictionary = {}
	var imported := DOCUMENT.import_player({"characters": {"fluttershy": full}}, moved, false)
	check(bool(imported["split"]), "a schema-10 character block imports")
	if bool(imported["split"]):
		moved = PROFILE.normalize_character_overrides(moved)
	check(not moved.has("characters") or (moved["characters"] as Dictionary).is_empty(),
		"an imported full-template file normalizes once")
	var current: Dictionary = {"characters": {"fluttershy": full}}
	var ignored := DOCUMENT.import_player({}, current, true)
	check(not bool(ignored["split"])
		and (current.get("characters", {}) as Dictionary).has("fluttershy"),
		"a current character document is not normalized twice")


## Every leaf path of a nested settings document.
func _flatten_paths(value: Variant, prefix := "") -> Dictionary:
	var out: Dictionary = {}
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			var path := name if prefix.is_empty() else prefix + "." + name
			out.merge(_flatten_paths((value as Dictionary)[key], path))
	else:
		out[prefix] = value
	return out


## The typed wrapper is the JSON edge: a round trip keeps the values and the nested block.
func _check_typed_rows() -> void:
	var document := {"intensity": "soft", "count": 2, "ratio": 0.5, "on": true,
		"nested": {"acts": false, "label": "x"}, "list": [1, 2]}
	var parsed: Variant = JSON.parse_string(JSON.stringify(document))
	check(parsed is Dictionary, "the settings document round-trips through JSON")
	var data: Dictionary = parsed if parsed is Dictionary else {}
	var rows := TYPES.Block.of(data)
	check(rows.str_value("intensity") == "soft", "the wrapper reads a string")
	check(rows.num("count") == 2.0 and near(rows.num("ratio"), 0.5),
		"the wrapper reads a number")
	check(rows.bool_value("on") and not rows.bool_value("missing"),
		"the wrapper reads a bool")
	check(rows.str_value("missing", "fallback") == "fallback",
		"a missing value takes the fallback")
	check(rows.has("nested") and not rows.has("absent"), "the wrapper answers presence")
	check(not rows.rows("nested").bool_value("acts", true),
		"the wrapper reads a nested document")
	check(rows.rows("absent").raw().is_empty(), "an absent nested document reads as empty")
	var keys := rows.keys()
	check(keys.size() == document.size() and "nested" in keys,
		"the wrapper lists the document keys")
	check(rows.raw() == parsed, "the wrapper hands back the same document")


## The migration log is a leaf-path diff: changed, added and removed paths, with `version` ignored.
func _check_migration_diff() -> void:
	var before := {"version": 3, "controls": {"act_key": "o"}, "thrust": {"travel": 0.5},
		"old": {"radius": 0.4}}
	var after := {"version": 9, "controls": {"act_key": 54.0}, "thrust": {"travel": 0.5},
		"jiggle": {"radius": 0.4}}
	var diff := DOCUMENT.migration_diff(before, after)
	check(diff["changed"] == ["controls.act_key"], "the diff names a changed leaf")
	check(diff["added"] == ["jiggle.radius"], "the diff names an added leaf")
	check(diff["removed"] == ["old.radius"], "the diff names a removed leaf")
	check(not (diff["changed"] as Array).has("version") and not (diff["added"] as Array).has("version"),
		"the schema version is not a migration change")
	var empty := DOCUMENT.migration_diff({}, {})
	check((empty["changed"] as Array).is_empty() and (empty["added"] as Array).is_empty()
		and (empty["removed"] as Array).is_empty(), "an unchanged document has no changes")


## An unreadable, malformed or newer player file is preserved, logged and replaced by a fresh
## document built from the shipped defaults.
func _check_player_file_recovery() -> void:
	var folder := "user://mods/data/unfplap"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder.path_join("settings.json")
	var characters_path := folder.path_join("characters.json")
	_clear_settings_backups(folder)
	if FileAccess.file_exists(characters_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(characters_path))

	var broken := FileAccess.open(path, FileAccess.WRITE)
	broken.store_string("{ broken")
	broken.close()
	C._reload()
	var backups := _settings_backups(folder)
	check(backups.size() == 1, "a malformed player file is preserved once")
	if backups.size() == 1:
		check(FileAccess.get_file_as_string(backups[0]).contains("broken"),
			"the malformed text is preserved")
	check(not C._read().is_empty(), "a malformed player file falls back to the defaults")
	check(_settings_version(path) == DOCUMENT.SCHEMA_VERSION,
		"a malformed player file is replaced by a current document")
	_clear_settings_backups(folder)

	var newer := {"version": DOCUMENT.SCHEMA_VERSION + 1, "debug_mode": true}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(newer, "\t") + "\n")
	file.close()
	C._reload()
	backups = _settings_backups(folder)
	check(backups.size() == 1, "a newer player file is preserved once")
	if backups.size() == 1:
		var backup_data: Variant = JSON.parse_string(
			FileAccess.get_file_as_string(backups[0]))
		check(backup_data is Dictionary
			and int((backup_data as Dictionary).get("version", 0)) == DOCUMENT.SCHEMA_VERSION + 1,
			"the newer schema is preserved")
	check(_settings_version(path) == DOCUMENT.SCHEMA_VERSION,
		"a newer player file is replaced by a current document")
	_clear_settings_backups(folder)

	# A malformed character file is preserved; the settings document still supplies its profile.
	var partial := {"version": DOCUMENT.SCHEMA_VERSION, "debug_mode": true,
		"characters": {"fluttershy": {"preferences": {"intensity": "soft"}}}}
	_write_json(path, partial)
	var broken_characters := FileAccess.open(characters_path, FileAccess.WRITE)
	broken_characters.store_string("{ broken")
	broken_characters.close()
	C._reload()
	var character_backups := _character_backups(folder)
	check(character_backups.size() == 1, "a malformed character file is preserved once")
	check(C.char("fluttershy").preferences.str_value("intensity", "") == "soft",
		"the settings profile moves into a fresh character file")
	var rebuilt := _read_json(characters_path)
	check(((rebuilt.get("characters", {}) as Dictionary).has("fluttershy")),
		"the moved profile is written to the character file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(characters_path))
	_clear_character_backups(folder)


## A schema-10 player document splits once: the profile and the per-mare rows move to
## characters.json, the prompt overrides go, and the settings file keeps its declared blocks.
func _check_player_split() -> void:
	var folder := "user://mods/data/unfplap"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder.path_join("settings.json")
	var characters_path := folder.path_join("characters.json")
	_clear_settings_backups(folder)
	if FileAccess.file_exists(characters_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(characters_path))
	var old := {
		"version": DOCUMENT.SCHEMA_VERSION - 1,
		"debug_mode": true,
		"default": {
			"preferences": {"intensity": "rough"},
			"act_prompts": {"cue": ["old"]},
			"event_prompts": {"climax": "old"},
		},
		"characters": {
			"fluttershy": {"preferences": {"intensity": "soft"},
				"act_prompts": {"cue": ["old"]}},
		},
		"anatomy": {"placement": {
			"default": {"offset_x": 0.01},
			"anon": {"scale": 1.1},
			"fluttershy": {"tail_y": 0.02},
		}},
	}
	_write_json(path, old)
	C._reload()
	var settings_file := _read_json(path)
	check(int(settings_file.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the split writes a current settings document")
	check(not settings_file.has("default") and not settings_file.has("characters"),
		"the settings document holds no character blocks after the split")
	var kept: Dictionary = (settings_file.get("anatomy", {}) as Dictionary).get("placement", {})
	check(kept.has("default") and kept.has("anon"),
		"the declared placement rows stay in the settings document")
	check(not kept.has("fluttershy"), "a per-mare placement row leaves the settings document")
	var characters_file := _read_json(characters_path)
	check(int(characters_file.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the split writes a current character document")
	var default_block: Dictionary = characters_file.get("default", {})
	check(not default_block.has("act_prompts") and not default_block.has("event_prompts"),
		"the default prompt overrides are gone")
	check(str((default_block.get("preferences", {}) as Dictionary).get("intensity", ""))
		== "rough", "the default profile difference moves")
	var roster: Dictionary = characters_file.get("characters", {})
	check(not (roster.get("fluttershy", {}) as Dictionary).has("act_prompts"),
		"a character's prompt overrides are gone")
	var anatomy_block: Dictionary = characters_file.get("anatomy", {})
	var placement: Dictionary = anatomy_block.get("placement", {})
	check(placement.has("fluttershy"), "the per-mare placement row moves")
	check(C.char("fluttershy").preferences.str_value("intensity", "") == "soft",
		"the moved profile is live")
	check(near(float(C.char("fluttershy").placement_for("").raw()["tail_y"]), 0.02),
		"the moved placement is live")

	# A current pair reloads with no migration: the second load writes the same bytes.
	var settings_before := FileAccess.get_file_as_string(path)
	var characters_before := FileAccess.get_file_as_string(characters_path)
	C._reload()
	check(FileAccess.get_file_as_string(path) == settings_before,
		"a current settings document reloads unchanged")
	check(FileAccess.get_file_as_string(characters_path) == characters_before,
		"a current character document reloads unchanged")
	var current := _read_json(path)
	check(MIGRATIONS.migrate(current.duplicate(true), DOCUMENT.SCHEMA_VERSION) == current,
		"a current file runs no migration step")


## Both files present is a recovery: the new character document wins and the old copies in the
## settings document are erased.
func _check_player_recovery() -> void:
	var folder := "user://mods/data/unfplap"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder.path_join("settings.json")
	var characters_path := folder.path_join("characters.json")
	_write_json(path, {"version": DOCUMENT.SCHEMA_VERSION, "debug_mode": false,
		"default": {"preferences": {"intensity": "rough"}},
		"characters": {"fluttershy": {"preferences": {"intensity": "rough"}}}})
	_write_json(characters_path, {"version": DOCUMENT.SCHEMA_VERSION,
		"default": {"preferences": {"intensity": "soft"}},
		"characters": {"fluttershy": {"preferences": {"intensity": "soft"}}}})
	C._reload()
	var settings_file := _read_json(path)
	check(not settings_file.has("default") and not settings_file.has("characters"),
		"the recovery erases the old copies from the settings document")
	check(C.char("fluttershy").preferences.str_value("intensity", "") == "soft",
		"the new character document wins the recovery")
	var characters_file := _read_json(characters_path)
	var roster: Dictionary = characters_file.get("characters", {})
	var profile: Dictionary = (roster.get("fluttershy", {}) as Dictionary).get("preferences", {})
	check(str(profile.get("intensity", "")) == "soft",
		"the recovered character document is kept")


func _write_json(path: String, data: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.close()


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _settings_backups(folder: String) -> Array:
	var out: Array = []
	for name: String in DirAccess.get_files_at(ProjectSettings.globalize_path(folder)):
		if name.begins_with("settings.json.") and name.ends_with(".invalid"):
			out.append(folder.path_join(name))
	return out


func _character_backups(folder: String) -> Array:
	var out: Array = []
	for name: String in DirAccess.get_files_at(ProjectSettings.globalize_path(folder)):
		if name.begins_with("characters.json.") and name.ends_with(".invalid"):
			out.append(folder.path_join(name))
	return out


func _clear_character_backups(folder: String) -> void:
	for path: String in _character_backups(folder):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _clear_settings_backups(folder: String) -> void:
	for name: String in DirAccess.get_files_at(ProjectSettings.globalize_path(folder)):
		if name.begins_with("settings.json.") and name.ends_with(".invalid"):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))


func _settings_version(path: String) -> int:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return int((parsed as Dictionary).get("version", 0))
	return -1
