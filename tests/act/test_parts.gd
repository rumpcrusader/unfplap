extends "res://mods/unfplap/tests/support/suite.gd"
## The act's own parts without a pose or a scene: the input verbs, the consent stop, the standing
## alignment's stance split and the one summary grade.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts.gd

const INPUT := preload("res://mods/unfplap/act/input.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const KISS := preload("res://mods/unfplap/act/kiss.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const SUMMARY := preload("res://mods/unfplap/act/summary/part.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const REACTIONS := preload("res://mods/unfplap/act/reactions/reactions.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CONTROLLER := preload("res://mods/unfplap/act/hands/controller.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const STANDING := preload("res://mods/unfplap/act/pose/standing_anon.gd")
const ANON_THRUST := preload("res://mods/unfplap/act/pose/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/act/pose/anon_hip_thrust.gd")
const PLACEMENT := preload("res://mods/unfplap/act/pose/placement.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY := "test_mare"

## The driver the facts callable answers in the hands case.
var _driver_node: Node = null


## The player's desktop pose driver, as the hands reach it: the act's facts callable answers this
## node and the controller writes each hold through it.
class Driver extends Node:
	var holds: Array[String] = []
	var released: Array[String] = []

	func set_hold_target(side: String, _frame: Transform3D, _kind := "hold") -> void:
		holds.append(side)

	func clear_hold_target(side: String) -> void:
		released.append(side)

	func hand_frame(_side: String) -> Transform3D:
		return Transform3D.IDENTITY


## Anon's rig as the act's Q writer, controls hold and the scene lease see it: a seat, the game's
## private hold and the flag its inventory, fly and jump gates read.
class FakeRig extends Node3D:
	var seat: Node = null
	var _q_held := false
	var controls_locked := false


## Anon's body under the player rig: it carries the live desktop driver.
class FakeAnon extends Node3D:
	var desktop_pose_driver: Node = null


## The world as the stock kiss reaches it: the game's own kisser, scripted.
class FakeKissWorld extends Node:
	var kisser: Node = null


## The game's kisser, which records whether his controls were free for its one call and refuses.
class FakeKisser extends Node:
	var rig: Node3D = null
	var calls := 0
	var saw_locked: Variant = null

	func begin_from_pony(_pony: Node) -> bool:
		calls += 1
		saw_locked = rig.get("controls_locked")
		return false


## The stock kiss's state node on her body: the game writes it only through its own side.
class FakeAffection extends Node:
	var kind := ""


## The standing part with its two wrapper answers counted, so the wrapper's wiring is observable.
class ProbeStanding extends STANDING:
	var thrusts := 0
	var leans := 0

	func apply_anon_thrust(_hip: Node3D, _facing: Basis) -> void:
		thrusts += 1

	func apply_anon_lean(_hip: Node3D, _facing: Basis) -> void:
		leans += 1


## The meter reads the consent part asks, scripted.
class StubReadiness extends READINESS:
	var stopped_now := false
	var warning := 0
	var distress_now := 0.0
	var cues: Array[String] = []
	var touches: Array[String] = []

	func _init() -> void:
		pass

	func stopped() -> bool:
		return stopped_now

	func tolerance_warning() -> int:
		return warning

	func distress() -> float:
		return distress_now

	func cue(text: String, _seconds: float) -> void:
		cues.append(text)

	func touch(kind: String) -> void:
		touches.append(kind)

	func last_dislike() -> String:
		return "ear"


## The reactions part the progress input calls, counted rather than jiggling a scene.
class StubReactions extends REACTIONS:
	var smacks := 0

	func _init() -> void:
		pass

	func smack(_strength: float) -> void:
		smacks += 1


## The hands part the progress input calls: the smack verb counted, with no controller behind it.
class StubHands extends HANDS:
	var smacks := 0

	func _init() -> void:
		pass

	func smack() -> void:
		smacks += 1


## One input part per case; the part is plain session state and frees with its local.
func _new_input() -> RefCounted:
	var input: RefCounted = INPUT.new()
	input.bind()
	return input


## Her anatomy part as the stroke scale reads it: the visible shaft length in metres.
class FakeAnonPart extends CORE.AnonBody:
	var length := 0.2

	func _init() -> void:
		super(null)

	func shaft_length_m() -> float:
		return length


## The anatomy stage as the input part reads it: the Anon handle and nothing else.
class FakeStage extends STAGE:
	var part: CORE.AnonBody = null

	func anon() -> CORE.AnonBody:
		return part


## The player's anatomy handle as the standing controller reads it: whether it shows, the wanted
## pelvis offset, and the offset it records as applied.
class FakeAnonHandle extends CORE.AnonBody:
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


## The stroke path with one pose family and the standing act's mouse strokes: the input part's
## depth tracker, its read into readiness and the meter's own readout.
func _stroke_run(family: String) -> Dictionary:
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.metrics = Types.ActMetrics.new()
	var part := FakeAnonPart.new()
	var stage := FakeStage.new()
	stage.part = part
	ctx.anatomy_stage = stage
	var view: RefCounted = POSE_VIEW.new()
	view.family = family
	var input: RefCounted = INPUT.new()
	input.bind(view, ctx)
	input.set_phase("Progress")
	var readiness := READINESS.new(func() -> float: return part.shaft_length_m(),
		func() -> String: return family, Callable())
	readiness.start(PONY, ctx.metrics)
	readiness.activate()
	for _i in 40:
		input.call("_mouse_thrust", -12.0)
		readiness.thrust(input.take_stroke())
		readiness.tick(0.05)
	return {
		"depth": readiness.depth(),
		"penetration": readiness.penetration_m(),
		"reach": readiness.reach_m(),
		"shaft": readiness.shaft_m(),
	}


func run() -> void:
	_check_part_defaults()
	_check_penetration()
	_check_input_verbs()
	_check_seated_q()
	_check_player_lock()
	_check_hold_verbs()
	_check_auto_stroke()
	_check_hand_driver()
	await _check_standing_driver()
	_check_standing_alignment()
	_check_progress_smack()
	_check_consent_gate()
	_check_consent_stop()
	_check_consent_actions()
	_check_summary_skips()
	_check_summary_stop()
	_check_summary_early()
	_check_summary_great()
	_check_summary_bad()
	if failures == 0:
		print("ACT_PARTS_PASS")
	finish()


func _key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event


## G/RMB are the smack, V/N the anatomy commands, and none of them queue in the afterglow.
func _check_input_verbs() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	check(input.event(_key(KEY_G)), "a running act consumes the smack key")
	check(input.take_smack(), "the smack key queues one smack")
	check(not input.take_smack(), "a queued smack is read once")
	check(input.event(_key(KEY_V)), "the hole command key is the act's")
	check_eq(input.take_command(), ACT_COMMANDS.HOLE, "V asks for the hole command")
	check_empty(input.take_command(), "a command is read once")
	check(input.event(_key(KEY_N)), "the oral command key is the act's")
	check_eq(input.take_command(), ACT_COMMANDS.ORAL, "N asks for the oral command")
	input.set_phase("Afterglow")
	check(input.event(_key(KEY_G)), "the afterglow still consumes the smack key")
	check(not input.take_smack(), "the afterglow queues no smack")


## The seated Q hold is the input part's every-frame write, while the scene lease leaves it alone;
## the hand's command queue reads once. None of these needs a scene beyond a rig and a seat.
func _check_seated_q() -> void:
	var world := Node.new()
	var rig := FakeRig.new()
	var seat := Node.new()
	root.add_child(world)
	root.add_child(rig)
	rig.add_child(seat)
	rig.seat = seat
	WORLD.bind_world(world)
	WORLD.bind_player(rig)
	var input := _new_input()
	input.set_phase("Progress")
	input.poll(0.01)
	check(rig._q_held, "a seated poll writes the Q hold")
	rig._q_held = false
	input.poll(0.01)
	check(rig._q_held, "every seated poll writes the Q hold again")
	rig.seat = null
	rig._q_held = false
	input.poll(0.01)
	check(not rig._q_held, "a standing poll leaves the Q hold alone")

	var pony := Node3D.new()
	root.add_child(pony)
	var hold: RefCounted = HOLD.new(pony)
	rig.seat = seat
	rig._q_held = false
	rig.remove_meta("kiss_hold")
	hold.lock_player()
	check(not rig._q_held, "the scene lock does not write the Q hold")
	check(rig.has_meta("kiss_hold"), "the scene lock holds the player with the game's meta")
	hold.unlock_player()
	check(not rig.has_meta("kiss_hold"), "the scene unlock gives the meta back")

	var hand := _new_input()
	check(hand.request_command(ACT_COMMANDS.HOLE), "the hand queues the hole command")
	check_eq(hand.take_command(), ACT_COMMANDS.HOLE, "the queued command is read once")
	check_empty(hand.take_command(), "a command is not read twice")
	check(not hand.request_command(""), "an empty command is refused")

	WORLD.unbind()
	root.remove_child(rig)
	rig.free()
	root.remove_child(world)
	world.free()
	root.remove_child(pony)
	pony.free()


## The scene lease owns the game's controls hold: it saves what the game had and gives exactly that
## value back, so a game hold that was already on stays on. The stock kiss borrows one unlocked call.
func _check_player_lock() -> void:
	var world := FakeKissWorld.new()
	var rig := FakeRig.new()
	root.add_child(world)
	root.add_child(rig)
	WORLD.bind_world(world)
	WORLD.bind_player(rig)
	var pony := Node3D.new()
	root.add_child(pony)
	var hold: HOLD = HOLD.new(pony)
	hold.lock_player()
	check(rig.controls_locked, "the scene lock holds his controls")
	hold.unlock_player()
	check(not rig.controls_locked, "the scene unlock releases an unheld control")
	rig.controls_locked = true
	hold.lock_player()
	check(rig.controls_locked, "a lock keeps a game hold that was already on")
	hold.unlock_player()
	check(rig.controls_locked, "the unlock leaves a game hold that was already on")
	rig.controls_locked = false
	hold.lock_player()
	hold.lock_player()
	hold.unlock_player()
	check(not rig.controls_locked, "a repeated lock restores the one saved value")
	hold.unlock_player()
	check(not rig.controls_locked, "a repeated unlock writes nothing")

	var body := Node3D.new()
	var affection := FakeAffection.new()
	affection.name = "Affection"
	body.add_child(affection)
	root.add_child(body)
	var kisser := FakeKisser.new()
	kisser.rig = rig
	root.add_child(kisser)
	world.kisser = kisser
	hold.lock_player()
	var kiss: RefCounted = KISS.new(body, PONY, null, hold)
	check(not kiss.start(1.0), "a refused stock kiss reports it did not start")
	check_eq(kisser.calls, 1, "the stock kiss is asked once")
	check(kisser.saw_locked == false, "the stock kiss's one call sees his controls free")
	check(rig.controls_locked, "the stock kiss gives the act's hold back")
	hold.unlock_player()

	WORLD.unbind()
	for node: Node in [kisser, body, pony, rig, world]:
		root.remove_child(node)
		node.free()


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
	check(near(float(bed["shaft"]), 0.2), "the bed shaft is the part's own length")


## The parts a suite builds from nothing start on their rest values: the meter's opening mood, the
## empty cue and no climax, and a kiss that has not started.
func _check_part_defaults() -> void:
	var readiness := READINESS.new()
	check(readiness.mood() == "warming" and readiness.cue_text() == "",
		"the meter starts warming with no cue")
	check(readiness.climaxes() == 0, "climaxes start at zero")
	check(is_zero_approx(readiness.depth()), "the depth starts at zero")
	var kiss: RefCounted = KISS.new(null, "", null, null)
	check(is_zero_approx(kiss.amount()) and not kiss.active() and is_zero_approx(kiss.side()),
		"the kiss reads start clear")


## The act-key hold: cancelling an entrance, ending a finished act, and releasing the latch.
func _check_hold_verbs() -> void:
	var input := _new_input()
	input.set_phase("Start")
	input.set_climaxes(0)
	input.poll(0.01)
	input.set_vr_hold(true)
	input.poll(0.4)
	check(input.cancel(), "holding the act key in the entrance cancels the act")
	check(not input.end_hold(), "a cancel is not an end")
	input.set_vr_hold(false)
	input.poll(0.01)
	input.set_phase("Progress")
	input.set_climaxes(1)
	input.set_vr_hold(true)
	input.poll(0.4)
	check(input.end_hold(), "holding the act key after a climax ends the act")
	check(not input.cancel(), "an end is not a cancel")
	input.poll(0.4)
	check(not input.end_hold(), "a held key fires once")


## Auto thrust scores its movement through the same stroke reader the mouse uses.
func _check_auto_stroke() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	input.toggle_auto()
	check(input.auto_readout().on, "auto thrust is on after the toggle")
	var moved := 0.0
	for _i in 120:
		input.poll(0.05)
		moved += absf(input.take_stroke())
	check(moved > 0.0, "auto thrust produces stroke movement")
	var pace: float = input.auto_readout().pace
	input.auto_wheel(1)
	check(input.auto_readout().pace > pace, "a wheel notch speeds the auto pace")
	input.toggle_auto()
	check(not input.auto_readout().on, "the toggle turns auto thrust off")


## The standing hands read the act's pose driver through the facts, so a hold and its release land
## on the player's live driver rather than nowhere. A target that did not move visibly is not
## written again, so the palm does not shimmer on the fit's own triangle toggles.
func _check_hand_driver() -> void:
	var driver := Driver.new()
	root.add_child(driver)
	_driver_node = driver
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	var view := POSE_VIEW.new()
	view.family = "standing"
	ctx.pose_view = view
	ctx.host.desktop_pose_driver = Callable(self, "_pose_driver")
	var controller := CONTROLLER.new(ctx)
	var frame := Transform3D(Basis.IDENTITY, Vector3(0.1, 0.2, 0.3))
	controller.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds, ["left"], "a standing hand hold reaches the pose driver")
	controller.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds.size(), 1, "a target that did not move is not written again")
	var nudged := frame
	nudged.origin += Vector3(0.0, 0.0001, 0.0)
	controller.hold(MODEL.Side.LEFT, nudged)
	check_eq(driver.holds.size(), 1, "a sub-millimetre move stays on the same hold")
	var moved := frame
	moved.origin += Vector3(0.02, 0.0, 0.0)
	controller.hold(MODEL.Side.LEFT, moved)
	check_eq(driver.holds.size(), 2, "a visible move writes the palm target again")
	controller.release_hold(MODEL.Side.LEFT)
	check_eq(driver.released, ["left"], "a released hold clears the same hand")
	controller.hold(MODEL.Side.LEFT, frame)
	check_eq(driver.holds.size(), 3, "a released hold is written again rather than latched")
	check(controller.driver() == driver, "the hands read the driver the facts answer")
	ctx.host.desktop_pose_driver = Callable()
	controller.hold(MODEL.Side.RIGHT, frame)
	check_eq(driver.holds.size(), 3, "an unbound pose driver takes no hold")
	controller._release()
	_driver_node = null
	root.remove_child(driver)
	driver.free()


func _pose_driver() -> Node:
	return _driver_node


## One smack take scores the meter, fires the reaction and presents the hand swing; a take with
## nothing queued presents nothing.
func _check_progress_smack() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	var hands := StubHands.new()
	var readiness := StubReadiness.new()
	var reactions := StubReactions.new()
	var ctx := T.Context.new()
	ctx.input = input
	ctx.hands = hands
	ctx.readiness = readiness
	ctx.reactions = reactions
	var progress := PROGRESS.new()
	# The state reads its own meter field, which `enter` fills from the context.
	progress.set("_readiness", readiness)
	check(input.event(_key(KEY_G)), "a running act consumes the smack key")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a consumed smack presents the hand swing")
	check_eq(readiness.touches, ["smack"], "a consumed smack still touches the meter")
	check_eq(reactions.smacks, 1, "a consumed smack still fires the reaction")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a smack is presented once per take")
	check_eq(readiness.touches.size(), 1, "a spent smack touches the meter once")


## The standing part installs its wrapper on the player's live driver, the wrapper answers the part
## itself, and the part gives the original driver back.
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
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	var view := POSE_VIEW.new()
	view.family = "standing"
	ctx.pose_view = view
	var part := ProbeStanding.new(ctx)
	part.install()
	var wrapper := WORLD.anon().pose_driver()
	check(wrapper is ANON_THRUST, "the standing part installs its pose wrapper")
	check(wrapper != null and wrapper.get("session") == part,
		"the wrapper answers the standing part")
	var hip := Node3D.new()
	rig.add_child(hip)
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(part.thrusts, 1, "the wrapper runs the act's hip thrust")
	check_eq(part.leans, 1, "the wrapper runs the act's lean")
	part.remove()
	check(WORLD.anon().pose_driver() == original, "the part gives the player's driver back")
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
	var ctx: T.Context = T.Context.new()
	var view := POSE_VIEW.new()
	view.family = "standing"
	ctx.pose_view = view
	ctx.physics_delta = 0.05
	var placement := FakePlacement.new()
	ctx.placement = placement
	var handle := FakeAnonHandle.new()
	var stage := FakeStage.new()
	stage.part = handle
	ctx.anatomy_stage = stage
	var part := STANDING.new(ctx)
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
	check_eq(handle.noted, hip.offset_world, "the part records the offset the bone carries")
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
	part.remove()
	check_eq(placement.resets, 2, "removing the part puts the placed line back")


## A part that is not live answers nothing and opens no stop.
func _check_consent_gate() -> void:
	var consent := CONSENT.new(null, null, PONY, "event", null, null, null)
	check_eq(consent.tick(0.1), CONSENT.NONE, "an ended consent part ticks nothing")
	check_null(consent.begin_stop("smack"), "an ended consent part opens no stop")
	check(not consent.force("stop"), "an ended consent part schedules nothing")


## A warning presents once, a stop waits for the next frame and a stop is its own fact.
func _check_consent_stop() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(pony, null, PONY, "event", null, null, null)
	var readiness := StubReadiness.new()
	readiness.warning = 1
	readiness.distress_now = 5.0
	consent.bind_readiness(readiness)
	consent.start("normal", true)
	check_eq(consent.tick(0.1), CONSENT.WARN, "a rising meter warning presents")
	check_eq(readiness.cues.size(), 1, "the warning writes her one cue")
	check_eq(consent.tick(0.1), CONSENT.NONE, "the same warning does not present twice")
	consent.reset()
	consent.on_tolerance(0, true, 0.0, "smack")
	check_eq(consent.tick(0.1), CONSENT.STOP, "a meter stop is applied on the next frame")
	check_eq(consent.stop_kind, "smack", "the stop keeps the meter's reason")
	consent.reset()
	readiness.stopped_now = true
	check_eq(consent.tick(0.1), CONSENT.STOP, "a stopped meter is a stop")
	check_eq(consent.stop_kind, "readiness", "the stop names the meter")
	readiness.stopped_now = false
	consent.reset()
	var stop := consent.begin_stop("debug", 7.0)
	check_not_null(stop, "a live part opens one stop")
	check_eq(consent.stop_kind, "debug", "the manual stop keeps its reason")
	check(consent.stopped_by_her, "she is marked stopped")
	check_approx(stop.distress, 7.0, "the stop keeps the caller's distress")
	check_eq(stop.tolerance, "normal", "the stop keeps her tolerance")
	check_null(consent.begin_stop("again"), "a second stop is refused")
	consent.end_act()
	check_eq(consent.tick(0.1), CONSENT.NONE, "an ended part ticks nothing")
	pony.free()


## The debug panel's forced warning and stop land on the next tick, once.
func _check_consent_actions() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(pony, null, PONY, "event", null, null, null)
	consent.start("normal", true)
	check(consent.force("warning"), "the debug warning is queued")
	check_eq(consent.tick(0.1), CONSENT.WARN, "the debug warning presents")
	check(consent.force("stop"), "the debug stop is queued")
	check_eq(consent.tick(0.1), CONSENT.STOP, "the debug stop applies")
	check_eq(consent.stop_kind, "debug", "the debug stop names itself")
	var stored: Dictionary = C.char(PONY).consent
	for action: String in ["public", "anal", "oral"]:
		check_eq(consent.allowed(action), bool(stored.get(action, false)),
			"the part answers her stored %s consent" % action)
	check(not consent.allowed("no_such_action"), "an unknown action is never consented")
	var empty := CONSENT.new(pony, null, "", "event", null, null, null)
	check(not empty.allowed("public"), "an unnamed mare allows nothing")
	pony.free()


## An aborted or too-short act grades as skipped, so history writes nothing.
func _check_summary_skips() -> void:
	var summary := SUMMARY.new()
	var aborted := _metrics()
	aborted.ending = Types.FinishReason.ABORTED
	check(summary.grade(aborted).skipped, "an aborted act grades as skipped")
	var short := _metrics()
	short.seconds = 0.0
	short.meter.thrusts = 0
	var short_summary := summary.grade(short)
	check(short_summary.skipped, "a too-short act grades as skipped")
	check_contains(short_summary.reasons, "short_act", "the skip names the short act")


## A stop is always a severe bad act, whatever the surrounding counters were.
func _check_summary_stop() -> void:
	var summary := SUMMARY.new()
	var metrics := _metrics()
	metrics.ending = Types.FinishReason.STOPPED
	metrics.meter.pony_climaxes = 2
	metrics.meter.touch_dislikes = {"ear": 1}
	metrics.meter.talk_dislikes = 1
	var out := summary.grade(metrics)
	check(not out.skipped, "a stop is a graded act")
	check_eq(out.grade, "bad", "a stop grades bad")
	check(out.severe, "a stop is always severe")
	check_eq(out.romance, -1, "a stop loses romance")
	check(not out.positive, "a stop is never positive")
	check_eq(out.slot, "act_early", "a stop is the early slot")
	check_contains(out.reasons, "stopped_by_her", "the reasons name the stop")
	check_contains(out.reasons, "disliked_ear", "the reasons keep the disliked touch")
	check_empty(out.hud, "a stop shows no grade card")
	# The lasting mood is the base game's; the summary only names it, by her own tolerance.
	var preferences := PREFERENCES.resolve(C.char(PONY).preferences)
	var expected := "angry" if str(preferences.get("tolerance", "normal")) == "strict" else "annoyed"
	check_eq(out.mood, expected, "a stop leaves her angry or annoyed by her tolerance")


## An early end with nothing else wrong is a plain bad act: she is sad, not annoyed, and the grade
## carries no severe mark.
func _check_summary_early() -> void:
	var summary := SUMMARY.new()
	var metrics := _metrics()
	metrics.ending = Types.FinishReason.EARLY
	metrics.meter.thrusts = 40
	var out := summary.grade(metrics)
	check_eq(out.grade, "bad", "an unfinished act grades bad")
	check(not out.severe, "an unfinished act with no dislike is not severe")
	check_eq(out.mood, "sad", "an early end leaves her sad")
	check_eq(out.slot, "act_early", "an early end is the early slot")
	check_eq(out.romance, -1, "an early end grades bad and loses romance")


## A clean act with two climaxes is a great act: positive, rewarded and happy.
func _check_summary_great() -> void:
	var summary := SUMMARY.new()
	var metrics := _metrics()
	var meter := metrics.meter
	meter.thrusts = 60
	meter.pony_climaxes = 2
	meter.intensity_total = 4
	meter.intensity_right = 4
	meter.pattern_total = 4
	meter.pattern_right = 4
	var preferences := PREFERENCES.resolve(C.char(PONY).preferences)
	if not (preferences.get("talk", []) as Array).is_empty():
		meter.talk_liked = 3
		meter.player_lines = 2
	var out := summary.grade(metrics)
	check(not out.skipped, "a full act is graded")
	check_eq(out.grade, "great", "a clean act with two climaxes is great")
	check(out.positive, "a great act is positive")
	check(out.reward, "a great act rewards")
	check_eq(out.romance, 2, "a great act raises romance")
	check_eq(out.mood, "happy", "a great act leaves her happy")
	check(out.total > 0, "the grade counts the checks it applied")
	check(out.right > 0, "the grade counts the checks that passed")
	check_eq(out.slot, "act", "a completed act is the act slot")
	check_eq(out.thrusts, 60, "the summary keeps the stroke count")
	check_eq(out.climaxes, 2, "the summary keeps her climax count")


## Dislikes and an early end score a bad act with its own reasons.
func _check_summary_bad() -> void:
	var summary := SUMMARY.new()
	var metrics := _metrics()
	var meter := metrics.meter
	meter.thrusts = 40
	meter.pony_climaxes = 0
	meter.touch_dislikes = {"ear": 3}
	metrics.ending = Types.FinishReason.EARLY
	var out := summary.grade(metrics)
	check_eq(out.grade, "bad", "a disliked early act grades bad")
	check(out.severe, "three dislikes are severe")
	check_eq(out.mood, "annoyed", "a severe bad act reads annoyed")
	check_contains(out.reasons, "ended_early", "the reasons name the early end")
	check_contains(out.reasons, "too_many_dislikes", "the reasons name the dislike total")
	check_eq(out.slot, "act_early", "an early end is the early slot")
	check_approx(out.quality, 0.0, "a bad act has no quality", 0.001)


func _metrics() -> Types.ActMetrics:
	var metrics := Types.ActMetrics.new()
	metrics.pony_id = PONY
	metrics.event_id = "act_parts"
	metrics.serial = 1
	metrics.pose = "missionary"
	metrics.source = "bed_side"
	metrics.seconds = 400.0
	metrics.ending = Types.FinishReason.COMPLETED
	metrics.meter = ACT_METER.new()
	metrics.meter.thrusts = 60
	return metrics
