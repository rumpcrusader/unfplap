extends "res://mods/unfplap/tests/support/suite.gd"
## The direct Kissing bridge: availability, the readiness-driven level, the bond cap, the activity
## fade, the climax boost, the optional fidget watch and the reset restore.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/integrations/test_kissing.gd

const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
const BODY := preload("res://mods/unfplap/body/handle.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakePony extends Node3D:
	var excitement: Node = null
	var skeleton: Node = null


class FakeExcitement extends Node:
	var _until := 1.25


class FakeFeelings extends Node:
	var level := 0.4
	var peak := 0.85

	func _peak() -> float:
		return peak


class QuietFeelings extends Node:
	var level := 0.4


class FakeFidgets extends Node3D:
	var _root := 7
	var _tap_next := 0.25


var _scene: Dictionary = {}
var _kissing_previous := true


func before() -> void:
	_kissing_previous = C.kissing_reactions
	C._set_value("kissing_reactions", true)


func teardown() -> void:
	C._set_value("kissing_reactions", _kissing_previous)
	_free_scene()


func run() -> void:
	_check_available()
	_check_start()
	_check_build_up()
	_check_pause()
	_check_climax()
	_check_afterglow()
	_check_affection_kiss()
	_check_cap()
	_check_optional_fidgets()
	_check_reset()
	if failures == 0:
		print("KISSING_BRIDGE_PASS")
	finish()


func _build(peak := 0.85, with_peak := true, with_fidgets := true) -> Dictionary:
	_free_scene()
	var pony := FakePony.new()
	pony.name = "KissingMare"
	var excitement := FakeExcitement.new()
	excitement.name = "Excitement"
	var beat := Timer.new()
	beat.name = "Beat"
	excitement.add_child(beat)
	pony.add_child(excitement)
	pony.excitement = excitement
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	var fidgets: Node = null
	if with_fidgets:
		fidgets = FakeFidgets.new()
		fidgets.name = "KissingFidgets"
		skeleton.add_child(fidgets)
	var feelings: Node = FakeFeelings.new() if with_peak else QuietFeelings.new()
	feelings.name = "KissingFeelings"
	(pony as FakePony).add_child(feelings)
	if feelings is FakeFeelings:
		(feelings as FakeFeelings).peak = peak
	root.add_child(pony)
	_scene = {
		"pony": pony, "excitement": excitement, "beat": beat, "skeleton": skeleton,
		"fidgets": fidgets, "feelings": feelings, "body": BODY.new(pony, "", null),
	}
	return _scene


func _free_scene() -> void:
	var pony: Variant = _scene.get("pony")
	if pony is Node and is_instance_valid(pony):
		(pony as Node).free()
	_scene = {}


func _tick(bridge: KISSING, frame: KISSING.Frame, delta: float, count := 1) -> void:
	for i in count:
		bridge.tick(delta, frame)


func _check_available() -> void:
	var scene := _build()
	var bridge := KISSING.new()
	check(not bridge.available(), "the bridge is unavailable before a body is bound")
	bridge.begin(scene["body"])
	check(bridge.available(), "Kissing runs when its required nodes exist")
	check(bridge.holds_excitement(), "Kissing requests the shared excitement Beat hold")

	C._set_value("kissing_reactions", false)
	scene = _build()
	bridge = KISSING.new()
	bridge.begin(scene["body"])
	check(not bridge.available(), "the feature flag gates the bridge")
	C._set_value("kissing_reactions", true)

	scene = _build(0.85, true, true)
	(scene["pony"] as Node).remove_child(scene["feelings"])
	(scene["feelings"] as Node).free()
	bridge = KISSING.new()
	bridge.begin(scene["body"])
	check(not bridge.available(), "a missing required node gates the bridge")


func _check_start() -> void:
	var scene := _build()
	var bridge := KISSING.new()
	bridge.begin(scene["body"])
	check_approx(scene["excitement"]._until, 0.0, "start clears the excitement cause")
	check_approx(scene["feelings"].level, 0.4, "start does not drive the level")
	check_eq(scene["fidgets"]._root, -1, "start suppresses the weight-shift root")
	check_approx(scene["fidgets"]._tap_next, 1.0e9, "start suppresses the hoof-tap clock")


func _check_build_up() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.mood = "close"
	frame.satisfaction = 82.5
	_tick(bridge, frame, 0.1, 10)
	check(scene["feelings"].level > 0.0, "a close mare builds a reaction")
	check(scene["feelings"].level <= 0.85 + 0.00001,
		"the close ramp stays under the bond cap")
	check_approx(scene["excitement"]._until, 0.5, "the close build keeps Kissing's cause alive")
	frame.satisfaction = 100.0
	_tick(bridge, frame, 0.1, 20)
	check_approx(scene["feelings"].level, 0.85, "full readiness reaches her bond cap", 0.01)


func _check_pause() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.mood = "close"
	frame.satisfaction = 100.0
	_tick(bridge, frame, 0.1, 20)
	frame.seconds_since_stroke = 2.0
	_tick(bridge, frame, 1.0, 4)
	check_approx(scene["feelings"].level, 0.0, "a stopped player fades the reaction down", 0.01)
	check_approx(scene["excitement"]._until, 0.0, "a stopped player releases the acted cause")


func _check_climax() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	frame.mood = "climax"
	frame.satisfaction = 100.0
	frame.seconds_since_stroke = 5.0
	_tick(bridge, frame, 0.1, 10)
	check_approx(scene["feelings"].level, 0.85, "the climax reaches her bond cap", 0.01)
	check_approx(scene["excitement"]._until, 0.5, "the climax keeps Kissing's cause alive")
	check_eq(scene["fidgets"]._root, 7, "the climax restores the root sway")
	check_approx(scene["fidgets"]._tap_next, 0.25, "the climax restores the hoof taps")
	frame.climax = false
	frame.mood = "close"
	frame.seconds_since_stroke = 0.0
	bridge.tick(0.1, frame)
	check_eq(scene["fidgets"]._root, -1, "leaving the climax suppresses the root sway again")
	check_approx(scene["fidgets"]._tap_next, 1.0e9,
		"leaving the climax suppresses the hoof taps again")


func _check_afterglow() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	frame.mood = "climax"
	frame.satisfaction = 100.0
	bridge.tick(0.1, frame)
	bridge.afterglow()
	check_approx(scene["excitement"]._until, 0.0, "afterglow lets Kissing's own hold and fade run")
	check_eq(scene["fidgets"]._root, -1, "afterglow suppresses a climax's fidgets")
	var level: float = scene["feelings"].level
	frame.afterglow = true
	frame.climax = false
	frame.mood = "close"
	frame.satisfaction = 100.0
	bridge.tick(1.0, frame)
	check_approx(scene["feelings"].level, level, "an afterglow tick leaves the fade to Kissing")


func _check_affection_kiss() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.mood = "close"
	frame.satisfaction = 100.0
	_tick(bridge, frame, 0.1, 20)
	var level: float = scene["feelings"].level
	var until: float = scene["excitement"]._until
	frame.affection_kind = "kiss"
	bridge.tick(1.0, frame)
	check_approx(scene["feelings"].level, level, "an Affection kiss keeps its own cause")
	check_approx(scene["excitement"]._until, until, "an Affection kiss leaves the acted cause")
	check_eq(scene["fidgets"]._root, -1, "an Affection kiss leaves the fidgets suppressed")


func _check_cap() -> void:
	var scene := _build(2.5)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	bridge.tick(10.0, frame)
	check_approx(scene["feelings"].level, 1.0, "a bond peak above one is clamped to the top", 0.01)

	scene = _build(-0.5)
	bridge = KISSING.new()
	frame = KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	bridge.tick(10.0, frame)
	check_approx(scene["feelings"].level, 0.0, "a bond peak below zero is clamped to the floor", 0.01)

	scene = _build(0.85, false)
	bridge = KISSING.new()
	frame = KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	bridge.tick(10.0, frame)
	check_approx(scene["feelings"].level, 1.0, "feelings without a peak read are uncapped", 0.01)


func _check_optional_fidgets() -> void:
	var scene := _build(0.85, true, false)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	check(scene["fidgets"] == null, "the fidget node starts absent")
	var fidgets := FakeFidgets.new()
	fidgets.name = "KissingFidgets"
	(scene["skeleton"] as Node).add_child(fidgets)
	bridge.tick(0.1, frame)
	check_eq(fidgets._root, -1, "a fidget node that appears mid-act is suppressed")
	check_approx(fidgets._tap_next, 1.0e9, "a late fidget node keeps no hoof taps")
	bridge.reset()
	check_eq(fidgets._root, 7, "reset restores a late fidget node")
	check_approx(fidgets._tap_next, 0.25, "reset restores the late hoof-tap clock")


func _check_reset() -> void:
	var scene := _build(0.85)
	var bridge := KISSING.new()
	var frame := KISSING.Frame.new()
	bridge.begin(scene["body"])
	frame.climax = true
	frame.mood = "climax"
	frame.satisfaction = 100.0
	bridge.tick(0.1, frame)
	bridge.reset()
	check_approx(scene["excitement"]._until, 1.25, "reset restores the saved cause")
	check_approx(scene["feelings"].level, 0.4, "reset restores the saved level")
	check_eq(scene["fidgets"]._root, 7, "reset restores the saved weight shift")
	check_approx(scene["fidgets"]._tap_next, 0.25, "reset restores the saved hoof-tap clock")
	check(not bridge.available(), "reset drops the body")
	bridge.reset()
	check_approx(scene["excitement"]._until, 1.25, "reset is idempotent")
