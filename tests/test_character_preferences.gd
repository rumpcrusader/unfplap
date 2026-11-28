extends "res://mods/unfplap/tests/support/suite.gd"
## The base-game character catalog is an explicit, adult, well-formed preference profile for every
## shipped template. One validation pass per row, plus the settings merge for one catalog mare.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_character_preferences.gd

const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const GAME := preload("res://mods/unfplap/config/game.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The base game's young ponies and the two adults whose identity resource does not match
## their written profile. They must stay out of the preference roster.
const EXCLUDED := [
	"twist", "fiddly_twang", "spike",
	"apple_bloom", "sweetie_belle", "scootaloo", "diamond_tiara", "silver_spoon",
	"dinky_doo", "ruby_pinch", "archer", "noi",
]
const STALLIONS := [
	"big_mcintosh", "braeburn", "caramel", "comet_tail", "compass_star", "double_diamond",
	"dr_caballeron", "drwhooves", "flash_sentry", "igneous_rock", "jackpot", "king_sombra",
	"night_light", "noteworthy", "party_favor", "pokey_pierce", "prince_blueblood",
	"shining_armor", "soarin", "sunburst", "thunderlane",
]



func run() -> void:
	var seen: Dictionary = {}
	var duplicates: PackedStringArray = []
	for id: Variant in PROFILE.TEMPLATES:
		var key := str(id)
		if seen.has(key):
			duplicates.append(key)
		seen[key] = true
	check(duplicates.is_empty(), "template ids are unique: " + ", ".join(duplicates))

	var unnamed: PackedStringArray = []
	for id: Variant in PROFILE.TEMPLATES:
		if GAME.pony_display_name(str(id)).strip_edges().is_empty():
			unnamed.append(str(id))
	check(unnamed.is_empty(), "every template has a display name: " + ", ".join(unnamed))

	var unresolved: PackedStringArray = []
	for id: Variant in PROFILE.TEMPLATES:
		var problem := _row_problem(str(id))
		check(problem.is_empty(), "row %s: %s" % [str(id), problem])
		var template: Dictionary = PROFILE.TEMPLATES.get(id, {})
		var notes := str((template.get("preferences", {}) as Dictionary).get("notes", ""))
		if str(PREFERENCES.resolve(template.get("preferences", {})).get("notes", "")) \
				!= notes.strip_edges():
			unresolved.append(str(id))
	check(unresolved.is_empty(), "resolve keeps every note: " + ", ".join(unresolved))

	var base: Dictionary = SHIPPED_DATA.characters_block("default")
	var merged: Dictionary = PROFILE.merge_chain(base, {}, "aloe")
	var merged_preference: Dictionary = merged.get("preferences", {})
	check(str(merged_preference.get("notes", "")).begins_with("You ")
		and not (merged_preference.get("touch", []) as Array).is_empty(),
		"a catalog mare's profile merges through the settings service")

	if failures == 0:
		print("CHARACTER_PREFERENCES_PASS")
	finish()


## The whole row schema. A non-empty result names the first broken rule; the caller prints it with
## the row id so one failing mare does not hide the rest.
func _row_problem(id: String) -> String:
	if id in EXCLUDED:
		return "a young or mislabelled pony is not romanceable"
	if id in STALLIONS:
		return "a stallion is not an adult mare"
	if str(GAME.pony_display_name(id)).strip_edges().is_empty():
		return "no display name"
	var template: Variant = PROFILE.TEMPLATES.get(id, null)
	if not template is Dictionary or (template as Dictionary).is_empty():
		return "no shipped template"
	var preference: Variant = (template as Dictionary).get("preferences", null)
	if not preference is Dictionary:
		return "no preferences block"
	var pref: Dictionary = preference
	for key: Variant in pref:
		var name := str(key)
		if name == "pose":
			return "has the legacy pose key"
		if not name in PREFERENCES.KEYS:
			return "unknown preference key " + name
	var intensity := str(pref.get("intensity", ""))
	if not intensity in PREFERENCES.INTENSITIES:
		return "invalid intensity " + intensity
	var pattern := str(pref.get("pattern", ""))
	if not pattern in PREFERENCES.PATTERNS:
		return "invalid pattern " + pattern
	var warmth := str(pref.get("warmth", ""))
	if not warmth in PREFERENCES.WARMTHS:
		return "invalid warmth " + warmth
	# The main cast predates the explicit tolerance row; its absence resolves to `normal`.
	var tolerance := str(pref.get("tolerance", "normal"))
	if not tolerance in PREFERENCES.TOLERANCES:
		return "invalid tolerance " + tolerance
	var touch: Variant = pref.get("touch", [])
	if not touch is Array or (touch as Array).is_empty():
		return "likes no touch"
	for value: Variant in (touch as Array):
		if not str(value) in PREFERENCES.TOUCHES:
			return "unknown liked touch " + str(value)
	var talk: Variant = pref.get("talk", [])
	if not talk is Array:
		return "talk is not a list"
	for value: Variant in (talk as Array):
		if not str(value) in PREFERENCES.TALKS:
			return "unknown talk " + str(value)
	var dislikes: Variant = pref.get("dislikes", [])
	if not dislikes is Array:
		return "dislikes is not a list"
	for value: Variant in (dislikes as Array):
		var key := str(value)
		if not (key in PREFERENCES.TOUCHES or key in PREFERENCES.TALKS):
			return "unknown dislike " + key
		if key in (touch as Array) or key in (talk as Array):
			return "a dislike is also a like: " + key
	var notes := str(pref.get("notes", ""))
	if not notes.begins_with("You "):
		return "notes are not second person"
	if notes.length() > 260:
		return "notes are too long"
	return ""
