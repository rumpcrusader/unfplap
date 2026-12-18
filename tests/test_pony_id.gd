extends "res://mods/unfplap/tests/support/suite.gd"
## The one stable pony id: the mod's original spelling, the conversion to the game's spelling at
## a game boundary, and the relationship metadata first, then the identity id.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_pony_id.gd

const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")

## The mod's roster aliases and the game's matching spellings.
const PAIRS := {
	"applejack": "applesack",
	"celestia": "celeste",
	"cheerilee": "teacherlee",
	"fluttershy": "flustershy",
	"pinkie_pie": "ponka_po",
	"rainbow_dash": "blue_fast",
	"rarity": "charity",
	"twilight_sparkle": "purple_smart",
}


func run() -> void:
	_check_pairs()
	_check_stable_reading()
	check(PONY_ID.from("relationship_id", {"id": "identity_id"}) == "relationship_id",
		"relationship metadata wins over the identity id")
	check(PONY_ID.from("", {"id": "identity_id"}) == "identity_id",
		"the identity id is the fallback")
	check(PONY_ID.from("", null) == "", "no identity has no id")
	check(PONY_ID.from("", {"display_name": "Rarity"}) == "",
		"an identity without an id has no id")

	if failures == 0:
		print("PONY_ID_PASS")
	finish()


## Every roster alias maps both ways, and an id outside the table is already stable.
func _check_pairs() -> void:
	for original: String in PAIRS:
		var game := str(PAIRS[original])
		check(PONY_ID.game_id(original) == game, "the game spelling of " + original)
		check(PONY_ID.original_id(game) == original, "the stable id of " + game)
		check(PONY_ID.game_id(game) == game, "a game spelling is already a game id")
		check(PONY_ID.original_id(original) == original, "a stable id is already stable")
	check(PONY_ID.original_id("sunset_shimmer") == "sunset_shimmer",
		"the retired resident keeps her stable id")
	check(PONY_ID.game_id("sunset_shimmer") == "sunset_shimmer",
		"the retired resident is not a game spelling")
	check(PONY_ID.original_id("chrysalis") == "chrysalis", "an integration id passes through")
	check(PONY_ID.game_id("provider_mare") == "provider_mare", "a provider id passes through")
	check(PONY_ID.original_id("") == "", "an empty id passes through")


## A game relationship id converts back to the stable id, both as metadata and as an identity.
func _check_stable_reading() -> void:
	check(PONY_ID.from("charity", null) == "rarity",
		"the relationship metadata crosses back to the stable id")
	check(PONY_ID.from("", {"id": "flustershy"}) == "fluttershy",
		"the identity id crosses back to the stable id")
	check(PONY_ID.from("charity", {"id": "flustershy"}) == "rarity",
		"the relationship metadata still wins before conversion")
