extends "res://mods/unfplap/tests/support/suite.gd"
## The pose-to-path selector: the contact kind and the pose spec's path name pick one cached provider.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/hands/test_path_selector.gd

const T := preload("res://mods/unfplap/act/types.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const SELECTOR := preload("res://mods/unfplap/act/hands/path_selector.gd")
const MISSIONARY := preload("res://mods/unfplap/act/hands/paths/missionary.gd")
const FLANK := preload("res://mods/unfplap/act/hands/paths/standing.gd")
const ORAL := preload("res://mods/unfplap/act/hands/paths/oral.gd")


func run() -> void:
	var ctx := T.Context.new()
	var view: RefCounted = VIEW.new()
	ctx.pose_view = view
	var pony := Node3D.new()
	root.add_child(pony)
	var selector := SELECTOR.new()

	view.hands = {"path": "missionary"}
	view.contact_kind = "none"
	var missionary: Variant = selector.path(pony, ctx)
	check(missionary is MISSIONARY, "the missionary spec selects the bed caress path")
	check_same(selector.path(pony, ctx), missionary,
		"the missionary provider is cached for the same pony")
	view.contact_kind = "mouth"
	check(selector.path(pony, ctx) is MISSIONARY,
		"the missionary spec keeps its path on a mouth contact")

	for kind: String in ["standing", "oral"]:
		view.hands = {"path": kind}
		view.contact_kind = "mouth"
		check(selector.path(pony, ctx) is ORAL,
			"the mouth contact selects the oral head path for %s" % kind)
	view.hands = {"path": "standing"}
	view.contact_kind = "opening"
	var flank: Variant = selector.path(pony, ctx)
	check(flank is FLANK, "the standing contact selects the area caress path")
	check_same(selector.path(pony, ctx), flank, "the flank provider is cached for the same pony")
	view.hands = {"path": "oral"}
	check_same(selector.path(pony, ctx), flank,
		"an oral spec without the mouth contact keeps the area path")

	var other := Node3D.new()
	root.add_child(other)
	var rebound: Variant = selector.path(other, ctx)
	check_same(rebound, flank, "a handover keeps the same provider object")
	check_same(rebound.pony, other, "a handover rebinds the provider to the new body")

	view.hands = {"path": "dance"}
	check_null(selector.path(pony, ctx), "an unknown path selects no provider")
	ctx.pose_view = null
	check_null(selector.path(pony, ctx), "no pose view selects no provider")

	root.remove_child(other)
	other.free()
	root.remove_child(pony)
	pony.free()
	finish()
