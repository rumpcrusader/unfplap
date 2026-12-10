extends "res://mods/unfplap/tests/support/suite.gd"
## The body's kiss module: the raw side the act asks with, the pony-signed side the stock kiss
## latches, the shown latch, the per-frame reads and the node comparison a body change re-points on.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/body/test_kiss.gd

const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const BODY := preload("res://mods/unfplap/body/handle.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const MOTION := preload("res://mods/unfplap/act/motion.gd")
const START_SUITE := preload("res://mods/unfplap/tests/act/states/test_start.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY_ID := "kiss_mare"


## A body with the live skeleton the reach attaches to.
class ReachPony extends Node3D:
	var skeleton: Skeleton3D = null


func run() -> void:
	_check_defaults()
	_check_release_latch()
	_check_side_conversion()
	_check_mouth_offset()
	_check_reads()
	_check_bind()
	_check_reset()
	_check_reach()
	if failures == 0:
		print("ACT_BODY_KISS_PASS")
	finish()


## The stock kiss is fed Anon's lips: the game's own offset below the camera plus the standing
## presentation's extra offsets. The shipped zeros must not turn the target back into his eye.
func _check_mouth_offset() -> void:
	var pose := START_SUITE.StubPose.new()
	var kiss := KISS.new(null, PONY_ID, null, null, null)
	kiss.set("_pose", pose)
	kiss.reads.anon_height_scale = 1.2
	var drop_previous := C.mouth_drop
	var forward_previous := C.mouth_forward
	var right_previous := C.mouth_right
	C._set_value("mouth_drop", 0.03)
	C._set_value("mouth_forward", 0.01)
	C._set_value("mouth_right", 0.04)
	pose.handle.family = "standing"
	var standing: Vector3 = kiss.call("_kiss_mouth_offset")
	check(standing.is_equal_approx(Vector3(0.04, -(0.07 + 0.03), -(0.02 + 0.01)) * 1.2),
		"the standing kiss targets the lips plus the presentation offsets")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(1.0, 2.0, 3.0)
	camera.rotation.y = 0.4
	var target: Vector3 = kiss.call("_target", camera)
	check(target.is_equal_approx(camera.global_position + camera.global_basis * standing),
		"the stock kiss target is his mouth, not the camera origin")
	pose.handle.family = "bed"
	check((kiss.call("_kiss_mouth_offset") as Vector3).is_equal_approx(
		Vector3(0.0, -0.07, -0.02) * 1.2),
		"a non-standing kiss keeps the fixed mouth offset")
	C._set_value("mouth_drop", drop_previous)
	C._set_value("mouth_forward", forward_previous)
	C._set_value("mouth_right", right_previous)
	root.remove_child(camera)
	camera.free()


func _check_defaults() -> void:
	var kiss := KISS.new(null, "", null, null, null)
	check(is_zero_approx(kiss.amount()) and not kiss.active() and is_zero_approx(kiss.side()),
		"the kiss reads start clear")
	check(not kiss.shown(), "the kiss shown latch starts clear")


## The shown answer is the act's latch: the stock kiss's own release has its own running answer,
## and the camera can fade the kiss path as soon as the player lets go.
func _check_release_latch() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var kiss := KISS.new(BODY.new(pony, PONY_ID, null), PONY_ID, null, null, null)
	kiss.set_shown(false)
	kiss.set("_base_kiss_releasing", true)
	kiss.set("_base_kiss_active", false)
	check(not kiss.shown(), "the shown answer is the act latch, not the stock release")
	check(kiss.active(), "the stock release still reports itself active")
	kiss.set_side(0.6)
	kiss.set("_base_kiss_active", true)
	kiss.set("_base_kiss_releasing", false)
	kiss.stop()
	check(is_equal_approx(kiss.side(), 0.6),
		"the latched side survives the end of the stock kiss")
	kiss.set("_base_kiss_releasing", true)
	kiss.call("_restore_base_kiss_pose")
	check(is_equal_approx(kiss.side(), 0.6),
		"the latched side survives the stock pose's release")
	kiss.reset()
	check(is_zero_approx(kiss.side()), "the act's reset clears the latched side")
	root.remove_child(pony)
	pony.free()


## The stock kiss takes the pony's own sign; the act's latch keeps the raw lean the camera reads.
## A refused stock kiss reports false and leaves the latch where the request left it.
func _check_side_conversion() -> void:
	var kiss := KISS.new(null, PONY_ID, null, null, null)
	check(not kiss.start(0.4), "a kiss without a live world is refused")
	check(is_equal_approx(kiss.side(), MOTION.kiss_pony_side(0.4)),
		"start converts the raw side for the stock kiss")
	check(is_equal_approx(MOTION.kiss_pony_side(0.4), 1.0), "the pony sign of a right lean is one")
	check(not kiss.start(-0.2), "a kiss is still refused")
	check(is_equal_approx(kiss.side(), -1.0), "a left lean converts to the other pony side")
	kiss.set_side(0.35)
	check_approx(kiss.side(), 0.35, "the act's side latch keeps the raw lean")


## `apply_reads` is the one per-frame feed the Act writes through the session.
func _check_reads() -> void:
	var kiss := KISS.new(null, PONY_ID, null, null, null)
	var camera := Camera3D.new()
	root.add_child(camera)
	kiss.apply_reads(true, camera, 0.25, 1.1, 0.9)
	check(kiss.reads.live, "the live phase is fed")
	check_same(kiss.reads.camera, camera, "the mouth camera is fed")
	check_approx(kiss.reads.lean_view_side, 0.25, "the leaned view side is fed")
	check_approx(kiss.reads.anon_height_scale, 1.1, "his height scale is fed")
	check_approx(kiss.reads.standing_lean_scale, 0.9, "the standing lean scale is fed")
	root.remove_child(camera)
	camera.free()


## The kiss compares the presented node, not the stable handle: the same body keeps the live latch,
## and a replacement node starts the kiss over.
func _check_bind() -> void:
	var old := Node3D.new()
	old.name = "OldKissBody"
	root.add_child(old)
	var fresh := Node3D.new()
	fresh.name = "NewKissBody"
	root.add_child(fresh)
	var kiss := KISS.new(BODY.new(old, PONY_ID, null), PONY_ID, null, null, null)
	kiss.set_shown(true)
	kiss.bind_body(BODY.new(old, PONY_ID, null))
	check(kiss.shown(), "a same-node bind keeps the live kiss latch")
	check(kiss.body.presented_is(old), "a same-node bind keeps the kissed body")
	kiss.bind_body(BODY.new(fresh, PONY_ID, null))
	check(not kiss.shown(), "a new-node bind clears the shown latch")
	check(kiss.body.presented_is(fresh), "a new-node bind re-points the kiss")
	check(kiss.body.presented_is(fresh), "the handle is the one the bind stored")
	for node: Node in [fresh, old]:
		root.remove_child(node)
		node.free()


## The act's teardown starts the kiss state over, shown latch included.
func _check_reset() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var kiss := KISS.new(BODY.new(pony, PONY_ID, null), PONY_ID, null, null, null)
	kiss.set_shown(true)
	kiss.set_amount(0.8)
	kiss.set_side(0.5)
	kiss.reset()
	check(not kiss.shown(), "the reset clears the shown latch")
	check(is_zero_approx(kiss.side()), "the reset clears the latched side")
	root.remove_child(pony)
	pony.free()


## The act's own reach is added only for a royal presented body.
func _check_reach() -> void:
	var pony := ReachPony.new()
	pony.name = "ReachMare"
	pony.skeleton = Skeleton3D.new()
	pony.add_child(pony.skeleton)
	root.add_child(pony)
	var affection := Node.new()
	root.add_child(affection)
	var royal := BODY_FORM.BodyForm.new()
	royal.rig_id = "celestia"
	var body := BODY.new(pony, PONY_ID, royal)
	var kiss := KISS.new(body, PONY_ID, null, null, null)
	kiss.set("_base_kiss_affection", affection)
	kiss.call("_start_kiss_reach")
	var reach: Variant = kiss.get("_kiss_reach")
	check(is_instance_valid(reach), "a royal body gets the act's kiss reach")
	check(is_instance_valid(reach) and reach.get("body") == body and reach.get("want") == true,
		"the royal reach follows her body and starts wanted")
	kiss.call("_free_kiss_reach")
	if is_instance_valid(reach):
		(reach as Node).free()
	check(kiss.get("_kiss_reach") == null, "the reach frees with the kiss")
	var ordinary := BODY_FORM.BodyForm.new()
	var plain_body := BODY.new(pony, PONY_ID, ordinary)
	var plain_kiss := KISS.new(plain_body, PONY_ID, null, null, null)
	plain_kiss.call("_start_kiss_reach")
	check(plain_kiss.get("_kiss_reach") == null,
		"an ordinary body keeps the stock pose alone")
	root.remove_child(affection)
	affection.free()
	root.remove_child(pony)
	pony.free()
