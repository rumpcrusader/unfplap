extends "res://mods/unfplap/tests/support/suite.gd"
## The debug facade: the executor the entry builds, the settings block in both wired and unwired
## states, the forwarding guards and the executor's own listener teardown.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_debug_api.gd
##
## One entry boot proves the facade as the entry wires it; the action suites stay pure fakes.

const MAIN := preload("res://mods/unfplap/main.gd")
const DEBUG_API := preload("res://mods/unfplap/debug/api.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")


func run() -> void:
	var main := MAIN.new()
	main.name = "Unfplap"
	root.add_child(main)
	var debug := main.debug
	check_not_null(debug, "the entry builds the debug service")
	if debug != null:
		check(debug.is_in_group("unfplap_world"), "the debug service joins the world group")
		check(debug.get_parent() == main, "the entry attaches the debug service")
		_check_executor(debug)
		_check_guards(debug)
		_check_block(debug)
		_check_teardown()
	root.remove_child(main)
	main.free()
	_check_bare()
	if failures == 0:
		print("DEBUG_API_PASS")
	finish()


func _check_executor(debug: DEBUG_API) -> void:
	var node: Node = debug.get_node_or_null("UnfplapDebugExecutor")
	check_not_null(node, "the facade owns the executor child")
	check(node is EXECUTOR, "the facade's child is the executor")


func _check_guards(debug: DEBUG_API) -> void:
	var press := _button(MOUSE_BUTTON_MIDDLE, true)
	check(not debug.wheel_event(press), "a middle press is refused headless")
	check(not debug.skeleton_click(), "a click without the overlay is false")


func _check_block(debug: DEBUG_API) -> void:
	var list := VBoxContainer.new()
	root.add_child(list)
	debug.build_settings_block(list, 16, "general")
	check(_has_label(list, "ACTIONS"), "a wired facade draws the action block")
	root.remove_child(list)
	list.free()


## The unwired facade is never reached by an input path, and its settings block still draws.
func _check_bare() -> void:
	var facade := DEBUG_API.new()
	root.add_child(facade)
	check(not facade.wheel_event(_button(MOUSE_BUTTON_MIDDLE, true)),
		"an unwired facade refuses the wheel")
	check(not facade.skeleton_click(), "an unwired facade refuses the click")
	var list := VBoxContainer.new()
	root.add_child(list)
	facade.build_settings_block(list, 16, "general")
	check(_has_label(list, "ACTIONS"), "an unwired facade still draws its block")
	root.remove_child(list)
	list.free()
	root.remove_child(facade)
	facade.free()


## The executor registers its settings listener in `_ready` and drops it on leaving the tree.
func _check_teardown() -> void:
	var baseline := CHANGE.listener_count()
	var node := EXECUTOR.new()
	root.add_child(node)
	check_eq(CHANGE.listener_count(), baseline + 1,
		"the executor joins the settings listeners")
	root.remove_child(node)
	check_eq(CHANGE.listener_count(), baseline,
		"removing the executor drops its listener")
	node.free()


func _button(index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


func _has_label(node: Node, text: String) -> bool:
	for child: Node in node.find_children("*", "Label", true, false):
		if child is Label and (child as Label).text == text:
			return true
	return false
