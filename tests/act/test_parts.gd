extends "res://mods/unfplap/tests/support/suite.gd"
## The act's own parts without a pose or a scene: the input verbs, the consent stop and the
## standing alignment's stance split.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts.gd

const INPUT := preload("res://mods/unfplap/act/input.gd")
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_OPS := preload("res://mods/unfplap/tests/support/fakes/fake_body_ops.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CONTROLLER := preload("res://mods/unfplap/act/hands/controller.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const STANDING := preload("res://mods/unfplap/act/pose/standing_anon.gd")
const ANON_THRUST := preload("res://mods/unfplap/act/pose/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/act/pose/anon_hip_thrust.gd")
const PLACEMENT := preload("res://mods/unfplap/act/pose/placement.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY := "test_mare"

## The driver the facts callable answers in the hands case.
var _driver_node: Node = null


## The player's desktop pose driver, as the hands reach it: the act's facts callable answers this
## node and the controller writes each hold through it.
class Driver extends Node:
	var holds: Array[String] = []
	var released: Array[String] = []
	var torso := 0

	func apply_torso_pose(_hip: Node3D, _facing: Basis) -> void:
		torso += 1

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
	var camera: Camera3D = null
	var _q_held := false
	var controls_locked := false


## Anon's body under the player rig: it carries the live desktop driver.
class FakeAnon extends Node3D:
	var desktop_pose_driver: Node = null


## A body with the game's excitement node the shared Beat reads.
class BodyWithBeat extends Node3D:
	var excitement: Variant = null


## The navigator lease the hold claims: its owner, reservation and wander flag are the game's own
## plain fields, and the stay is counted so a re-assert is observable.
class FakeNav extends Node:
	var command_owner := ""
	var reserved_by := ""
	var wander_enabled := true
	var stays := 0

	func stay() -> void:
		stays += 1


## The game's chat box as the act opens it: a focused field whose empty submission closes the box,
## which is what the opening Enter must not trigger.
class FakeChat extends CanvasLayer:
	var _lock_owned := false
	var field: LineEdit = null
	var opened := false
	var submitted := 0

	func _open() -> bool:
		if opened:
			return false
		opened = true
		visible = true
		if field == null:
			field = LineEdit.new()
			add_child(field)
			field.text_submitted.connect(_submit)
		field.grab_focus()
		return true

	func _submit(_text: String) -> void:
		submitted += 1
		_close()

	func _close() -> void:
		opened = false
		visible = false
		if is_instance_valid(field):
			field.release_focus()


## The act node's own input route, so a pushed event reaches the part exactly as it does in play.
class InputProbe extends Node:
	var input: RefCounted

	func _input(event: InputEvent) -> void:
		if input != null:
			input.call("event", event)


## The world as the stock kiss reaches it: the game's own kisser, scripted.
class FakeKissWorld extends Node:
	var kisser: Node = null


## The game's kisser: the act's placed pair must not go through its walk-up entry.
class FakeKisser extends Node:
	var calls := 0

	func begin_from_pony(_pony: Node) -> bool:
		calls += 1
		return false


## The stock kiss's state node on her body: the game writes it only through its own side.
class FakeAffection extends Node:
	var kind := ""
	var calls := 0
	var accepts := false

	func begin(value: String, _point: Vector3, _by_her := false) -> bool:
		calls += 1
		if not accepts:
			return false
		kind = value
		return true


## Her body for the interruption rule: the held flag and the stock affection kind, scripted.
class InterruptBody extends BODY:
	var held := false
	var stock_kind := ""

	func _init() -> void:
		pass

	func is_held() -> bool:
		return held

	func affection_kind() -> String:
		return stock_kind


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
## The body session the progress kiss calls: the start/end verbs counted, no actions behind them.
class KissSession extends SESSION:
	var begins := 0
	var ends := 0
	var active := false

	func _init() -> void:
		pass

	func kiss_active() -> bool:
		return active

	func kiss_begin(_side: float) -> bool:
		begins += 1
		return true

	func kiss_end() -> void:
		ends += 1


## The camera view's glance, counted so the kiss end's clear is one assert.
class SpyView extends CAMERA_VIEW:
	var clears := 0

	func _init() -> void:
		pass

	func clear_glance() -> void:
		clears += 1


## The body session the progress input calls: the smack verb counted, with no actions behind it.
class StubSession extends SESSION:
	var smacks := 0

	func _init() -> void:
		pass

	func smack() -> void:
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
	}


func run() -> void:
	_check_part_defaults()
	_check_penetration()
	_check_input_verbs()
	await _check_chat_enter()
	_check_kiss_trigger()
	_check_seated_q()
	_check_player_lock()
	_check_hold_body_rebind()
	_check_hold_nav_rebind()
	_check_hold_verbs()
	_check_auto_stroke()
	_check_hand_driver()
	await _check_standing_driver()
	_check_standing_alignment()
	_check_progress_smack()
	_check_progress_interrupted()
	_check_kiss_touch()
	_check_consent_gate()
	_check_consent_live()
	_check_consent_keys()
	_check_consent_stop()
	_check_consent_actions()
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
	# The debug wheel's hold reaches the entry: the act yields the middle press and the held
	# frame, then resumes its own keys after the release.
	var was_debug := C.debug_mode
	C.debug_mode = true
	var middle := InputEventMouseButton.new()
	middle.button_index = MOUSE_BUTTON_MIDDLE
	middle.pressed = true
	check(not input.event(middle), "the act yields the wheel's middle press")
	Input.parse_input_event(middle)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(6.0, -6.0)
	check(not input.event(motion), "the act yields while the wheel's hold is down")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_MIDDLE
	release.pressed = false
	Input.parse_input_event(release)
	check(input.event(_key(KEY_G)), "the act resumes after the wheel's hold")
	check(input.take_smack(), "the resumed key reaches the act")
	C.debug_mode = was_debug
	check(input.event(_key(KEY_V)), "the hole command key is the act's")
	check_eq(input.take_command(), ACT_COMMANDS.HOLE, "V asks for the hole command")
	check_empty(input.take_command(), "a command is read once")
	check(input.event(_key(KEY_N)), "the oral command key is the act's")
	check_eq(input.take_command(), ACT_COMMANDS.ORAL, "N asks for the oral command")
	input.set_phase("Afterglow")
	check(input.event(_key(KEY_G)), "the afterglow still consumes the smack key")
	check(not input.take_smack(), "the afterglow queues no smack")


## Enter opens the act chat and takes that press: the field the chat just focused must not receive
## the same event, whose empty submission would close the box again. The probe runs the part from
## `_input`, so the GUI hand-off after it is the real one.
func _check_chat_enter() -> void:
	var world := Node.new()
	var rig := FakeRig.new()
	rig.controls_locked = true
	var chat := FakeChat.new()
	chat.name = "ChatBox"
	world.add_child(chat)
	root.add_child(world)
	root.add_child(rig)
	WORLD.bind_world(world)
	WORLD.bind_player(rig)
	var input := _new_input()
	input.set_phase("Progress")
	var probe := InputProbe.new()
	probe.input = input
	root.add_child(probe)
	var enter := _key(KEY_ENTER)
	enter.keycode = KEY_ENTER
	root.push_input(enter)
	check(chat.opened, "the act opens the chat past the controls lock")
	check(rig.controls_locked, "the chat restores the controls lock")
	check(root.is_input_handled(), "the opening press belongs to the act")
	check_eq(chat.submitted, 0, "the freshly focused field does not submit the opening press")
	chat._close()
	await process_frame
	root.remove_child(probe)
	probe.free()
	WORLD.unbind()
	root.remove_child(world)
	world.free()
	root.remove_child(rig)
	rig.free()


## The kiss trigger follows the leaned view, not the keys still held: a full side lean asks in
## standing, a full front lean in missionary, and a folded side press stays a lean.
func _check_kiss_trigger() -> void:
	var bed: Variant = _kiss_trigger("bed", 0.0, 1.0, true)
	check(bed != null and bool(bed.start), "a full bed front lean asks without W held")
	check(is_zero_approx(bed.side), "a centred bed kiss latches no side")
	check(_kiss_trigger("bed", 0.0, 0.5, true) == null, "a half bed lean asks for no kiss")
	check(_kiss_trigger("bed", 1.0, 1.0, true) == null,
		"a folded side press stays a lean, not a front kiss")
	check(_kiss_trigger("bed", 0.0, 1.0, false) == null, "no kiss key asks for no kiss")
	var standing: Variant = _kiss_trigger("standing", -1.0, 0.0, true)
	check(standing != null and bool(standing.start), "a full standing side lean asks")
	check(near(standing.side, -1.0), "the standing kiss latches the leaned side")
	check(_kiss_trigger("standing", 0.5, 1.0, true) == null,
		"a half standing side lean asks for no kiss")


## One kiss decision at a known leaned view and key state; the returned intent is the queue's.
func _kiss_trigger(family: String, side: float, forward: float, key_down: bool) -> Variant:
	var ctx: T.Context = T.Context.new()
	ctx.metrics = T.Types.ActMetrics.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.camera.lean_side = side
	ctx.camera.lean_forward = forward
	ctx.camera.lean_view_side = side
	ctx.camera.shot_lean = forward
	var view: RefCounted = POSE_VIEW.new()
	view.family = family
	view.contact_kind = "opening"
	var input: RefCounted = INPUT.new()
	input.bind(view, ctx)
	input.set_phase("Progress")
	input.call("_kiss_step", key_down)
	return input.take_kiss()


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
	var ctx := T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.player = PLAYER_BODY.new(rig, rig)
	var input := _new_input()
	input.bind(null, ctx)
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
	var hold: RefCounted = HOLD.new(BODY.new(pony, "hold"), PLAYER_BODY.new(rig, rig))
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
## value back, so a game hold that was already on stays on. The act's stock kiss starts at its placed
## pair without borrowing an unlocked call.
func _check_player_lock() -> void:
	var world := FakeKissWorld.new()
	var rig := FakeRig.new()
	root.add_child(world)
	root.add_child(rig)
	WORLD.bind_world(world)
	WORLD.bind_player(rig)
	var pony := Node3D.new()
	root.add_child(pony)
	var hold: HOLD = HOLD.new(BODY.new(pony, "lock"), PLAYER_BODY.new(rig, rig))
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
	var view := Camera3D.new()
	root.add_child(view)
	rig.camera = view
	var kisser := FakeKisser.new()
	root.add_child(kisser)
	world.kisser = kisser
	hold.lock_player()
	var kiss: RefCounted = KISS.new(BODY.new(body, PONY, null), PONY, null, hold,
		PLAYER_BODY.new(rig, rig))
	check(not kiss.start(1.0), "a stock kiss the affection refuses reports it did not start")
	check_eq(kisser.calls, 0, "the act's stock kiss never uses the walk-up kisser")
	check_eq(affection.calls, 1, "the stock affection is asked once")
	check(rig.controls_locked, "the act's hold stays on through the stock kiss")
	hold.unlock_player()
	view.global_position = Vector3(1000.0, 0.0, 0.0)
	hold.lock_player()
	var far_kiss: RefCounted = KISS.new(BODY.new(body, PONY, null), PONY, null, hold,
		PLAYER_BODY.new(rig, rig))
	check(not far_kiss.start(1.0), "a far camera refuses the stock kiss")
	check_eq(affection.calls, 1, "the far kiss never asks the stock affection")
	check_eq(kisser.calls, 0, "the far kiss never claims the stock kisser")
	hold.unlock_player()

	WORLD.unbind()
	for node: Node in [view, kisser, body, pony, rig, world]:
		root.remove_child(node)
		node.free()


## A body swap releases the old Beat's hold and kisser without unlocking the player, then pauses the
## new body's own Beat for the holders that survived.
func _check_hold_body_rebind() -> void:
	var old := BodyWithBeat.new()
	old.name = "OldBeatBody"
	root.add_child(old)
	var new := BodyWithBeat.new()
	new.name = "NewBeatBody"
	root.add_child(new)
	var third := BodyWithBeat.new()
	third.name = "IdleBeatBody"
	root.add_child(third)
	var old_beat := _beat_for(old)
	var new_beat := _beat_for(new)
	var third_beat := _beat_for(third)
	var kisser := Node.new()
	root.add_child(kisser)
	kisser.set_physics_process(false)
	var hold: HOLD = HOLD.new(BODY.new(old, "old_beat"), PLAYER_BODY.new(null, null))
	hold.kisser = kisser
	hold.kisser_processing = true
	hold.hold_beat("kiss")
	check(old_beat.paused, "the hold pauses the old body's Beat")
	hold.release_body()
	check(not old_beat.paused, "the release restores the old Beat's pause state")
	check(hold.kisser == null, "the release forgets the old kisser")
	check(kisser.is_physics_processing(), "the release restores the old kisser's processing")
	check(hold._beat == null, "the release forgets the old Beat")
	hold.rebind(BODY.new(new, "new_beat"))
	check_same(hold._beat, new_beat, "the rebind resolves the new body's Beat")
	check(new_beat.paused, "the rebind pauses the new Beat for the surviving holder")
	hold.release_beat("kiss")
	check(not new_beat.paused, "the last release restores the new Beat's own pause")
	check(hold._beat == null, "the last release forgets the Beat")
	hold.rebind(BODY.new(third, "third_beat"))
	check(hold._beat == null, "a rebind with no holders resolves nothing")
	check(not third_beat.paused, "a rebind with no holders leaves the Beat alone")
	for node: Node in [kisser, third, new, old]:
		root.remove_child(node)
		node.free()


## A body swap keeps the claimed navigator view: a keep and a release after the rebind act on the
## old body's lease and leave the new body's navigator alone.
func _check_hold_nav_rebind() -> void:
	var old := Node3D.new()
	old.name = "OldNavBody"
	root.add_child(old)
	var new := Node3D.new()
	new.name = "NewNavBody"
	root.add_child(new)
	var old_nav := FakeNav.new()
	old_nav.name = "Navigator"
	old.add_child(old_nav)
	var new_nav := FakeNav.new()
	new_nav.name = "Navigator"
	new.add_child(new_nav)
	var hold: HOLD = HOLD.new(BODY.new(old, "old_nav"), PLAYER_BODY.new(null, null))
	check(hold.claim_nav("nav_test"), "the hold claims the old body's navigator")
	check_eq(old_nav.command_owner, "unfplap:nav_test", "the claim owns the old navigator")
	check(not old_nav.wander_enabled, "the claim stops the old navigator's wander")
	hold.rebind(BODY.new(new, "new_nav"))
	old_nav.command_owner = "other"
	hold.keep_nav()
	check_eq(old_nav.command_owner, "unfplap:nav_test",
		"the keep re-asserts the old lease after the rebind")
	hold.release_nav()
	check_eq(old_nav.command_owner, "", "the release frees the old body's lease")
	check(old_nav.wander_enabled, "the release restores the old navigator's wander")
	check_eq(new_nav.command_owner, "", "the new body's navigator was never claimed")
	check(new_nav.wander_enabled, "the new body's navigator keeps its wander")
	check_null(hold._nav_view, "the release forgets the claimed view")
	for node: Node in [new, old]:
		root.remove_child(node)
		node.free()


## One body's excitement node with the Beat the hold resolves.
func _beat_for(body: BodyWithBeat) -> Timer:
	var excitement := Node.new()
	excitement.name = "Excitement"
	body.add_child(excitement)
	var beat := Timer.new()
	beat.name = "Beat"
	excitement.add_child(beat)
	body.excitement = excitement
	return beat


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
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	check(input.event(wheel), "the wheel is consumed while auto owns the stroke")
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
	ctx.player = PLAYER_BODY.new()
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
	var session := StubSession.new()
	var ctx := T.Context.new()
	ctx.input = input
	ctx.hands = hands
	ctx.readiness = readiness
	ctx.body_session = session
	var progress := PROGRESS.new()
	# The state reads its own meter field, which `enter` fills from the context.
	progress.set("_readiness", readiness)
	check(input.event(_key(KEY_G)), "a running act consumes the smack key")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a consumed smack presents the hand swing")
	check_eq(readiness.touches, ["smack"], "a consumed smack still touches the meter")
	check_eq(session.smacks, 1, "a consumed smack still fires the body's reaction")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a smack is presented once per take")
	check_eq(readiness.touches.size(), 1, "a spent smack touches the meter once")


## The interruption rule: a body with no stock affection at all is never an interruption, and a
## stock kiss interrupts only while the act's own kiss is not the one running.
func _check_progress_interrupted() -> void:
	var mare := InterruptBody.new()
	var ctx := T.Context.new()
	ctx.mare = mare
	var progress := PROGRESS.new()
	check(not bool(progress.call("_interrupted", ctx)),
		"a body with no stock affection does not interrupt")
	mare.held = true
	check(bool(progress.call("_interrupted", ctx)), "a body the game holds interrupts")
	mare.held = false
	mare.stock_kind = "pet"
	check(bool(progress.call("_interrupted", ctx)),
		"a stock affection other than the kiss interrupts")
	mare.stock_kind = "kiss"
	check(bool(progress.call("_interrupted", ctx)),
		"a stock kiss with no session of ours interrupts")
	var session := KissSession.new()
	session.active = true
	ctx.body_session = session
	check(not bool(progress.call("_interrupted", ctx)),
		"the act's own kiss is not an interruption")
	session.active = false
	check(bool(progress.call("_interrupted", ctx)),
		"a stock kiss left after ours ends interrupts")


## The kiss start/end are the body's verbs; the Act keeps the meter touch and the glance clear.
func _check_kiss_touch() -> void:
	var ctx := T.Context.new()
	var session := KissSession.new()
	ctx.body_session = session
	ctx.camera = CAMERA.new(ctx)
	var view := SpyView.new()
	ctx.camera.view = view
	ctx.pose = POSES.new(null, ctx)
	ctx.pose_view = ctx.pose.view()
	var touches: Array[String] = []
	var glances: Array[String] = []
	ctx.host.on_kiss = func() -> void: touches.append("kiss")
	ctx.host.set_forced_glance = func(side: String) -> void: glances.append(side)
	var progress := PROGRESS.new()
	progress.call("_begin_kiss", ctx, 0.4)
	check_eq(session.begins, 1, "the kiss start asks the body session")
	check_eq(touches, ["kiss"], "the kiss start touches the meter once")
	progress.call("_end_kiss", ctx)
	check_eq(session.ends, 1, "the kiss end asks the body session")
	check_eq(glances, [""], "the kiss end clears the forced glance")
	check_eq(view.clears, 1, "the kiss end clears the view glance")
	progress.call("_end_kiss", ctx)
	check_eq(session.ends, 1, "a kiss that already ended asks nothing again")
	ctx.pose.exit()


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
	ctx.player = PLAYER_BODY.new(rig, avatar)
	var part := ProbeStanding.new(ctx)
	part.install()
	var wrapper := ctx.player.pose_driver()
	check(wrapper is ANON_THRUST, "the standing part installs its pose wrapper")
	check(wrapper != null and wrapper.get("session") == part,
		"the wrapper answers the standing part")
	var hip := Node3D.new()
	rig.add_child(hip)
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(part.thrusts, 1, "the wrapper runs the act's hip thrust")
	check_eq(part.leans, 1, "the wrapper runs the act's lean")
	check(wrapper.player == ctx.player, "the wrapper carries the act's player handle")
	check_eq(original.torso, 1, "the wrapper writes his torso pose through the player's driver")
	wrapper.player = null
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(original.torso, 1, "a wrapper without a player handle writes nothing")
	wrapper.player = ctx.player
	wrapper.apply_torso_pose(hip, Basis.IDENTITY)
	check_eq(original.torso, 2, "the wrapper's player handle is the one it writes through")
	part.remove()
	check(ctx.player.pose_driver() == original, "the part gives the player's driver back")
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


## The consent part's one body surface: a session over a bare presented body. A null pony is a part
## with no body, which is the ended and key-only cases.
func _session(pony: Node3D) -> SESSION:
	return SESSION.new(BODY.new(pony, PONY, null), PLAYER_BODY.new(), BODY_OPS.new())


## A part that is not live answers nothing and opens no stop.
func _check_consent_gate() -> void:
	var consent := CONSENT.new(null, null, PONY, "event", null, null)
	check_eq(consent.tick(), CONSENT.NONE, "an ended consent part ticks nothing")
	check_null(consent.begin_stop("smack"), "an ended consent part opens no stop")
	check(not consent.force("stop"), "an ended consent part schedules nothing")


## The swap's live switch: a suspended consent cannot present or queue a warning, and the resume
## returns the same part to the live phase.
func _check_consent_live() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	consent.start("normal", true)
	consent.set_live(false)
	check(not consent.force("warning"), "a suspended consent queues no warning")
	check(not consent.force("stop"), "a suspended consent queues no stop")
	check_eq(consent.tick(), CONSENT.NONE, "a suspended consent ticks nothing")
	consent.set_live(true)
	check(consent.force("warning"), "a resumed consent queues the debug warning")
	check_eq(consent.tick(), CONSENT.WARN, "the resumed consent presents the warning")
	consent.set_live(false)
	check_eq(consent.tick(), CONSENT.NONE, "the suspended phase blocks a later warning")
	pony.free()


## Her stored consent keys are read at use from the merged record, so a player edit lands on the
## next command. An empty id consents to nothing.
func _check_consent_keys() -> void:
	var consent := CONSENT.new(null, null, PONY, "event", null, null)
	WRITE.save_consent(PONY, {"oral": true, "anal": false})
	check(consent.allows("oral"), "a stored oral consent reads true")
	check(not consent.allows("anal"), "a stored anal refusal reads false")
	WRITE.save_consent(PONY, {"oral": false, "anal": true})
	check(not consent.allows("oral"), "a stored oral refusal reads false")
	check(consent.allows("anal"), "a stored anal consent reads true")
	var empty := CONSENT.new(null, null, "", "event", null, null)
	check(not empty.allows("oral"), "an empty mare id consents to nothing")


## A warning presents once, a stop waits for the next frame and a stop is its own fact.
func _check_consent_stop() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	var readiness := StubReadiness.new()
	readiness.warning = 1
	readiness.distress_now = 5.0
	consent.bind_readiness(readiness)
	consent.start("normal", true)
	check_eq(consent.tick(), CONSENT.WARN, "a rising meter warning presents")
	check_eq(readiness.cues.size(), 1, "the warning writes her one cue")
	check_eq(consent.tick(), CONSENT.NONE, "the same warning does not present twice")
	consent.reset()
	readiness.stopped_now = true
	check_eq(consent.tick(), CONSENT.STOP, "a stopped meter is a stop")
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
	check_eq(consent.tick(), CONSENT.NONE, "an ended part ticks nothing")
	pony.free()


## The debug panel's forced warning and stop land on the next tick, once.
func _check_consent_actions() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var consent := CONSENT.new(_session(pony), null, PONY, "event", null, null)
	consent.start("normal", true)
	check(consent.force("warning"), "the debug warning is queued")
	check_eq(consent.tick(), CONSENT.WARN, "the debug warning presents")
	check(consent.force("stop"), "the debug stop is queued")
	check_eq(consent.tick(), CONSENT.STOP, "the debug stop applies")
	check_eq(consent.stop_kind, "debug", "the debug stop names itself")
	pony.free()


