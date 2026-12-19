extends "res://mods/unfplap/tests/support/suite.gd"
## The act's input part without a pose or a scene: the verbs it consumes, the chat hand-off,
## the kiss trigger, the seated Q write and the scene lease's controls, body and nav holds.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts_input.gd

const INPUT := preload("res://mods/unfplap/act/input.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_parts_fixture.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY := "test_mare"

const FakeRig := FIXTURE.FakeRig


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


func run() -> void:
	_check_input_verbs()
	await _check_chat_enter()
	_check_kiss_trigger()
	_check_seated_q()
	_check_player_lock()
	_check_hold_body_rebind()
	_check_hold_nav_rebind()
	_check_hold_verbs()
	_check_auto_stroke()
	_check_auto_keys()
	if failures == 0:
		print("ACT_PARTS_INPUT_PASS")
	finish()


## One key press as the act's input part reads it.
func _key(code: int) -> InputEventKey:
	return FIXTURE.key(code)


## One input part per case; the part is plain session state and frees with its local.
func _new_input() -> RefCounted:
	return FIXTURE.new_input()


## One fixed step through the part's step entry, the same one the Act node calls.
func _tick(input: RefCounted, dt: float) -> void:
	input.step(dt, false, 0.0, "")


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
	check(input.event(_key(KEY_Z)), "the pose cycle key is the act's")
	check(input.take_pose_cycle(), "Z asks for the next bed pose")
	check(not input.take_pose_cycle(), "a pose cycle is read once")
	input.set_phase("Afterglow")
	check(input.event(_key(KEY_Z)), "the afterglow consumes the pose cycle key")
	check(not input.take_pose_cycle(), "the afterglow queues no pose cycle")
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
	var camera := CAMERA.new()
	camera.lean_side = side
	camera.lean_forward = forward
	camera.lean_view_side = side
	camera.shot_lean = forward
	var view: RefCounted = POSE_VIEW.new()
	view.family = family
	view.contact_kind = "opening"
	var input: RefCounted = INPUT.new()
	input.bind(view, camera)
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
	var player := PLAYER_BODY.new(rig, rig)
	var input := INPUT.new(player)
	input.bind()
	input.set_phase("Progress")
	_tick(input, 0.01)
	check(rig._q_held, "a seated poll writes the Q hold")
	rig._q_held = false
	_tick(input, 0.01)
	check(rig._q_held, "every seated poll writes the Q hold again")
	rig.seat = null
	rig._q_held = false
	_tick(input, 0.01)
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


## The act-key hold: cancelling an entrance, ending a finished act, and releasing the latch.
func _check_hold_verbs() -> void:
	var input := _new_input()
	input.set_phase("Start")
	input.set_climaxes(0)
	_tick(input, 0.01)
	input.set_vr_hold(true)
	_tick(input, 0.4)
	check(input.cancel(), "holding the act key in the entrance cancels the act")
	check(not input.end_hold(), "a cancel is not an end")
	input.set_vr_hold(false)
	_tick(input, 0.01)
	input.set_phase("Progress")
	input.set_climaxes(1)
	input.set_vr_hold(true)
	_tick(input, 0.4)
	check(input.end_hold(), "holding the act key after a climax ends the act")
	check(not input.cancel(), "an end is not a cancel")
	_tick(input, 0.4)
	check(not input.end_hold(), "a held key fires once")


## Auto thrust scores its movement through the same stroke reader the mouse uses.
func _check_auto_stroke() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	input.toggle_auto()
	check(input.auto_readout().on, "auto thrust is on after the toggle")
	var moved := 0.0
	for _i in 120:
		_tick(input, 0.05)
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


## A tap of X reaches the layer's toggle on the release edge; holding it opens the settings instead.
func _check_auto_keys() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	input._auto_layer_step(0.016, false)
	input._auto_layer_step(0.016, true)
	input._auto_layer_step(0.016, false)
	check(input.auto_readout().on, "an X tap turns auto thrust on")
	input._auto_layer_step(0.016, true)
	input._auto_layer_step(0.016, false)
	check(not input.auto_readout().on, "a second X tap turns auto thrust off")
	input._auto_layer_step(0.016, true)
	input._auto_layer_step(0.016, false)
	input._auto_layer_step(0.016, true)
	input._auto_layer_step(0.4, true)
	check(input.auto_readout().panel_open, "holding X opens the auto settings layer")
