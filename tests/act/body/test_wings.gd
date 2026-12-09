extends "res://mods/unfplap/tests/support/suite.gd"
## The body's wings module: the host clock, the retargeted body, the act's hold, the afterglow fold
## and the game wing node's own allowlisted process switch.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/body/test_wings.gd

const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const BODY := preload("res://mods/unfplap/body/handle.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const WING_POSE := preload("res://mods/unfplap/act/pose/wing_pose.gd")
const WING_TUCK := preload("../../../body/wing_tuck.gd")
const EXCITEMENT := preload("res://world/characters/hybrid_mare/excitement.gd")
const WING := preload("res://world/characters/hybrid_mare/hybrid_open_wings.gd")

const PONY_ID := "wings_mare"


class FakeIdentity extends Resource:
	func has_wings() -> bool:
		return true


## The body's kiss view the fold reads; only the two values the wings ask.
class FakeKiss extends KISS:
	var amount_value := 0.0
	var side_value := 0.0

	func _init() -> void:
		pass

	func amount() -> float:
		return amount_value

	func side() -> float:
		return side_value


## The excitement Beat the wing node hangs off, with the two ops the module calls.
class FakeBeat extends EXCITEMENT:
	var wing_node: Variant = null
	var flutters := 0
	var spreads := 0

	func _wings() -> Node:
		return wing_node

	func flutter() -> bool:
		flutters += 1
		return true

	func spread(_seconds: float = EXCITEMENT.SPREAD_SECONDS) -> bool:
		spreads += 1
		return true


## The game's wing node; `hold_at` is the half-open hold and `set_process` the fold's parking switch.
class FakeWingNode extends WING:
	var holds: Array[String] = []
	var hold_value := 0.0
	var releases: Array[String] = []

	func hold_at(owner: String, value: float = 1.0) -> bool:
		holds.append(owner)
		hold_value = value
		return true

	func release_hold(owner: String) -> void:
		releases.append(owner)

	func set_open(_open: bool) -> void:
		pass


class FakePony extends Node3D:
	var identity: Variant = null
	var excitement: Variant = null
	var skeleton: Skeleton3D = null


var _pony: FakePony
var _beat: FakeBeat
var _wing_node: FakeWingNode
var _wing_open_l: MeshInstance3D
var _wing_open_r: MeshInstance3D
var _wing_fold_l: MeshInstance3D
var _wing_fold_r: MeshInstance3D
var _sk: Skeleton3D
var _chrysalis_pony: FakePony
var _chrysalis_beat: FakeBeat
var _chrysalis_wing_node: FakeWingNode
var _chrysalis_wing: MeshInstance3D
var _clock_value := 5.0


func before() -> void:
	_pony = FakePony.new()
	_pony.name = "WingsMare"
	root.add_child(_pony)
	_pony.identity = FakeIdentity.new()
	_beat = FakeBeat.new()
	_beat.name = "Excitement"
	_pony.add_child(_beat)
	_pony.excitement = _beat
	_wing_node = FakeWingNode.new()
	_wing_node.name = "Wings"
	_beat.add_child(_wing_node)
	_beat.wing_node = _wing_node
	_wing_open_l = MeshInstance3D.new()
	_wing_open_l.name = "wing open_L"
	_wing_open_r = MeshInstance3D.new()
	_wing_open_r.name = "wing open_R"
	_wing_fold_l = MeshInstance3D.new()
	_wing_fold_l.name = "wing folded_L"
	_wing_fold_l.visible = false
	_wing_fold_r = MeshInstance3D.new()
	_wing_fold_r.name = "wing folded_R"
	_wing_fold_r.visible = false
	for mesh: MeshInstance3D in [_wing_open_l, _wing_open_r, _wing_fold_l, _wing_fold_r]:
		_wing_node.add_child(mesh)
	_wing_node.meshes = [_wing_open_l, _wing_open_r]
	_wing_node.folded = [_wing_fold_l, _wing_fold_r]
	_sk = Skeleton3D.new()
	_sk.name = "Skeleton3D"
	_sk.add_bone("pony_WingBase_L")
	_sk.add_bone("pony_WingBase_R")
	var tip_l := _sk.add_bone("pony_WingBaseF_L")
	var tip_r := _sk.add_bone("pony_WingBaseF_R")
	_sk.set_bone_parent(tip_l, 0)
	_sk.set_bone_parent(tip_r, 1)
	_sk.set_bone_rest(tip_l, Transform3D(Basis.IDENTITY, Vector3(-0.11, 0.0, 0.0)))
	_sk.set_bone_rest(tip_r, Transform3D(Basis.IDENTITY, Vector3(0.11, 0.0, 0.0)))
	_sk.reset_bone_poses()
	_pony.add_child(_sk)
	_pony.skeleton = _sk
	_chrysalis_pony = FakePony.new()
	_chrysalis_pony.name = "ChrysalisWingsMare"
	root.add_child(_chrysalis_pony)
	_chrysalis_pony.identity = FakeIdentity.new()
	var chrysalis_skeleton := Skeleton3D.new()
	chrysalis_skeleton.name = "Skeleton"
	_chrysalis_pony.add_child(chrysalis_skeleton)
	chrysalis_skeleton.add_bone("pony_spine3")
	_chrysalis_pony.skeleton = chrysalis_skeleton
	_chrysalis_wing = MeshInstance3D.new()
	_chrysalis_wing.name = "Wings"
	_chrysalis_wing.mesh = _chrysalis_wing_mesh()
	chrysalis_skeleton.add_child(_chrysalis_wing)
	_chrysalis_beat = FakeBeat.new()
	_chrysalis_beat.name = "Excitement"
	_chrysalis_pony.add_child(_chrysalis_beat)
	_chrysalis_pony.excitement = _chrysalis_beat
	_chrysalis_wing_node = FakeWingNode.new()
	_chrysalis_wing_node.name = "Wings"
	_chrysalis_beat.add_child(_chrysalis_wing_node)
	_chrysalis_beat.wing_node = _chrysalis_wing_node


func teardown() -> void:
	if is_instance_valid(_pony):
		_pony.free()
	if is_instance_valid(_chrysalis_pony):
		_chrysalis_pony.free()


func run() -> void:
	_check_clock()
	_check_reset()
	_check_thrust_flutter()
	_check_lean_fold()
	_check_kiss_fold()
	_check_fold_latch()
	_check_fold_pose()
	_check_afterglow_fold()
	_check_afterglow_rearm()
	_check_chrysalis()
	_check_inert()
	if failures == 0:
		print("ACT_BODY_WINGS_PASS")
	finish()


func _clock() -> float:
	return _clock_value


## Her own body's single wing surface, two triangles meeting at the centreline.
func _chrysalis_wing_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.03, 0.9, -0.05), Vector3(-0.4, 1.5, 0.2), Vector3(-0.2, 1.4, 0.2),
		Vector3(0.03, 0.9, -0.05), Vector3(0.4, 1.5, 0.2), Vector3(0.2, 1.4, 0.2),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = "cq_Wings"
	mesh.surface_set_material(0, material)
	return mesh


func _wings(kiss_in: FakeKiss = null) -> WINGS:
	return WINGS.new(BODY.new(_pony, PONY_ID, null), Callable(self, "_clock"), kiss_in)


## The act's processed time keeps the flutter cooldown; an unbound clock reads as zero.
func _check_clock() -> void:
	var wings := _wings()
	check(wings.clock.is_valid(), "the wings read the act's processed clock")
	check_approx(wings._now(), 5.0, "the wings read the act clock's value")
	var bare := WINGS.new()
	check_approx(bare._now(), 0.0, "an unbound wing clock reads as zero")


## A reset re-arms the wings on the current body and takes the stock half-open hold.
func _check_reset() -> void:
	var wings := _wings()
	wings.reset()
	check(bool(wings.get("_winged")), "the reset finds the body's wings")
	wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	check(_wing_node.holds.has("unfplap"), "the act takes the wing hold")
	check(bool(wings.get("_wing_hold")), "the hold is latched")
	check(wings.get("_wing_pose") != null, "the standing tick installs the wing pose")
	wings.release()
	check(_wing_node.releases.has("unfplap"), "the release gives the wing hold back")
	check(not bool(wings.get("_wing_hold")), "the release clears the hold latch")


## A thrust flicks the wings and flutters them once per cooldown, keyed on the host clock.
func _check_thrust_flutter() -> void:
	var wings := _wings()
	wings.reset()
	wings.on_thrust(0.5)
	check_eq(_beat.flutters, 1, "a thrust flutters the wings")
	_clock_value = 6.0
	wings.on_thrust(0.5)
	check_eq(_beat.flutters, 1, "a second thrust inside the cooldown stays still")
	_clock_value = 8.0
	wings.on_thrust(1.0)
	check_eq(_beat.flutters, 2, "a thrust after the cooldown flutters again")


## A side lean folds the near wing partway; the released lean opens it and clears the side.
func _check_lean_fold() -> void:
	var wings := _wings()
	wings.reset()
	for i: int in 10:
		wings.tick(0.1, "standing", 0.0, 0.0, 1.0)
	check(float(wings.get("_fold_side")) < 0.0, "a right lean folds her right wing")
	check_approx(float(wings.get("_fold")), 0.6,
		"a plain full lean is a partial fold", 0.02)
	for i: int in 20:
		wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	check_approx(float(wings.get("_fold")), 0.0, "the released lean unfolds the wing", 0.02)
	check_approx(float(wings.get("_fold_side")), 0.0, "the released lean clears the side")


## A standing kiss completes the fold on its latched side even without a live side lean.
func _check_kiss_fold() -> void:
	var kiss := FakeKiss.new()
	kiss.amount_value = 1.0
	kiss.side_value = -1.0
	var wings := _wings(kiss)
	wings.reset()
	for i: int in 10:
		wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	check(float(wings.get("_fold_side")) > 0.0, "a left kiss folds her left wing")
	check_approx(float(wings.get("_fold")), 1.0, "the kiss completes the fold", 0.02)
	check(float(wings.get("_folded_side")) > 0.0, "the full tuck shows her folded mesh")
	check(not _wing_open_l.visible and _wing_fold_l.visible,
		"the folded side hides its open mesh")
	check(_wing_open_r.visible and not _wing_fold_r.visible,
		"the far side keeps its open mesh")
	kiss.amount_value = 0.0
	for i: int in 20:
		wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	check_approx(float(wings.get("_fold")), 0.0, "the ended kiss unfolds the wing", 0.02)
	check_approx(float(wings.get("_fold_side")), 0.0, "the ended kiss clears the side")
	check(float(wings.get("_folded_side")) == 0.0 and _wing_open_l.visible
		and not _wing_fold_l.visible, "the open mesh returns when the tuck ends")


## Flipping the lean mid-fold opens the wing before the other side takes it, so it never crosses
## through her body.
func _check_fold_latch() -> void:
	var wings := _wings()
	wings.reset()
	for i: int in 5:
		wings.tick(0.1, "standing", 0.0, 0.0, 0.8)
	var held := float(wings.get("_fold"))
	check(held > 0.0 and float(wings.get("_fold_side")) < 0.0, "the lean starts a fold")
	wings.tick(0.1, "standing", 0.0, 0.0, -0.8)
	check(float(wings.get("_fold")) < held, "an opposite lean opens the wing first")
	check(float(wings.get("_fold_side")) < 0.0, "the old side holds while it opens")
	for i: int in 6:
		wings.tick(0.1, "standing", 0.0, 0.0, -0.8)
	check(float(wings.get("_fold_side")) > 0.0,
		"the opposite lean folds the other wing after it opens")


## The modifier tucks only the selected side's bones to the authored rows.
func _check_fold_pose() -> void:
	var pose := WING_POSE.new()
	_sk.add_child(pose)
	var rows := WING_TUCK.new()
	rows.names = PackedStringArray(["pony_WingBase_L", "pony_WingBase_R"])
	rows.rotations.append(Quaternion(0.0, 0.3826834, 0.0, 0.9238795))
	rows.rotations.append(Quaternion(0.0, 0.3826834, 0.0, 0.9238795))
	pose.setup(_sk, 10.0, rows)
	pose.amount = 0.0
	pose.fold = 1.0
	pose.fold_side = 1.0
	var left := _sk.find_bone("pony_WingBase_L")
	var right := _sk.find_bone("pony_WingBase_R")
	var tuck := Quaternion(0.0, 0.3826834, 0.0, 0.9238795)
	pose._apply(_sk)
	check(_sk.get_bone_pose_rotation(left).is_equal_approx(tuck),
		"the selected wing reaches the authored tuck")
	check(_sk.get_bone_pose_rotation(right).is_equal_approx(Quaternion.IDENTITY),
		"the far wing keeps the held pose")
	pose.fold_side = -1.0
	pose._apply(_sk)
	check(_sk.get_bone_pose_rotation(right).is_equal_approx(tuck),
		"the other side tucks when selected")
	check(_sk.get_bone_pose_rotation(left).is_equal_approx(tuck),
		"an already tucked side is not unfolded by the other")


## The afterglow fold drives the wing node's tuck blend and parks its own process for the return.
func _check_afterglow_fold() -> void:
	var wings := _wings()
	wings.reset()
	wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	_wing_node.tuck = 0.2
	_wing_node.half = 0.8
	wings.begin_afterglow()
	check(bool(wings.get("_wing_returning")), "the afterglow starts the return fold")
	check(_wing_node.releases.has("unfplap"), "the fold releases the act's hold first")
	check(not _wing_node.is_processing(), "the fold parks the game wing process")
	wings.afterglow_tick(3.0)
	check(_wing_node.tuck > 0.2 and _wing_node.half < 0.8, "the fold advances the tuck blend")
	wings.afterglow_tick(3.0)
	check_approx(_wing_node.tuck, 1.0, "the fold ends fully tucked")
	check_approx(_wing_node.half, 0.0, "the fold ends with no half-open blend")
	check(_wing_node.is_processing(), "the wing node's own process finalizes the fold")


## A resume resets the wings and the Afterglow then begins the fold without a prior tick.
func _check_afterglow_rearm() -> void:
	var wings := _wings()
	wings.reset()
	wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	wings.reset()
	wings.begin_afterglow()
	check(bool(wings.get("_wing_returning")), "the afterglow re-arms after a reset")


## A standing Chrysalis body takes the own-mesh flutter; a bed body keeps the stock game hold.
func _check_chrysalis() -> void:
	var wings := WINGS.new(BODY.new(_chrysalis_pony, "chrysalis", null), Callable(self, "_clock"))
	wings.reset()
	wings.tick(0.1, "standing", 0.0, 0.0, 0.0)
	check(not _chrysalis_wing.visible, "the standing tick animates her own wing mesh")
	check(_chrysalis_wing_node.holds.is_empty(),
		"the standing tick does not take the game wing hold")
	wings.release()
	check(_chrysalis_wing.visible, "the release restores her own wing mesh")
	wings.reset()
	wings.tick(0.1, "bed", 0.0, 0.0, 0.0)
	check(_chrysalis_wing.visible, "a bed tick leaves her own wings folded")
	check(_chrysalis_wing_node.holds.has("unfplap"), "the bed tick keeps the stock game hold")
	wings.release()


## A module with no body and no clock is inert, and an idle wing return tick does nothing.
func _check_inert() -> void:
	var bare := WINGS.new()
	bare.reset()
	bare.tick(0.1, "bed", 0.0, 0.0, 0.0)
	bare.afterglow_tick(0.1)
	bare.on_thrust(1.0)
	bare.release()
	check(not bool(bare.get("_winged")), "an unbound wing part has no wings")
	var wings := _wings()
	wings.reset()
	wings.afterglow_tick(0.1)
	check(not bool(wings.get("_wing_returning")), "an idle wing return does not start")
