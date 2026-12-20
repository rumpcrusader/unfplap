extends RefCounted
## The Integrations tab's catalogue: the mods it lists and their settings. A declaration's
## position here is its position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const INTEGRATIONS := TYPES.INTEGRATIONS

const ORDER := ["kissing", "pantyhose", "lively_manes_and_tails"]

const ENTRIES := {
	"kissing": {
		"mod_id": "kissing",
		"mod_name": "Kissing",
		"author": "modChad",
		"verified_version": "1.2.18",
		"features": ["kissing_reactions"],
	},
	## The Pantyhose & Panties adapter is a world integration: no per-act bridge, its own
	## every-frame pass.
	"pantyhose": {
		"mod_id": "pantyhose",
		"mod_name": "Pantyhose & Panties",
		"author": "mitty",
		"verified_version": "0.1.2",
		"features": [],
	},
	## The Lively Manes and Tails bridge uses that pack's existing force motion and unfplap's
	## mane and tail spring jolts, so the pack stays unmodified.
	"lively_manes_and_tails": {
		"mod_id": "lively_manes_and_tails",
		"mod_name": "Lively Manes and Tails",
		"author": "modChad",
		"verified_version": "2.0.1",
		"features": [],
	},
}


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## Runs the Kissing reaction bridge during an act; a mid-act edit starts or stops the
	## bridge live.
	out.append(TYPES.flag("kissing_reactions", "features.kissing_reactions",
		"Use Kissing reactions",
		"Play the Kissing mod's horn, wing and earth-pony reactions during the act.",
		INTEGRATIONS, ""))

	## Depth-field cells across the anatomy width; more is smoother and costs a one-time
	## rebuild, and the adapter updates the hull every frame with no refresh setting.
	out.append(TYPES.num("pantyhose_hull_width",
		"debug.pantyhose_hull_width", "Hull width",
		"Depth-field cells across the anatomy width. Higher is smoother and costs a one-time rebuild.",
		INTEGRATIONS, "Pantyhose").with_step(1.0).as_debug())

	## Depth-field cells across the anatomy height; the same one-time rebuild cost as the width.
	out.append(TYPES.num("pantyhose_hull_height",
		"debug.pantyhose_hull_height", "Hull height",
		"Depth-field cells across the anatomy height. Higher is smoother and costs a one-time rebuild.",
		INTEGRATIONS, "Pantyhose").with_step(1.0).as_debug())

	## Averaging passes over the depth field; more softens the cloth lift but slows the rebuild.
	out.append(TYPES.num("pantyhose_hull_smoothing",
		"debug.pantyhose_hull_smoothing", "Hull smoothing",
		"Averaging passes over the depth field; more softens the cloth lift.",
		INTEGRATIONS, "Pantyhose").with_step(1.0).as_debug())

	## Extra lift over the anatomy toward the sides, in millimetres; the adapter rebuilds
	## the hull once after an edit.
	out.append(TYPES.num("pantyhose_hull_margin_mm",
		"debug.pantyhose_hull_margin_mm", "Hull margin",
		"Extra lift over the anatomy surface toward the sides, in millimetres.",
		INTEGRATIONS, "Pantyhose").with_unit("mm").with_step(0.5).as_debug())

	## Lift kept at the vulva's vertical centre line, where the side margin stops.
	out.append(TYPES.num("pantyhose_hull_min_margin_mm",
		"debug.pantyhose_hull_min_margin_mm", "Min hull margin",
		"Lift at the vulva's vertical center line; Hull margin applies toward the sides.",
		INTEGRATIONS, "Pantyhose").with_unit("mm").with_step(0.5).as_debug())

	## Draws the depth field over the anatomy as a heatmap; it is a debug overlay only.
	out.append(TYPES.flag("pantyhose_hull_show", "debug.pantyhose_hull_show",
		"Show hull", "Draw the depth field over the anatomy as a heatmap.",
		INTEGRATIONS, "Pantyhose").as_debug())

	## Drives the Lively Manes and Tails thrust reaction through the bridge; an opt-in debug switch.
	out.append(TYPES.flag("lively_manes_and_tails_thrust_jiggle",
		"debug.lively_manes_and_tails_thrust_jiggle", "Thrust jiggle",
		"Enable Lively Manes and Tails' tail and mane bounce with each thrust during the act.",
		INTEGRATIONS, "Lively Manes and Tails").as_debug())

	## Overrides the pack's tail motion on each thrust; Auto keeps the weight-band choice.
	out.append(TYPES.choice("lively_manes_and_tails_thrust_motion",
		"debug.lively_manes_and_tails_thrust_motion",
		["auto", "swish_quick", "swish_slow", "lash", "surprise", "wag"],
		["Auto", "Quick swish", "Slow swish", "Lash", "Surprise", "Wag"],
		"Tail motion",
		"Tail motion Lively Manes and Tails plays on each thrust; Auto picks by thrust strength.",
		INTEGRATIONS, "Lively Manes and Tails").as_debug())

	## Selects how the mane chain bends on each thrust; the root stays planted.
	out.append(TYPES.choice("lively_manes_and_tails_thrust_mane_pattern",
		"debug.lively_manes_and_tails_thrust_mane_pattern",
		["edge_bounce", "edge_sway", "alternate"],
		["Edge bounce", "Edge sway", "Alternate sides"],
		"Mane jolt pattern",
		"How the mane chain bends on each thrust: edge bounce, consistent edge sway, or alternate sides.",
		INTEGRATIONS, "Lively Manes and Tails").as_debug())

	## Scales the mane jolt amplitude on each thrust.
	out.append(TYPES.num("lively_manes_and_tails_thrust_mane_strength",
		"debug.lively_manes_and_tails_thrust_mane_strength", "Mane jolt strength",
		"Scales the mane chain's jolt amplitude on each thrust.",
		INTEGRATIONS, "Lively Manes and Tails").with_step(0.05).as_debug())

	## Scales the tail jolt amplitude on each thrust.
	out.append(TYPES.num("lively_manes_and_tails_thrust_tail_strength",
		"debug.lively_manes_and_tails_thrust_tail_strength", "Tail jolt strength",
		"Scales the tail chain's swish amplitude on each thrust.",
		INTEGRATIONS, "Lively Manes and Tails").with_step(0.05).as_debug())

	## Scales how long the mane and tail spring jolts take to settle.
	out.append(TYPES.num("lively_manes_and_tails_thrust_duration",
		"debug.lively_manes_and_tails_thrust_duration", "Jolt duration",
		"Scales how long the mane and tail spring jolts last before they settle.",
		INTEGRATIONS, "Lively Manes and Tails").with_step(0.05).as_debug())
	return out


## Every integration entry in panel order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ORDER:
		out.append(ENTRIES[id])
	return out
