extends "res://mods/unfplap/tests/support/suite.gd"
## The stable-id boundary guard: the game's reworked spellings and display names live in the one
## adapter, not in shipped code, shipped data or the mod's docs. Tests, tools and the adapter are
## the only allowed fixtures.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_identity_boundary.gd

const MOD_ROOT := "res://mods/unfplap"
const ADAPTER := "res://mods/unfplap/shared/pony_id.gd"
const GAME_IDS := ["applesack", "celeste", "teacherlee", "flustershy", "ponka_po",
	"blue_fast", "charity", "purple_smart"]
const DISPLAY_NAMES := ["Applesack", "Princess Celeste", "Celeste", "Teacherlee",
	"Flustershy", "Ponka Po", "Blue Fast", "Charity", "Purple Smart"]
## Development trees and fixtures that may carry the game's spelling.
const SKIP_DIRS := ["tests", "tools", "scripts", "dist", "sources", "build", ".git",
	".godot", ".opencode", ".github", ".agents", ".claude", "assets", "shaders"]
const TEXT_SUFFIXES := [".gd", ".json", ".md", ".txt"]


func run() -> void:
	var files: Array[String] = []
	_collect(MOD_ROOT, files)
	check(files.size() > 10, "the guard walks the shipped tree")
	var id_hits: Array[String] = []
	var name_hits: Array[String] = []
	for path: String in files:
		if path == ADAPTER:
			continue
		var text := FileAccess.get_file_as_string(path)
		for id: String in GAME_IDS:
			if _word(text, id) and not id_hits.has("%s: %s" % [path, id]):
				id_hits.append("%s: %s" % [path, id])
		for name: String in DISPLAY_NAMES:
			if text.contains(name) and not name_hits.has("%s: %s" % [path, name]):
				name_hits.append("%s: %s" % [path, name])
	check(id_hits.is_empty(), "no game spelling outside the adapter: %s" % str(id_hits))
	check(name_hits.is_empty(), "no game display name outside the adapter: %s" % str(name_hits))


## Every scannable file under one directory, skipping the development trees.
func _collect(path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file: String in dir.get_files():
		var found := path.path_join(file)
		var suffix := "." + found.get_extension()
		if suffix in TEXT_SUFFIXES:
			out.append(found)
	for child: String in dir.get_directories():
		if child in SKIP_DIRS:
			continue
		_collect(path.path_join(child), out)


## A whole-word match, so a common word such as `charity` in prose does not fail the guard.
func _word(text: String, word: String) -> bool:
	var regex := RegEx.create_from_string("(?<![A-Za-z0-9_])%s(?![A-Za-z0-9_])" % word)
	return regex.search(text) != null
