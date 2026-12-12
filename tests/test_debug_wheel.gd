extends "res://mods/unfplap/tests/support/suite.gd"
## The debug wheel's own input path: the open gate, the held-middle contract, the dev-key
## passthrough and the stay rule. The action table is `test_debug_table.gd`.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_debug_wheel.gd

const DEBUG_WHEEL := preload("res://mods/unfplap/debug/wheel.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")


## A stand-in for the actions node: the gate, the context and the slot dispatch.
class WheelActions extends "res://mods/unfplap/debug/executor.gd":
	var last_action := ""
	var allowed := true
	var act_live := false
	var target: Node = null

	func debug_wheel_allowed() -> bool:
		return allowed

	func debug_wheel_context() -> EXECUTOR.WheelTarget:
		var out := EXECUTOR.WheelTarget.new()
		out.pony = target
		return out

	func debug_wheel_act_live() -> bool:
		return act_live

	func debug_wheel_action(name: String) -> String:
		last_action = name
		return ""


func run() -> void:
	await _check_passthrough()
	await _check_node()
	await _check_stay()
	if failures == 0:
		print("DEBUG_WHEEL_PASS")
	finish()


func _button(index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _hover_top(wheel: DEBUG_WHEEL) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, -200.0)
	wheel.handle_input(motion)


## While open, the wheel consumes every event; the game's dev keys close it and pass through.
func _check_passthrough() -> void:
	var wheel := DEBUG_WHEEL.new()
	root.add_child(wheel)
	var fake := WheelActions.new()
	root.add_child(fake)
	wheel.actions = fake
	await process_frame
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)),
		"the middle press opens the wheel")
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(4.0, -4.0)
	check(wheel.handle_input(motion), "motion while open is consumed")
	check(wheel.handle_input(_key(KEY_A)), "a letter while open is consumed")
	check(wheel.is_open(), "a letter leaves the wheel open")
	check(wheel.handle_input(_key(KEY_ESCAPE)), "Escape is consumed while open")
	check(not wheel.is_open(), "Escape closes the wheel")
	_check_dev_key(wheel, KEY_F4)
	_check_dev_key(wheel, KEY_F9)
	_check_dev_key(wheel, KEY_F10)
	_check_dev_key(wheel, KEY_F11)
	wheel.free()
	fake.free()


## A dev key closes the open wheel and is not consumed, so the game still sees it.
func _check_dev_key(wheel: DEBUG_WHEEL, code: Key) -> void:
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)), "the wheel reopens")
	check(not wheel.handle_input(_key(code)), "the dev key %s passes through" % code)
	check(not wheel.is_open(), "the dev key %s closes the wheel" % code)


## The wheel scene builds without a game and follows the hold-middle contract; this catches a
## broken _ready or input path before a manual lab does.
func _check_node() -> void:
	var wheel := DEBUG_WHEEL.new()
	root.add_child(wheel)
	check(not wheel.is_open(), "the wheel starts closed")
	check(not wheel.handle_input(InputEventMouseButton.new()),
		"the wheel ignores an unhandled button while closed")
	var fake := WheelActions.new()
	root.add_child(fake)
	wheel.actions = fake
	await process_frame
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)),
		"the middle press is consumed")
	check(wheel.is_open(), "the middle press opens the wheel")
	_hover_top(wheel)
	check(wheel.handle_input(_button(MOUSE_BUTTON_LEFT, true)),
		"the left press is consumed")
	check(fake.last_action == "show_data", "the left click runs the top slot")
	check(not wheel.is_open(), "the left click closes the wheel")
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)),
		"the wheel reopens on a middle press")
	fake.last_action = ""
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, false)),
		"the centre release is consumed")
	check(not wheel.is_open(), "the centre release closes the wheel")
	check(fake.last_action.is_empty(), "the centre release does not run a slot")
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)),
		"the wheel reopens after a centre release")
	_hover_top(wheel)
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, false)),
		"the slot release is consumed")
	check(not wheel.is_open(), "the slot release closes the wheel")
	check(fake.last_action == "show_data", "the middle release runs the hovered slot")
	wheel.free()
	fake.free()


## An open wheel stays only while the gate, its target and its act page all still hold.
func _check_stay() -> void:
	var wheel := DEBUG_WHEEL.new()
	root.add_child(wheel)
	var fake := WheelActions.new()
	root.add_child(fake)
	wheel.actions = fake
	var target := Node3D.new()
	root.add_child(target)
	fake.target = target
	await process_frame
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)), "the wheel opens")
	check(wheel._can_stay(), "an open wheel stays while its facts hold")
	fake.allowed = false
	wheel._process(0.0)
	check(not wheel.is_open(), "a closed gate closes the open wheel")

	fake.allowed = true
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)), "the wheel reopens")
	target.free()
	check(not wheel._can_stay(), "a freed target stops the open wheel")
	wheel._process(0.0)
	check(not wheel.is_open(), "the freed target closes the wheel")

	fake.target = null
	check(wheel.handle_input(_button(MOUSE_BUTTON_MIDDLE, true)),
		"the wheel reopens with no target")
	fake.act_live = true
	check(not wheel._can_stay(), "a changed act context stops the open wheel")
	wheel._process(0.0)
	check(not wheel.is_open(), "the act change closes the wheel")
	wheel.free()
	fake.free()
