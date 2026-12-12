extends RefCounted
## The act-parts split's shared stand-ins: Anon's rig as the input and standing parts see it, the
## scripted meter the progress and consent parts ask, and the one key/input recipe the input and
## progress suites share.

const INPUT := preload("res://mods/unfplap/act/input.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")


## Anon's rig as the act's Q writer, controls hold and the scene lease see it: a seat, the game's
## private hold and the flag its inventory, fly and jump gates read.
class FakeRig extends Node3D:
	var seat: Node = null
	var camera: Camera3D = null
	var _q_held := false
	var controls_locked := false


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


## One input part per case; the part is plain session state and frees with its local.
static func new_input() -> RefCounted:
	var input: RefCounted = INPUT.new()
	input.bind()
	return input


## One pressed key event at a physical keycode.
static func key(code: int) -> InputEventKey:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = true
	return event
