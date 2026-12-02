extends RefCounted
## The World tab's declarations, in panel order. A declaration's position here is its
## position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WORLD := TYPES.WORLD


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## The lowest relationship level that consents to sex; the offer and readiness gates read
	## it through the relationship provider.
	out.append(TYPES.choice("promiscuity", "relationship.promiscuity",
		["soulmates", "head_over_hooves", "marefriend", "new_couple", "crush", "any"],
		["Soulmates", "Head Over Hooves", "Marefriend / Coltfriend", "New Couple", "Crush", "Any Adult"],
		"Promiscuity", "Lowest relationship level for sex.", WORLD, ""))

	## Gives mares the 30-day cycle: heat warms faster and offers sooner, diestrus is Context.
	out.append(TYPES.flag("estrus_cycle", "features.estrus_cycle",
		"Enable estrus cycle",
		"Give mares a 30-day cycle: seven days of heat, two days turned off, then normal. In heat they warm faster and offer sooner; in diestrus they refuse sex.", WORLD, ""))

	## Adds a thrust-paced interjection instruction to her cue lines; off keeps her sentences
	## whole.
	out.append(TYPES.flag("act_speech_feel", "features.act_speech_feel",
		"Enable speech interjections",
		"Describe how Anon's current strokes break up her speech with interjections. Off keeps her sentences whole.", WORLD, ""))
	return out
