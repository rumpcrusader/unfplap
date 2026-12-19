extends "res://mods/unfplap/tests/support/suite.gd"
## The act key's one press route: the player initiator claims the mod action, the claim survives a
## rebind, a text field refuses it through the router and the node gives the claim back on exit.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/player_initiator/test_claim.gd

const PLAYER := preload("res://mods/unfplap/player_initiator/node.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const HOOKS := preload("res://world/modding/hooks.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## The game's registry autoload backed by the real input router: the suite sees the same claim,
## text-field guard and press-only rule the game gives the node.
class HookModsHost extends Node:
	var hooks := HOOKS.new()
	var claims: Array = []

	func _ready() -> void:
		hooks.host = self

	func claim_input(mod_id: String, input: String, callback: Callable,
			priority: int = 0, reason := "") -> void:
		claims.append([mod_id, input, callback, priority, reason])
		hooks.claim_input(mod_id, input, callback, priority, reason)

	func release_input(mod_id: String, input: String) -> void:
		hooks.release_input(mod_id, input)

	func route_input(event: InputEvent) -> bool:
		return hooks.route_input(event)


## The one press the router hands over; the target pipeline is `test_target.gd`.
class ClaimPlayer extends PLAYER:
	var starts := 0

	func try_start() -> bool:
		starts += 1
		return true


var _host: HookModsHost
var _real_mods: Node
var _player: ClaimPlayer
var _key_before := 0


func before() -> void:
	_key_before = int(C.act_key)
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = HookModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)


func teardown() -> void:
	if is_instance_valid(_player):
		root.remove_child(_player)
		_player.free()
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"
	C._set_value("act_key", float(_key_before))


func run() -> void:
	await process_frame
	await _check_claim()
	await _check_text_focus()
	_check_rebind()
	_check_release()
	if failures == 0:
		print("PLAYER_CLAIM_PASS")
	finish()


func _check() -> void:
	var event := _key_event(ACT_KEYS.code(int(C.act_key)))
	check(_host.route_input(event), "the act action's press is taken by the claim")
	check_eq(_player.starts, 1, "one press starts once")
	check(not _host.route_input(event), "the same press is not routed twice")
	check_eq(_player.starts, 1, "the duplicate leaves the start count alone")
	var fresh := _key_event(ACT_KEYS.code(int(C.act_key)))
	check(_host.route_input(fresh), "the next press is its own claim")
	check_eq(_player.starts, 2, "the next press starts once")


func _check_claim() -> void:
	_player = ClaimPlayer.new(null, null, null)
	root.add_child(_player)
	await process_frame
	check_eq(_host.claims.size(), 1, "the node registers one input claim")
	if _host.claims.size() == 1:
		check_eq(str(_host.claims[0][0]), "unfplap", "the claim carries the mod id")
		check_eq(str(_host.claims[0][1]), String(ACT_KEYS.ACTION), "the claim names the action")
	check(InputMap.has_action(ACT_KEYS.ACTION), "the mod action is installed")
	_check()


## The router's own text-field guard keeps the callback from running while a field has focus.
func _check_text_focus() -> void:
	var edit := LineEdit.new()
	root.add_child(edit)
	edit.grab_focus()
	await process_frame
	var before := _player.starts
	check(not _host.route_input(_key_event(ACT_KEYS.code(int(C.act_key)))),
		"a text field refuses the claim")
	check_eq(_player.starts, before, "a refused claim starts nothing")
	edit.release_focus()
	root.remove_child(edit)
	edit.free()


## The claim is keyed to the action name, so a config rebind needs no new registration.
func _check_rebind() -> void:
	C._set_value("act_key", float(KEY_F))
	_player._install_action()
	check(InputMap.has_action(ACT_KEYS.ACTION), "the action survives a rebind")
	check_eq(_host.claims.size(), 1, "a rebind keeps the one claim")
	var before := _player.starts
	check(_host.route_input(_key_event(KEY_F)), "the rebound key reaches the same claim")
	check_eq(_player.starts, before + 1, "the rebound key starts once")


## The node gives the claim back on exit; the router no longer has a callback to ask.
func _check_release() -> void:
	root.remove_child(_player)
	var event := _key_event(ACT_KEYS.code(int(C.act_key)))
	check(not _host.route_input(event), "the released claim takes no press")
	check(not InputMap.has_action(ACT_KEYS.ACTION), "the node removes its action on exit")
	_player.free()


func _key_event(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code as Key
	event.pressed = true
	return event
