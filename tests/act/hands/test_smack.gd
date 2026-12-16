extends "res://mods/unfplap/tests/support/suite.gd"
## The smack's hand choice, target math, swing blends and the part's cooldown, ownership, held
## frame and impact one-shot.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/hands/test_smack.gd

const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const SMACK := preload("res://mods/unfplap/act/hands/smack.gd")
const TARGET := preload("res://mods/unfplap/act/hands/smack_target.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const ARBITER := preload("res://mods/unfplap/act/hands/arbiter.gd")
const HT := preload("res://mods/unfplap/act/hands/types.gd")
const HANDS_SUPPORT := preload("res://mods/unfplap/tests/support/fakes/fake_hands_frame.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const FLANK_TOUCH := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")


## The player's desktop pose driver, recording the game hold targets the swing writes.
class Driver extends Node:
	var sides: Array[String] = []
	var frames: Array[Transform3D] = []
	var released: Array[String] = []

	func set_hold_target(side: String, at: Transform3D, _kind := "hold") -> void:
		sides.append(side)
		frames.append(at)

	func clear_hold_target(side: String) -> void:
		released.append(side)

	func hand_frame(_side: String) -> Transform3D:
		return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, -0.1))


## The player handle the swing writes through; the rig node is what makes it live.
class FakePlayer extends PLAYER_BODY:
	var driver: Driver = null

	func _init() -> void:
		pass

	func live() -> bool:
		return true

	func pose_driver() -> Node:
		return driver


## One mare body node with the flank patch the coat, the standing path and the impact read.
class TouchPony extends Node3D:
	var body_scale := 1.0


## The stock patch with the jiggle counted, so the impact's fan-out is one assert.
class FakeFlank extends FLANK_TOUCH:
	var impacts := 0

	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

	func impact(_index: int, _at: Vector3 = Vector3.INF, _strength: float = 0.8) -> void:
		impacts += 1


func run() -> void:
	_check_choose_hand()
	_check_finger_hint()
	_check_query_offset()
	_check_pitch_basis()
	_check_frames()
	_check_blends()
	_check_cooldown()
	_check_swing()
	_check_bed_swing()
	if failures == 0:
		print("SMACK_PASS")
	finish()


## A smack takes the free hand; both busy picks one, both free leaves the lean to choose.
func _check_choose_hand() -> void:
	check_eq(TARGET.choose_hand(true, true, 0.2), MODEL.Side.LEFT,
		"both busy picks the left hand below the split")
	check_eq(TARGET.choose_hand(true, true, 0.8), MODEL.Side.RIGHT,
		"both busy picks the right hand above the split")
	check_eq(TARGET.choose_hand(true, false, 0.5), MODEL.Side.RIGHT,
		"a left-busy act swings the free right hand")
	check_eq(TARGET.choose_hand(false, true, 0.5), MODEL.Side.LEFT,
		"a right-busy act swings the free left hand")
	check_eq(TARGET.choose_hand(false, false, 0.5), MODEL.Side.NONE,
		"both hands free leaves the choice to the lean")


## A caressing hand points along her head; a free smack hand points down at the coat.
func _check_finger_hint() -> void:
	check(TARGET.finger_hint(true, Vector3.FORWARD).is_equal_approx(Vector3.FORWARD),
		"a caress hand points along her forward")
	check_eq(TARGET.finger_hint(true, Vector3.ZERO), Vector3.FORWARD,
		"a caress hand without a forward falls back to forward")
	check_eq(TARGET.finger_hint(false, Vector3.BACK), Vector3.DOWN,
		"a free smack hand points down at the coat")


## The free-hand query sits above and behind the cheek mark, both terms scaled by the pony.
func _check_query_offset() -> void:
	var offset: Vector3 = TARGET.query_offset(0.1, 0.2, 2.0, Vector3.UP, Vector3.BACK)
	check(offset.is_equal_approx(Vector3(0.0, 0.2, 0.4)),
		"the free-hand query offset scales both terms with her body")


## A positive pitch tips the palm down, a negative one up, and no pitch leaves the basis alone.
func _check_pitch_basis() -> void:
	var straight := Basis.IDENTITY
	check_eq(SMACK.pitch_basis(straight, 0.0), straight, "no pitch keeps the straight basis")
	var down: Basis = SMACK.pitch_basis(straight, 12.0)
	var up: Basis = SMACK.pitch_basis(straight, -12.0)
	check((-down.z).y < 0.0, "a positive pitch tips the palm down")
	check((-up.z).y > 0.0, "a negative pitch tips the palm up")
	check(down.is_equal_approx(straight.rotated(straight.x, -deg_to_rad(12.0))),
		"the positive pitch is the downward rotation")
	check(up.is_equal_approx(straight.rotated(straight.x, deg_to_rad(12.0))),
		"the negative pitch is the upward rotation")


## The raise frames are finite and their origins follow the coat normal and the body's back.
func _check_frames() -> void:
	var contact := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var raised: Transform3D = SMACK.raise_frame(contact, Vector3.UP, 0.1, 0.05,
		Vector3.BACK, 10.0)
	check(raised.is_finite(), "the coat raise frame is finite")
	check(raised.origin.is_equal_approx(Vector3(0.0, 0.1, 0.05)),
		"the coat raise lifts along the normal and slides back")
	var swung: Transform3D = SMACK.swing_raise_frame(contact, Vector3.UP, Vector3.BACK,
		0.2, 10.0)
	check(swung.is_finite(), "the swing raise frame is finite")
	check(swung.origin.is_equal_approx(Vector3(0.0,
		0.2 * SMACK.SMACK_SWING_OUT_RATIO - 0.2 * SMACK.SMACK_SWING_DOWN_RATIO, 0.2)),
		"the swing raise backs off, drops and pushes out by its ratios")


## Each blend starts at its source and ends at its target, including the raise arc.
func _check_blends() -> void:
	var from := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var to := Transform3D(Basis(Vector3.UP, 0.5), Vector3(1.0, 2.0, 3.0))
	var raise_start: Transform3D = SMACK.raise_blend(from, to, Vector3.BACK, 0.0)
	var raise_end: Transform3D = SMACK.raise_blend(from, to, Vector3.BACK, 1.0)
	check(raise_start.is_equal_approx(from), "the raise blend starts at the captured frame")
	check(raise_end.is_equal_approx(to), "the raise blend reaches the raised frame")
	check(near(SMACK.raise_blend(from, to, Vector3.BACK, 0.5).origin.z, 2.5, 0.001),
		"the raise blend arcs back through its halfway point")
	var strike_start: Transform3D = SMACK.strike_blend(from, to, 0.0)
	var strike_end: Transform3D = SMACK.strike_blend(from, to, 1.0)
	check(strike_start.is_equal_approx(from), "the strike blend starts at the raised frame")
	check(strike_end.is_equal_approx(to), "the strike blend lands on the contact")
	var recover_start: Transform3D = SMACK.recover_blend(from, to, 0.0)
	var recover_end: Transform3D = SMACK.recover_blend(from, to, 1.0)
	check(recover_start.is_equal_approx(from), "the recover blend starts at the contact")
	check(recover_end.is_equal_approx(to), "the recover blend returns to the rest frame")


## The fallback impact still starts the cooldown, and the cooldown clears after its window.
func _check_cooldown() -> void:
	var smack := SMACK.new(null)
	check(smack.can_start(Time.get_ticks_msec()), "a fresh smack can start")
	smack.instant(HT.Frame.new(), 0, Vector3.ZERO)
	var after := Time.get_ticks_msec()
	check(not smack.can_start(after + 10), "the fallback impact starts the cooldown")
	check(smack.can_start(after + 250), "the cooldown clears after its window")


## A begun swing claims one hand in the arbiter until it is cancelled, and cancel clears that
## hand's game hold.
func _check_swing() -> void:
	var made := _hand_fixture()
	var hands: HANDS = made["hands"]
	var driver: Driver = made["driver"]
	var smack := SMACK.new(hands, made["arbiter"])
	var now := Time.get_ticks_msec()
	smack.begin(made["frame"], MODEL.Side.LEFT, 0, Vector3.ZERO, Transform3D.IDENTITY,
		Transform3D.IDENTITY, Vector3.UP, false, false, MODEL.SmackPresentation.new(), now)
	check((made["arbiter"] as ARBITER).smack_owns(MODEL.Side.LEFT), "the started swing owns its hand")
	check(not (made["arbiter"] as ARBITER).smack_owns(MODEL.Side.RIGHT), "the other hand stays free")
	check(not smack.can_start(now + 10), "a live swing cannot start another")
	smack.cancel()
	check(not (made["arbiter"] as ARBITER).smack_owns(MODEL.Side.LEFT), "cancelling drops the hand")
	check_eq(driver.released, ["left"], "cancelling clears the game hold")
	check(smack.can_start(now + 250), "a cancelled swing still pays its cooldown")
	_free_fixture(made)


## The bed swing aims at the resolved target, not the identity, and its contact frame writes the
## impact and the touch kind onto the tick: a regression here is a hand that snaps to the origin
## or a smack that never reaches the body.
func _check_bed_swing() -> void:
	var made := _hand_fixture()
	var hands: HANDS = made["hands"]
	var driver: Driver = made["driver"]
	var frame: HT.Frame = made["frame"]
	var flank: FakeFlank = made["flank"]
	var smack := SMACK.new(hands, made["arbiter"])
	var from := Transform3D(Basis.IDENTITY, Vector3.ZERO)
	var target := Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 1.0))
	smack.begin(made["frame"], MODEL.Side.LEFT, 0, Vector3.ZERO, from, target, Vector3.UP,
		false, false, MODEL.SmackPresentation.new(), Time.get_ticks_msec())
	smack.set("_started", Time.get_ticks_msec() - 50)
	smack.tick(frame)
	check_eq(driver.sides, ["left"], "the bed swing writes its one held frame")
	if driver.sides.size() == 1:
		check(driver.frames[0].origin.z > 0.5,
			"the bed swing moves toward its target, not the identity frame")
	check(not frame.impact, "the swing before contact writes no impact")
	smack.set("_started", Time.get_ticks_msec() - 120)
	frame.impact = false
	frame.touch_kind = ""
	smack.tick(frame)
	check(frame.impact, "the contact frame writes the impact one-shot")
	check_eq(frame.touch_kind, "smack", "the contact frame names the smack touch")
	check_eq(flank.impacts, 1, "the contact jiggles the flank patch once")
	smack.cancel()
	_free_fixture(made)


## One mare body with the patch and one player handle with a recording driver, ticked once so the
## part binds its driver.
func _hand_fixture() -> Dictionary:
	var pony := TouchPony.new()
	root.add_child(pony)
	var flank := FakeFlank.new()
	flank.name = "FlankTouch"
	pony.add_child(flank)
	flank.mare = pony
	flank.centers = [Vector3(0.2, 0.4, 0.1), Vector3(-0.2, 0.4, 0.1)]
	flank.normals = [Vector3.RIGHT, Vector3.LEFT]
	var driver := Driver.new()
	root.add_child(driver)
	var player := FakePlayer.new()
	player.driver = driver
	var body := BODY.new(pony, "", null)
	var frame := HT.Frame.new()
	frame.dt = 0.016
	frame.body = body
	frame.player = player
	frame.pose_family = "standing"
	frame.actionable = true
	var arbiter := ARBITER.new()
	var hands := HANDS.new(body, player, null, {}, arbiter)
	hands.bind_frame(HANDS_SUPPORT.StubCamera.new(), HANDS_SUPPORT.StubInput.new())
	hands.tick(0.016, false)
	return {"pony": pony, "flank": flank, "driver": driver, "hands": hands, "frame": frame,
		"arbiter": arbiter}


func _free_fixture(made: Dictionary) -> void:
	(made["hands"] as HANDS).exit()
	var pony: Node3D = made["pony"]
	var driver: Node = made["driver"]
	root.remove_child(pony)
	pony.free()
	root.remove_child(driver)
	driver.free()
