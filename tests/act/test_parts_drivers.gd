extends "res://mods/unfplap/tests/support/suite.gd"
## The act parts that drive the pair: the rest defaults, the stroke depth, the standing hands'
## player-driver hold path and the standing part's wrapper and anatomy alignment.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts_drivers.gd

const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const HANDS_SUPPORT := preload("res://mods/unfplap/tests/support/fakes/fake_hands_frame.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const INPUT := preload("res://mods/unfplap/act/input.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const STANDING := preload("res://mods/unfplap/poses/standing_anon.gd")
const ANON_THRUST := preload("res://mods/unfplap/poses/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/poses/anon_hip_thrust.gd")
const PLACEMENT := preload("res://mods/unfplap/poses/placement.gd")
const ANON_NODE := preload("res://mods/unfplap/anatomy/anon/node.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_parts_fixture.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY := "test_mare"

const FakeRig := FIXTURE.FakeRig


## The player's desktop pose driver, as the hands reach it: the act's player handle answers this
## node and the hands part writes each hold through it.
class Driver extends Node:
	var holds: Array[String] = []
	var kinds: Array[String] = []
	var released: Array[String] = []
	var torso := 0
	var busy := false
	var arms_free := false

	func apply_torso_pose(_hip: Node3D, _facing: Basis) -> void:
		torso += 1

	func is_busy() -> bool:
		return busy

	func free_stride_arms() -> bool:
		return arms_free

	func set_hold_target(side: String, _frame: Transform3D, kind := "hold") -> void:
		holds.append(side)
		kinds.append(kind)

	func clear_hold_target(side: String) -> void:
		released.append(side)

	func hand_frame(_side: String) -> Transform3D:
		return Transform3D.IDENTITY


## Anon's body under the player rig: it carries the live desktop driver.
class FakeAnon extends Node3D:
	var desktop_pose_driver: Node = null


## The standing part with its two wrapper answers counted, so the wrapper's wiring is observable.
class ProbeStanding extends STANDING:
	var thrusts := 0
	var leans := 0

	func apply_anon_thrust(_hip: Node3D, _facing: Basis) -> void:
		thrusts += 1

	func apply_anon_lean(_hip: Node3D, _facing: Basis) -> void:
		leans += 1


## Her anatomy part as the stroke scale reads it: the visible shaft length in metres.
class FakeAnonPart extends ANON_NODE:
	var length := 0.2

	func _init() -> void:
		super(null)

	func shaft_length_m() -> float:
		return length


## The anatomy stage as the input part reads it: the Anon handle and nothing else.
class FakeStage extends STAGE:
	var part: ANON_NODE = null

	func anon() -> ANON_NODE:
		return part


## The player's anatomy node as the standing controller reads it: whether it shows, the wanted
## pelvis offset, and the offset it records as applied.
class FakeAnonHandle extends ANON_NODE:
	var shown := true
	var wanted := Vector3.ZERO
	var noted := Vector3.INF

	func _init() -> void:
		super(null)

	func showing() -> bool:
		return shown

	func hip_offset() -> Vector3:
		return wanted

	func note_hip_offset(offset: Vector3) -> void:
		noted = offset


## The placement's stance trim as the standing controller calls it: one known delta per trim and
## the three operations counted, so the wiring is all this fake has to show.
class FakePlacement extends PLACEMENT:
	var delta := 0.0
	var trims := 0
	var relaxes := 0
	var resets := 0
	var last_wanted := 0.0
	var last_dt := 0.0

	func trim_stand_eye(wanted_y: float, dt: float) -> float:
		trims += 1
		last_wanted = wanted_y
		last_dt = dt
		return delta

	func relax_stand_eye(_dt: float) -> void:
		relaxes += 1

	func reset_stand_eye() -> void:
		resets += 1


func run() -> void:
	_check_part_defaults()
	_check_penetration()
	_check_hand_driver()
	await _check_standing_driver()
	_check_standing_alignment()
	if failures == 0:
		print("ACT_PARTS_DRIVERS_PASS")
	finish()


## The stroke path with one pose family and the standing act's mouse strokes: the input part's
## depth tracker, its read into readiness and the meter's own readout.
func _stroke_run(family: String) -> Dictionary:
	var camera := CAMERA.new()
	var metrics := Types.ActMetrics.new()
	var part := FakeAnonPart.new()
	var stage := FakeStage.new()
	stage.part = part
	var view: RefCounted = POSE_VIEW.new()
	view.family = family
	var input: RefCounted = INPUT.new()
	input.bind(view, camera, stage)
	input.set_phase("Progress")
	var readiness := READINESS.new()
	readiness.start(PONY, metrics)
	readiness.activate()
	for _i in 40:
		input.call("_mouse_thrust", -12.0)
		readiness.thrust(input.take_stroke())
		readiness.tick(0.05, part.shaft_length_m(), family, false)
	var out := {
		"depth": readiness.depth(),
		"penetration": readiness.penetration_m(),
		"reach": readiness.reach_m(),
	}
	part.free()
	return out


## The parts a suite builds from nothing start on their rest values: the meter's opening mood, the
## empty cue and no climax, and a kiss that has not started.
func _check_part_defaults() -> void:
	var readiness := READINESS.new()
	check(readiness.mood() == "warming" and readiness.cue_text() == "",
		"the meter starts warming with no cue")
	check(readiness.climaxes() == 0, "climaxes start at zero")
	check(is_zero_approx(readiness.depth()), "the depth starts at zero")
	var kiss: RefCounted = KISS.new(null, "", null, null, null)
	check(is_zero_approx(kiss.amount()) and not kiss.active() and is_zero_approx(kiss.side()),
		"the kiss reads start clear")


## The bed stroke lands the standing act's depth: the depth scale and the meter's read are the same
## in both families, so a bed act fed the same strokes reaches a non-zero penetration.
func _check_penetration() -> void:
	var standing := _stroke_run("standing")
	var bed := _stroke_run("bed")
	check(float(standing["penetration"]) > 0.0,
		"the standing stroke reaches a non-zero penetration: %.3f" % standing["penetration"])
	check(float(bed["penetration"]) > 0.0,
		"a bed stroke reaches a non-zero penetration: %.3f" % bed["penetration"])
	check(near(float(bed["penetration"]), float(standing["penetration"])),
		"the bed stroke carries the standing act's depth: %.3f vs %.3f" % [
			bed["penetration"], standing["penetration"]])
	check(float(bed["depth"]) > 0.0, "the bed meter climbs: %.3f" % bed["depth"])
	check(near(float(bed["reach"]), 0.2 - C.pelvis_gap_m),
		"the bed reach is the real shaft behind the pelvis gap: %.3f" % bed["reach"])


## The standing hands read the player's live pose driver, so a hold and its release land on it
## rather than nowhere. A target that did not move visibly is not written again, so the palm does
## not shimmer on the fit's own triangle toggles.
func _check_hand_driver() -> void:
	var rig := Node3D.new()
	var avatar := FakeAnon.new()
	avatar.name = "AnonBody"
	rig.add_child(avatar)
	root.add_child(rig)
	var driver := Driver.new()
	avatar.add_child(driver)
	avatar.desktop_pose_driver = driver
	var player := PLAYER_BODY.new(rig, avatar)
	var hands := HANDS.new(null, player, null, {})
	HANDS_SUPPORT.bind(hands)
	hands.tick(0.0, false)
	check(hands.can_hold(), "the hands can hold through the player's live pose driver")
	check(hands.hand_frame(MODEL.Side.LEFT).is_finite(),
		"the hands read a hand frame through the player's driver")
	var frame := Transform3D(Basis.IDENTITY, Vector3(0.1, 0.2, 0.3))
	hands.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds, ["left"], "a standing hand hold reaches the pose driver")
	check_eq(driver.kinds, ["rub"], "the caress hold is the rub the driver expects")
	hands.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds.size(), 1, "a target that did not move is not written again")
	var nudged := frame
	nudged.origin += Vector3(0.0, 0.0001, 0.0)
	hands.hold(MODEL.Side.LEFT, nudged)
	check_eq(driver.holds.size(), 1, "a sub-millimetre move stays on the same hold")
	var moved := frame
	moved.origin += Vector3(0.02, 0.0, 0.0)
	hands.hold(MODEL.Side.LEFT, moved)
	check_eq(driver.holds.size(), 2, "a visible move writes the palm target again")
	hands.release_hold(MODEL.Side.LEFT)
	check_eq(driver.released, ["left"], "a released hold clears the same hand")
	hands.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds.size(), 3, "a released hold is written again rather than latched")
	avatar.desktop_pose_driver = null
	hands.tick(0.0, false)
	hands.hold(MODEL.Side.RIGHT, frame)
	check_eq(driver.holds.size(), 3, "an unbound pose driver takes no hold")
	check(not hands.can_hold(), "an unbound pose driver leaves the hands no hold target")
	hands.exit()
	root.remove_child(rig)
	rig.free()


func _check_standing_driver() -> void:
	var world := Node.new()
	var rig := FakeRig.new()
	var avatar := FakeAnon.new()
	avatar.name = "AnonBody"
	rig.add_child(avatar)
	root.add_child(world)
	root.add_child(rig)
	WORLD.bind_world(world)
	WORLD.bind_player(rig)
	var original := Driver.new()
	avatar.add_child(original)
	avatar.desktop_pose_driver = original
	var camera := CAMERA.new()
	var view := POSE_VIEW.new()
	view.family = "standing"
	var player := PLAYER_BODY.new(rig, avatar)
	var bindings := BINDINGS.new()
	bindings.pose_view = view
	bindings.camera = camera
	bindings.player = player
	var part := ProbeStanding.new(bindings)
	part.install()
	var wrapper := player.pose_driver()
	check(wrapper is ANON_THRUST, "the standing part installs its pose wrapper")
	check(wrapper != null and wrapper.get("session") == part,
		"the wrapper answers the standing part")
	var hip := Node3D.new()
	rig.add_child(hip)
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(part.thrusts, 1, "the wrapper runs the act's hip thrust")
	check_eq(part.leans, 1, "the wrapper runs the act's lean")
	check(wrapper.player == player, "the wrapper carries the act's player handle")
	check_eq(original.torso, 1, "the wrapper writes his torso pose through the player's driver")
	original.busy = true
	original.arms_free = true
	check(wrapper.is_busy(), "the wrapper forwards the game's busy read")
	check(wrapper.free_stride_arms(), "the wrapper forwards the game's stride-arm read")
	original.busy = false
	original.arms_free = false
	check(not wrapper.is_busy() and not wrapper.free_stride_arms(),
		"the wrapper's stride gates follow the original both ways")
	original.busy = false
	wrapper.player = null
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(original.torso, 1, "a wrapper without a player handle writes nothing")
	wrapper.player = player
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(original.torso, 2, "the wrapper's player handle is the one it writes through")
	part.remove()
	check(player.pose_driver() == original, "the part gives the player's driver back")
	# The wrapper is queue-freed by the part; the frame lets its deletion land before the rig goes.
	await process_frame
	WORLD.unbind()
	root.remove_child(rig)
	rig.free()
	root.remove_child(world)
	world.free()


## The standing part's anatomy branch asks the placement to carry the downward alignment on the
## stance and takes exactly that drop off the bone, then records the offset the bone really
## carries. An upward ask keeps the whole bone offset, a hidden part relaxes the stance, and a new
## phase or the part's removal puts the placed line back.
func _check_standing_alignment() -> void:
	var view := POSE_VIEW.new()
	view.family = "standing"
	var placement := FakePlacement.new()
	var handle := FakeAnonHandle.new()
	var stage := FakeStage.new()
	stage.part = handle
	var bindings := BINDINGS.new()
	bindings.pose_view = view
	bindings.physics_delta = 0.05
	bindings.placement = placement
	bindings.anatomy_stage = stage
	var part := STANDING.new(bindings)
	var hip := HIP_THRUST.new()
	part.set("_hip_thrust", hip)
	handle.wanted = Vector3(0.01, -0.03, 0.0)
	placement.delta = -0.012
	part.apply_anon_thrust(null, Basis.IDENTITY)
	check_eq(placement.trims, 1, "the anatomy branch asks the placement for the stance trim")
	check_approx(placement.last_wanted, -0.03, "the trim is asked with the wanted vertical")
	check_approx(placement.last_dt, 0.05, "the trim gets the act's physics step")
	check(hip.offset_world.is_equal_approx(Vector3(0.01, -0.018, 0.0)),
		"the applied stance drop comes off the bone offset")
	handle.wanted = Vector3(0.0, 0.02, 0.0)
	placement.delta = 0.0
	part.apply_anon_thrust(null, Basis.IDENTITY)
	check_approx(hip.offset_world.y, 0.02, "an upward ask keeps the full bone offset")
	handle.shown = false
	part.apply_anon_thrust(null, Basis.IDENTITY)
	check_eq(placement.relaxes, 1, "a hidden part relaxes the stance")
	check(hip.offset_world.is_equal_approx(Vector3.FORWARD * STANDING.hip_offset(0.0, 1.0,
		STANDING.THRUST_TRAVEL)), "a hidden part keeps the nominal forward stroke")
	part.reset_phase()
	check_eq(placement.resets, 1, "a fresh phase puts the placed line back")
	part.set("_hip_thrust", null)
	hip.free()
	handle.free()
	part.remove()
	check_eq(placement.resets, 2, "removing the part puts the placed line back")
