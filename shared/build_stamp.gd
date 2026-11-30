extends RefCounted
## Build stamp: the newest mtime over the mod's source files. A source file has a real mtime while
## a pack reports 0, so the entry's log line separates a source run from a packed build.

static var L := preload("res://mods/unfplap/shared/log.gd").L("shared/build_stamp")

## The files whose newest mtime identifies the build. Kept small: one scan per process start.
const PATHS: Array[String] = [
	"res://mods/unfplap/main.gd",
	"res://mods/unfplap/act/node.gd",
	"res://mods/unfplap/act/readiness/thrust.gd",
	"res://mods/unfplap/shared/preferences.gd",
	"res://mods/unfplap/dialogue/utterance.gd",
	"res://mods/unfplap/act/pose/missionary_recipe.gd",
	"res://mods/unfplap/act/pose/standing_recipe.gd",
]


## The newest mtime in a list. Pure: the unit test feeds values instead of files.
static func newest(mtimes: Array[int]) -> int:
	var newest := 0
	for mtime: int in mtimes:
		newest = maxi(newest, mtime)
	return newest


## The newest mtime over the source files, or 0 in a pack.
static func source_mtime() -> int:
	var mtimes: Array[int] = []
	for path: String in PATHS:
		mtimes.append(FileAccess.get_modified_time(path))
	return newest(mtimes)


## The one line the entry logs after construction.
static func log_stamp() -> void:
	L.debug("entry ready (debug logs %s) runtime_mtime=%d", [
		"ON" if L.enabled else "OFF", source_mtime()])
