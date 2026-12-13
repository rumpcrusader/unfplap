extends RefCounted
## The shipped prompts document, parsed once per process and returned detached. It is shipped,
## read-only data: never a player file, never a settings-sync promotion target, and no provider may
## override it. Preloading nothing keeps the pure modules out of a cycle.

const SHIPPED_FILE := preload("res://mods/unfplap/shared/shipped_file.gd")

const PROMPTS_FILE := "res://mods/unfplap/config/prompts.json"

static var _prompts_cache: Dictionary = {}
static var _prompts_loaded := false
static var _prompts_error := ""


## The parsed prompts document, or `{}` when the file is missing or malformed. `prompts_valid()`
## says whether it parsed.
static func prompts() -> Dictionary:
	if not _prompts_loaded:
		_prompts_loaded = true
		var loaded := SHIPPED_FILE.parse(PROMPTS_FILE)
		_prompts_cache = loaded["data"]
		_prompts_error = loaded["error"]
	return _prompts_cache


## True when the shipped prompts document parsed as a JSON object.
static func prompts_valid() -> bool:
	prompts()
	return _prompts_error.is_empty()


## A detached nested block of the prompts document under a dotted prefix.
static func prompts_block(prefix: String) -> Dictionary:
	return SHIPPED_FILE.block(prompts(), prefix)
