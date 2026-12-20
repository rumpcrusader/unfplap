extends RefCounted
## Builds the one declaration list from the per-tab catalog modules, in panel order. The catalogue
## is internal: the page receives the list, and no consumer reads it.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const GENERAL := preload("res://mods/unfplap/config/catalog/general.gd")
const ANATOMY := preload("res://mods/unfplap/config/catalog/anatomy.gd")
const COLOR := preload("res://mods/unfplap/config/catalog/color.gd")
const POSES := preload("res://mods/unfplap/config/catalog/poses.gd")
const WORLD_TAB := preload("res://mods/unfplap/config/catalog/world.gd")
const INTEGRATIONS := preload("res://mods/unfplap/config/catalog/integrations.gd")


## Every declaration, in page order.
static func build() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	out.append_array(GENERAL.declarations())
	out.append_array(ANATOMY.declarations())
	out.append_array(COLOR.declarations())
	out.append_array(POSES.declarations())
	out.append_array(WORLD_TAB.declarations())
	out.append_array(INTEGRATIONS.declarations())
	return out
