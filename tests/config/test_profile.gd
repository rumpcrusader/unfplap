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
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const CONSENT := preload("res://mods/unfplap/shared/consent.gd")
const CHARACTERS := preload("res://mods/unfplap/config/roster.gd")


func run() -> void:
	C.reset_providers()
	_check_merge_chain()
	_check_sparse_override()
	_check_placement()
	_check_default_placement()
	_check_tail_seat()
	_check_profiles()
	_check_profile_identity()
	_check_character_overrides()
	_check_participation()
	C.reset_providers()
	if failures == 0:
		print("CONFIG_PROFILE_PASS")
	finish()


func _base() -> TYPES.Block:
	return TYPES.Block.of(DEFAULTS.characters_block("default"))


## The placement a body fit resolves before the player's saved row.
func _default_placement(id: String, fit := "") -> TYPES.Block:
	return PROFILE.placement_default(id, fit, C._placement_values(), C._placement_declared())


func _check_merge_chain() -> void:
	var off_roster: Dictionary = PROFILE.merge_chain(_base().raw(), {}, "a_modded_mare")
	check((off_roster.get("preferences", {}) as Dictionary)
		== PROFILE.default_preferences_for(_base(), "a_modded_mare").raw(),
		"an off-roster mare uses the global preference profile")
	check(not (off_roster.get("poses", {}) as Dictionary).is_empty(),
		"an off-roster mare gets the pose defaults")
	var own: Dictionary = PROFILE.merge_chain(_base().raw(),
		{"fluttershy": {"cue_gap": 15.0}}, "fluttershy")
	check(near(float(own.get("cue_gap", 0.0)), 15.0), "a saved override wins over her template")
	check(not PROFILE.template_for("fluttershy", C._read()).raw().is_empty(), "a known mare has a live template")


func _check_sparse_override() -> void:
	var id := "profile_mare"
	var default: TYPES.Block = PROFILE.default_preferences(id, C._read())
	check(C.char(id).preferences.raw() == default.raw(), "a fresh mare reads her default")
	C._save_preferences(id, TYPES.Block.of({"intensity": "soft", "warmth": "slow"}))
	check(C.char(id).preferences.str_value("intensity", "") == "soft", "the player preference applies")
	check(C.char(id).preferences.str_value("pattern", "")
		== default.str_value("pattern", ""), "an unedited key keeps the default")
	check(not PROFILE.preferences_match(C.char(id).preferences, default),
		"a real edit differs from the default")
	C._reset_preferences(id)
	check(C.char(id).preferences.raw() == default.raw(), "a reset returns to the default")
	C._save_consent(id, TYPES.Block.of({"public": true}))
	check(C.char(id).consent.bool_value("public", false), "the consent override applies")
	C._reset_participation(id)
	check(C.char(id).participation.bool_value("acts", true),
		"a reset returns to the resolved participation")


func _check_placement() -> void:
	var id := "profile_placement_mare"
	var default := _default_placement(id).raw()
	var placed := C.char(id).placement_for("").raw()
	check(placed == default, "a fresh mare uses the global placement")
	placed["tail_y"] = float(placed["tail_y"]) + 0.02
	C._save_anatomy_placement(id, TYPES.Block.of(placed))
	check(C.char(id).has_placement_override(""), "a differing row is an override")
	check(near(float(C.char(id).placement_for("").raw().get("tail_y", 0.0)),
		float(placed["tail_y"])), "the override reads back")
	C._save_anatomy_placement(id, _default_placement(id))
	check(not C.char(id).has_placement_override(""), "the default removes the override")
	var anon := C.char("anon").placement.raw()
	check(not anon.is_empty(), "the player part has its own placement")


## The placement read one character record uses.
func _placement_for(id: String) -> Callable:
	return func(fit_id: String) -> TYPES.Block: return C.char(id).placement_for(fit_id)


## Whether the player saved a differing placement row for that body fit.
func _has_override(id: String, fit := "") -> bool:
	return C.char(id).has_placement_override(fit)


## The global default placement and the player-part block.
func _check_default_placement() -> void:
	var base := _default_placement("").raw()
	for key: String in PLACEMENT.KEYS:
		check(base.has(key), "the placement default carries %s" % key)
	var nudged := base.duplicate(true)
	nudged["offset_y"] = float(base["offset_y"]) + 0.1
	nudged["scale"] = float(base["scale"]) + 0.1
	C._save_anatomy_placement_default(TYPES.Block.of(nudged))
	var applied := _default_placement("").raw()
	check(near(float(applied["offset_y"]), float(nudged["offset_y"])),
		"a placement action applies the default immediately")
	check(near(float(applied["scale"]), float(nudged["scale"])),
		"a placement action applies the whole default block")
	C._reset_anatomy_placement_default()
	var restored := _default_placement("").raw()
	check(near(float(restored["offset_y"]), float(base["offset_y"]))
		and near(float(restored["scale"]), float(base["scale"])),
		"reset restores the shipped default placement")

	var anon := C.char("anon").placement.raw()
	for key: String in ["offset_x", "offset_y", "offset_z", "pitch_deg", "scale"]:
		check(anon.has(key), "the anon placement carries %s" % key)
	check(near(float(anon["offset_x"]), 0.0) and near(float(anon["pitch_deg"]), 0.0),
		"the anon placement has no X or pitch offset")
	check(float(anon["scale"]) > 0.0, "the anon placement keeps a positive scale")


## Tail and dock placement share the anatomy block and disappear at the default.
func _check_tail_seat() -> void:
	var default := _default_placement("octavia_melody").raw()
	for key: String in PLACEMENT.KEYS:
		check(default.has(key), "a mare with no override resolves %s" % key)
	var maud_before := C.char("maud_pie").placement_for("").raw()
	var values := default.duplicate(true)
	values["tail_y"] = float(default["tail_y"]) + 0.012
	values["tail_z"] = float(default["tail_z"]) + 0.007
	values["dock_y"] = float(default["dock_y"]) - 0.008
	values["dock_scale"] = float(default["dock_scale"]) + 0.06
	values["tail_tilt_deg"] = float(default["tail_tilt_deg"]) + 7.0
	C._save_anatomy_placement("octavia_melody", TYPES.Block.of(values))
	var placed := C.char("octavia_melody").placement_for("").raw()
	check(near(float(placed["tail_y"]), float(values["tail_y"]))
		and near(float(placed["tail_z"]), float(values["tail_z"])),
		"a tail placement override reads back")
	check(near(float(placed["dock_y"]), float(values["dock_y"]))
		and near(float(placed["dock_scale"]), float(values["dock_scale"])),
		"a dock placement override reads back")
	check(near(float(placed["tail_tilt_deg"]), float(values["tail_tilt_deg"])),
		"a tail tilt override reads back")
	check(_has_override("octavia_melody"),
		"a non-default tail/dock placement is an override")
	check(near(float(C.char("maud_pie").placement_for("").raw()["tail_y"]),
		float(maud_before["tail_y"])), "tail placement overrides are per mare")
	C._save_anatomy_placement("octavia_melody",
		_default_placement("octavia_melody"))
	check(not _has_override("octavia_melody"),
		"returning to the default removes the override")
	var data := C._read()
	var anatomy: Variant = data.get("anatomy", {})
	var placement: Variant = (anatomy as Dictionary).get("placement", {}) \
		if anatomy is Dictionary else {}
	check(not placement is Dictionary or not (placement as Dictionary).has("octavia_melody"),
		"a default placement removes the mare row")


## Per-mare profiles share the file and the merge; a few representative checks.
func _check_profiles() -> void:
	var base := TYPES.Block.of(DEFAULTS.characters_block("default"))
	var modded: Dictionary = PROFILE.merge_chain(base.raw(), {}, "a_modded_mare")
	check((modded["preferences"] as Dictionary)
		== PROFILE.default_preferences_for(base, "a_modded_mare").raw(),
		"an off-roster mare uses the global preference profile")
	check(not (modded.get("poses", {}) as Dictionary).is_empty(),
		"an off-roster mare gets the pose defaults")
	var modded_override := PROFILE.profile_for(base,
		TYPES.Block.of({"a_modded_mare": {"preferences": {"intensity": "soft"}}}),
		"a_modded_mare", _placement_for("a_modded_mare"))
	check(modded_override.preferences.str_value("intensity", "") == "soft",
		"an off-roster mare keeps a saved preference override")
	check(modded_override.participation.bool_value("acts", true),
		"the typed profile carries her participation")
	check(modded_override.consent.has("public"),
		"the typed profile carries her consent")
	check(not modded_override.identity.has("eligible"),
		"an off-roster mare has no provider assertion")
	check(_default_placement("a_modded_mare").raw() == _default_placement("").raw(),
		"an off-roster mare uses the global anatomy placement")
	var override: Dictionary = PROFILE.merge_chain(base.raw(),
		{"fluttershy": {"cue_gap": 15.0}}, "fluttershy")
	check(near(float(override.get("cue_gap", 0.0)), 15.0), "a character override wins")
	check(not PROFILE.template_for("fluttershy", C._read()).raw().is_empty(),
		"live template")


## The identity document is tri-state: a provider assertion is present, absence leaves the game the
## decision, and the typed profile shares the same participation block.
func _check_profile_identity() -> void:
	var id := "typed_identity_mare"
	PROVIDERS.reset()
	var generation := C.generation
	var revision := C.provider_revision
	check(not PROFILE.profile_has_assertion(id, C._read(), generation, revision),
		"without a provider the identity has no assertion")
	var identity := TYPES.Block.of(PROFILE.profile_identity(id, C._read(), generation, revision))
	check(identity.rows("participation").bool_value("acts", false),
		"the identity carries participation")
	check(not identity.has("eligible"), "an absent assertion is not stored")
	var base := TYPES.Block.of(DEFAULTS.characters_block("default"))
	var profile := PROFILE.profile_for(base, TYPES.Block.of({}), id, _placement_for(id))
	check(profile.identity.rows("participation").raw() == profile.participation.raw(),
		"the profile facets share the participation block")
	check(profile.consent.keys().size() == CONSENT.KEYS.size(),
		"the profile carries the consent keys")
	PROVIDERS.register(1, PROVIDERS.Descriptor.from_dict({
		"id": id,
		"source": "identity_test",
		"eligible": true,
		"profile": {"participation": {"acts": false}},
	}))
	generation = C.generation
	revision = C.provider_revision
	check(PROFILE.profile_has_assertion(id, C._read(), generation, revision)
		and PROFILE.profile_eligible(id, C._read(), generation, revision),
		"a provider assertion is readable")
	var asserted := PROFILE.profile_for(base, TYPES.Block.of({}), id, _placement_for(id))
	check(asserted.identity.bool_value("eligible", false),
		"the typed identity carries the assertion")
	check(not asserted.participation.bool_value("acts", true),
		"the provider participation reaches the typed profile")
	PROVIDERS.reset()
	check(not PROFILE.profile_has_assertion(id, C._read(), C.generation, C.provider_revision),
		"the assertion clears when the provider leaves")


## A saved character block holds only real differences from the built-in template, so a provider
## can update the fields the player never edited.
func _check_character_overrides() -> void:
	var full: Dictionary = CHARACTERS.TEMPLATES["fluttershy"].duplicate(true)
	var data := {"characters": {"fluttershy": full}}
	var normalized := PROFILE.normalize_character_overrides(data)
	check(not normalized.has("characters")
		or (normalized["characters"] as Dictionary).is_empty(),
		"a materialized built-in template normalizes away")

	var empty := {"characters": {"fluttershy": {"preferences": {}}}}
	var empty_normalized := PROFILE.normalize_character_overrides(empty)
	check(not empty_normalized.has("characters"),
		"an empty saved profile is not a player override")

	var shipped_consent := CONSENT.defaults("fluttershy")
	var consent_data := {"characters": {"fluttershy": {"consent": shipped_consent}}}
	var consent_normalized := PROFILE.normalize_character_overrides(consent_data)
	check(not consent_normalized.has("characters"),
		"unchanged consent normalizes away")
	var changed_consent := shipped_consent.duplicate(true)
	changed_consent["public"] = not bool(shipped_consent.get("public", false))
	var changed_data := {"characters": {"fluttershy": {"consent": changed_consent}}}
	var changed_normalized := PROFILE.normalize_character_overrides(changed_data)
	var stored_consent: Dictionary = ((changed_normalized.get("characters", {}) as Dictionary)
		.get("fluttershy", {}) as Dictionary).get("consent", {})
	check(stored_consent.has("public") and not stored_consent.has("anal")
		and not stored_consent.has("oral"), "only changed consent is kept")
	var custom_consent := CONSENT.defaults("a_modded_mare")
	var custom_consent_data := {"characters": {"a_modded_mare": {"consent": custom_consent}}}
	var custom_consent_normalized := PROFILE.normalize_character_overrides(custom_consent_data)
	check(not custom_consent_normalized.has("characters"),
		"a custom mare's unchanged consent also normalizes away")

	var edited := PROFILE.default_preferences("fluttershy", C._read()).raw()
	edited["intensity"] = "soft"
	var edited_data := {"characters": {"fluttershy": {"preferences": edited}}}
	var edited_norm := PROFILE.normalize_character_overrides(edited_data)
	var edited_pref: Dictionary = ((edited_norm["characters"] as Dictionary)["fluttershy"]
		as Dictionary).get("preferences", {})
	check(edited_pref.has("intensity") and not edited_pref.has("notes"),
		"a full saved profile normalizes to the edited key")
	check(not edited_pref.has("tolerance"), "the untouched defaults are not pinned")

	var sparse := {"characters": {"fluttershy": {"preferences": {"intensity": "soft"}}}}
	var sparse_norm := PROFILE.normalize_character_overrides(sparse)
	var sparse_pref: Dictionary = ((sparse_norm["characters"] as Dictionary)["fluttershy"]
		as Dictionary).get("preferences", {})
	check(sparse_pref == {"intensity": "soft"},
		"a sparse profile keeps only its own key")

	var custom := {"characters": {"a_modded_mare": {"preferences": {"intensity": "soft"}}}}
	var custom_norm := PROFILE.normalize_character_overrides(custom)
	check((custom_norm["characters"] as Dictionary).has("a_modded_mare"),
		"a custom mare block is untouched")

	var base := TYPES.Block.of(DEFAULTS.characters_block("default"))
	var fluttershy: Dictionary = PROFILE.merge_chain(base.raw(), {}, "fluttershy")
	check(not (fluttershy.get("poses", {}) as Dictionary).is_empty(),
		"built-in poses seed without a saved block")

	C._save_preferences("fluttershy", TYPES.Block.of({"intensity": "soft"}))
	var saved: Dictionary = C._read().get("characters", {})
	var entry: Dictionary = (saved as Dictionary).get("fluttershy", {})
	var stored: Dictionary = entry.get("preferences", {})
	check(stored.has("intensity") and not stored.has("notes"),
		"a save stores only the preference difference")
	C._reset_preferences("fluttershy")

	# The teat size is a per-mare field: it saves as its own difference, merges over the template
	# and resets with the rest of the profile.
	C._save_preferences("fluttershy", TYPES.Block.of({"teat_size": "large"}))
	saved = C._read().get("characters", {})
	entry = (saved as Dictionary).get("fluttershy", {})
	stored = entry.get("preferences", {})
	check(str(stored.get("teat_size", "")) == "large" and not stored.has("notes"),
		"a saved teat size stores only its own difference")
	check(C.char("fluttershy").preferences.str_value("teat_size", "") == "large",
		"the saved teat size merges over the template")
	check(not PROFILE.preferences_match(C.char("fluttershy").preferences,
		PROFILE.default_preferences("fluttershy", C._read())),
		"a changed teat size is a real preset difference")
	C._reset_preferences("fluttershy")
	check(C.char("fluttershy").preferences.str_value("teat_size", "") == "auto",
		"a reset restores the automatic teat size")

	var consent := C.char("fluttershy").consent
	var mutated := consent.raw().duplicate(true)
	mutated["anal"] = not consent.bool_value("anal", false)
	check(C.char("fluttershy").consent.raw() == consent.raw(),
		"a consent caller cannot mutate the memoized block")
	C._save_consent("fluttershy", consent)
	saved = C._read().get("characters", {})
	entry = (saved as Dictionary).get("fluttershy", {})
	check(not entry.has("consent"), "saving the resolved consent stores nothing")
	var changed := consent.raw().duplicate(true)
	changed["public"] = not consent.bool_value("public", false)
	C._save_consent("fluttershy", TYPES.Block.of(changed))
	saved = C._read().get("characters", {})
	entry = (saved as Dictionary).get("fluttershy", {})
	var consent_diff: Dictionary = entry.get("consent", {})
	check(consent_diff.has("public") and not consent_diff.has("anal"),
		"a consent save stores only the changed key")
	check(C.char("fluttershy").consent.bool_value("public")
		== bool(changed.get("public", false)),
		"a consent save invalidates the memoized block")
	C._save_consent("fluttershy", consent)


## A participation block is a subtractive capability layer. A player's `eligible` assertion is
## never stored, and only the player's real participation differences are saved.
func _check_participation() -> void:
	var data := {"characters": {"fluttershy": {
		"eligible": true,
		"profile": {"participation": {"acts": true, "anatomy": false, "tail": true}},
	}}}
	var normalized := PROFILE.normalize_character_overrides(data)
	var entry: Dictionary = (normalized.get("characters", {}) as Dictionary).get("fluttershy", {})
	check(not entry.has("eligible"), "a player's eligible assertion is dropped")
	var participation: Dictionary = (entry.get("profile", {}) as Dictionary).get("participation", {})
	check(not participation.has("acts"), "an unchanged participation is not stored")
	check(not bool(participation.get("anatomy", true)), "a changed participation is kept")
	check(not participation.has("tail"), "an unchanged participation is not stored")

	var resolved := PROFILE.profile_participation("fluttershy", C._read(),
		C.generation, C.provider_revision)
	check(resolved.bool_value("acts", false), "the base participation is all allowed")
	check(resolved.bool_value("anatomy", false), "the base participation is all allowed")
	check(resolved.bool_value("tail", false), "the base participation is all allowed")

	C._save_participation("fluttershy",
		TYPES.Block.of({"acts": false, "anatomy": true, "tail": true}))
	var saved: Variant = C._read().get("characters", {})
	var saved_entry: Dictionary = (saved as Dictionary).get("fluttershy", {})
	var saved_profile: Dictionary = (saved_entry.get("profile", {}) as Dictionary).get("participation", {})
	check(not bool(saved_profile.get("acts", true)), "a saved opt-out is stored")
	check(not saved_profile.has("anatomy"), "an unchanged participation is not stored")
	check(not saved_profile.has("tail"), "an unchanged participation is not stored")
	var opted_out := PROFILE.profile_participation("fluttershy", C._read(),
		C.generation, C.provider_revision)
	check(not opted_out.bool_value("acts", true), "the memoized profile invalidates on a save")
	C._reset_participation("fluttershy")
	var after: Variant = C._read().get("characters", {})
	check(not (after as Dictionary).has("fluttershy"), "reset removes the participation block")
	var restored := PROFILE.profile_participation("fluttershy", C._read(),
		C.generation, C.provider_revision)
	check(restored.bool_value("acts", false), "the memoized profile invalidates on a reset")
