extends RefCounted
## The player files as bytes: read, preserve an unusable file, and write through a temp file. No
## logging and no schema rule lives here; the caller decides what a problem means.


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
