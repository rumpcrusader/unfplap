extends RefCounted
## The one reader for the mod's shipped JSON documents: one parse and one dotted-prefix block, so
## the settings, characters and prompts documents cannot drift apart. Preloading nothing keeps the
## pure modules out of a cycle.

## The parsed document and its first error, or an empty document and the read error.
static func parse(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {"data": {}, "error": "cannot read %s" % path}
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return {"data": {}, "error": "%s is not a JSON object" % path}
	return {"data": parsed, "error": ""}


## A detached nested block under a dotted prefix, or `{}` when the prefix is absent or not a
## dictionary.
static func block(data: Dictionary, prefix: String) -> Dictionary:
	var node: Variant = data
	for part: String in prefix.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(part):
			return {}
		node = (node as Dictionary)[part]
	return (node as Dictionary).duplicate(true) if node is Dictionary else {}
