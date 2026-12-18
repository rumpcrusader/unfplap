extends RefCounted
## The per-character merge chain: the global default, her shipped template, provider layers and the
## player's saved differences, resolved into the typed blocks a consumer reads. Placement follows
## the same chain. The player document is passed in and returned; the service owns the write.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const CONSENT := preload("res://mods/unfplap/config/consent.gd")
const PARTICIPATION := preload("res://mods/unfplap/shared/participation.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const PONY_CONFIG := preload("res://world/population/pony_population_config.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")

## The shipped per-mare templates, read once from `config/characters.json`. Read-only: callers
## copy a template before merging. A provider layer is applied by `config/api.gd`, never here.
static var TEMPLATES: Dictionary = SHIPPED_DATA.characters_block("characters")

## Resolved identity facts per mare, rebuilt on a settings generation or provider revision change;
## resolving a whole template per mare per scan was the idle offer scan's largest cost.
static var _identity_cache: Dictionary = {}
static var _identity_generation := -1
static var _identity_revision := -1
## Resolved consent per mare, rebuilt with the same two keys. A returned dictionary is always a
## detached copy, so a caller cannot change the cache.
static var _consent_cache: Dictionary = {}
static var _consent_generation := -1
static var _consent_revision := -1


## The base catalogue, read once: the scene path of every pony the game can spawn.
static var _catalogue: Dictionary = {}
static var _catalogue_loaded := false
## The scene identity per id, read once from the scene state and never instanced.
static var _identities: Dictionary = {}


# ---------------------------------------------------------------- the base cast
## Every id the base game's catalogue can spawn, in catalogue order and under the mod's stable
## spelling.
static func catalogue_ids() -> Array[String]:
	var out: Array[String] = []
	for key: Variant in _game_catalogue().keys():
		var id := PONY_ID.original_id(str(key))
		if not out.has(id):
			out.append(id)
	return out


## The display name the base game gives a pony: the game's Names table (a player's own label wins
## there) over her scene identity's name, then the game's fallback. The mod never renames a base
## mare.
static func pony_display_name(id: String) -> String:
	var key := PONY_ID.game_id(id)
	var names := _names_node()
	if names != null and names.has_method("display_name"):
		var label := str(names.call("display_name", key)).strip_edges()
		if not label.is_empty():
			return label
	var identity := _scene_identity(key)
	if identity != null:
		var name := str(identity.get("display_name")).strip_edges()
		if not name.is_empty():
			return name
	return PONY_CONFIG.pony_name(key)


## Whether the base game marks the id as an adult mare: an identity is present, she is not a filly
## and not a stallion. A provider id outside the catalogue is never a base mare.
static func pony_is_adult_mare(id: String) -> bool:
	var identity := _scene_identity(PONY_ID.game_id(id))
	if identity == null or identity.get("race") == null:
		return false
	return not bool(identity.get("filly")) and not bool(identity.get("stallion"))


## The game's Names autoload, or null before the tree exists.
static func _names_node() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("Names") if tree != null else null


## The identity resource a pony's scene carries, read from the scene state so the scene is never
## instanced. Null for an id the catalogue does not know or a scene without one.
static func _scene_identity(id: String) -> Resource:
	if _identities.has(id):
		return _identities[id]
	var found: Resource = null
	var path := str(_game_catalogue().get(id, ""))
	if not path.is_empty() and ResourceLoader.exists(path):
		var scene := load(path) as PackedScene
		if scene != null:
			var state := scene.get_state()
			for index: int in state.get_node_property_count(0):
				if state.get_node_property_name(0, index) == &"identity":
					found = state.get_node_property_value(0, index) as Resource
	_identities[id] = found
	return found


static func _game_catalogue() -> Dictionary:
	if not _catalogue_loaded:
		_catalogue_loaded = true
		_catalogue = PONY_CONFIG.catalogue()
	return _catalogue


## Whether the mod knows the id: a base adult mare, a shipped template or a provider mare.
static func is_known(id: String) -> bool:
	var key := PONY_ID.original_id(id)
	return pony_is_adult_mare(key) or TEMPLATES.has(key) or PROVIDERS.has(key)


## The base cast: every adult mare in the game's catalogue with a shipped profile, in alphabetical
## order. The shipped profile is the mod's written adult set, so the two base ponies whose identity
## flags miss their written age carry none and stay out. Provider ids, player overrides and live
## mares are added by the facade and never filtered here.
static func character_order() -> Array[String]:
	var out: Array[String] = []
	for id: String in catalogue_ids():
		if TEMPLATES.has(id) and pony_is_adult_mare(id):
			out.append(id)
	out.sort()
	return out


## The saved `default` template, or the shipped one when the file has none.
static func profile_base(data: Dictionary) -> Dictionary:
	var value: Variant = data.get("default")
	return value if value is Dictionary else SHIPPED_DATA.characters_block("default")


## The saved per-mare overrides block; a malformed block reads as none.
static func profile_characters(data: Dictionary) -> Dictionary:
	var value: Variant = data.get("characters")
	return value if value is Dictionary else {}


## The merged default + per-character template actually used at runtime, with pose defaults
## filled and preferences resolved.
static func template_for(id: String, data: Dictionary) -> Dictionary:
	return merge_chain(profile_base(data), profile_characters(data), id)


## Merge for `template_for`: the built-in template, then provider layers, then the saved player
## differences. Provider layers are process state, so tests that register one reset it.
static func merge_chain(base: Dictionary, characters: Dictionary, id: String) -> Dictionary:
	var key := PONY_ID.original_id(id)
	var selected: Dictionary = base.duplicate(true)
	# A known mare's whole template is the base for provider and player layers, so removing a
	# saved override returns to her shipped template instead of the global default.
	var character_default: Variant = TEMPLATES.get(key, {})
	if character_default is Dictionary and not (character_default as Dictionary).is_empty():
		selected = DOCUMENT.merge(selected, character_default)
	var provided := PROVIDERS.template_for(key)
	if not provided.is_empty():
		selected = DOCUMENT.merge(selected, provided.to_dict())
	if characters.has(key):
		var over: Variant = characters[key]
		if over is Dictionary:
			selected = DOCUMENT.merge(selected, over)
	selected["preferences"] = PREFERENCES.resolve(selected.get("preferences", {}))
	return DOCUMENT.fill_pose_defaults(selected)


## The resolved preference block for a mare.
static func preferences(id: String, data: Dictionary) -> Dictionary:
	return PREFERENCES.resolve(template_for(id, data).get("preferences", {}))


## The preference profile a character returns to when her saved override is removed: her built-in
## template plus any provider layer for a known or registered mare, the global default otherwise.
static func default_preferences_for(base: Dictionary, id: String) -> Dictionary:
	var template := merge_chain(base, {}, id)
	return PREFERENCES.resolve(template.get("preferences", {}))


static func default_preferences(id: String, data: Dictionary) -> Dictionary:
	return default_preferences_for(profile_base(data), id)


## Compare two preference profiles. Arrays are sets, so a reordered saved list still matches.
static func preferences_match(a: Dictionary, b: Dictionary) -> bool:
	var left := PREFERENCES.resolve(a)
	var right := PREFERENCES.resolve(b)
	for key: String in ["intensity", "pattern", "warmth", "tolerance", "notes", "teat_size"]:
		if str(left.get(key, "")) != str(right.get(key, "")):
			return false
	for key: String in ["touch", "talk", "dislikes"]:
		if not DOCUMENT.same_set(left.get(key, []), right.get(key, [])):
			return false
	return true


## integration: her consent for the optional anatomy actions. A per-character override wins, else
## the id's deterministic defaults. Memoized on the settings generation and provider revision.
static func consent(id: String, data: Dictionary, generation: int, revision: int) -> Dictionary:
	if _consent_generation != generation or _consent_revision != revision:
		_consent_generation = generation
		_consent_revision = revision
		_consent_cache.clear()
	var cached: Variant = _consent_cache.get(id)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var template := template_for(id, data)
	var resolved := CONSENT.resolve(id, template.get("consent", {}))
	_consent_cache[id] = resolved
	return resolved.duplicate(true)


## integration: save only the consent block. Preferences and poses are preserved. Like
## preferences, only differences from her resolved consent defaults are stored.
static func save_consent(id: String, values: Dictionary, data: Dictionary) -> Dictionary:
	var characters: Variant = data.get("characters", {})
	if not characters is Dictionary:
		characters = {}
	var roster: Dictionary = characters
	var entry: Variant = roster.get(id, {})
	if not entry is Dictionary:
		entry = {}
	var character: Dictionary = entry
	var base := profile_base(data)
	var defaults := profile_consent(base, id)
	var cleaned := CONSENT.clean(values)
	var diff: Dictionary = {}
	for key: String in CONSENT.KEYS:
		if cleaned.has(key) and bool(cleaned[key]) != bool(defaults.get(key, false)):
			diff[key] = bool(cleaned[key])
	if diff.is_empty():
		character.erase("consent")
	else:
		character["consent"] = diff
	if character.is_empty():
		roster.erase(id)
	else:
		roster[id] = character
	if roster.is_empty():
		data.erase("characters")
	else:
		data["characters"] = roster
	return data


## The consent a character gets from her built-in template plus provider layers, before the
## player's saved differences.
static func profile_consent(base: Dictionary, id: String) -> Dictionary:
	var template := merge_chain(base, {}, id)
	return CONSENT.resolve(id, template.get("consent", {}))


## The participation block a character gets from her built-in template plus provider layers; the
## provider's `eligible` assertion lives outside it.
static func profile_participation_for(base: Dictionary, id: String) -> Dictionary:
	var template := merge_chain(base, {}, id)
	return PARTICIPATION.resolve(profile_participation_raw(template))


static func profile_participation_raw(template: Dictionary) -> Variant:
	var raw: Variant = template.get("profile", {})
	if raw is Dictionary:
		return (raw as Dictionary).get("participation", {})
	return {}


## The identity half of a mare's resolved profile: the provider-only `eligible` assertion and the
## participation block. Memoized on the settings generation and provider revision.
static func profile_identity(id: String, data: Dictionary, generation: int,
		revision: int) -> Dictionary:
	if _identity_generation != generation or _identity_revision != revision:
		_identity_generation = generation
		_identity_revision = revision
		_identity_cache.clear()
	var cached: Variant = _identity_cache.get(id)
	if cached is Dictionary:
		return (cached as Dictionary).duplicate(true)
	var template := merge_chain(profile_base(data), profile_characters(data), id)
	var resolved: Dictionary = {}
	var raw: Variant = template.get("eligible", null)
	if raw is bool:
		resolved["eligible"] = bool(raw)
	resolved["participation"] = PARTICIPATION.resolve(profile_participation_raw(template))
	_identity_cache[id] = resolved
	return resolved.duplicate(true)


## The resolved participation block for a mare: built-in default, provider layer, then her saved
## differences. It is a subtractive layer, so `true` means "does not veto".
static func profile_participation(id: String, data: Dictionary, generation: int,
		revision: int) -> Dictionary:
	return profile_identity(id, data, generation, revision).get("participation", {})


## Whether a provider asserted an eligibility value for the mare; without one the game decides.
static func profile_has_assertion(id: String, data: Dictionary, generation: int,
		revision: int) -> bool:
	return profile_identity(id, data, generation, revision).has("eligible")


## The resolved provider-only `eligible` assertion. `true`/`false` is a provider's assertion;
## `profile_has_assertion` distinguishes an absent one. The player's saved block never carries it.
static func profile_eligible(id: String, data: Dictionary, generation: int, revision: int) -> bool:
	var identity := profile_identity(id, data, generation, revision)
	return bool(identity.get("eligible", false))


## Save only the participation block; preferences, consent and poses are preserved, and
## only keys that differ from her resolved default are stored.
static func save_participation(id: String, values: Dictionary, data: Dictionary) -> Dictionary:
	var characters: Variant = data.get("characters", {})
	if not characters is Dictionary:
		characters = {}
	var roster: Dictionary = characters
	var entry: Variant = roster.get(id, {})
	if not entry is Dictionary:
		entry = {}
	var character: Dictionary = entry
	var base := profile_base(data)
	var defaults := profile_participation_for(base, id)
	var cleaned := PARTICIPATION.clean(values)
	var diff: Dictionary = {}
	for key: String in PARTICIPATION.KEYS:
		if cleaned.has(key) and bool(cleaned[key]) != bool(defaults.get(key, true)):
			diff[key] = bool(cleaned[key])
	if diff.is_empty():
		character.erase("profile")
	else:
		var profile: Variant = character.get("profile", {})
		if not profile is Dictionary:
			profile = {}
		(profile as Dictionary)["participation"] = diff
		character["profile"] = profile
	if character.is_empty():
		roster.erase(id)
	else:
		roster[id] = character
	if roster.is_empty():
		data.erase("characters")
	else:
		data["characters"] = roster
	return data


## Remove only the participation override; the provider's default returns. Preferences, consent
## and poses stay.
static func reset_participation(id: String, data: Dictionary) -> Dictionary:
	var characters: Variant = data.get("characters", {})
	if not characters is Dictionary:
		characters = {}
	var roster: Dictionary = characters
	var entry: Variant = roster.get(id, {})
	if entry is Dictionary:
		var character: Dictionary = entry
		if character.has("profile"):
			var profile: Variant = character["profile"]
			if profile is Dictionary:
				(profile as Dictionary).erase("participation")
				if (profile as Dictionary).is_empty():
					character.erase("profile")
			else:
				character.erase("profile")
		if character.is_empty():
			roster.erase(id)
		else:
			roster[id] = character
	else:
		roster.erase(id)
	if roster.is_empty():
		data.erase("characters")
	else:
		data["characters"] = roster
	return data


## A provider name is a layer only where the base game has no mare: it never renames one.
static func character_name(id: String) -> String:
	if pony_is_adult_mare(id) or TEMPLATES.has(id):
		return pony_display_name(id)
	var provided := PROVIDERS.name_for(id)
	if not provided.is_empty():
		return provided
	return pony_display_name(id)


## Save only the preference block; poses are preserved. Only keys that differ from her
## resolved default are stored, so a provider update still reaches the rest.
static func save_preferences(id: String, preferences: Dictionary, data: Dictionary) -> Dictionary:
	var characters: Variant = data.get("characters", {})
	if not characters is Dictionary:
		characters = {}
	var roster: Dictionary = characters
	var entry: Variant = roster.get(id, {})
	if not entry is Dictionary:
		entry = {}
	var character: Dictionary = entry
	var base := profile_base(data)
	var defaults := default_preferences_for(base, id)
	# A partial input changes only the keys it names; missing keys keep the resolved default.
	var intended := PREFERENCES.resolve(DOCUMENT.merge(defaults, preferences))
	var diff := DOCUMENT.preferences_diff(intended, defaults)
	if diff.is_empty():
		character.erase("preferences")
	else:
		character["preferences"] = diff
	if character.is_empty():
		roster.erase(id)
	else:
		roster[id] = character
	if roster.is_empty():
		data.erase("characters")
	else:
		data["characters"] = roster
	return data


## Remove only the preference override; the generated/default preference returns. Poses stay.
static func reset_preferences(id: String, data: Dictionary) -> Dictionary:
	var characters: Variant = data.get("characters", {})
	if not characters is Dictionary:
		characters = {}
	var roster: Dictionary = characters
	var entry: Variant = roster.get(id, {})
	if entry is Dictionary:
		(entry as Dictionary).erase("preferences")
		if (entry as Dictionary).is_empty():
			roster.erase(id)
		else:
			roster[id] = entry
	else:
		roster.erase(id)
	if roster.is_empty():
		data.erase("characters")
	else:
		data["characters"] = roster
	return data


## Strip a saved character block down to the player's genuine changes against her template. A value
## that disagrees with today's template is kept, because it may be a real edit. Idempotent.
static func normalize_character_overrides(data: Dictionary) -> Dictionary:
	var roster: Variant = data.get("characters")
	if not roster is Dictionary:
		return data
	var cleaned: Dictionary = {}
	for key: Variant in (roster as Dictionary).keys():
		var id := str(key)
		var raw: Variant = (roster as Dictionary)[key]
		if not raw is Dictionary:
			cleaned[id] = raw
			continue
		var entry: Dictionary = (raw as Dictionary).duplicate(true)
		# The provider's `eligible` assertion never becomes a player value.
		entry.erase("eligible")
		# The profile block is a sparse capability layer; only the player's real differences
		# from the provider's default are stored.
		if entry.has("profile"):
			var profile: Variant = entry["profile"]
			if profile is Dictionary:
				var cleaned_profile := clean_profile(profile, profile_base(data), id)
				if cleaned_profile.is_empty():
					entry.erase("profile")
				else:
					entry["profile"] = cleaned_profile
			else:
				entry.erase("profile")
		var built_in: Variant = TEMPLATES.get(id, {})
		var template: Dictionary = {}
		if built_in is Dictionary and not (built_in as Dictionary).is_empty():
			template = built_in
			if entry.has("preferences"):
				var saved: Variant = entry["preferences"]
				if saved is Dictionary and not (saved as Dictionary).is_empty():
					var diff := DOCUMENT.preferences_present_diff(
						saved, template.get("preferences", {}))
					if diff.is_empty():
						entry.erase("preferences")
					else:
						entry["preferences"] = diff
				else:
					entry.erase("preferences")
			# These blocks are kept whole once any part of them was edited. A provider update
			# inside an edited block is an edge case; the player's block stays authoritative.
			for field: String in ["poses"]:
				if entry.has(field) and entry[field] == template.get(field, null):
					entry.erase(field)
			for field: String in ["cue_gap", "aftercare_min", "smack_zone_radius"]:
				if entry.has(field) and entry[field] == template.get(field, null):
					entry.erase(field)
		# Consent is not tied to a built-in template. Old files stored all three keys even when
		# the player never changed one; keep only real differences so a provider's consent
		# defaults still apply to the rest.
		if entry.has("consent"):
			var saved_consent: Variant = entry["consent"]
			if saved_consent is Dictionary and not (saved_consent as Dictionary).is_empty():
				var consent_defaults := CONSENT.resolve(id, template.get("consent", {}))
				var saved := CONSENT.clean(saved_consent)
				var diff: Dictionary = {}
				for consent_key: String in CONSENT.KEYS:
					if saved.has(consent_key) \
							and bool(saved[consent_key]) != bool(consent_defaults.get(consent_key, false)):
						diff[consent_key] = bool(saved[consent_key])
				if diff.is_empty():
					entry.erase("consent")
				else:
					entry["consent"] = diff
			else:
				entry.erase("consent")
		if not entry.is_empty():
			cleaned[id] = entry
	if cleaned.is_empty():
		data.erase("characters")
	else:
		data["characters"] = cleaned
	return data


## Reduce a saved profile block to the player's real participation differences. The provider's
## `eligible` assertion is never a player value and is dropped here.
static func clean_profile(profile: Dictionary, base: Dictionary, id: String) -> Dictionary:
	var defaults := profile_participation_for(base, id)
	var cleaned := PARTICIPATION.clean(profile.get("participation", {}))
	var diff: Dictionary = {}
	for key: String in PARTICIPATION.KEYS:
		if cleaned.has(key) and bool(cleaned[key]) != bool(defaults.get(key, true)):
			diff[key] = bool(cleaned[key])
	if diff.is_empty():
		return {}
	return {"participation": diff}


static func aftercare_min(id: String, data: Dictionary) -> int:
	return clampi(int(template_for(id, data).get("aftercare_min", 10)), 0, 100)


## A cue line cannot repeat faster than this per mare. Values outside the band are clamped so
## a hand-edited character file cannot make her speak over every touch.
static func cue_gap_value(value: float) -> float:
	return clampf(value, 8.0, 30.0)


static func cue_gap(id: String, data: Dictionary) -> float:
	return cue_gap_value(float(template_for(id, data).get("cue_gap", 12.0)))


static func pose(id: String, pose_id: String, data: Dictionary) -> Dictionary:
	var poses: Dictionary = template_for(id, data).get("poses", {})
	if poses.has(pose_id):
		var value: Variant = poses[pose_id]
		if value is Dictionary:
			return (value as Dictionary).duplicate(true)
	return CATALOG.defaults(pose_id)


# ---------------------------------------------------------------- anatomy placement
## The placement a mare gets from the global default and the shipped per-mare table, before any
## player override; `fit_id` picks the body-fit row, and an empty value falls back to `id`.
static func placement_default(id: String, fit_id: String, values: Dictionary,
		declared: Dictionary) -> Dictionary:
	var key := PONY_ID.original_id(fit_id if not fit_id.is_empty() else id)
	var base := PLACEMENT.sanitize(values, declared)
	# The id is an opaque key, not a path segment: a provider id may contain a dot.
	var shipped_block: Dictionary = SHIPPED_DATA.characters_block("anatomy.placement")
	var shipped: Variant = shipped_block.get(key, {})
	var placed := PLACEMENT.merge(base, shipped)
	var provided := PROVIDERS.placement(key)
	if provided.is_empty():
		return placed
	return PLACEMENT.merge(placed, provided.to_dict())


## The placement a mare actually uses: her player override, then the shipped per-mare default, then
## the global default. The override is keyed by her stable id, so a changed body keeps her edit.
static func placement(id: String, fit_id: String, data: Dictionary, values: Dictionary,
		declared: Dictionary) -> Dictionary:
	var key := PONY_ID.original_id(id)
	var base := placement_default(key, fit_id, values, declared)
	var anatomy: Variant = data.get("anatomy", {})
	if not anatomy is Dictionary:
		return base
	var placement_block: Variant = (anatomy as Dictionary).get("placement", {})
	if not placement_block is Dictionary:
		return base
	var over: Variant = (placement_block as Dictionary).get(key, {})
	return PLACEMENT.merge(base, over)


static func placement_has_override(id: String, fit_id: String, data: Dictionary,
		values: Dictionary, declared: Dictionary) -> bool:
	var key := PONY_ID.original_id(id)
	var anatomy: Variant = data.get("anatomy", {})
	if not anatomy is Dictionary:
		return false
	var placement_block: Variant = (anatomy as Dictionary).get("placement", {})
	if not placement_block is Dictionary:
		return false
	var over: Variant = (placement_block as Dictionary).get(key, {})
	if not over is Dictionary or (over as Dictionary).is_empty():
		return false
	var base := placement_default(key, fit_id, values, declared)
	return not PLACEMENT.same(PLACEMENT.merge(base, over), base)


## The player-part placement. It is one global block, never per-mare.
static func anon_placement(values: Dictionary, declared: Dictionary) -> Dictionary:
	return PLACEMENT.sanitize(values, declared)


## Store only the keys that differ from the mare's default. An empty diff removes the override.
static func save_placement(id: String, placement_values: Dictionary, fit_id: String,
		data: Dictionary, values: Dictionary, declared: Dictionary) -> Dictionary:
	var key := PONY_ID.original_id(id)
	if key.is_empty() or key == "default" or key == "anon":
		return data
	var base := placement_default(key, fit_id, values, declared)
	var current := PLACEMENT.sanitize(placement_values, base)
	var over := PLACEMENT.diff(current, base)
	var anatomy: Variant = data.get("anatomy", {})
	var block: Dictionary = anatomy if anatomy is Dictionary else {}
	var placement_block: Variant = block.get("placement", {})
	var rows: Dictionary = placement_block if placement_block is Dictionary else {}
	if over.is_empty():
		rows.erase(key)
	else:
		rows[key] = over
	if rows.is_empty():
		block.erase("placement")
	else:
		block["placement"] = rows
	if block.is_empty():
		data.erase("anatomy")
	else:
		data["anatomy"] = block
	return data


## Persist the global default from one placement action; `paths` maps each block key to its path.
static func save_placement_default(placement_values: Dictionary, data: Dictionary,
		paths: Dictionary, declared: Dictionary) -> Dictionary:
	var current := PLACEMENT.sanitize(placement_values, declared)
	for key: String in paths:
		DOCUMENT.write_path(data, str(paths[key]), current[key])
	return data


## Restore the shipped placement defaults.
static func reset_placement_default(data: Dictionary, paths: Dictionary,
		declared: Dictionary) -> Dictionary:
	for key: String in paths:
		DOCUMENT.write_path(data, str(paths[key]), declared[key])
	return data


# ---------------------------------------------------------------- the character record
## Build one record for any id; an unknown id gets the global defaults and `known: false`.
static func build_character(id: String, data: Dictionary, generation: int, revision: int,
		placement_for: Callable, known: bool,
		placement_override_for := Callable()) -> TYPES.CharacterConfiguration:
	var c := TYPES.CharacterConfiguration.new()
	c._placement_for = placement_for
	c._placement_override_for = placement_override_for
	fill_character(c, id, data, generation, revision, known)
	return c


## Refresh one held record in place, so a caller that kept it sees the new values.
static func refresh_character(c: TYPES.CharacterConfiguration, data: Dictionary,
		generation: int, revision: int, known: bool) -> void:
	fill_character(c, c._id, data, generation, revision, known)


static func fill_character(c: TYPES.CharacterConfiguration, id: String, data: Dictionary,
		generation: int, revision: int, known: bool) -> void:
	var key := PONY_ID.original_id(id)
	var template := template_for(key, data)
	var identity := profile_identity(key, data, generation, revision)
	var poses: Dictionary = template.get("poses", {})
	c._id = key
	c._name = character_name(key)
	c._known = known
	c._default = key == "default"
	c._sources = PROVIDERS.sources(key)
	c._has_assertion = identity.has("eligible")
	c._eligible = bool(identity.get("eligible", false))
	c._preferences = PREFERENCES.resolve(template.get("preferences", {}))
	c._consent = consent(key, data, generation, revision)
	c._identity = identity
	c._participation = identity.get("participation", {})
	var built: Dictionary[String, Dictionary] = {}
	for pose_id: String in CATALOG.all():
		var row: Variant = poses.get(pose_id, {})
		built[pose_id] = row if row is Dictionary else {}
	c._poses = built
	c._placement = c.placement_for("")
	c._cue_gap = cue_gap(key, data)
	c._aftercare_min = aftercare_min(key, data)
	c._smack_zone_radius = maxf(0.0, float(template.get("smack_zone_radius", 0.035)))
	c._raw = template


## The four resolved views of one explicit merge, for a caller that supplies its own documents.
## Each call gets a fresh memo era, so a synthetic base never reads a cached identity.
static var _profile_for_era := -1000000


static func profile_for(base: Dictionary, characters: Dictionary, id: String,
		placement_for: Callable) -> TYPES.CharacterConfiguration:
	_profile_for_era -= 1
	var data := {"default": base, "characters": characters}
	return build_character(id, data, _profile_for_era, 0, placement_for, is_known(id))
