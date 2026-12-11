extends RefCounted
## The player files: their two paths beside the game's mods folder, the pair read and written
## together, and the raw read, preserve, write and remove. No schema or document rule lives here.

static var L := preload("res://mods/unfplap/shared/log.gd").L("config/file")

const ID := "unfplap"
const FILE := "settings.json"
## The player's character file: the profile difference and the per-mare rows.
const CHARACTERS_FILE := "characters.json"


## The settings document path: the game's mods data folder for this mod, or the user folder when
## the tree is not up yet.
static func settings_path() -> String:
	var loop := Engine.get_main_loop() as SceneTree
	if loop != null and loop.root != null:
		var mods := loop.root.get_node_or_null("Mods")
		if is_instance_valid(mods) and mods.has_method("data_folder"):
			var folder := str(mods.call("data_folder", ID))
			if not folder.is_empty():
				return folder.path_join(FILE)
	return "user://mods/data/%s/%s" % [ID, FILE]


## The character document sits beside the settings document.
static func characters_path() -> String:
	return settings_path().get_base_dir().path_join(CHARACTERS_FILE)


## Both paths together, so one load reads and writes the same pair.
static func paths() -> Dictionary:
	return {"settings": settings_path(), "characters": characters_path()}


## Read both player documents. An unusable one is moved aside and logged, so the fresh write cannot
## destroy it; the two are checked separately, so a bad character file never discards the settings.
static func read_pair(paths: Dictionary, schema_version: int) -> Dictionary:
	var stored := _read_preserved(str(paths["settings"]), schema_version)
	var stored_characters := _read_preserved(str(paths["characters"]), schema_version)
	return {
		"settings": stored["data"],
		"characters": stored_characters["data"],
		"settings_present": bool(stored["present"]),
		"characters_present": bool(stored_characters["present"]),
		"settings_version": int(stored["version"]),
	}


## Write both player documents; the pair is not atomic. An empty character document removes its
## file, so a player with no character data keeps no stale one.
static func write_pair(paths: Dictionary, settings_document: Dictionary,
		characters_document: Dictionary) -> bool:
	var ok := write(str(paths["settings"]), settings_document)
	var path := str(paths["characters"])
	if characters_document.is_empty():
		if not remove(path):
			L.error("could not remove the stale %s", [path])
			ok = false
	elif not write(path, characters_document):
		ok = false
	return ok


## One player document read, preserving an unusable one so the fresh write cannot destroy it.
static func _read_preserved(path: String, schema_version: int) -> Dictionary:
	var out := read(path, schema_version)
	var problem := str(out["problem"])
	if not problem.is_empty():
		var backup := preserve(path)
		L.error("%s %s; preserved as %s and starting from defaults", [
			path, problem, backup if not backup.is_empty() else "(could not preserve)"])
	return out


## One player document read. `problem` is empty for a usable file; `data` is empty and `present`
## false for an unreadable, malformed or newer one, so a fresh document replaces it.
static func read(path: String, schema_version: int) -> Dictionary:
	var out := {"data": {}, "present": false, "version": 0, "problem": ""}
	if not FileAccess.file_exists(path):
		return out
	out["present"] = true
	var problem := ""
	var parsed_data: Dictionary = {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		problem = "cannot be read"
	else:
		var text := file.get_as_text()
		var read_error := file.get_error()
		file.close()
		if read_error != OK:
			problem = "cannot be read"
		elif text.strip_edges().is_empty():
			problem = "is empty"
		else:
			var parsed: Variant = JSON.parse_string(text)
			if not parsed is Dictionary:
				problem = "is not a valid JSON object"
			else:
				parsed_data = parsed
				var newer := int(parsed_data.get("version", 0))
				if newer > schema_version:
					problem = "has schema %d, newer than this build's %d" % [newer, schema_version]
	if not problem.is_empty():
		out["data"] = {}
		out["present"] = false
		out["problem"] = problem
		return out
	out["data"] = parsed_data
	out["version"] = int(parsed_data.get("version", 0))
	return out


## Move an unreadable, malformed or newer player file aside so the fresh write cannot destroy it.
## Returns the backup path, or "" when both the move and the copy failed.
static func preserve(path: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace("-", "") \
		.replace(":", "").replace("T", "-")
	var backup := "%s.%s.invalid" % [path, stamp]
	var index := 1
	while FileAccess.file_exists(backup):
		backup = "%s.%s-%d.invalid" % [path, stamp, index]
		index += 1
	var source := ProjectSettings.globalize_path(path)
	var target := ProjectSettings.globalize_path(backup)
	if DirAccess.rename_absolute(source, target) == OK:
		return backup
	# A copy leaves the original for the fresh write to replace, but still preserves the bytes.
	if DirAccess.copy_absolute(source, target) == OK:
		return backup
	return ""


## Write through a temp file and rename, so a save cannot truncate the profile. A failed rename
## followed by a direct write is the normal Windows fallback and stays silent.
static func write(path: String, document: Dictionary) -> bool:
	var folder := path.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var text := JSON.stringify(document, "\t") + "\n"
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file != null:
		file.store_string(text)
		file.close()
		var source_global := ProjectSettings.globalize_path(temp)
		var target_global := ProjectSettings.globalize_path(path)
		if DirAccess.rename_absolute(source_global, target_global) == OK:
			return true
		DirAccess.remove_absolute(source_global)
	var direct := FileAccess.open(path, FileAccess.WRITE)
	if direct == null:
		return false
	direct.store_string(text)
	direct.close()
	return true


## Remove a file the player no longer needs. A missing file is not an error.
static func remove(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
