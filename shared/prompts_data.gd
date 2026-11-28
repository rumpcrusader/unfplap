extends RefCounted
## The shipped prompts document, parsed once per process and returned detached. It is shipped,
## read-only data: never a player file, never a settings-sync promotion target, and no provider may
## override it. Preloading nothing keeps the pure modules out of a cycle.

const PROMPTS_FILE := "res://mods/unfplap/config/prompts.json"

static var _prompts_cache: Dictionary = {}
static var _prompts_loaded := false
static var _prompts_error := ""


## The parsed prompts document, or `{}` when the file is missing or malformed. `error()` says why.
static func prompts() -> Dictionary:
	if not _prompts_loaded:
		_prompts_loaded = true
		var loaded := _parse(PROMPTS_FILE)
		_prompts_cache = loaded["data"]
		_prompts_error = loaded["error"]
	return _prompts_cache


## True when the shipped prompts document parsed as a JSON object.
static func prompts_valid() -> bool:
	prompts()
	return _prompts_error.is_empty()


## The first problem with the shipped prompts document, or "" when it is valid.
static func prompts_error() -> String:
	prompts()
	return _prompts_error


## A detached nested block of the prompts document under a dotted prefix.
static func prompts_block(prefix: String) -> Dictionary:
	var node: Variant = prompts()
	for part: String in prefix.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(part):
			return {}
		node = (node as Dictionary)[part]
	return (node as Dictionary).duplicate(true) if node is Dictionary else {}


static func _parse(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {"data": {}, "error": "cannot read %s" % path}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {"data": {}, "error": "%s is not a JSON object" % path}
	return {"data": parsed, "error": ""}
