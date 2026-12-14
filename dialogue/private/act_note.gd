extends Node
## One live line for the game's pony prompt, read from the current act. It uses the game's
## prompt-note provider so nothing is stored as a world event; only the act's pony sees it, and it
## stops with the act.

const ACT_LIVE := preload("res://mods/unfplap/shared/act_live.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

const NOTES_GROUP := "pony_prompt_notes"


## The live act snapshot the dialogue service binds for this act, or null outside one.
var live: ACT_LIVE = null


func _ready() -> void:
	add_to_group(NOTES_GROUP)


## One line for the game's prompt situation block; empty for every other pony and every pose the
## act does not name.
func prompt_note(pony_id: String) -> String:
	if live == null or pony_id.is_empty() or pony_id != live.pony_id:
		return ""
	if live.state != "Progress" or live.pose_view == null:
		return ""
	match str(live.pose_view.id):
		CATALOG.MISSIONARY:
			return "- You are on a bed with Anon, having sex; he is on top of you."
		CATALOG.BED_FACESIT:
			return "- You are on a bed with Anon, having sex; your hindquarters are on his face."
		CATALOG.COWGIRL:
			return "- You are on a bed with Anon, having sex; you are on top of him, riding him."
	return ""
