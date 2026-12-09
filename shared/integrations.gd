extends RefCounted
## The supported mod integrations: metadata and feature flags for the Integrations tab. Pure data
## with no scene access; the settings tab lists it and nothing else reads it.

const ORDER := ["kissing", "pantyhose"]

const ENTRIES := {
	"kissing": {
		"mod_id": "kissing",
		"mod_name": "Kissing",
		"author": "modChad",
		"verified_version": "1.2.9",
		"features": ["kissing_reactions"],
	},
	## The Pantyhose & Panties adapter is a world integration: no per-act bridge, its own
	## every-frame pass.
	"pantyhose": {
		"mod_id": "pantyhose",
		"mod_name": "Pantyhose & Panties",
		"author": "mitty",
		"verified_version": "0.1.1",
		"features": ["pantyhose_undress", "pantyhose_bulge", "pantyhose_jiggle"],
	},
}


## Integration ids in panel order.
static func ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in ORDER:
		out.append(id)
	return out


## Every integration entry in panel order.
static func all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id: String in ORDER:
		out.append(ENTRIES[id])
	return out


## One integration entry, or an empty dictionary for an unknown id.
static func entry(id: String) -> Dictionary:
	var found: Variant = ENTRIES.get(id, {})
	if found is Dictionary:
		return found
	return {}
