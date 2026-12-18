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
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const POSE_CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")


func run() -> void:
	_check_shipped_settings()
	_check_shipped_base()
	_check_characters()
	_check_player_document()
	_check_load_pipeline()
	_check_import()
	_check_migration_diff()
	_check_player_file_recovery()
	_check_player_split()
	_check_player_recovery()
	_check_id_migration()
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


## The shipped base is the shipped settings, the shipped global profile and the section state the
## code owns; every declaration takes its default from the same document.
func _check_shipped_base() -> void:
	var base := DOCUMENT.shipped_base(C._decl_order)
	check(not base.is_empty(), "the shipped base builds from the shipped documents")
	check(DOCUMENT.shipped_valid(), "the shipped documents are usable")
	var ui: Variant = base.get("ui")
	check(ui is Dictionary and (ui as Dictionary).has("sections"),
		"the shipped base carries the code-owned section state")
	var profile: Variant = base.get("default")
	check(profile is Dictionary and not (profile as Dictionary).is_empty(),
		"the shipped base carries the global profile")
	var missing: Array = []
	for d: TYPES.Declaration in C._decl_order:
		if DOCUMENT.read_path(base, d.path, null) == null:
			missing.append(d.path)
	check(missing.is_empty(), "every declaration's path is in the shipped base: %s"
		% str(missing))
	var resolved: Array = []
	for d: TYPES.Declaration in C._decl_order:
		if d.default == null:
			resolved.append(d.path)
	check(resolved.is_empty(), "every declaration resolved its shipped default: %s"
		% str(resolved))


## The load pipeline answers one merged document from a fresh folder, an existing pair, a corrupt
## file and a schema-10 split, and leaves the writing to its caller.
func _check_load_pipeline() -> void:
	var root := "user://config_load"

	var fresh_paths := _pair(root.path_join("fresh"))
	var fresh := DOCUMENT.load(fresh_paths, C._decl_order)
	var fresh_data: Dictionary = fresh["data"]
	check(not fresh_data.is_empty(), "a fresh player loads the shipped base")
	check(int(fresh_data.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"a fresh load stamps the schema")
	check(fresh_data.has("debug_mode"), "a fresh load materialises a declared setting")
	check(not fresh_data.has("characters"), "a fresh load carries no character block")
	check(str(fresh["mare_path"]).is_empty() and str(fresh["anon_path"]).is_empty(),
		"a fresh load imports no legacy placement")
	check(not FileAccess.file_exists(fresh_paths["settings"]),
		"a load leaves the writing to its caller")

	var existing_paths := _pair(root.path_join("existing"))
	_write_json(existing_paths["settings"], {"version": DOCUMENT.SCHEMA_VERSION,
		"debug_mode": true, "old": {"radius": 0.4}})
	_write_json(existing_paths["characters"], {"version": DOCUMENT.SCHEMA_VERSION,
		"characters": {"fluttershy": {"preferences": {"intensity": "soft"}}}})
	var existing := DOCUMENT.load(existing_paths, C._decl_order)
	var existing_data: Dictionary = existing["data"]
	check(bool(existing_data.get("debug_mode", false)),
		"an existing player keeps the saved value")
	check(not existing_data.has("old"), "an existing player drops an undeclared block")
	check((existing_data.get("characters", {}) as Dictionary).has("fluttershy"),
		"an existing player keeps the character document")
	check(int(existing_data.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"an existing player is stamped current")

	var corrupt_folder := root.path_join("corrupt")
	var corrupt_paths := _pair(corrupt_folder)
	_write_text(corrupt_paths["settings"], "{ broken")
	var corrupt := DOCUMENT.load(corrupt_paths, C._decl_order)
	check(not (corrupt["data"] as Dictionary).is_empty(),
		"a corrupt settings file falls back to the shipped base")
	check(_backups_in(corrupt_folder, "settings.json").size() == 1,
		"a corrupt settings file is preserved once by the load")
	check(not FileAccess.file_exists(corrupt_paths["settings"]),
		"the preserved settings file is free for the fresh write")

	var split_paths := _pair(root.path_join("split"))
	_write_json(split_paths["settings"], {
		"version": 10,
		"debug_mode": true,
		"default": {"preferences": {"intensity": "rough"},
			"act_prompts": {"cue": ["old"]}},
		"characters": {"fluttershy": {"preferences": {"intensity": "soft"}}},
		"anatomy": {"placement": {"default": {"offset_x": 0.01},
			"anon": {"scale": 1.1}, "fluttershy": {"tail_y": 0.02}}},
	})
	var split := DOCUMENT.load(split_paths, C._decl_order)
	var split_data: Dictionary = split["data"]
	var split_profile: Dictionary = split_data.get("default", {})
	check(str((split_profile.get("preferences", {}) as Dictionary).get("intensity", ""))
		== "rough", "a schema-10 default profile reaches the merged document")
	check(not split_profile.has("act_prompts"),
		"a schema-10 prompt override is dropped by the load")
	var split_settings := DOCUMENT.settings_document(split_data)
	check(not split_settings.has("default") and not split_settings.has("characters"),
		"the split keeps the profile out of the settings document")
	var kept: Dictionary = (split_settings.get("anatomy", {}) as Dictionary).get("placement", {})
	check(kept.has("default") and kept.has("anon") and not kept.has("fluttershy"),
		"the split keeps the declared placement rows in the settings document")
	var split_characters := DOCUMENT.characters_document(split_data)
	var roster: Dictionary = split_characters.get("characters", {})
	check(str(((roster.get("fluttershy", {}) as Dictionary).get("preferences", {})
		as Dictionary).get("intensity", "")) == "soft",
		"the split moves the per-mare profile to the character document")
	var moved: Dictionary = (split_characters.get("anatomy", {}) as Dictionary).get("placement", {})
	check(moved.has("fluttershy") and not moved.has("default") and not moved.has("anon"),
		"the split moves the per-mare placement row")


## The two player paths under one folder.
func _pair(folder: String) -> Dictionary:
	return {"settings": folder.path_join("settings.json"),
		"characters": folder.path_join("characters.json")}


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
	var characters := SHIPPED_DATA.characters()
	check(not characters.is_empty(), "the shipped characters document exists")
	check(SHIPPED_DATA.characters_valid(), "the shipped characters document parses")
	check(not characters.has("act_prompts"), "the characters document has no prompt catalog")
	check(not characters.has("event_prompts"), "the characters document has no event prompts")
	check(not characters.has("character_templates"),
		"the characters document has no template catalog")
	var settings_document := SHIPPED_DATA.settings()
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
		var expected_ids: Array = PROFILE.TEMPLATES.keys()
		expected_ids.sort()
		check(ids == expected_ids, "the characters block covers every shipped template")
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
	var shipped: Dictionary = DOCUMENT.shipped_base(C._decl_order)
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
	var full: Dictionary = PROFILE.TEMPLATES["fluttershy"].duplicate(true)
	var moved: Dictionary = {}
	var imported := DOCUMENT.import_player({"characters": {"fluttershy": full}}, moved, false)
	check(bool(imported["split"]), "a schema-10 character block imports")
	var current: Dictionary = {"characters": {"fluttershy": full}}
	var ignored := DOCUMENT.import_player({}, current, true)
	check(not bool(ignored["split"])
		and (current.get("characters", {}) as Dictionary).has("fluttershy"),
		"a current character document is not normalized twice")


## Every leaf path of a nested settings document.
## The migration log is a leaf-path diff: changed, added and removed paths, with `version` ignored.
func _check_migration_diff() -> void:
	var before := {"version": 3, "controls": {"act_key": "o"}, "thrust": {"orientation": "up"},
		"old": {"radius": 0.4}}
	var after := {"version": 9, "controls": {"act_key": 54.0}, "thrust": {"orientation": "up"},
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
	check(str(C.char("fluttershy").preferences.get("intensity", "")) == "soft",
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
		"version": 10,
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
	check(str(C.char("fluttershy").preferences.get("intensity", "")) == "soft",
		"the moved profile is live")
	check(near(float(C.char("fluttershy").placement_for("").get("tail_y", 0.0)), 0.02),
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
	check(MIGRATIONS.migrate(current.duplicate(true), DOCUMENT.SCHEMA_VERSION,
		C._decl_order) == current, "a current file runs no migration step")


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
	check(str(C.char("fluttershy").preferences.get("intensity", "")) == "soft",
		"the new character document wins the recovery")
	var characters_file := _read_json(characters_path)
	var roster: Dictionary = characters_file.get("characters", {})
	var profile: Dictionary = (roster.get("fluttershy", {}) as Dictionary).get("preferences", {})
	check(str(profile.get("intensity", "")) == "soft",
		"the recovered character document is kept")


## A schema-12 pair written under the game's spellings comes back to the stable ids, keeps every
## value and the retired resident, and the reload writes the stable keys. An older schema that
## already carries stable keys passes through.
func _check_id_migration() -> void:
	var root := "user://config_id_migration"
	var paths := _pair(root.path_join("canonical"))
	var settings := {
		"version": 12,
		"debug_mode": true,
		"anatomy": {"placement": {
			"default": {"offset_x": 0.01},
			"anon": {"scale": 1.2},
			"applesack": {"tail_y": 0.04},
			"rarity": {"dock_y": 0.01},
			"charity": {"dock_y": 0.02},
		}},
	}
	var characters := {
		"version": 12,
		"characters": {
			"flustershy": {"preferences": {"intensity": "soft", "notes": "kept"},
				"consent": {"public": true}},
			"charity": {"cue_gap": 22.0},
			"rarity": {"cue_gap": 21.0},
			"applejack": {"cue_gap": 23.0},
			"sunset_shimmer": {"cue_gap": 24.0},
		},
		"anatomy": {"placement": {
			"flustershy": {"tail_y": 0.02},
			"fluttershy": {"tail_y": 0.06},
			"sunset_shimmer": {"tail_y": 0.03},
		}},
	}
	_write_json(paths["settings"], settings)
	_write_json(paths["characters"], characters)
	var loaded := DOCUMENT.load(paths, C._decl_order)
	var data: Dictionary = loaded["data"]
	var roster: Dictionary = data.get("characters", {})
	var placement: Dictionary = (data.get("anatomy", {}) as Dictionary).get("placement", {})
	check(int(data.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"a schema-12 pair stamps the current schema")
	check(roster.has("fluttershy") and not roster.has("flustershy"),
		"a character game spelling becomes the stable id")
	check(roster.get("fluttershy") == characters["characters"]["flustershy"],
		"the migrated character keeps its value")
	check(not roster.has("charity") and roster.get("rarity") == characters["characters"]["rarity"],
		"a stable character key wins beside the game spelling")
	check(roster.get("applejack") == characters["characters"]["applejack"],
		"a stable character key passes through")
	check(roster.get("sunset_shimmer") == characters["characters"]["sunset_shimmer"],
		"the retired resident keeps her character row")
	check(placement.has("applejack") and not placement.has("applesack"),
		"a settings placement row returns to the stable id")
	check(placement.get("applejack") == settings["anatomy"]["placement"]["applesack"],
		"the migrated settings row keeps its value")
	check(placement.has("fluttershy") and not placement.has("flustershy")
		and placement.get("fluttershy") == characters["anatomy"]["placement"]["fluttershy"],
		"a stable placement key wins beside the game spelling")
	check(placement.has("rarity") and not placement.has("charity")
		and placement.get("rarity") == settings["anatomy"]["placement"]["rarity"],
		"a stable placement key beats the settings game spelling")
	check(placement.get("sunset_shimmer") == characters["anatomy"]["placement"]["sunset_shimmer"],
		"the retired resident keeps her placement row")
	var split_roster: Dictionary = DOCUMENT.characters_document(data).get("characters", {})
	check(split_roster.has("fluttershy") and not split_roster.has("flustershy"),
		"the split character document writes stable keys")

	# An older schema with stable keys is already in the player's stored shape.
	var old_paths := _pair(root.path_join("old"))
	_write_json(old_paths["settings"], {"version": 11, "debug_mode": true})
	_write_json(old_paths["characters"], {"version": 11,
		"characters": {"rarity": {"cue_gap": 19.0}},
		"anatomy": {"placement": {"rarity": {"dock_y": 0.02}}}})
	var old := DOCUMENT.load(old_paths, C._decl_order)["data"] as Dictionary
	var old_roster: Dictionary = old.get("characters", {})
	var old_placement: Dictionary = (old.get("anatomy", {}) as Dictionary).get("placement", {})
	check(old_roster.get("rarity") == {"cue_gap": 19.0}
		and not old_roster.has("charity"), "an old schema keeps its stable character key")
	check(old_placement.get("rarity") == {"dock_y": 0.02}
		and not old_placement.has("charity"), "an old schema keeps its stable placement key")

	# The live reload writes the stable keys back and resolves the migrated values.
	var folder := "user://mods/data/unfplap"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var path := folder.path_join("settings.json")
	var characters_path := folder.path_join("characters.json")
	_clear_character_backups(folder)
	_write_json(path, {"version": 12, "debug_mode": true})
	_write_json(characters_path, {"version": 12,
		"characters": {"flustershy": {"preferences": {"intensity": "soft"}},
			"sunset_shimmer": {"cue_gap": 18.0}},
		"anatomy": {"placement": {"flustershy": {"tail_y": 0.021},
			"sunset_shimmer": {"tail_y": 0.03}}}})
	C._reload()
	var wrote := _read_json(characters_path)
	var wrote_roster: Dictionary = wrote.get("characters", {})
	var wrote_placement: Dictionary = (wrote.get("anatomy", {}) as Dictionary).get("placement", {})
	check(int(wrote.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the reload writes a current character document")
	check(wrote_roster.has("fluttershy") and not wrote_roster.has("flustershy"),
		"the reload persists the stable character key")
	check(wrote_placement.has("fluttershy") and not wrote_placement.has("flustershy"),
		"the reload persists the stable placement key")
	check(str(C.char("fluttershy").preferences.get("intensity", "")) == "soft",
		"the migrated profile is live after reload")
	check(near(float(C.char("fluttershy").placement_for("").get("tail_y", 0.0)), 0.021),
		"the migrated placement is live after reload")
	check(wrote_roster.has("sunset_shimmer") and wrote_placement.has("sunset_shimmer"),
		"the retired resident survives the reload")


func _write_json(path: String, data: Dictionary) -> void:
	_write_text(path, JSON.stringify(data, "\t") + "\n")


func _write_text(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _settings_backups(folder: String) -> Array:
	return _backups_in(folder, "settings.json")


func _character_backups(folder: String) -> Array:
	return _backups_in(folder, "characters.json")


## The preserved copies of one document, in the order the folder lists them.
func _backups_in(folder: String, name: String) -> Array:
	var out: Array = []
	for entry: String in DirAccess.get_files_at(ProjectSettings.globalize_path(folder)):
		if entry.begins_with(name + ".") and entry.ends_with(".invalid"):
			out.append(folder.path_join(entry))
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
