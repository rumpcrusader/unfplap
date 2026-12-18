extends RefCounted
## Pure stable pony id: the relationship metadata first, then the identity id. Eligibility,
## runtime, preferences, placement, memory and the anatomy internals all key off this one rule.
##
## The mod keeps the original ids in its own data and APIs. The game's 0.4 catalogue, identity
## resources, relationship runtime, director and story rows use the reworked spellings, so a
## game-facing read or call converts through `game_id` and a game value converts back through
## `original_id` at the boundary. Only the pairs this mod's own roster carries are listed: an
## unknown id, a provider id and the retired-but-summonable resident pass through unchanged.
##
## It takes plain values and reads no Node, scene or settings file.

const GAME_IDS := {
	"applejack": "applesack",
	"celestia": "celeste",
	"cheerilee": "teacherlee",
	"fluttershy": "flustershy",
	"pinkie_pie": "ponka_po",
	"rainbow_dash": "blue_fast",
	"rarity": "charity",
	"twilight_sparkle": "purple_smart",
}

static var _originals: Dictionary = {}


## The game's spelling of a stable mod id; an unknown id is already one.
static func game_id(id: String) -> String:
	return str(GAME_IDS.get(id, id))


## The stable mod id of a game spelling; an unknown id is already one.
static func original_id(id: String) -> String:
	if GAME_IDS.has(id):
		return id
	if _originals.is_empty():
		for original: String in GAME_IDS:
			_originals[str(GAME_IDS[original])] = original
	return str(_originals.get(id, id))


static func from(meta_id: String, identity: Variant) -> String:
	if not meta_id.is_empty():
		return original_id(meta_id)
	if identity == null:
		return ""
	var id: Variant = identity.get("id")
	return original_id(str(id)) if id != null else ""


## One body's stable id, read from its relationship metadata and identity.
static func of(pony: Node) -> String:
	if not is_instance_valid(pony):
		return ""
	return from(str(pony.get_meta("relationship_id", "")), pony.get("identity"))
