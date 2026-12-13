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

	## Gives mares the 30-day cycle: heat warms faster and offers sooner.
	out.append(TYPES.flag("estrus_cycle", "features.estrus_cycle",
		"Enable estrus cycle",
		"Give mares a 30-day cycle: seven days of heat, then normal. In heat they warm faster and offer sooner.", WORLD, ""))

	## Adds a thrust-paced interjection instruction to her cue lines; off keeps her sentences
	## whole.
	out.append(TYPES.flag("act_speech_feel", "features.act_speech_feel",
		"Enable speech interjections",
		"Describe how Anon's current strokes break up her speech with interjections. Off keeps her sentences whole.", WORLD, ""))

	## Gates the footstool requirement in the standing pose; the shop and house drops
	## supply the `goods:footstool` stacks it spends.
	out.append(TYPES.flag("standing_stool", "features.standing_stool",
		"Enable footstool",
		"A mare much taller than Anon needs a footstool for the standing act. Find one in a house or buy one at the shop.", WORLD, ""))

	## Caps her climaxes per act; the HUD reads it for the `❤ N/limit` row and zero
	## shows the unlimited form.
	out.append(TYPES.num("max_pony_climaxes", "thrust.max_pony_climaxes",
		"Climax limit", "How many times a mare can climax in one act. 0 is unlimited.", WORLD, "") \
		.with_step(1.0).with_range(0.0, 20.0))
	return out
