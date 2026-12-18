extends "res://mods/unfplap/tests/support/suite.gd"
## The migration steps: the value-carrying moves, the undeclared-key sweep, the schema split and
## the legacy placement files.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_migrate.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const DEPRECATIONS := preload("res://mods/unfplap/config/deprecations.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const PLACEMENT_CHAIN := preload("res://mods/unfplap/config/placement.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")


func run() -> void:
	_check_migration()
	_check_id_migration()
	_check_moves()
	_check_perf_migration()
	_check_placement_migration()
	if failures == 0:
		print("CONFIG_MIGRATE_PASS")
	finish()


## Every defined move runs first; the sweep then drops every key no declaration owns, and the
## block each removal empties.
func _check_migration() -> void:
	var current: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"pose1_forward": 0.3,
		"relationship": {"ignore_gates": true, "promiscuity": "any"},
		"features": {"act_chat": true, "blush_arc": true, "hud_readouts": true},
		"anatomy": {"anal_scale": 1.1, "skeleton_overlay": true, "skin_tone": 0.4},
		"history": {"bad_hurt": 3.0},
		"ui": {"sections": {"general/General": false}},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	check(not current.has("pose1_forward"), "an undeclared top-level key is dropped")
	check(int(current.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"the schema stamp survives the sweep")
	var relationship: Dictionary = current.get("relationship", {})
	check(not relationship.has("ignore_gates"), "an undeclared key leaves a live block")
	check(str(relationship.get("promiscuity", "")) == "any",
		"a declared setting beside it survives")
	var features: Dictionary = current.get("features", {})
	check(not features.has("act_chat") and not features.has("blush_arc"),
		"every undeclared feature key is dropped")
	check(bool(features.get("hud_readouts", false)),
		"a declared feature survives the sweep")
	var anatomy: Dictionary = current.get("anatomy", {})
	check(not anatomy.has("skeleton_overlay"), "an undeclared anatomy key is dropped")
	check(near(float(anatomy.get("anal_scale", 0.0)), 1.1)
		and near(float(anatomy.get("skin_tone", 0.0)), 0.4),
		"a declared anatomy value survives")
	check(not current.has("history"), "a block the sweep empties is pruned")
	var ui: Dictionary = current.get("ui", {})
	var sections: Dictionary = ui.get("sections", {})
	check(sections.has("general/General") and not bool(sections.get("general/General", true)),
		"the free-form section state survives the sweep")

	# A sparse block loses only its undeclared rows; a block it empties disappears whole.
	var sparse: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"presentation": {"act": {"climax_mode": "fluster"},
			"missionary": {"free_look": true, "part_inset_m": 0.0},
			"standing": {"chest_back_m": 0.0, "gap_offset_m": 0.1}},
		"thrust": {"travel": 0.5, "orientation": "up"},
		"caress": {"normal_deg_s": 120.0, "hover_m": 0.02},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	var sparse_presentation: Dictionary = sparse.get("presentation", {})
	check(not sparse_presentation.has("act"), "the emptied climax block is pruned")
	var sparse_missionary: Dictionary = sparse_presentation.get("missionary", {})
	check(not sparse_missionary.has("part_inset_m"), "an undeclared pose key is dropped")
	check(bool(sparse_missionary.get("free_look", false)), "a declared pose flag survives")
	var sparse_standing: Dictionary = sparse_presentation.get("standing", {})
	check(not sparse_standing.has("chest_back_m"), "the undeclared chest back is dropped")
	check(near(float(sparse_standing.get("gap_offset_m", 0.0)), 0.1),
		"the standing row beside it survives")
	var sparse_thrust: Dictionary = sparse.get("thrust", {})
	check(not sparse_thrust.has("travel"), "the undeclared hip travel is dropped")
	check(str(sparse_thrust.get("orientation", "")) == "up",
		"the thrust neighbour survives")
	var sparse_caress: Dictionary = sparse.get("caress", {})
	check(not sparse_caress.has("normal_deg_s"), "the undeclared caress smoothing is dropped")
	check(near(float(sparse_caress.get("hover_m", 0.0)), 0.02),
		"a live caress value survives the sweep")

	# The schema-11 step drops the prompt overrides a pre-0.7 file still carries.
	var older_version := 10
	var older: Dictionary = MIGRATIONS.migrate({
		"version": older_version,
		"default": {"act_prompts": {"cue": ["old"]}, "event_prompts": {"climax": "old"}},
		"characters": {"fluttershy": {"act_prompts": {"cue": ["old"]},
			"event_prompts": {"climax": "old"}}},
	}, older_version, C._decl_order)
	var prompt_paths: Array = []
	for path: String in _flatten_paths(older):
		if path.ends_with("act_prompts") or path.ends_with("event_prompts"):
			prompt_paths.append(path)
	check(prompt_paths.is_empty(),
		"no prompt override survives the schema-11 step: %s" % str(prompt_paths))
	var unchanged: Dictionary = {"version": DOCUMENT.SCHEMA_VERSION, "default": {"cue_gap": 15.0},
		"characters": {"fluttershy": {"cue_gap": 16.0}}}
	check(MIGRATIONS.migrate(unchanged.duplicate(true), DOCUMENT.SCHEMA_VERSION,
		C._decl_order) == unchanged, "a current file runs no migration step")


## Schema 13 returns a player file written under the game's spellings to the stable ids, preserving
## every value, letting a stable key beside a game spelling win, and leaving the retired resident.
func _check_id_migration() -> void:
	var old_characters := {
		"applesack": {"cue_gap": 11.0},
		"celeste": {"cue_gap": 12.0},
		"teacherlee": {"cue_gap": 13.0},
		"flustershy": {"preferences": {"intensity": "soft", "notes": "kept"},
			"consent": {"public": true}},
		"ponka_po": {"cue_gap": 15.0},
		"blue_fast": {"cue_gap": 16.0},
		"charity": {"cue_gap": 17.0},
		"rarity": {"cue_gap": 18.0},
		"purple_smart": {"cue_gap": 19.0},
		"sunset_shimmer": {"cue_gap": 20.0},
	}
	var old_placement := {
		"default": {"offset_x": 0.01},
		"anon": {"scale": 1.0},
		"flustershy": {"tail_y": 0.02},
		"fluttershy": {"tail_y": 0.06},
		"charity": {"dock_y": 0.03},
		"rarity": {"dock_y": 0.05},
		"celeste": {"pitch_deg": 4.0},
		"sunset_shimmer": {"tail_y": 0.04},
		"luna": {"tail_y": 0.01},
	}
	var migrated: Dictionary = MIGRATIONS.migrate({
		"version": 12,
		"characters": old_characters.duplicate(true),
		"anatomy": {"placement": old_placement.duplicate(true)},
	}, 12, C._decl_order)
	var roster: Dictionary = migrated.get("characters", {})
	var placement: Dictionary = (migrated.get("anatomy", {}) as Dictionary).get("placement", {})
	var char_pairs := {
		"applesack": "applejack",
		"celeste": "celestia",
		"teacherlee": "cheerilee",
		"flustershy": "fluttershy",
		"ponka_po": "pinkie_pie",
		"blue_fast": "rainbow_dash",
		"charity": "rarity",
		"purple_smart": "twilight_sparkle",
	}
	var bad: Array[String] = []
	for game: String in char_pairs:
		var stable := str(char_pairs[game])
		if roster.has(game):
			bad.append("game character " + game)
		var expected: Variant = old_characters[stable] if old_characters.has(stable) \
			else old_characters[game]
		if roster.get(stable) != expected:
			bad.append("character value " + stable)
	if roster.get("rarity") != old_characters["rarity"]:
		bad.append("stable character wins beside the game spelling")
	if roster.get("sunset_shimmer") != old_characters["sunset_shimmer"]:
		bad.append("retired character row")
	if placement.has("flustershy"):
		bad.append("game placement key")
	if placement.get("fluttershy") != old_placement["fluttershy"]:
		bad.append("stable placement wins beside the game spelling")
	if placement.has("charity"):
		bad.append("game placement charity")
	if placement.get("rarity") != old_placement["rarity"]:
		bad.append("stable placement rarity")
	if placement.get("celestia") != old_placement["celeste"]:
		bad.append("placement value celestia")
	if placement.get("sunset_shimmer") != old_placement["sunset_shimmer"]:
		bad.append("retired placement row")
	if placement.get("luna") != old_placement["luna"]:
		bad.append("unrelated placement row")
	check(bad.is_empty(), "schema-12 game spellings return to stable ids: %s" % str(bad))
	check_size(roster, 9, "the character map keeps one entry per stable id")
	check_size(placement, 7, "the placement map keeps one row per stable id")
	var again: Dictionary = MIGRATIONS.migrate(migrated.duplicate(true), 13, C._decl_order)
	check(again == migrated, "the id migration is idempotent")


## A move lands on a live setting or on another move's old path, so the sweep cannot swallow the
## value a converter wrote; the dock's three switches chain into the one style pill.
func _check_moves() -> void:
	var declared: Dictionary = {}
	for d: TYPES.Declaration in C._decl_order:
		declared[d.path] = true
	var moving: Dictionary = {}
	for rule: DEPRECATIONS.Rule in DEPRECATIONS.rules():
		moving[rule.path] = true
	var live_paths: Array = []
	var dead_targets: Array = []
	for rule: DEPRECATIONS.Rule in DEPRECATIONS.rules():
		if declared.has(rule.path):
			live_paths.append(rule.path)
		if not rule.target.is_empty() and not declared.has(rule.target) \
				and not moving.has(rule.target):
			dead_targets.append("%s -> %s" % [rule.path, rule.target])
	check(live_paths.is_empty(), "no move names a live setting: %s" % str(live_paths))
	check(dead_targets.is_empty(), "every move target is live or another move: %s"
		% str(dead_targets))

	var shown: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"anatomy": {"hide_dock": false, "dock_color": "genitals"},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	var shown_anatomy: Dictionary = shown.get("anatomy", {})
	check(str(shown_anatomy.get("dock_style", "")) == "genitals",
		"a shown dock keeps the colour")
	check(not shown_anatomy.has("hide_dock") and not shown_anatomy.has("dock_color"),
		"the dock's old keys are swept")
	var hidden: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"anatomy": {"hide_dock": true, "dock_color": "genitals"},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	check(str((hidden.get("anatomy", {}) as Dictionary).get("dock_style", "")) == "hide",
		"a hidden dock overrides the colour")

	var thrust: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"thrust": {"pixels_per_full": 400.0},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order).get("thrust", {})
	check(near(float(thrust.get("pixels_per_cm", 0.0)), 20.0),
		"a full-stroke sensitivity becomes pixels per centimetre")
	var hull: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"debug": {"pantyhose_hull_resolution": 8.0},
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order).get("debug", {})
	check(near(float(hull.get("pantyhose_hull_width", 0.0)), 8.0)
		and near(float(hull.get("pantyhose_hull_height", 0.0)), 8.0),
		"the one hull precision seeds both cells")


## The old boolean perf switch becomes the output pill: on was print and panel, off was neither.
func _check_perf_migration() -> void:
	var enabled: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"debug_perf": true,
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	check(str(enabled.get("perf_mode", "")) == "both",
		"the old perf switch on becomes Both")
	check(not enabled.has("debug_perf"), "the old perf key is erased")
	var disabled: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"debug_perf": false,
	}, DOCUMENT.SCHEMA_VERSION, C._decl_order)
	check(str(disabled.get("perf_mode", "")) == "none",
		"the old perf switch off becomes None")
	check(not disabled.has("debug_perf"), "the old perf key is erased when off")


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


## The placement a body fit resolves before the player's saved row.
func _default_placement(id: String, fit := "") -> Dictionary:
	return PLACEMENT_CHAIN.default_for(C, id, fit)


## The old placement files import into the one block and collapse rows equal to the default.
func _check_placement_migration() -> void:
	var folder := "user://mods/data/unfplap"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var mare_path := folder.path_join("anatomy_place.json")
	var anon_path := folder.path_join("anon_place.json")
	# Read the player-part block before the legacy files exist: a service read would load and
	# archive them.
	var anon_default := C.char("anon").placement
	var fluttershy := _default_placement("fluttershy")
	fluttershy["offset_y"] = float(fluttershy["offset_y"]) + 0.005
	var applejack := _default_placement("applejack")
	var dash := _default_placement("rainbow_dash")
	dash["pitch_deg"] = float(dash["pitch_deg"]) + 3.0
	var mare := FileAccess.open(mare_path, FileAccess.WRITE)
	mare.store_string(JSON.stringify({"version": PLACEMENT.LEGACY_VERSION,
		"fluttershy": _legacy_row(fluttershy),
		"applejack": _legacy_row(applejack),
		"rainbow_dash": _legacy_row(dash),
	}, "\t"))
	mare.close()
	anon_default["scale"] = float(anon_default["scale"]) + 0.1
	var anon := FileAccess.open(anon_path, FileAccess.WRITE)
	anon.store_string(JSON.stringify(_legacy_row(anon_default), "\t"))
	anon.close()
	var legacy := MIGRATIONS.normalize_anatomy_placement({}, folder,
		func(prefix: String) -> Dictionary:
			return DOCUMENT.default_block(C._decl_order, prefix))
	var data: Dictionary = legacy["data"]
	var placement: Dictionary = (data.get("anatomy", {}) as Dictionary).get("placement", {})
	check(placement.has("fluttershy"), "a differing mare row imports")
	check(not placement.has("applejack"), "a row equal to the default collapses")
	check(placement.has("anon"), "the anon row imports")
	check(near(float((placement["fluttershy"] as Dictionary).get("offset_y", 0.0)),
		float(fluttershy["offset_y"])), "the imported mare row keeps its value")
	check(near(float((placement["anon"] as Dictionary).get("scale", 0.0)),
		float(anon_default["scale"])), "the imported anon row keeps its value")
	var dash_row: Dictionary = placement.get("rainbow_dash", {})
	check(dash_row.size() == 1 and near(float(dash_row.get("pitch_deg", 0.0)),
		float(dash["pitch_deg"])), "a one-key legacy row stores only that key")
	MIGRATIONS.archive(str(legacy["mare_path"]))
	MIGRATIONS.archive(str(legacy["anon_path"]))
	check(not FileAccess.file_exists(mare_path), "the old mare file is archived")
	check(not FileAccess.file_exists(anon_path), "the old anon file is archived")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mare_path + ".migrated"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(anon_path + ".migrated"))
	# A current schema still imports a legacy file that appears after the bump.
	var late_values := _default_placement("rarity")
	late_values["pitch_deg"] = float(late_values["pitch_deg"]) + 3.0
	var late := FileAccess.open(mare_path, FileAccess.WRITE)
	late.store_string(JSON.stringify({"version": PLACEMENT.LEGACY_VERSION,
		"rarity": _legacy_row(late_values)}, "\t"))
	late.close()
	# The load pipeline folds the file into its own document and names it for the caller's archive.
	var loaded := DOCUMENT.load(FILE_IO.paths(), C._decl_order)
	var loaded_placement: Dictionary = ((loaded["data"] as Dictionary).get("anatomy", {})
		as Dictionary).get("placement", {})
	check(loaded_placement.has("rarity"),
		"the load pipeline imports a legacy placement row")
	check(str(loaded["mare_path"]) == mare_path,
		"the load pipeline names the legacy file it read")
	check(FileAccess.file_exists(mare_path),
		"the load pipeline leaves the archive to its caller")
	C._reload()
	check(near(float(C.char("rarity").placement_for("").get("pitch_deg", 0.0)),
		float(late_values["pitch_deg"])),
		"a current settings file still imports a late legacy placement")
	check(not FileAccess.file_exists(mare_path), "the late legacy file is archived")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mare_path + ".migrated"))


## One row of the old placement file, from a resolved placement block.
func _legacy_row(placement: Dictionary) -> Dictionary:
	return {
		"position": [float(placement["offset_x"]), float(placement["offset_y"]),
			float(placement["offset_z"])],
		"pitch": float(placement["pitch_deg"]),
		"scale": float(placement["scale"]),
	}
