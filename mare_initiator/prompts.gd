extends RefCounted
## Wording for a proactive ask: the `ask` prompts say the words; this file picks the pose, the
## privacy branch and the heat line. Notes arrive as strings, so this file reads no settings,
## scene or game state.

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PROMPTS_DATA := preload("res://mods/unfplap/shared/prompts_data.gd")
const PROMPT_TEXT := preload("res://mods/unfplap/shared/prompt_text.gd")
const POLICY := preload("policy.gd")


## The plain facts one ask is built from. The node fills it once per route.
class Ask extends RefCounted:
	var pose := ""
	var cuddle := false
	var private := false
	var heat := false
	var relation_note := ""
	var history_note := ""


## The observed-situation prompt that opens the ask.
static func ask_context(ask: Ask) -> String:
	return _build("ask.context", _context_opening(ask), _context_mode(ask), ask)


## The generated-intent purpose for the ask line; the dialogue turns this into her words.
static func ask_purpose(ask: Ask) -> String:
	return _build("ask.purpose", _purpose_opening(ask), _purpose_mode(ask), ask)


## World-context text: she has decided to ask.
static func situation_ask(ask: Ask) -> String:
	return PROMPT_TEXT.render(PROMPTS_DATA.prompts_block("ask.situation"), {
		"opening": _situation_opening(ask),
		"crowd": "" if ask.private else _variant("ask", "crowd"),
	})


## The heat sentence appended to both ask forms. Empty outside heat.
static func heat_line(heat: bool) -> String:
	return _variant("ask", "heat") if heat else ""


static func _build(id: String, opening: String, mode: String, ask: Ask) -> String:
	return PROMPT_TEXT.render(PROMPTS_DATA.prompts_block(id), {
		"opening": opening,
		"relation": ask.relation_note,
		"mode": mode,
		"heat": heat_line(ask.heat),
		"history": ask.history_note,
	})


static func _context_opening(ask: Ask) -> String:
	var key := "context_standing"
	if ask.cuddle:
		key = "context_cuddle"
	elif ask.pose == CATALOG.MISSIONARY:
		key = "context_bed"
	return _variant("ask.openings", key)


static func _purpose_opening(ask: Ask) -> String:
	var key := "purpose_default"
	if ask.cuddle:
		key = "purpose_cuddle"
	elif ask.pose == CATALOG.MISSIONARY:
		key = "purpose_bed"
	elif ask.pose == CATALOG.STANDING:
		key = "purpose_standing"
	return _variant("ask.openings", key)


static func _situation_opening(ask: Ask) -> String:
	var key := "situation_default"
	if ask.cuddle:
		key = "situation_cuddle"
	elif ask.pose == CATALOG.MISSIONARY:
		key = "situation_bed"
	elif ask.pose == CATALOG.STANDING:
		key = "situation_standing"
	return _variant("ask.openings", key)


static func _context_mode(ask: Ask) -> String:
	if not _free(ask):
		return _variant("ask.modes", "context_public")
	if ask.pose == CATALOG.STANDING:
		return _variant("ask.modes", "context_free_standing")
	if ask.pose == CATALOG.MISSIONARY:
		return _variant("ask.modes", "context_free_bed")
	return _variant("ask.modes", "context_free")


static func _purpose_mode(ask: Ask) -> String:
	if not _free(ask):
		return _variant("ask.modes", "purpose_public")
	if ask.pose == CATALOG.STANDING:
		return _variant("ask.modes", "purpose_free_standing")
	if ask.pose == CATALOG.MISSIONARY:
		return _variant("ask.modes", "purpose_free_bed")
	return _variant("ask.modes", "purpose_free")


static func _variant(group: String, key: String) -> String:
	var rows: Dictionary = PROMPTS_DATA.prompts_block(group)
	return PROMPT_TEXT.render(str(rows.get(key, "")), {})


## The single free/indirect decision. Every builder above branches on this once.
static func _free(ask: Ask) -> bool:
	return POLICY.wording_mode(ask.private) == POLICY.MODE_FREE
