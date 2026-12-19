extends RefCounted
## The Integrations tab's catalogue: the mods it lists and their settings. A declaration's
## position here is its position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const INTEGRATIONS := TYPES.INTEGRATIONS

const ORDER := ["kissing", "pantyhose"]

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
	return out


## Every integration entry in panel order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ORDER:
		out.append(ENTRIES[id])
	return out
