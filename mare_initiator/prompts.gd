extends RefCounted
## Wording for a proactive ask: the `ask` prompts say the words; this file picks the pose, the
## privacy branch and the heat line. Notes arrive as strings, so this file reads no settings,
## scene or game state.

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PROMPTS_DATA := preload("res://mods/unfplap/shared/prompts_data.gd")
const PROMPT_TEXT := preload("res://mods/unfplap/shared/prompt_text.gd")


## The plain facts one ask is built from. The node fills it once per route.
class Ask extends RefCounted:
	var pose := ""
	var cuddle := false
	var private := false
	var heat := false
	var relation_note := ""
	var history_note := ""


## The generated-intent purpose for the ask line; the dialogue turns this into her words.
static func ask_purpose(ask: Ask) -> String:
	return PROMPT_TEXT.render(PROMPTS_DATA.prompts_block("ask.purpose"), {
		"opening": _opening("purpose", ask),
		"relation": ask.relation_note,
		"mode": _purpose_mode(ask),
		"heat": _variant("ask", "heat") if ask.heat else "",
		"history": ask.history_note,
	})


## World-context text: she has decided to ask.
static func situation_ask(ask: Ask) -> String:
	return PROMPT_TEXT.render(PROMPTS_DATA.prompts_block("ask.situation"), {
		"opening": _opening("situation", ask),
		"crowd": "" if ask.private else _variant("ask", "crowd"),
	})


static func _opening(prefix: String, ask: Ask) -> String:
	var key := prefix + "_default"
	if ask.cuddle:
		key = prefix + "_cuddle"
	elif ask.pose == CATALOG.MISSIONARY:
		key = prefix + "_bed"
	elif ask.pose == CATALOG.STANDING:
		key = prefix + "_standing"
	return _variant("ask.openings", key)


static func _purpose_mode(ask: Ask) -> String:
	if not ask.private:
		return _variant("ask.modes", "purpose_public")
	if ask.pose == CATALOG.STANDING:
		return _variant("ask.modes", "purpose_free_standing")
	if ask.pose == CATALOG.MISSIONARY:
		return _variant("ask.modes", "purpose_free_bed")
	return _variant("ask.modes", "purpose_free")


static func _variant(group: String, key: String) -> String:
	var rows: Dictionary = PROMPTS_DATA.prompts_block(group)
	return PROMPT_TEXT.render(str(rows.get(key, "")), {})
