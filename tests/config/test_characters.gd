extends "res://mods/unfplap/tests/support/suite.gd"
## The merged cast: one `default` entry, no `anon`, the base cast, and a live adult mare added by
## `track` while an unknown lookup stays out of it.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_characters.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const PONY_CONFIG := preload("res://world/population/pony_population_config.gd")

## The mod's own roster keys, and the game spellings they must not leak into shipped data.
const STABLE_CAST := ["applejack", "celestia", "cheerilee", "fluttershy", "pinkie_pie",
	"rainbow_dash", "rarity", "twilight_sparkle"]
const GAME_CAST := ["applesack", "celeste", "teacherlee", "flustershy", "ponka_po",
	"blue_fast", "charity", "purple_smart"]


func run() -> void:
	C.reset_providers()
	_check_base_cast()
	_check_lookup_memo()
	_check_cast()
	_check_lookup()
	_check_track()
	_check_provider_mare()
	_check_record()
	_check_stable_ids()
	if failures == 0:
		print("CONFIG_CHARACTERS_PASS")
	finish()


## The base cast is the game's own catalogue: every adult mare, alphabetically, named by the game.
func _check_base_cast() -> void:
	var order := PROFILE.character_order()
	check(not order.is_empty(), "the game catalogue yields a base cast")
	var sorted := order.duplicate()
	sorted.sort()
	check(order == sorted, "the base cast is alphabetical")
	check(PROFILE.pony_is_adult_mare("fluttershy"), "a base adult mare is in the base cast")
	check(not PROFILE.pony_is_adult_mare("big_mcintosh"), "a stallion is not a base mare")
	check(not PROFILE.pony_is_adult_mare("apple_bloom"), "a filly is not a base mare")
	check(not PROFILE.pony_is_adult_mare("not_a_real_mare"), "an id outside the catalogue is no mare")
	check(not "twist" in order and not "fiddly_twang" in order,
		"a mislabelled schoolfilly with no shipped profile stays out of the cast")
	check(C.char("trixie").name == "Trixie Lulamoon", "a base mare takes the game's display name")
	check(C.char("not_a_real_mare").name == "Not A Real Mare",
		"an id outside the catalogue takes the game's fallback name")


## A cast miss is memoised for the settings generation, so a hot lookup is not a template rebuild.
func _check_lookup_memo() -> void:
	var known := C.char("trixie")
	check_same(known, C.char("trixie"), "a known lookup keeps its record between asks")
	var unknown := C.char("memo_unknown")
	check_same(unknown, C.char("memo_unknown"), "an unknown lookup keeps its record between asks")


func _check_cast() -> void:
	var cast := C.chars
	check(cast.has("default"), "the global profile is the one default entry")
	check(C.char("default").default, "the default entry marks itself")
	check(not cast.has("anon"), "the player-part scope is never an entry")
	check(cast.has("fluttershy"), "the base cast is present")
	check(cast.size() >= PROFILE.character_order().size(), "the base cast is in the cast")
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
	check(not C.chars.has("memo_unknown"), "a memoised unknown lookup stays out of the cast")
	check(unknown.preferences == PROFILE.default_preferences_for(
		DOCUMENT.shipped_base(C._decl_order).get("default", {}), "not_a_real_mare"),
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


func _check_provider_mare() -> void:
	var owner := Node.new()
	root.add_child(owner)
	var registered := C.register_provider(owner, {
		"id": "chrysalis", "source": "config_test", "name": "Queen Chrysalis",
		"eligible": true, "preferences": {"intensity": "rough"},
	})
	check(registered.ok, "a provider mare outside the base catalogue registers")
	check(C.chars.has("chrysalis"), "a provider mare joins the cast")
	check(C.char("chrysalis").name == "Queen Chrysalis", "a provider mare keeps her provider name")
	check(C.char("chrysalis").has_assertion and C.char("chrysalis").eligible,
		"a provider mare keeps her eligible assertion")
	check(not PROFILE.pony_is_adult_mare("chrysalis"),
		"the provider mare is not a base catalogue adult")
	var before := C.chars.size()
	C.track("chrysalis")
	check(C.chars.size() == before, "tracking a provider mare does not duplicate her")
	check(C.char("chrysalis").eligible, "tracking keeps the provider assertion")
	C.track("live_provider_mare")
	check(C.chars.has("live_provider_mare"), "a live mare outside every catalogue still joins")
	check(C.chars.size() == before + 1, "the live mare adds one entry")
	C.unregister_provider(owner.get_instance_id(), "chrysalis")
	check(C.chars.has("chrysalis"), "a tracked mare stays after her provider layer leaves")
	check(not C.char("chrysalis").has_assertion, "the provider assertion leaves with its layer")
	owner.free()


func _check_record() -> void:
	var record := C.char("fluttershy")
	check(record.id == "fluttershy", "the record carries its stable id")
	check(record.name == PROFILE.pony_display_name("fluttershy"),
		"the record carries the game's display label")
	check(record.known, "a base mare is known")
	check(record.sources.is_empty(), "a base mare has no provider source")
	check(not record.preferences.is_empty(), "the preference block resolves")
	check(record.consent.has("public"), "the consent block resolves")
	check(bool(record.participation.get("acts", true)), "the participation block resolves")
	check(not record.identity.has("eligible") or record.has_assertion,
		"the identity carries the assertion only when a provider set one")
	check(record.poses.has("missionary") and record.poses.has("standing"),
		"the public poses are in the record")
	check(not record.placement.is_empty(), "the placement block resolves")
	check(not record.raw().is_empty(), "the merged template is available")


## The shipped roster and every lookup stay under the mod's stable ids without the game's legacy
## alias layer; the display label is the game's own, not a copy in the mod.
func _check_stable_ids() -> void:
	var order := PROFILE.character_order()
	var placement: Dictionary = SHIPPED_DATA.characters_block("anatomy.placement")
	var missing: Array[String] = []
	var leaked: Array[String] = []
	for index: int in STABLE_CAST.size():
		var stable: String = STABLE_CAST[index]
		var game: String = GAME_CAST[index]
		if not PROFILE.TEMPLATES.has(stable):
			missing.append("template " + stable)
		if not stable in order:
			missing.append("order " + stable)
		if not placement.has(stable):
			missing.append("placement " + stable)
		if C.char(stable).id != stable:
			missing.append("record " + stable)
		if C.char(game).id != stable:
			missing.append("game spelling " + game)
		var label := PROFILE.pony_display_name(stable)
		if label.is_empty() or label != _game_label(stable):
			missing.append("label " + stable)
		if C.char(stable).name != label:
			missing.append("record label " + stable)
		if PROFILE.TEMPLATES.has(game) or game in order or placement.has(game):
			leaked.append(game)
	check(missing.is_empty(), "stable ids resolve templates, cast, placement and labels: %s"
		% str(missing))
	check(leaked.is_empty(), "game spellings are not shipped roster keys: %s" % str(leaked))
	check_size(PROFILE.TEMPLATES, 103, "the shipped roster keeps all templates")
	check_size(placement, 73, "the shipped placement keeps all rows")
	check(PROFILE.TEMPLATES.has("sunset_shimmer") and placement.has("sunset_shimmer"),
		"the retired resident keeps her template and placement rows")


## The label the game itself would show for a pony: its Names table, else its scene identity.
func _game_label(id: String) -> String:
	var names := root.get_node_or_null("Names")
	if names != null and names.has_method("display_name"):
		var value := str(names.call("display_name", PONY_ID.game_id(id))).strip_edges()
		if not value.is_empty():
			return value
	var path := str(PONY_CONFIG.catalogue().get(PONY_ID.game_id(id), ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		return ""
	var scene := load(path) as PackedScene
	if scene == null:
		return ""
	var state := scene.get_state()
	for index: int in state.get_node_property_count(0):
		if state.get_node_property_name(0, index) == &"identity":
			var identity: Variant = state.get_node_property_value(0, index)
			if identity != null:
				return str(identity.get("display_name")).strip_edges()
	return ""
