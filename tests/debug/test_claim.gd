extends "res://mods/unfplap/tests/support/suite.gd"
## The debug wheel's input claim: the service owns one middle-press claim, the executor opens only
## through it when the wheel gate accepts, and the claim is given back on service teardown.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/debug/test_claim.gd

const DEBUG_API := preload("res://mods/unfplap/debug/api.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")


## The game's registry autoload: records the claim, the node watcher and the release.
class FakeModsHost extends Node:
	var claims: Array = []
	var watchers: Array = []

	func on_node(matcher: Variant, callback: Callable) -> void:
		watchers.append([matcher, callback])

	func claim_input(mod_id: String, input: String, callback: Callable,
			priority: int = 0, reason := "") -> void:
		claims.append([mod_id, input, callback, priority, reason])

	func release_input(mod_id: String, input: String) -> void:
		claims = claims.filter(func(row: Array) -> bool:
			return not (row[0] == mod_id and row[1] == input))


## The executor with the frame gate under the suite's control; everything else is the real path.
class GateExecutor extends EXECUTOR:
	var allowed := false

	func debug_wheel_allowed() -> bool:
		return allowed


var _host: FakeModsHost
var _real_mods: Node


func before() -> void:
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = FakeModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)


func teardown() -> void:
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"


func run() -> void:
	await _check_service_claim()
	await _check_open_gate()
	if failures == 0:
		print("DEBUG_CLAIM_PASS")
	finish()


## The facade registers one middle-button claim even without a wired executor, and shutdown gives
## it back.
func _check_service_claim() -> void:
	var debug := DEBUG_API.new()
	debug.name = "UnfplapDebug"
	root.add_child(debug)
	await process_frame
	check_eq(_host.claims.size(), 1, "the debug service registers one input claim")
	if _host.claims.size() == 1:
		check_eq(str(_host.claims[0][0]), "unfplap", "the debug claim carries the mod id")
		check_eq(str(_host.claims[0][1]), "mouse:middle", "the debug claim is the middle button")
	check(not bool(debug.call("_on_wheel_claim", _middle(true))),
		"an unwired service refuses the wheel press")
	debug.shutdown()
	check_empty(_host.claims, "shutdown releases the debug claim")
	root.remove_child(debug)
	debug.free()


## The executor opens only through the gate; a refused press leaves the game's own route alone.
func _check_open_gate() -> void:
	var executor := GateExecutor.new()
	executor.name = "UnfplapDebugExecutor"
	root.add_child(executor)
	await process_frame
	executor.allowed = false
	check(not executor.debug_wheel_open(_middle(true)),
		"a closed wheel gate refuses the middle press")
	check(executor.get_node_or_null("UnfplapDebugWheel") == null,
		"a refused press builds no wheel")
	executor.allowed = true
	check(executor.debug_wheel_open(_middle(true)), "the open gate accepts the middle press")
	var wheel: Node = executor.get_node_or_null("UnfplapDebugWheel")
	check_not_null(wheel, "the accepted press builds the wheel")
	if wheel != null:
		check(bool(wheel.call("is_open")), "the accepted press opens the wheel")
		var motion := InputEventMouseMotion.new()
		motion.relative = Vector2(3.0, -3.0)
		check(executor.debug_wheel_input(motion), "the open wheel still takes its motion")
		check(executor.debug_wheel_input(_middle(false)), "the middle release still closes it")
		check(not bool(wheel.call("is_open")), "the release runs the wheel's own close")
	root.remove_child(executor)
	executor.free()


func _middle(pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_MIDDLE
	event.pressed = pressed
	return event
