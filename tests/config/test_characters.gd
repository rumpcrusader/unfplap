extends "res://mods/unfplap/tests/support/suite.gd"
## The merged cast: one `default` entry, no `anon`, the base cast, and a live adult mare added by
## `track` while an unknown lookup stays out of it.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_characters.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const ROSTER := preload("res://mods/unfplap/config/roster.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")


func run() -> void:
	C.reset_providers()
	_check_roster()
	_check_cast()
	_check_lookup()
	_check_track()
	_check_record()
	if failures == 0:
		print("CONFIG_CHARACTERS_PASS")
	finish()


## The shipped roster: one display name and one editable template per ordered mare.
func _check_roster() -> void:
	check(ROSTER.ORDER.size() == ROSTER.NAMES.size(),
		"every pony has a display name")
	check(ROSTER.ORDER.size() == ROSTER.TEMPLATES.size(),
		"every editable pony has a preference template")


func _check_cast() -> void:
	var cast := C.chars
	check(cast.has("default"), "the global profile is the one default entry")
	check(C.char("default").default, "the default entry marks itself")
	check(not cast.has("anon"), "the player-part scope is never an entry")
	check(cast.has("fluttershy"), "the base cast is present")
	check(cast.size() >= ROSTER.ORDER.size(), "the base cast is in the cast")
	var names: Array[String] = []
	for id: String in cast:
		names.append(id)
	check(names[0] == "default", "the default entry comes first")
	var default_entries := 0
	for id: String in cast:
		if C.char(id).default:
			default_entries += 1
	check(default_entries == 1, "exactly one entry is the global profile")


func _check_lookup() -> void:
	var before := C.chars.size()
	var unknown := C.char("not_a_real_mare")
	check(not unknown.known, "an unknown id is not known")
	check(unknown.name == "Not A Real Mare", "an unknown id still gets a display name")
	check(C.chars.size() == before, "a queried unknown id does not join the cast")
	check(unknown.preferences.raw() == PROFILE.default_preferences_for(
		TYPES.Block.of(C._defaults().get("default", {})), "not_a_real_mare").raw(),
		"an unknown id resolves the global profile")


func _check_track() -> void:
	var before := C.chars.size()
	var seen: Array[int] = [0]
	var listener := func() -> void: seen[0] += 1
	CHANGE.on_changed(listener)
	C.track("live_mare")
	CHANGE.off_changed(listener)
	check(C.chars.has("live_mare"), "a tracked mare joins the cast")
	check(C.chars.size() == before + 1, "track adds one entry")
	check(seen[0] == 1, "track emits one change pass")
	C.track("")
	C.track("anon")
	check(not C.chars.has("anon"), "the player-part scope is never tracked")


func _check_record() -> void:
	var record := C.char("fluttershy")
	check(record.id == "fluttershy", "the record carries its id")
	check(record.name == "Fluttershy", "the record carries her name")
	check(record.known, "a base mare is known")
	check(not record.sources.is_empty() == false, "a base mare has no provider source")
	check(not record.preferences.raw().is_empty(), "the preference block resolves")
	check(record.consent.has("public"), "the consent block resolves")
	check(record.participation.bool_value("acts", true), "the participation block resolves")
	check(not record.identity.has("eligible") or record.has_assertion,
		"the identity carries the assertion only when a provider set one")
	check(record.poses.has("missionary") and record.poses.has("standing"),
		"the public poses are in the record")
	check(not record.placement.raw().is_empty(), "the placement block resolves")
	check(near(record.placement_for("").raw().get("offset_y", 0.0),
		record.placement.raw().get("offset_y", 0.0)), "the default fit matches her placement")
	check(not record.raw().is_empty(), "the merged template is available")
