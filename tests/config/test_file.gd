extends "res://mods/unfplap/tests/support/suite.gd"
## The player files as bytes: a read's problem report, the atomic write that creates its folder,
## the preserved invalid copy and the removal. No schema or log rule lives here.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_file.gd

const FILE_IO := preload("res://mods/unfplap/config/file.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")

const FOLDER := "user://config_file_suite"


func run() -> void:
	_clear()
	_check_read()
	_check_write()
	_check_missing_folder()
	_check_write_failure()
	_check_preserve()
	_check_remove()
	_clear()
	if failures == 0:
		print("CONFIG_FILE_PASS")
	finish()


func _clear() -> void:
	_remove_tree(FOLDER)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while not name.is_empty():
		if dir.current_is_dir():
			_remove_tree(path.path_join(name))
		else:
			dir.remove(name)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


## A read answers a usable document, and reports why it is not usable otherwise.
func _check_read() -> void:
	var missing := FILE_IO.read(FOLDER.path_join("none.json"), DOCUMENT.SCHEMA_VERSION)
	check(missing["data"] == {} and not bool(missing["present"]) and int(missing["version"]) == 0,
		"a missing file reads as an empty document")
	check(str(missing["problem"]).is_empty(), "a missing file is not a problem")

	var path := FOLDER.path_join("settings.json")
	_write_text(path, JSON.stringify({"version": DOCUMENT.SCHEMA_VERSION, "debug_mode": true}, "\t"))
	var good := FILE_IO.read(path, DOCUMENT.SCHEMA_VERSION)
	check(bool(good["present"]), "a usable file is present")
	check(int(good["version"]) == DOCUMENT.SCHEMA_VERSION, "a usable file reports its schema")
	check(bool((good["data"] as Dictionary).get("debug_mode", false)),
		"a usable file hands back its document")
	check(str(good["problem"]).is_empty(), "a usable file has no problem")

	_write_text(path, "   \n")
	var empty := FILE_IO.read(path, DOCUMENT.SCHEMA_VERSION)
	check(str(empty["problem"]) == "is empty", "an empty file reports itself")
	check(not bool(empty["present"]) and empty["data"] == {},
		"an empty file reads as no document")

	_write_text(path, "{ broken")
	var malformed := FILE_IO.read(path, DOCUMENT.SCHEMA_VERSION)
	check(str(malformed["problem"]) == "is not a valid JSON object",
		"a malformed file reports itself")
	check(not bool(malformed["present"]), "a malformed file is not present")

	_write_text(path, JSON.stringify({"version": DOCUMENT.SCHEMA_VERSION + 1}, "\t"))
	var newer := FILE_IO.read(path, DOCUMENT.SCHEMA_VERSION)
	check(str(newer["problem"]).begins_with("has schema"),
		"a newer file reports the schema it carries")
	check(not bool(newer["present"]), "a newer file is not present")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A write goes through a temp file and leaves the document, with no temp file behind it.
func _check_write() -> void:
	var path := FOLDER.path_join("settings.json")
	var document := {"version": DOCUMENT.SCHEMA_VERSION, "debug_mode": true,
		"nested": {"count": 2, "list": [1, 2]}}
	check(FILE_IO.write(path, document), "a write succeeds")
	check(not FileAccess.file_exists(path + ".tmp"), "a write leaves no temp file")
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(parsed is Dictionary, "a write stores a JSON object")
	var stored: Dictionary = parsed if parsed is Dictionary else {}
	check(int(stored.get("version", 0)) == DOCUMENT.SCHEMA_VERSION,
		"a write stores the schema version")
	check(bool(stored.get("debug_mode", false)), "a write stores a flag")
	var nested: Dictionary = stored.get("nested", {})
	check(int(nested.get("count", 0)) == 2 and (nested.get("list", []) as Array).size() == 2,
		"a write stores a nested block")

	var second := {"version": DOCUMENT.SCHEMA_VERSION, "debug_mode": false}
	check(FILE_IO.write(path, second), "a write over an existing file succeeds")
	check(not FileAccess.file_exists(path + ".tmp"), "an overwrite leaves no temp file")
	parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	stored = parsed if parsed is Dictionary else {}
	check(not bool(stored.get("debug_mode", true)), "an overwrite replaces the document")
	check(not stored.has("nested"), "an overwrite does not keep the old keys")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## The write creates a missing folder, so a fresh install needs no setup step.
func _check_missing_folder() -> void:
	var path := FOLDER.path_join("a/b/c/settings.json")
	check(FILE_IO.write(path, {"version": DOCUMENT.SCHEMA_VERSION}), "a write creates its folder")
	check(FileAccess.file_exists(path), "the created folder holds the file")
	check(DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(FOLDER.path_join("a/b/c"))),
		"the whole folder chain exists")


## A path whose parent is a file cannot be written, and the write says so.
func _check_write_failure() -> void:
	var blocker := FOLDER.path_join("blocker")
	_write_text(blocker, "not a folder")
	var path := blocker.path_join("sub/settings.json")
	check(not FILE_IO.write(path, {"version": DOCUMENT.SCHEMA_VERSION}),
		"a write under a file fails")
	check(not FileAccess.file_exists(path), "a failed write leaves no file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(blocker))


## An unusable file is moved aside with the invalid suffix and its bytes kept.
func _check_preserve() -> void:
	var path := FOLDER.path_join("broken.json")
	_write_text(path, "{ broken")
	var backup := FILE_IO.preserve(path)
	check(not backup.is_empty(), "a file is preserved")
	check(backup.begins_with(path) and backup.ends_with(".invalid"),
		"the backup carries the invalid suffix")
	check(not FileAccess.file_exists(path), "the original path is free for the fresh write")
	check(FileAccess.get_file_as_string(backup) == "{ broken", "the backup keeps the bytes")
	check(FILE_IO.preserve(FOLDER.path_join("absent.json")).is_empty(),
		"an absent file cannot be preserved")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(backup))


## Removing a file that is gone is not an error.
func _check_remove() -> void:
	var path := FOLDER.path_join("remove.json")
	_write_text(path, "{}")
	check(FILE_IO.remove(path), "a file is removed")
	check(not FileAccess.file_exists(path), "the removed file is gone")
	check(FILE_IO.remove(path), "removing an absent file succeeds")
