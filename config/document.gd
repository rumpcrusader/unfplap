extends RefCounted
## The two player documents as shapes: the dotted-path helpers, the settings/characters split, the
## sparse differences and the schema version. No file IO and no profile rule lives here.

const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")

## The player data schema version. Bump it when a one-time migration step is added, so an old
## file runs that step exactly once.
const SCHEMA_VERSION := 11


## Read one dotted path out of a settings dictionary, or `fallback` when it is absent.
static func read_path(data: Dictionary, path: String, fallback: Variant) -> Variant:
	var node: Variant = data
	for key: String in path.split(".", false):
		if not node is Dictionary or not (node as Dictionary).has(key):
			return fallback
		node = (node as Dictionary)[key]
	return node


static func write_path(root: Dictionary, path: String, value: Variant) -> void:
	var parts := path.split(".", false)
	if parts.is_empty():
		return
	var node: Dictionary = root
	for index: int in parts.size() - 1:
		var key := parts[index]
		var child: Variant = node.get(key)
		if not child is Dictionary:
			child = {}
			node[key] = child
		node = child
	node[parts[parts.size() - 1]] = value


## Remove one dotted path, leaving the rest of its block.
static func erase_path(data: Dictionary, path: String) -> void:
	var parts := path.split(".", false)
	if parts.is_empty():
		return
	var node: Dictionary = data
	for index: int in parts.size() - 1:
		var key := parts[index]
		var child: Variant = node.get(key)
		if not child is Dictionary:
			return
		node = child
	node.erase(parts[parts.size() - 1])


static func merge(base: Dictionary, over: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for key: Variant in over:
		var value: Variant = over[key]
		if value is Dictionary and out.get(key) is Dictionary:
			out[key] = merge(out[key], value)
		else:
			out[key] = value
	return out


static func same_set(a: Variant, b: Variant) -> bool:
	var left: Array = a if a is Array else []
	var right: Array = b if b is Array else []
	if left.size() != right.size():
		return false
	var seen: Dictionary = {}
	for item: Variant in left:
		seen[str(item)] = true
	for item: Variant in right:
		if not seen.has(str(item)):
			return false
	return true


## Only the preference keys that differ from `base`. Used both by the settings form and by the
## load-time normalization, so a saved profile never pins fields the player did not edit.
static func preferences_diff(values: Dictionary, base: Dictionary) -> Dictionary:
	var left := PREFERENCES.resolve(values)
	var right := PREFERENCES.resolve(base)
	var out: Dictionary = {}
	for key: String in ["intensity", "pattern", "warmth", "tolerance", "notes", "teat_size"]:
		if str(left.get(key, "")) != str(right.get(key, "")):
			out[key] = left[key]
	for key: String in ["touch", "talk", "dislikes"]:
		if not same_set(left.get(key, []), right.get(key, [])):
			out[key] = (left.get(key, []) as Array).duplicate()
	return out


## Only the keys a sparse block carries are compared. Resolving the whole block would fill the
## keys her template owns with the global default and pin them as player values.
static func preferences_present_diff(values: Dictionary, base: Dictionary) -> Dictionary:
	var left := PREFERENCES.resolve(values)
	var right := PREFERENCES.resolve(base)
	var out: Dictionary = {}
	for key: Variant in values.keys():
		var name := str(key)
		if not name in PREFERENCES.KEYS:
			continue
		if name in ["touch", "talk", "dislikes"]:
			if not same_set(left.get(name, []), right.get(name, [])):
				out[name] = (left.get(name, []) as Array).duplicate()
		elif str(left.get(name, "")) != str(right.get(name, "")):
			out[name] = left[name]
	return out


## The player's differences in the global `default` profile from the shipped one. An empty result
## means the file stores no `default` block at all.
static func default_profile_diff(resolved: Dictionary, shipped: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: Variant in resolved.keys():
		var name := str(key)
		var value: Variant = resolved[key]
		if name == "preferences" and value is Dictionary:
			var preference := preferences_diff(value, shipped.get(name, {}))
			if not preference.is_empty():
				out[name] = preference
			continue
		var diff: Variant = dict_diff(value, shipped.get(name, null))
		if diff != null:
			out[name] = diff
	return out


## The subset of `value` that differs from `reference`, or null when nothing does. Dictionaries
## recurse and numbers compare approximately, so a round-tripped default is not a difference.
static func dict_diff(value: Variant, reference: Variant) -> Variant:
	if value is Dictionary:
		var base: Dictionary = reference if reference is Dictionary else {}
		var out: Dictionary = {}
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			var diff: Variant = dict_diff((value as Dictionary)[key], base.get(name, null))
			if diff != null:
				out[name] = diff
		return out if not out.is_empty() else null
	if reference == null:
		return value
	return null if same_leaf(value, reference) else value


static func collect_leaves(value: Variant, prefix: String, out: Dictionary) -> void:
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			collect_leaves((value as Dictionary)[key],
				name if prefix.is_empty() else prefix + "." + name, out)
		return
	if not prefix.is_empty():
		out[prefix] = value


static func same_leaf(a: Variant, b: Variant) -> bool:
	var a_number := a is int or a is float
	var b_number := b is int or b is float
	if a_number or b_number:
		return a_number and b_number and is_equal_approx(float(a), float(b))
	if typeof(a) != typeof(b):
		return false
	return a == b


## A leaf-path diff between two settings documents, sorted and excluding the schema version.
static func migration_diff(before: Dictionary, after: Dictionary) -> Dictionary:
	var old := {}
	var fresh := {}
	collect_leaves(before, "", old)
	collect_leaves(after, "", fresh)
	var changed: Array[String] = []
	var added: Array[String] = []
	var removed: Array[String] = []
	for path: String in fresh:
		if path == "version":
			continue
		if not old.has(path):
			added.append(path)
		elif not same_leaf(old[path], fresh[path]):
			changed.append(path)
	for path: String in old:
		if path == "version":
			continue
		if not fresh.has(path):
			removed.append(path)
	changed.sort()
	added.sort()
	removed.sort()
	return {"changed": changed, "added": added, "removed": removed}


## Move a schema-10 profile and its rows into the character file; a present file wins.
static func import_player(data: Dictionary, characters: Dictionary,
		characters_present: bool) -> Dictionary:
	var split := false
	var recovered := false
	var old_default: Variant = data.get("default")
	var old_characters: Variant = data.get("characters")
	if old_default is Dictionary or old_characters is Dictionary:
		if characters_present:
			recovered = true
		else:
			split = true
			if old_default is Dictionary:
				characters["default"] = (old_default as Dictionary).duplicate(true)
			if old_characters is Dictionary:
				characters["characters"] = (old_characters as Dictionary).duplicate(true)
		data.erase("default")
		data.erase("characters")
	var anatomy: Variant = data.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var kept: Dictionary = {}
			var rows: Dictionary = {}
			for key: Variant in (placement as Dictionary).keys():
				var id := str(key)
				if id == "default" or id == "anon":
					kept[id] = (placement as Dictionary)[key]
				else:
					rows[id] = (placement as Dictionary)[key]
			if not rows.is_empty():
				split = true
				var target: Variant = characters.get("anatomy")
				var target_block: Dictionary = target if target is Dictionary else {}
				var target_placement: Variant = target_block.get("placement")
				var target_rows: Dictionary = target_placement \
					if target_placement is Dictionary else {}
				for id: Variant in rows.keys():
					if not target_rows.has(id):
						target_rows[id] = rows[id]
				target_block["placement"] = target_rows
				characters["anatomy"] = target_block
			if kept.is_empty():
				(anatomy as Dictionary).erase("placement")
			else:
				(anatomy as Dictionary)["placement"] = kept
	drop_prompt_overrides(characters)
	return {"split": split, "recovered": recovered}


## Bring the character document's three blocks into the merged view.
static func attach_characters(data: Dictionary, characters: Dictionary) -> Dictionary:
	var default_block: Variant = characters.get("default")
	if default_block is Dictionary and not (default_block as Dictionary).is_empty():
		data["default"] = (default_block as Dictionary).duplicate(true)
	var roster: Variant = characters.get("characters")
	if roster is Dictionary and not (roster as Dictionary).is_empty():
		data["characters"] = (roster as Dictionary).duplicate(true)
	var anatomy: Variant = characters.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary and not (placement as Dictionary).is_empty():
			var target: Variant = data.get("anatomy")
			var target_block: Dictionary = target if target is Dictionary else {}
			var target_placement: Variant = target_block.get("placement")
			var rows: Dictionary = target_placement if target_placement is Dictionary else {}
			for id: Variant in (placement as Dictionary).keys():
				rows[str(id)] = (placement as Dictionary)[id]
			target_block["placement"] = rows
			data["anatomy"] = target_block
	return data


## Prompt overrides are gone; a block that carried them must not reach the new document.
static func drop_prompt_overrides(document: Dictionary) -> void:
	var default_block: Variant = document.get("default")
	if default_block is Dictionary:
		(default_block as Dictionary).erase("act_prompts")
		(default_block as Dictionary).erase("event_prompts")
	var roster: Variant = document.get("characters")
	if roster is Dictionary:
		for id: Variant in (roster as Dictionary).keys():
			var entry: Variant = (roster as Dictionary)[id]
			if entry is Dictionary:
				(entry as Dictionary).erase("act_prompts")
				(entry as Dictionary).erase("event_prompts")


## The declared values and the section state. The other player file carries the profile.
static func settings_document(data: Dictionary) -> Dictionary:
	var out := data.duplicate(true)
	out.erase("default")
	out.erase("characters")
	var anatomy: Variant = out.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var kept: Dictionary = {}
			for id: String in ["default", "anon"]:
				if (placement as Dictionary).has(id):
					kept[id] = (placement as Dictionary)[id]
			if kept.is_empty():
				(anatomy as Dictionary).erase("placement")
			else:
				(anatomy as Dictionary)["placement"] = kept
		if (anatomy as Dictionary).is_empty():
			out.erase("anatomy")
	out["version"] = SCHEMA_VERSION
	return out


## The player's character document. Empty when there is nothing to save, so no file is written.
static func characters_document(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var resolved: Variant = data.get("default")
	if resolved is Dictionary:
		var diff := default_profile_diff(resolved, SHIPPED_DATA.characters_block("default"))
		if not diff.is_empty():
			out["default"] = diff
	var roster: Variant = data.get("characters")
	if roster is Dictionary and not (roster as Dictionary).is_empty():
		out["characters"] = (roster as Dictionary).duplicate(true)
	var anatomy: Variant = data.get("anatomy")
	if anatomy is Dictionary:
		var placement: Variant = (anatomy as Dictionary).get("placement")
		if placement is Dictionary:
			var rows: Dictionary = {}
			for key: Variant in (placement as Dictionary).keys():
				var id := str(key)
				if id == "default" or id == "anon":
					continue
				rows[id] = (placement as Dictionary)[key]
			if not rows.is_empty():
				out["anatomy"] = {"placement": rows}
	if out.is_empty():
		return {}
	out["version"] = SCHEMA_VERSION
	return out


static func fill_pose_defaults(template: Dictionary) -> Dictionary:
	var out: Dictionary = template.duplicate(true)
	var poses: Variant = out.get("poses", {})
	var merged: Dictionary = {}
	for pose_id: String in CATALOG.all():
		var over: Variant = (poses as Dictionary).get(pose_id, {}) if poses is Dictionary else {}
		var base: Dictionary = CATALOG.defaults(pose_id)
		merged[pose_id] = merge(base, over if over is Dictionary else {})
	out["poses"] = merged
	return out
