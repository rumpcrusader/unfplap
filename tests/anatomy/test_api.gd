extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy locator and mare node surface: the absent nodes answer safely and the node exposes
## purpose-neutral act verbs only. Internal attachment behavior stays in its own suite.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_api.gd

const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")


func run() -> void:
	# The locator answers null without a body or a node, and it creates no mare itself.
	var api: ANATOMY = ANATOMY.new()
	var player := PLAYER_BODY.new()
	check_null(api.mare(null), "no body answers no mare node")
	check_null(api.player(null), "no player body answers no player node")
	check_null(api.player(player), "an unbound player has no anatomy node")

	# A mare node without a controller answers every verb as a safe no-op.
	var orphan := MARE.new(null)
	check(orphan.entrance_point() == Vector3.INF, "an absent anatomy has no entrance")
	check(orphan.opening_point() == Vector3.INF, "an absent anatomy has no opening")
	check(orphan.opening_axis() == Vector3.ZERO, "an absent anatomy has no opening axis")
	check(orphan.surface().field(8, 8, 0) == null, "an absent surface has no field")
	check(orphan.surface().coat_line() == null, "an absent surface has no coat line")
	check(orphan.surface().transform() == Transform3D.IDENTITY,
		"an absent surface has no transform")
	check_null(orphan.surface().mesh(), "an absent surface has no mesh")
	check(not orphan.surface().visible(), "an absent surface is not visible")
	orphan.begin_act()
	orphan.thrust(MARE.Opening.VULVA, 0.4, 0.1, 0.02)
	orphan.set_penetration_params(Vector3.ONE, Vector3.BACK, 0.2, PackedFloat32Array())
	orphan.clear_penetration_params()
	orphan.wink(1)
	orphan.rest(0.4)
	orphan.fluid_burst(Vector3.ONE, Vector3.BACK)
	orphan.set_pose_frame("bed", Transform3D.IDENTITY)
	orphan.end_act()
	check(orphan.opening_point() == Vector3.INF, "the absent verbs leave no opening")
	orphan.free()
	api.free()

	# The opening enum is the act's purpose-neutral vocabulary: none, vulva, anus.
	check_eq(MARE.Opening.NONE, 0, "the no-opening value is explicit")
	check_eq(MARE.Opening.VULVA, 1, "the vulva follows the no-opening value")
	check_eq(MARE.Opening.ANUS, 2, "the anus follows the vulva")
	finish()
