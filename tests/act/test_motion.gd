extends "res://mods/unfplap/tests/support/suite.gd"
## The shared act motion math the camera and the kiss trigger read: the lean mapping and the kiss
## gate. Pure values only; no scene.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_motion.gd

const MOTION := preload("res://mods/unfplap/shared/act_motion.gd")


func run() -> void:
	_check_lean_map()
	_check_kiss_wanted()
	_check_breath_scales()
	_check_glance_chain()
	if failures == 0:
		print("ACT_MOTION_PASS")
	finish()


## A side press folds into the forward target, which is why the bed gate also reads the side share.
func _check_lean_map() -> void:
	check(MOTION.lean_targets(-1.0, 0.0).is_equal_approx(Vector2(1.0, -1.0)),
		"a side press asks for forward and side together")
	check(MOTION.lean_targets(0.0, -1.0).is_equal_approx(Vector2(1.0, 0.0)),
		"a forward press asks for forward alone")
	check(MOTION.lean_targets(0.0, 1.0).is_equal_approx(Vector2(-1.0, 0.0)),
		"a back press asks for the negative forward")


## The leaned view is the authority: a full side lean asks in standing and a full front lean asks in
## missionary, whether or not the lean key is still held.
func _check_kiss_wanted() -> void:
	check(not MOTION.kiss_wanted("standing", false, 1.0, 0.0),
		"the standing kiss needs the kiss key")
	check(MOTION.kiss_wanted("standing", true, 0.95, 0.0),
		"a full standing side lean asks")
	check(not MOTION.kiss_wanted("standing", true, 0.85, 0.0),
		"a half standing side lean asks for no kiss")
	check(MOTION.kiss_wanted("standing", true, -0.95, 0.0),
		"either standing side asks")
	check(not MOTION.kiss_wanted("bed", false, 0.0, 1.0),
		"the bed kiss needs the kiss key")
	check(MOTION.kiss_wanted("bed", true, 0.0, 0.95),
		"a full bed front lean asks with no forward key held")
	check(not MOTION.kiss_wanted("bed", true, 0.0, 0.85),
		"a half bed front lean asks for no kiss")
	check(MOTION.kiss_wanted("bed", true, 0.3, 0.95),
		"a small side share still reads as a front lean")
	check(not MOTION.kiss_wanted("bed", true, 1.0, 0.95),
		"a folded side press stays a lean, not a front kiss")
	check(not MOTION.kiss_wanted("oral", true, 0.0, 1.0),
		"an unknown family asks for no kiss")
	check(near(MOTION.kiss_pony_side(-0.7), -1.0) and near(MOTION.kiss_pony_side(0.0), 0.0),
		"the latched side follows the lean's sign")


## The live breath runs at its base rate and strength until the meter warms, then reaches double.
func _check_breath_scales() -> void:
	check(MOTION.breath_scales(0.0).is_equal_approx(Vector2.ONE),
		"a cold meter keeps the base breath")
	check(MOTION.breath_scales(0.5).is_equal_approx(Vector2(1.5, 1.5)),
		"half satisfaction gives half the extra breath")
	check(MOTION.breath_scales(1.0).is_equal_approx(Vector2(2.0, 2.0)),
		"full satisfaction doubles the breath rate and strength")
	check(MOTION.breath_scales(2.0).is_equal_approx(Vector2(2.0, 2.0)),
		"a meter past full stays clamped")


## The glance is one chain: every joint has a share, the shares sum to one, and the head's gaze
## owns the part above the neck.
func _check_glance_chain() -> void:
	var total := 0.0
	for weight: float in MOTION.GLANCE_CHAIN_WEIGHTS:
		total += weight
	check(near(total, 1.0), "the glance chain distributes one share")
	var previous := 0.0
	for joint: int in MOTION.GLANCE_CHAIN_WEIGHTS.size():
		var angle := absf(MOTION.glance_chain_angle(1.0, joint))
		check(angle > previous, "each glance chain joint takes a larger share")
		check(angle < 0.45, "each glance chain joint stays small")
		previous = angle
	check(MOTION.glance_chain_angle(-1.0, 0) < 0.0,
		"the glance chain keeps the requested side")
	check(near(MOTION.glance_chain_angle(0.0, 0), 0.0),
		"a zero glance turns no chain joint")
	var chin_total := 0.0
	for joint: int in MOTION.GLANCE_CHIN_WEIGHTS.size():
		chin_total += MOTION.glance_chin_angle(1.0, joint)
	check(near(chin_total, deg_to_rad(30.0), 0.001),
		"a full glance adds its whole extra chin lift")
	check(MOTION.glance_chin_angle(MOTION.GLANCE_SIDE_TURN, 0)
		< MOTION.glance_chin_angle(1.0, 0),
		"an ordinary side glance takes a share of the chin lift")
	check(near(MOTION.glance_chin_angle(-1.0, 0), MOTION.glance_chin_angle(1.0, 0)),
		"the chin lift follows the glance size, not its side")
	check(near(MOTION.glance_chin_angle(0.0, 0), 0.0),
		"a zero glance adds no chin lift")
	check(near(MOTION.glance_weight(MOTION.GLANCE_SIDE_TURN), 1.0),
		"an ordinary side glance reaches the full glance weight")
	check(near(MOTION.glance_head_angle(-1.0), -MOTION.glance_head_angle(1.0)),
		"the head yaw share follows the requested side")
	check(near(MOTION.glance_head_angle(MOTION.GLANCE_SIDE_TURN),
		MOTION.glance_head_angle(1.0)),
		"an ordinary side glance gets the full head yaw share")
