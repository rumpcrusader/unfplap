extends "res://mods/unfplap/tests/support/suite.gd"
## The migration steps: the retired keys, the schema split and the legacy placement files.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_migrate.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const MIGRATIONS := preload("res://mods/unfplap/config/migrations.gd")
const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const PLACEMENT_CHAIN := preload("res://mods/unfplap/config/placement.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")


func run() -> void:
	_check_migration()
	_check_perf_migration()
	_check_placement_migration()
	if failures == 0:
		print("CONFIG_MIGRATE_PASS")
	finish()


## Retired keys and deprecations run on every file; the only version step is the schema-11 split.
func _check_migration() -> void:
	var current: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"pose1_forward": 0.3,
		"relationship": {"ignore_gates": true, "promiscuity": "any"},
		"features": {"act_chat": true, "blush_arc": true, "hud_readouts": true},
		"anatomy": {"genital_yaw_deg": 1.0, "skeleton_overlay": true, "skin_tone": 0.4},
	}, DOCUMENT.SCHEMA_VERSION)
	check(current.has("pose1_forward"), "a current file skips a dropped pre-0.7 rename")
	var relationship: Dictionary = current.get("relationship", {})
	check(not relationship.has("ignore_gates"), "a retired setting is erased on a current file")
	check(str(relationship.get("promiscuity", "")) == "any",
		"a retired setting leaves its neighbour alone")
	var features: Dictionary = current.get("features", {})
	check(not features.has("act_chat"), "a retired key is erased on a current file")
	check(not features.has("blush_arc"), "the dropped blush arc is erased on a current file")
	check(bool(features.get("hud_readouts", false)), "a live key survives the retired-key pass")
	var anatomy: Dictionary = current.get("anatomy", {})
	check(not anatomy.has("skeleton_overlay"),
		"a retired overlay key is erased on a current file")
	check(near(float(anatomy.get("genital_yaw_deg", 0.0)), 1.0),
		"the overlay's neighbour survives the retired-key pass")
	check(near(float(anatomy.get("skin_tone", 0.0)), 0.4),
		"a stored skin tone is kept as a number")

	# The History, Neglect tolerance and idle-Heat rows are fixed values now; their blocks and
	# keys are erased whole, and a sparse block loses only the retired rows.
	var retired: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"history": {"bad_hurt": 3.0, "offer_min_s": 120.0},
		"tolerance": {"normal_stop": 5.0},
		"cues": {"base_stable_seconds": 3.0, "reaction_max_age_seconds": 31.0},
		"talk": {"receptive_seconds": 9.0},
		"anatomy": {"wink_min_s": 8.0, "wink_peak": 0.8, "fluid_alpha": 0.2,
			"drip": 0.1, "anal_scale": 1.1, "skin_tone": 0.4},
		"caress": {"normal_deg_s": 120.0, "contact_smooth": 24.0, "hover_m": 0.02},
		"features": {"standing_body_sway": false, "missionary_body_motion": true,
			"idle_camera_sway": true, "caress_reach_shoulder_m": 0.0,
			"hud_readouts": true},
		"relationship": {"promiscuity": "any"},
		"thrust": {"travel": 0.5, "orientation": "up"},
		"presentation": {"act": {"climax_mode": "fluster"},
			"missionary": {"size": 0.5, "part_inset_m": 0.0},
			"standing": {"chest_back_m": 0.0, "gap_offset_m": 0.1}},
	}, DOCUMENT.SCHEMA_VERSION)
	check(not retired.has("history"), "an emptied history block is pruned")
	check(not retired.has("tolerance"), "an emptied tolerance block is pruned")
	check(not retired.has("cues"), "an emptied cues block is pruned")
	check(not retired.has("talk"), "an emptied talk block is pruned")
	var retired_presentation: Dictionary = retired.get("presentation", {})
	check(not retired_presentation.has("act"), "the dropped climax face block is pruned")
	check(near(float((retired_presentation.get("missionary", {}) as Dictionary)
		.get("size", 0.0)), 0.5), "the pose block beside it survives")
	var retired_missionary: Dictionary = retired_presentation.get("missionary", {})
	check(not retired_missionary.has("part_inset_m"), "the retired cock inset is erased")
	var retired_standing: Dictionary = retired_presentation.get("standing", {})
	check(not retired_standing.has("chest_back_m"), "the retired chest back is erased")
	check(near(float(retired_standing.get("gap_offset_m", 0.0)), 0.1),
		"the standing row beside it survives")
	var retired_caress: Dictionary = retired.get("caress", {})
	check(not retired_caress.has("normal_deg_s") and not retired_caress.has("contact_smooth"),
		"the fixed caress smoothing rows are erased")
	check(near(float(retired_caress.get("hover_m", 0.0)), 0.02),
		"a live caress value survives the retirement")
	var retired_thrust: Dictionary = retired.get("thrust", {})
	check(not retired_thrust.has("travel"), "the unread hip back-off is erased")
	check(str(retired_thrust.get("orientation", "")) == "up",
		"the thrust neighbour survives the retirement")
	var retired_anatomy: Dictionary = retired.get("anatomy", {})
	check(not retired_anatomy.has("wink_min_s") and not retired_anatomy.has("wink_peak")
		and not retired_anatomy.has("fluid_alpha") and not retired_anatomy.has("drip"),
		"the fixed anatomy heat rows are erased")
	check(near(float(retired_anatomy.get("anal_scale", 0.0)), 1.1)
		and near(float(retired_anatomy.get("skin_tone", 0.0)), 0.4),
		"a live anatomy value survives the retirement")
	var retired_features: Dictionary = retired.get("features", {})
	check(not retired_features.has("standing_body_sway"),
		"the unconditional body sway flag is erased")
	check(not retired_features.has("missionary_body_motion")
		and not retired_features.has("idle_camera_sway"),
		"the always-on feature flags are erased")
	check(not retired_features.has("caress_reach_shoulder_m"),
		"the fixed caress reach is erased")
	check(bool(retired_features.get("hud_readouts", false)),
		"a live feature survives the sway retirement")
	check(str((retired.get("relationship", {}) as Dictionary)
		.get("promiscuity", "")) == "any", "pruning a retired block leaves its neighbour alone")

	# The schema-11 step drops the prompt overrides a pre-0.7 file still carries.
	var older: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION - 1,
		"default": {"act_prompts": {"cue": ["old"]}, "event_prompts": {"climax": "old"}},
		"characters": {"fluttershy": {"act_prompts": {"cue": ["old"]},
			"event_prompts": {"climax": "old"}}},
	}, DOCUMENT.SCHEMA_VERSION - 1)
	var prompt_paths: Array = []
	for path: String in _flatten_paths(older):
		if path.ends_with("act_prompts") or path.ends_with("event_prompts"):
			prompt_paths.append(path)
	check(prompt_paths.is_empty(),
		"no prompt override survives the schema-11 step: %s" % str(prompt_paths))
	var unchanged: Dictionary = {"version": DOCUMENT.SCHEMA_VERSION, "default": {"cue_gap": 15.0},
		"characters": {"fluttershy": {"cue_gap": 16.0}}}
	check(MIGRATIONS.migrate(unchanged.duplicate(true), DOCUMENT.SCHEMA_VERSION) == unchanged,
		"a current file has no structural step")


## The old boolean perf switch becomes the output pill: on was print and panel, off was neither.
func _check_perf_migration() -> void:
	var enabled: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"debug_perf": true,
	}, DOCUMENT.SCHEMA_VERSION)
	check(str(enabled.get("perf_mode", "")) == "both",
		"the old perf switch on becomes Both")
	check(not enabled.has("debug_perf"), "the old perf key is erased")
	var disabled: Dictionary = MIGRATIONS.migrate({
		"version": DOCUMENT.SCHEMA_VERSION,
		"debug_perf": false,
	}, DOCUMENT.SCHEMA_VERSION)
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
