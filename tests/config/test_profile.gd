extends "res://mods/unfplap/tests/support/suite.gd"
## The per-character merge chain: the shipped default, her template, provider layers and the
## player's sparse differences, and the placement row that follows the same chain.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_profile.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const DEFAULTS := preload("res://mods/unfplap/shared/defaults_data.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")


func run() -> void:
	C.reset_providers()
	_check_merge_chain()
	_check_sparse_override()
	_check_placement()
	C.reset_providers()
	if failures == 0:
		print("CONFIG_PROFILE_PASS")
	finish()


func _base() -> TYPES.Block:
	return TYPES.Block.of(DEFAULTS.characters_block("default"))


func _check_merge_chain() -> void:
	var off_roster: Dictionary = PROFILE.merge_chain(_base().raw(), {}, "a_modded_mare")
	check((off_roster.get("preferences", {}) as Dictionary)
		== C.default_preferences_for(_base(), "a_modded_mare").raw(),
		"an off-roster mare uses the global preference profile")
	check(not (off_roster.get("poses", {}) as Dictionary).is_empty(),
		"an off-roster mare gets the pose defaults")
	var own: Dictionary = PROFILE.merge_chain(_base().raw(),
		{"fluttershy": {"cue_gap": 15.0}}, "fluttershy")
	check(near(float(own.get("cue_gap", 0.0)), 15.0), "a saved override wins over her template")
	check(not C.template_for("fluttershy").raw().is_empty(), "a known mare has a live template")


func _check_sparse_override() -> void:
	var id := "profile_mare"
	var default: TYPES.Block = C.default_preferences(id)
	check(C.preferences(id).raw() == default.raw(), "a fresh mare reads her default")
	C._save_preferences(id, TYPES.Block.of({"intensity": "soft", "warmth": "slow"}))
	check(C.preferences(id).str_value("intensity", "") == "soft", "the player preference applies")
	check(C.preferences(id).str_value("pattern", "")
		== default.str_value("pattern", ""), "an unedited key keeps the default")
	check(not C.preferences_match(C.preferences(id), default),
		"a real edit differs from the default")
	C._reset_preferences(id)
	check(C.preferences(id).raw() == default.raw(), "a reset returns to the default")
	C._save_consent(id, TYPES.Block.of({"public": true}))
	check(C.char(id).consent.bool_value("public", false), "the consent override applies")
	C._reset_participation(id)
	check(C.char(id).participation.bool_value("acts", true),
		"a reset returns to the resolved participation")


func _check_placement() -> void:
	var id := "profile_placement_mare"
	var default := C.anatomy_placement_default(id).raw()
	var placed := C.anatomy_placement(id).raw()
	check(placed == default, "a fresh mare uses the global placement")
	placed["tail_y"] = float(placed["tail_y"]) + 0.02
	C._save_anatomy_placement(id, TYPES.Block.of(placed))
	check(C.anatomy_placement_has_override(id), "a differing row is an override")
	check(near(float(C.anatomy_placement(id).raw().get("tail_y", 0.0)),
		float(placed["tail_y"])), "the override reads back")
	C._save_anatomy_placement(id, C.anatomy_placement_default(id))
	check(not C.anatomy_placement_has_override(id), "the default removes the override")
	var anon := C.anon_placement().raw()
	check(not anon.is_empty(), "the player part has its own placement")
