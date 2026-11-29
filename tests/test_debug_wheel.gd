extends "res://mods/unfplap/tests/support/suite.gd"
## The debug action table's pages, the settings-only split and the wheel's dispatch.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_debug_wheel.gd
##
## Pure: the wheel layout, the settings-only split, the dynamic cycle labels, the open gate and
## the table's dispatch to the actions node.

const TABLE := preload("res://mods/unfplap/debug/table.gd")
const DEBUG_WHEEL := preload("res://mods/unfplap/debug/wheel.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")



## The cycle-phase read the labels ask the actions node.
class PhaseNode extends Node:
	var phase := "heat"

	func debug_cycle_phase() -> String:
		return phase


## A stand-in for the actions node: the gate, the context and the slot dispatch.
class WheelActions extends "res://mods/unfplap/debug/executor.gd":
	var last_action := ""

	func debug_wheel_allowed() -> bool:
		return true

	func debug_wheel_context() -> EXECUTOR.WheelTarget:
		return EXECUTOR.WheelTarget.new()

	func debug_wheel_act_live() -> bool:
		return false

	func debug_wheel_action(name: String) -> String:
		last_action = name
		return ""


func run() -> void:
	_check_roots()
	_check_pages()
	_check_registry()
	_check_labels()
	_check_gate()
	await _check_node()
	await _check_passthrough()
	await _check_dispatch()
	if failures == 0:
		print("DEBUG_WHEEL_PASS")
	finish()


func _check_roots() -> void:
	check(TABLE.wheel_root(false) == "mare", "no act opens the Mare page")
	check(TABLE.wheel_root(true) == "act", "a live act opens the Act page")
	check(TABLE.wheel_title("mare") == "Mare", "the Mare page is titled")
	check(TABLE.wheel_title("act") == "Act", "the Act page is titled")
	check(TABLE.WHEEL_MAX_SLOTS == 9, "the wheel is capped at nine slots")


func _check_pages() -> void:
	check(TABLE.wheel_actions("mare") == [
		"show_data", "bed_offer", "bed_cuddle", "standing_offer", "anon_offer",
		"cycle_heat", "cycle_diestrus", "sex_ready", "deep_stretch"],
		"the Mare page order is stable")
	check(TABLE.wheel_actions("act") == [
		"show_data", "force_tolerance_warning", "force_tolerance_stop", "force_act_face",
		"deep_stretch"], "the Act page order is stable")
	for page: String in ["mare", "act"]:
		var actions: Array[String] = TABLE.wheel_actions(page)
		var seen := {}
		check(not actions.is_empty(), "%s page has actions" % page)
		check(actions.size() <= TABLE.WHEEL_MAX_SLOTS,
			"%s page fits the slot cap" % page)
		for name: String in actions:
			check(not seen.has(name), "%s page has no duplicate %s" % [page, name])
			seen[name] = true
			check(TABLE.ACTIONS.has(name), "%s page action %s is registered" % [page, name])
	check(TABLE.wheel_actions("act").has("force_act_face"),
		"the Act page carries the face action")
	check(not TABLE.wheel_actions("act").has("cycle_heat"),
		"the Act page has no cycle toggle")
	check(not TABLE.wheel_actions("mare").has("force_tolerance_stop"),
		"the Mare page has no neglect action")
	check(TABLE.wheel_actions("mare").has("show_data")
		and TABLE.wheel_actions("act").has("show_data"),
		"Show data is on both pages")


func _check_registry() -> void:
	for settings_only: String in ["reset_act_history", "reload_pose", "give_stool",
			"cycle_auto", "facesit_variant", "clear_cooldown"]:
		check(TABLE.ACTIONS.has(settings_only),
			"the settings-only action %s stays registered" % settings_only)
		check(not _wheel_has(settings_only), "the wheel leaves %s to settings" % settings_only)
		check(bool(TABLE.ACTIONS[settings_only].get("panel", true)),
			"the settings-only action %s stays on the panel" % settings_only)
	check(str(TABLE.ACTIONS["facesit_variant"].get("label", "")) == "Pose: face-sit",
		"the face-sit action label")
	check(str(TABLE.ACTIONS["facesit_variant"].get("method", "")) == "action_facesit_variant",
		"the face-sit action method")
	check(str(TABLE.ACTIONS["facesit_variant"].get("help", "")).contains("face-sit"),
		"the face-sit action help names the pose")
	check(not (TABLE.ACTIONS["facesit_variant"] as Dictionary).has("hotkey"),
		"the face-sit action has no hotkey")
	for page: String in TABLE.WHEEL_PAGES:
		for name: String in TABLE.wheel_actions(page):
			check(not bool(TABLE.ACTIONS[name].get("panel", true)),
				"the wheel action %s stays off the settings blocks" % name)
	for name: String in TABLE.ACTIONS:
		if name.begins_with("anatomy_") or name.begins_with("tail_") \
				or name.begins_with("placement_"):
			check(not _wheel_has(name), "the wheel leaves the anatomy action %s out" % name)
	check(str(TABLE.ACTIONS["cycle_heat"].get("phase", "")) == "heat",
		"cycle heat carries its phase")
	check(str(TABLE.ACTIONS["cycle_diestrus"].get("phase", "")) == "diestrus",
		"cycle diestrus carries its phase")
	check(str(TABLE.ACTIONS["cycle_heat"].get("match_label", "")) == "Clear heat",
		"cycle heat carries its Clear label")
	check(str(TABLE.ACTIONS["cycle_diestrus"].get("match_label", "")) == "Clear diestrus",
		"cycle diestrus carries its Clear label")
	check(not bool(TABLE.ACTIONS["bed_cuddle"].get("panel", true)),
		"the bed cuddle is wheel-only")
	check(str(TABLE.ACTIONS["bed_cuddle"].get("short", "")) == "Bed cuddle",
		"the bed cuddle has its wheel label")
	check(not bool(TABLE.ACTIONS["sex_ready"].get("panel", true)),
		"the sex-ready action is wheel-only")
	check(str(TABLE.ACTIONS["sex_ready"].get("short", "")) == "Sex ready",
		"the sex-ready action has its wheel label")
	check(not bool(TABLE.ACTIONS["force_act_face"].get("panel", true)),
		"the face action is wheel-only")
	check(TABLE.ACTIONS.has("deep_stretch"), "the deep-stretch action is registered")
	check(str(TABLE.ACTIONS["deep_stretch"].get("label", "")) == "Force deep stretch",
		"the deep-stretch action label")
	check(str(TABLE.ACTIONS["deep_stretch"].get("method", "")) == "action_deep_stretch",
		"the deep-stretch action method")
	check(str(TABLE.ACTIONS["deep_stretch"].get("short", "")) == "Deep stretch",
		"the deep-stretch wheel label")
	check(not bool(TABLE.ACTIONS["deep_stretch"].get("panel", true)),
		"the deep-stretch action is wheel-only")
	check(not (TABLE.ACTIONS["deep_stretch"] as Dictionary).has("hotkey"),
		"the deep-stretch action has no hotkey")


## One clear desktop frame, then one closed gate at a time.
func _check_gate() -> void:
	check(TABLE.wheel_gate(true, false, true, false, false, true, true, false, false,
		false), "a captured, focused desktop frame opens the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, false, false,
		false, false), "a free mouse refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, true, false, true, true, false,
		false, false), "a paused tree refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, false,
		true, false), "a focused text field refuses the wheel")
	check(not TABLE.wheel_gate(false, false, true, false, false, true, true, false,
		false, false), "debug off refuses the wheel")
	check(not TABLE.wheel_gate(true, true, true, false, false, true, true, false,
		false, false), "a headless display refuses the wheel")
	check(not TABLE.wheel_gate(true, false, false, false, false, true, true, false,
		false, false), "no world refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, true, true, true, false,
		false, false), "a headset eye refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, false, true, false,
		false, false), "an unfocused window refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, true,
		false, false), "an open menu refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, false,
		false, true), "a held left button refuses the wheel")


## The table resolves its target from the node it is given: no node runs nothing.
func _check_dispatch() -> void:
	check(TABLE.run("show_data", null).is_empty(), "no actions node runs no action")
	check(TABLE.run("no_such_action", null).is_empty(), "an unknown action runs nothing")
	var node := EXECUTOR.new()
	root.add_child(node)
	await process_frame
	check(TABLE.run("show_data", node) == "Player not ready.",
		"the table dispatch reaches the actions node")
	check(TABLE.action_short("show_data") == "Show data",
		"the table short label needs no node")
	check(TABLE.action_label("show_data") == "Show data",
		"the table full label needs no node")
	check(not node.debug_wheel_open(), "the actions node has no wheel yet")
	var press := _button(MOUSE_BUTTON_MIDDLE, true)
	check(not node.debug_wheel_input(press),
		"the live wheel input refuses while the headless gate is closed")
	var bare := Node.new()
	check(TABLE.run("show_data", bare).is_empty(), "a node without the action runs nothing")
	bare.free()
	root.remove_child(node)
	node.free()


func _check_labels() -> void:
	var node := PhaseNode.new()
	check(TABLE.action_label("cycle_heat", null) == "Force heat",
		"cycle heat defaults to Force without a target")
	check(TABLE.action_short("cycle_heat", null) == "Force heat",
		"the short cycle heat defaults to Force without a target")
	node.phase = "heat"
	check(TABLE.action_label("cycle_heat", node) == "Clear heat",
		"cycle heat shows Clear in heat")
	check(TABLE.action_short("cycle_heat", node) == "Clear heat",
		"the short cycle heat shows Clear in heat")
	check(TABLE.action_label("cycle_diestrus", node) == "Force diestrus",
		"cycle diestrus stays Force in heat")
	node.phase = "diestrus"
	check(TABLE.action_label("cycle_diestrus", node) == "Clear diestrus",
		"cycle diestrus shows Clear in diestrus")
	check(TABLE.action_label("cycle_heat", node) == "Force heat",
		"cycle heat returns to Force in diestrus")
	node.free()


func _button(index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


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


func _key(code: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = true
	return event


func _hover_top(wheel: CanvasLayer) -> void:
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(0.0, -200.0)
	wheel.call("handle_input", motion)


## The wheel scene builds without a game and follows the hold-middle contract; this catches a
## broken _ready or input path before a manual lab does.
func _check_node() -> void:
	var wheel: CanvasLayer = DEBUG_WHEEL.new()
	root.add_child(wheel)
	check(not bool(wheel.call("is_open")), "the wheel starts closed")
	check(not bool(wheel.call("handle_input", InputEventMouseButton.new())),
		"the wheel ignores an unhandled button while closed")
	var fake := WheelActions.new()
	root.add_child(fake)
	wheel.set("actions", fake)
	await process_frame
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, true))),
		"the middle press is consumed")
	check(bool(wheel.call("is_open")), "the middle press opens the wheel")
	_hover_top(wheel)
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_LEFT, true))),
		"the left press is consumed")
	check(fake.last_action == "show_data", "the left click runs the top slot")
	check(not bool(wheel.call("is_open")), "the left click closes the wheel")
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, true))),
		"the wheel reopens on a middle press")
	fake.last_action = ""
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, false))),
		"the centre release is consumed")
	check(not bool(wheel.call("is_open")), "the centre release closes the wheel")
	check(fake.last_action.is_empty(), "the centre release does not run a slot")
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, true))),
		"the wheel reopens after a centre release")
	_hover_top(wheel)
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, false))),
		"the slot release is consumed")
	check(not bool(wheel.call("is_open")), "the slot release closes the wheel")
	check(fake.last_action == "show_data", "the middle release runs the hovered slot")
	check(bool(wheel.call("handle_input", _button(MOUSE_BUTTON_MIDDLE, true))),
		"the wheel reopens after a slot release")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	check(bool(wheel.call("handle_input", escape)), "Escape is consumed while open")
	check(not bool(wheel.call("is_open")), "Escape closes the wheel")
	wheel.free()
	fake.free()


func _wheel_has(name: String) -> bool:
	for page: String in TABLE.WHEEL_PAGES:
		if TABLE.wheel_actions(page).has(name):
			return true
	return false
