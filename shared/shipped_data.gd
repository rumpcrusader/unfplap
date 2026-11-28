extends RefCounted
## The two shipped settings documents, parsed once per process and returned detached.
## Preloading nothing keeps the pure modules out of a cycle.

const SETTINGS_FILE := "res://mods/unfplap/config/settings.json"
const CHARACTERS_FILE := "res://mods/unfplap/config/characters.json"

static var _settings_cache: Dictionary = {}
static var _settings_loaded := false
static var _settings_error := ""
static var _characters_cache: Dictionary = {}
static var _characters_loaded := false
static var _characters_error := ""


## The parsed settings document, or `{}` when the file is missing or malformed. `error()` says why.
static func settings() -> Dictionary:
	if not _settings_loaded:
		_settings_loaded = true
		var loaded := _parse(SETTINGS_FILE)
		_settings_cache = loaded["data"]
		_settings_error = loaded["error"]
	return _settings_cache


## The parsed characters document, or `{}` when the file is missing or malformed.
static func characters() -> Dictionary:
	if not _characters_loaded:
		_characters_loaded = true
		var loaded := _parse(CHARACTERS_FILE)
		_characters_cache = loaded["data"]
		_characters_error = loaded["error"]
	return _characters_cache


## True when the shipped settings document parsed as a JSON object.
static func valid() -> bool:
	settings()
	return _settings_error.is_empty()


## True when the shipped characters document parsed as a JSON object.
static func characters_valid() -> bool:
	characters()
	return _characters_error.is_empty()


## The first problem with the shipped settings document, or "" when it is valid.
static func error() -> String:
	settings()
	return _settings_error


## The first problem with the shipped characters document, or "" when it is valid.
static func characters_error() -> String:
	characters()
	return _characters_error


## A detached nested block of the settings document under a dotted prefix, or `{}` when the prefix
## is absent or not a dictionary.
static func settings_block(prefix: String) -> Dictionary:
	return _block(settings(), prefix)


## A detached nested block of the characters document under a dotted prefix.
static func characters_block(prefix: String) -> Dictionary:
	return _block(characters(), prefix)


static func _block(data: Dictionary, prefix: String) -> Dictionary:
	var node: Variant = data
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
