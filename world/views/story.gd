extends RefCounted
## The world context's story journal, its line store and its event list, bound to the context node.
## The journal keys rows by the game's spelling, so the view converts the stable id at each call
## and converts a row's speakers back.

const PONY_ID := preload("../../shared/pony_id.gd")

var _context: Node


## One stored line, typed from the journal's row dictionary.
class StoryRow:
	var id := ""
	var kind := ""
	var text := ""
	var speaker := ""
	var listener := ""
	var raw: Dictionary = {}

	static func from_dict(row: Dictionary) -> StoryRow:
		var out := StoryRow.new()
		out.raw = row
		out.id = str(row.get("id", ""))
		out.kind = str(row.get("kind", ""))
		out.text = str(row.get("text", ""))
		out.speaker = PONY_ID.original_id(str(row.get("speaker", "")))
		out.listener = PONY_ID.original_id(str(row.get("listener", "")))
		return out


func _init(context: Node) -> void:
	_context = context


func _bound() -> Node:
	return _context


## The context's story journal; null when it has none.
func journal() -> Object:
	if not is_instance_valid(_context):
		return null
	var story: Variant = _context.get("story")
	return story as Object if is_instance_valid(story) else null


## The journal's line store; null when it has none.
func store() -> Object:
	var story := journal()
	if not is_instance_valid(story):
		return null
	var store: Variant = story.get("store")
	return store as Object if is_instance_valid(store) else null


## True while the journal can answer lines.
func open() -> bool:
	var story := journal()
	if not is_instance_valid(story) or not story.has_method("is_open"):
		return false
	return bool(story.call("is_open"))


## The newest line id the store holds; -1 without the reader.
func last_line_id() -> int:
	var line_store := store()
	if not is_instance_valid(line_store) or not line_store.has_method("last_line_id"):
		return -1
	return int(line_store.call("last_line_id"))


## The store's matching lines, newest first; a typed copy, empty without the reader.
func search(pony: String, words: Array[String], before: int, limit: int) -> Array[StoryRow]:
	var out: Array[StoryRow] = []
	var line_store := store()
	if not is_instance_valid(line_store) or not line_store.has_method("search"):
		return out
	var rows: Variant = line_store.call("search", PONY_ID.game_id(pony), words, before, limit)
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			out.append(StoryRow.from_dict(row))
	return out


## The store's recent witnessed lines; a typed copy, empty without the reader.
func witnessed(pony: String, limit: int, before: int, kinds: Array[String]) -> Array[StoryRow]:
	var out: Array[StoryRow] = []
	var line_store := store()
	if not is_instance_valid(line_store) or not line_store.has_method("witnessed"):
		return out
	var rows: Variant = line_store.call("witnessed", PONY_ID.game_id(pony), limit, before, kinds)
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			out.append(StoryRow.from_dict(row))
	return out


## One stored line's text through the journal's own reader.
func line_text(row: StoryRow, pony: String, with_day: bool) -> String:
	var story := journal()
	if not is_instance_valid(story) or not story.has_method("line_text"):
		return ""
	if row == null:
		return ""
	return str(story.call("line_text", row.raw, PONY_ID.game_id(pony), with_day))


## The context's recent events for one pony; empty without the reader.
func events(id: String, limit: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not is_instance_valid(_context) or not _context.has_method("events_for"):
		return out
	var events: Variant = _context.call("events_for", PONY_ID.game_id(id), limit)
	if not events is Array:
		return out
	for event: Variant in events:
		if event is Dictionary:
			out.append(event)
	return out
