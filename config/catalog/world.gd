extends RefCounted
## The World tab's declarations, in panel order. A declaration's position here is its
## position on the page; the catalogue is internal to the config service.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WORLD := TYPES.WORLD


static func declarations() -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []

	## The lowest relationship level that consents to sex; the offer and eligibility gates read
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

	## Hurt one sincere apology removes per day; shared/act_history.gd owns the points rule.
	out.append(TYPES.num("apology_repair", "history.apology_repair",
		"Apology repair", "Hurt removed by one sincere apology per day.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt a bad act adds to the next act's history.
	out.append(TYPES.num("bad_hurt", "history.bad_hurt", "Bad hurt",
		"Hurt added by a bad act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt one decay step removes; the step itself is Decay days.
	out.append(TYPES.num("decay_amount", "history.decay_amount", "Decay amount",
		"Hurt removed by one decay step.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## In-game days per hurt decay step; shared/act_history.gd runs the step and the amount it
	## removes.
	out.append(TYPES.num("decay_days", "history.decay_days", "Decay days",
		"In-game days per hurt decay step.", WORLD, "History › Points") \
		.with_unit("days").with_step(0.5).as_debug())

	## Comfort a good act adds.
	out.append(TYPES.num("good_comfort", "history.good_comfort", "Good comfort",
		"Comfort added by a good act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt a good act removes.
	out.append(TYPES.num("good_repair", "history.good_repair", "Good repair",
		"Hurt removed by a good act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Comfort a great act adds.
	out.append(TYPES.num("great_comfort", "history.great_comfort", "Great comfort",
		"Comfort added by a great act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt a great act removes.
	out.append(TYPES.num("great_repair", "history.great_repair", "Great repair",
		"Hurt removed by a great act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Cap on stored comfort; a better act cannot raise it further.
	out.append(TYPES.num("max_comfort", "history.max_comfort", "Comfort cap",
		"Maximum stored comfort points.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Cap on stored hurt, which also caps every threshold below.
	out.append(TYPES.num("max_hurt", "history.max_hurt", "Hurt cap",
		"Maximum stored hurt points.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt a neutral early end adds.
	out.append(TYPES.num("mild_hurt", "history.mild_hurt", "Early-end hurt",
		"Hurt added by a neutral early end.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt at which a mare stops asking for sex; shared/act_history.gd compares the stored
	## hurt with it before an offer.
	out.append(TYPES.num("offer_block_hurt", "history.offer_block_hurt",
		"No offers at", "Hurt points at which a mare stops asking for sex.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt at which a mare starts reminding Anon instead of offering.
	out.append(TYPES.num("reminder_hurt", "history.reminder_hurt", "Reminder at",
		"Hurt points at which a mare starts reminding Anon.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt a severe act adds.
	out.append(TYPES.num("severe_hurt", "history.severe_hurt", "Severe hurt",
		"Hurt added by a severe act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Hurt at which a mare gently refuses an act; it sits above the offer block.
	out.append(TYPES.num("withdraw_hurt", "history.withdraw_hurt", "Not tonight at",
		"Hurt points at which a mare gently refuses an act.", WORLD, "History › Points") \
		.with_step(1.0).as_debug())

	## Share of applicable actions at or below which the act scores bad; summary/score.gd
	## compares it with the good threshold.
	out.append(TYPES.num("bad_max", "history.bad_max", "Bad threshold",
		"Fraction of the applicable actions at or below which an act is bad.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Seconds before an intentional early end can count as a summary instead of a cut act.
	out.append(TYPES.num("early_grace_s", "history.early_grace_s", "Early grace",
		"Seconds before an intentional early end counts as a summary.", WORLD, "History › Score") \
		.with_unit("s").with_step(1.0).as_debug())

	## Share of applicable actions that must go right for a good act.
	out.append(TYPES.num("good_min", "history.good_min", "Good threshold",
		"Fraction of the applicable actions that must go right for a good act.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Real thrusts a very short act needs before any of it is scored.
	out.append(TYPES.num("min_thrusts", "history.min_thrusts", "Minimum thrusts",
		"Real thrusts that make a very short act scoreable.", WORLD, "History › Score") \
		.with_step(1.0).as_debug())

	## Points a scored disliked touch or talk subtracts.
	out.append(TYPES.num("p_dislike", "history.p_dislike", "Dislike penalty",
		"Subtract per scored disliked touch or talk.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Extra points lost for a missed touch or movement preference, on top of the dislike
	## penalty.
	out.append(TYPES.num("p_miss", "history.p_miss", "Missed-preference penalty",
		"Extra penalty for a missed touch or movement preference.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Extra points lost for repeated disliked handling in one act.
	out.append(TYPES.num("p_severe", "history.p_severe", "Severe penalty",
		"Extra penalty for repeated disliked handling.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Extra points lost for silent sex with a mare whose profile likes to talk.
	out.append(TYPES.num("p_silence", "history.p_silence", "Silence penalty",
		"Extra penalty for silent sex with a mare who likes to talk.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Weight of her reaching climax in the act score.
	out.append(TYPES.num("w_climax", "history.w_climax", "Climax weight",
		"Score weight for her reaching climax.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Weight of matching both of her motion preferences; summary/score.gd sums the weights
	## into the act score.
	out.append(TYPES.num("w_motion", "history.w_motion", "Motion weight",
		"Weight for matching both of her motion preferences.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Weight of not ending before a mare finishes.
	out.append(TYPES.num("w_not_early", "history.w_not_early", "Not-early weight",
		"Weight for not ending before a mare finishes.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Weight of talk that a talk-seeking mare enjoys.
	out.append(TYPES.num("w_talk", "history.w_talk", "Talk weight",
		"Score weight for talk that a talk-seeking mare enjoys.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Weight of touch that matches her preference.
	out.append(TYPES.num("w_touch", "history.w_touch", "Touch weight",
		"Score component for touch that matches her preference.", WORLD, "History › Score") \
		.with_step(0.01).with_range(0.0, 1.0).as_debug())

	## Base cooldown between proactive offers; shared/act_history.gd turns the weights and
	## comfort into the actual wait.
	out.append(TYPES.num("offer_base_s", "history.offer_base_s", "Offer cooldown",
		"Base seconds between proactive offers.", WORLD, "History › Offers") \
		.with_unit("s").with_step(10.0).as_debug())

	## Seconds the cooldown loses per comfort point.
	out.append(TYPES.num("offer_comfort_scale", "history.offer_comfort_scale", "Comfort cooldown", "Cooldown reduction per comfort point.", WORLD, "History › Offers") \
		.with_step(0.01).as_debug())

	## Shortest cooldown at high comfort, so a warm mare still waits between offers.
	out.append(TYPES.num("offer_min_s", "history.offer_min_s", "Cooldown floor",
		"Shortest cooldown at high comfort.", WORLD, "History › Offers") \
		.with_unit("s").with_step(10.0).as_debug())

	## Base chance weight of a proactive offer before comfort and hurt are applied.
	out.append(TYPES.num("offer_weight_base", "history.offer_weight_base",
		"Offer weight", "Base chance weight for a proactive offer.", WORLD, "History › Offers") \
		.with_step(0.01).as_debug())

	## Offer weight one comfort point adds.
	out.append(TYPES.num("offer_weight_comfort", "history.offer_weight_comfort", "Comfort weight", "Offer weight added per comfort point.", WORLD, "History › Offers") \
		.with_step(0.01).as_debug())

	## Offer weight one hurt point removes.
	out.append(TYPES.num("offer_weight_hurt", "history.offer_weight_hurt",
		"Hurt weight", "Offer weight removed per hurt point.", WORLD, "History › Offers") \
		.with_step(0.01).as_debug())

	## Distress one decay step removes; readiness/tolerance.gd owns the step timing.
	out.append(TYPES.num("tolerance_decay_amount", "tolerance.decay_amount", "Decay amount", "Distress removed per decay step.", WORLD, "Neglect tolerance") \
		.with_step(0.1).as_debug())

	## Seconds per passive distress decay step; readiness/tolerance.gd runs the decay while
	## the act is idle.
	out.append(TYPES.num("decay_seconds", "tolerance.decay_seconds",
		"Decay interval", "Seconds per passive distress decay step.", WORLD, "Neglect tolerance") \
		.with_unit("s").with_step(1.0).as_debug())

	## Distress each actual disliked touch or talk adds.
	out.append(TYPES.num("dislike_amount", "tolerance.dislike_amount",
		"Dislike amount", "Distress added by each actual disliked touch or talk.", WORLD, "Neglect tolerance") \
		.with_step(0.1).as_debug())

	## Distress at which a forgiving mare gives her one warning; readiness/tolerance.gd raises
	## it once and never stops the act.
	out.append(TYPES.num("forgiving_warning", "tolerance.forgiving_warning",
		"Forgiving warning", "Distress at which a forgiving mare gives her one warning.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())

	## Distress each actual liked touch or talk removes.
	out.append(TYPES.num("like_relief", "tolerance.like_relief", "Like relief",
		"Distress removed by each actual liked touch or talk.", WORLD, "Neglect tolerance") \
		.with_step(0.1).as_debug())

	## Sex-only cooldown after a normal mare stops the act.
	out.append(TYPES.num("normal_cooldown_s", "tolerance.normal_cooldown_s",
		"Normal cooldown", "Sex-only cooldown after a normal mare stops.", WORLD, "Neglect tolerance") \
		.with_unit("s").with_step(10.0).as_debug())

	## Distress at which a normal mare stops the act; readiness/tolerance.gd ends it through
	## the consent stop.
	out.append(TYPES.num("normal_stop", "tolerance.normal_stop", "Normal stop",
		"Distress at which a normal mare stops the act.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())

	## First warning threshold for a normal mare.
	out.append(TYPES.num("normal_warning_1", "tolerance.normal_warning_1",
		"Normal warning 1", "First warning for a normal mare.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())

	## Second warning threshold for a normal mare, before the stop.
	out.append(TYPES.num("normal_warning_2", "tolerance.normal_warning_2",
		"Normal warning 2", "Second warning for a normal mare.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())

	## Sex-only cooldown after a strict mare stops; readiness/tolerance.gd holds offers for it.
	out.append(TYPES.num("strict_cooldown_s", "tolerance.strict_cooldown_s",
		"Strict cooldown", "Sex-only cooldown after a strict mare stops.", WORLD, "Neglect tolerance") \
		.with_unit("s").with_step(10.0).as_debug())

	## Distress at which a strict mare stops the act, on the same consent stop as a normal mare.
	out.append(TYPES.num("strict_stop", "tolerance.strict_stop", "Strict stop",
		"Distress at which a strict mare stops the act.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())

	## The one warning threshold a strict mare gives.
	out.append(TYPES.num("strict_warning", "tolerance.strict_warning",
		"Strict warning", "Warning threshold for a strict mare.", WORLD, "Neglect tolerance") \
		.with_step(1.0).as_debug())
	return out
