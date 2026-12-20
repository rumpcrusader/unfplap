extends RefCounted
## The Color tab's declarations, in panel order. A declaration's position here is its position on
## the page; the player palette is declared hidden because the tab's picker draws it by hand.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const COLOR := TYPES.COLOR


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## Pole colour of the player part; the Color tab's picker writes it.
	out.append(TYPES.color("part_color", "anatomy.part_color", "Pole colour", "",
		COLOR, "").as_hidden())

	## Tip colour of the player part; the Color tab's picker writes it.
	out.append(TYPES.color("part_tip_color", "anatomy.part_tip_color", "Tip colour", "",
		COLOR, "").as_hidden())

	## Cycles the player part's palette through hues on its own tick.
	out.append(TYPES.flag("part_rainbow", "anatomy.part_rainbow", "Rainbow", "",
		COLOR, "").as_hidden())

	## Tint of the inner folds; it is applied per material build.
	out.append(TYPES.color("vulva_inner_color", "anatomy.vulva_inner_color", "Inner folds colour",
		"", COLOR, ""))

	## Tint of the clitoris; the fold-colouring hack overrides both colours during missionary.
	out.append(TYPES.color("clitoris_color", "anatomy.clitoris_color", "Clitoris colour",
		"", COLOR, ""))

	return out
