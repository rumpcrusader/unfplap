extends RefCounted
## Pose catalog: stable ids and the per-pose settings schema.
## New poses add an entry here and a controller/recipe; shared runtime should not branch on
## numeric pose indexes. `POSE_KEYS` only describes the schema; the default values ship in the
## characters document.

const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")

const MISSIONARY := "missionary"
const STANDING := "standing"
## The internal standing oral pose: a procedural delta on `standing`, reached only by its edge.
const STANDING_ORAL := "standing_oral"
## The internal bed face-sit: its own authored bed asset, reached only by the debug pair edge.
const BED_FACESIT := "bed_facesit"
## The internal bed cowgirl: its own authored bed asset, reached only by its edge pair.
const COWGIRL := "cowgirl"

## The Z cycle for the internal bed poses. Missionary is the default start; the engine's edge graph
## supplies the authored transition for each adjacent pair.
const BED_CYCLE: Array[String] = [MISSIONARY, COWGIRL, BED_FACESIT]

const POSE_KEYS := {
	MISSIONARY: ["nuzzle_scale", "nuzzle_period", "nuzzle_duration"],
	STANDING: [
		"bow", "foreleg", "foreleg_spread", "hind_spread", "chin_up_deg", "neck_down_deg",
		"gaps", "glance_min", "glance_max", "glance_hold", "glance_yaw",
		"glance_back_pitch", "glance_back_chance",
	],
}
const GAP_KEYS := ["same height", "mounting", "canon", "hoers"]


static func all() -> Array:
	return [MISSIONARY, STANDING]


## The next bed pose in the Z cycle, or "" when `id` is not one of the cycle poses.
static func next_bed_cycle(id: String) -> String:
	var index := BED_CYCLE.find(id)
	if index < 0:
		return ""
	return BED_CYCLE[(index + 1) % BED_CYCLE.size()]


## The shipped defaults for one pose, or `{}` when the pose has none.
static func defaults(id: String) -> Dictionary:
	return SHIPPED_DATA.characters_block("default.poses." + id)
