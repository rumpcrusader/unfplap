extends "res://mods/unfplap/tests/support/suite.gd"
## The debug facade: the executor the entry builds, the settings block in both wired and unwired
## states, the forwarding guards and the executor's own listener teardown.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/debug/test_api.gd
##
## One entry boot proves the facade as the entry wires it; the action suites stay pure fakes.

const MAIN := preload("res://mods/unfplap/main.gd")
const DEBUG_API := preload("res://mods/unfplap/debug/api.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const TAIL_HIDE := preload("res://mods/unfplap/debug/tail_hide.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## A debug facade that records the entry's ask and answers with a chosen verdict, so the entry's
## one input route is observable without a desktop display.
class Probe extends DEBUG_API:
	var calls := 0
	var claims := false

	func wheel_event(_event: InputEvent) -> bool:
		calls += 1
		return claims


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
		_check_tail_hide(debug)
		_check_guards(debug)
		_check_block(debug)
		_check_entry_route(main, debug)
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


## The executor owns the debug tail hide; a settings edit and a world cycle drive its switch.
func _check_tail_hide(debug: DEBUG_API) -> void:
	var executor: Node = debug.get_node_or_null("UnfplapDebugExecutor")
	var module: Node = executor.get_node_or_null("UnfplapTailHide") if executor != null else null
	check(module is TAIL_HIDE, "the executor owns the private tail-hide module")
	if module == null:
		return
	var before := C.debug_hide_tails
	C._set_value("debug_hide_tails", true)
	check(bool(module.get("_on")) and module.is_processing(),
		"a settings edit turns the hide switch on")
	debug.on_world_closed()
	check(not bool(module.get("_on")) and not module.is_processing(),
		"a world close turns the hide switch off")
	debug.on_world(null)
	check(bool(module.get("_on")), "a world enter re-applies the saved hide switch")
	C._set_value("debug_hide_tails", before)
	check(not bool(module.get("_on")), "a settings edit turns the hide switch off again")
	debug.shutdown()
	check(executor.get("_tail_hide") == null, "shutdown drops the private hide handle")


func _check_guards(debug: DEBUG_API) -> void:
	var press := _button(MOUSE_BUTTON_MIDDLE, true)
	check(not debug.wheel_event(press), "a middle press is refused headless")


func _check_block(debug: DEBUG_API) -> void:
	var list := VBoxContainer.new()
	root.add_child(list)
	debug.build_settings_block(list, 16, "anatomy")
	check(_has_label(list, "ACTIONS"), "a wired facade draws the action block")
	root.remove_child(list)
	list.free()


## The entry's one input route: a middle press reaches the facade, and only a claimed event is
## consumed. Debug mode is off in this suite, so the shipped gate itself refuses the press and no
## wheel node is built.
func _check_entry_route(main: Node, debug: DEBUG_API) -> void:
	root.push_input(_button(MOUSE_BUTTON_MIDDLE, true))
	check(debug.get_node_or_null("UnfplapDebugExecutor/UnfplapDebugWheel") == null,
		"a middle press opens no wheel with debug off")
	var probe := Probe.new()
	main.set("debug", probe)
	root.push_input(_button(MOUSE_BUTTON_MIDDLE, true))
	check_eq(probe.calls, 1, "a middle press reaches the entry's debug route")
	probe.claims = true
	root.push_input(_neutral_input())
	check(root.is_input_handled(), "a claimed event is consumed by the entry")
	probe.claims = false
	root.push_input(_neutral_input())
	check(not root.is_input_handled(), "an unclaimed event keeps its own route")
	main.set("debug", debug)
	probe.free()


## The unwired facade is never reached by an input path, and its settings block still draws.
func _check_bare() -> void:
	var facade := DEBUG_API.new()
	root.add_child(facade)
	check(not facade.wheel_event(_button(MOUSE_BUTTON_MIDDLE, true)),
		"an unwired facade refuses the wheel")
	var list := VBoxContainer.new()
	root.add_child(list)
	facade.build_settings_block(list, 16, "anatomy")
	check(_has_label(list, "ACTIONS"), "an unwired facade still draws its block")
	root.remove_child(list)
	list.free()
	root.remove_child(facade)
	facade.free()


## The executor registers its settings listener in `_ready` and drops it on leaving the tree.
func _check_teardown() -> void:
	var baseline := CHANGE.updated.get_connections().size()
	var node := EXECUTOR.new()
	root.add_child(node)
	check_eq(CHANGE.updated.get_connections().size(), baseline + 1,
		"the executor joins the settings listeners")
	root.remove_child(node)
	check_eq(CHANGE.updated.get_connections().size(), baseline,
		"removing the executor drops its listener")
	node.free()


func _button(index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


## An event the game's own handlers leave alone, so the viewport's handled flag is only the
## entry's answer to the facade.
func _neutral_input() -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = JOY_BUTTON_A
	event.pressed = true
	return event


func _has_label(node: Node, text: String) -> bool:
	for child: Node in node.find_children("*", "Label", true, false):
		if child is Label and (child as Label).text == text:
			return true
	return false
