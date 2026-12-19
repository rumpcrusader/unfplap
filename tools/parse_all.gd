extends SceneTree
## Loads every script named on the command line in one engine boot and reports the ones that fail.
##
## A boot per file pays the project start and the same shared preload closure again for every file.
## Loading only compiles: no scene is built and no autoload singleton is read.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tools/parse_all.gd
##   ... -- --bundled-dir <empty dir> res://mods/unfplap/main.gd res://mods/unfplap/tests/test_api.gd
##
## `--bundled-dir` is the game loader's flag that keeps its built-in mods out of the boot; only
## script paths are loaded here.
##
## Prints `FAIL <path>` for each script that does not load, then `PARSED <files> <failed>`.

func _initialize() -> void:
	var paths: Array[String] = []
	var args := OS.get_cmdline_user_args()
	var index := 0
	while index < args.size():
		if args[index] == "--bundled-dir" and index + 1 < args.size():
			index += 2
			continue
		if not args[index].begins_with("-"):
			paths.append(args[index])
		index += 1
	var failed := 0
	for path in paths:
		print("CHECK ", path)
		var script := ResourceLoader.load(path) as Script
		if script == null or not script.can_instantiate():
			print("FAIL ", path)
			failed += 1
	print("PARSED %d %d" % [paths.size(), failed])
	quit(1 if failed > 0 else 0)
