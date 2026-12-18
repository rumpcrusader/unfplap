extends "res://mods/unfplap/tests/support/suite.gd"
## The changelings provider selects a shape by the mod's stable id and by the label the game
## shows for her, never by a copy of the game's reworked spelling.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_changelings_ids.gd

const CHANGELINGS := preload("res://mods/unfplap/integrations/changelings.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


func run() -> void:
	C.reset_providers()
	var source := CHANGELINGS.new()
	var candidates: Array[String] = source.call("_shape_candidates")
	check(candidates.has("rarity") and candidates.has("fluttershy"),
		"the shape list carries the stable base ids")
	check(not candidates.has("charity") and not candidates.has("flustershy"),
		"the shape list carries no game spelling")
	check(int(source.call("_name_score", "wear rarity", "rarity")) > 0,
		"a stable id selects the shape")
	check(int(source.call("_name_score", "wear fluttershy", "fluttershy")) > 0,
		"another stable id selects its shape")
	var label := str(C.char("rarity").name).strip_edges().to_lower()
	check(not label.is_empty(), "the game gives the shape a display label")
	check(int(source.call("_name_score", "wear " + label, "rarity")) > 0,
		"the game's display label selects the shape")
	check(int(source.call("_name_score", "wear ponka po", "rarity")) == 0,
		"an unrelated game label matches nothing")
	source.free()
	if failures == 0:
		print("INTEGRATIONS_CHANGELINGS_IDS_PASS")
	finish()
