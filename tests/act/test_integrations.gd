extends "res://mods/unfplap/tests/support/suite.gd"
## The act's integrations seam with the real Kissing bridge: begin resolves the required nodes and
## takes the Beat, one tick writes the build-up, a missing node skips the start, reset restores
## every saved value, and the bond-stage ceiling read clamps to the context's range.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_integrations.gd

const PART := preload("res://mods/unfplap/act/integrations.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const BODY := preload("res://mods/unfplap/body/handle.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## One pony body with the Kissing bridge's nodes, named as the bridge looks them up.
class FakePony extends Node3D:
	var excitement: Node = null
	var skeleton: Node = null


## The game's excitement cause; its `_until` is the value the bridge writes and restores.
class FakeExcitement extends Node:
	var _until := 1.25


## Kissing's build-up level and the bond-stage ceiling the bridge reads.
class FakeFeelings extends Node:
	var level := 0.4
	var peak := 0.85

	func _peak() -> float:
		return peak


## Feelings without the optional `_peak()` read: the bridge stays uncapped.
class QuietFeelings extends Node:
	var level := 0.4


## The weight-shift root and hoof-tap clock the climax restores.
class FakeFidgets extends Node3D:
	var _root := 7
	var _tap_next := 0.25


## The pose read model one context value carries.
class FakeView extends RefCounted:
	var family := "bed"


var _scene: Dictionary = {}
var _holders: Array[String] = []
var _kissing_previous := true
var _mod_active_value := true


func before() -> void:
	_kissing_previous = C.kissing_reactions
	C._set_value("kissing_reactions", true)


func teardown() -> void:
	C._set_value("kissing_reactions", _kissing_previous)
	_free_scene()


func run() -> void:
	_check_begin_reset()
	_check_policy_tick()
	_check_missing_required()
	_check_peak_cap()
	_check_mod_inactive()
	_check_feature_off()
	if failures == 0:
		print("INTEGRATIONS_SERVICE_PASS")
	finish()


## The readiness the bridge reads: the values this suite sets, without the scoring that produces
## them.
class FakeReadiness extends READINESS:
	var mood_value := "close"
	var satisfaction_value := 80.0
	var stroke_seconds := 0.0

	func mood() -> String:
		return mood_value

	func satisfaction() -> float:
		return satisfaction_value

	func seconds_since_stroke() -> float:
		return stroke_seconds


func _build(peak := 0.85, with_peak := true) -> Dictionary:
	_free_scene()
	_holders.clear()
	var pony := FakePony.new()
	pony.name = "IntegrationMare"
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
	var fidgets := FakeFidgets.new()
	fidgets.name = "KissingFidgets"
	skeleton.add_child(fidgets)
	var feelings: Node = FakeFeelings.new() if with_peak else QuietFeelings.new()
	feelings.name = "KissingFeelings"
	(pony as FakePony).add_child(feelings)
	if feelings is FakeFeelings:
		(feelings as FakeFeelings).peak = peak
	var affection := Node.new()
	affection.name = "Affection"
	affection.set("kind", "")
	pony.add_child(affection)
	root.add_child(pony)
	var ctx: T.Context = T.Context.new()
	var readiness := FakeReadiness.new()
	ctx.readiness = readiness
	ctx.mare = BODY.new(pony, "", null)
	var pose := POSE_VIEW.new()
	pose.family = "bed"
	ctx.pose_view = pose
	ctx.host.hold_excitement = Callable(self, "_hold")
	ctx.host.release_excitement = Callable(self, "_release")
	ctx.host.mod_enabled = Callable(self, "_mod_active")
	_scene = {
		"pony": pony, "excitement": excitement, "beat": beat, "skeleton": skeleton,
		"fidgets": fidgets, "feelings": feelings, "affection": affection, "ctx": ctx,
		"readiness": readiness,
	}
	return _scene


func _free_scene() -> void:
	var pony: Variant = _scene.get("pony")
	if pony is Node and is_instance_valid(pony):
		(pony as Node).free()
	_scene = {}


func _hold(owner: String) -> void:
	if not _holders.has(owner):
		_holders.append(owner)


func _release(owner: String) -> void:
	_holders.erase(owner)


func _mod_active(_id: String) -> bool:
	return _mod_active_value


## begin resolves the nodes and saves the originals; reset puts every one back and is idempotent.
func _check_begin_reset() -> void:
	var scene := _build()
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var fidgets: FakeFidgets = scene["fidgets"]
	var part := PART.new(ctx)
	part.begin()
	part.begin()
	check_approx(excitement._until, 0.0, "the start clears the game's excitement cause")
	check_approx(feelings.level, 0.4, "the start leaves her level to the act")
	check(_holders.has("kissing"), "the bridge takes the started excitement hold")
	check_eq(fidgets._root, -1, "the start suppresses the weight shift")
	check_approx(fidgets._tap_next, 1.0e9, "the start suppresses the hoof taps")
	part.reset()
	check_approx(excitement._until, 1.25, "reset restores the saved cause")
	check_approx(feelings.level, 0.4, "reset restores the saved level")
	check_eq(fidgets._root, 7, "reset restores the saved weight shift")
	check_approx(fidgets._tap_next, 0.25, "reset restores the saved hoof-tap clock")
	check_empty(_holders, "reset gives the excitement hold back")
	part.reset()
	check_approx(excitement._until, 1.25, "reset is idempotent")


## One live tick writes through the resolved nodes; the climax restores the fidgets, the afterglow
## hands the fade back and suppresses them again.
func _check_policy_tick() -> void:
	var scene := _build()
	var ctx: T.Context = scene["ctx"]
	var readiness: FakeReadiness = scene["readiness"]
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var fidgets: FakeFidgets = scene["fidgets"]
	var part := PART.new(ctx)
	part.begin()
	readiness.mood_value = "climax"
	part.tick(0.1, true)
	check_approx(excitement._until, 0.5, "the tick gives Kissing the acted cause")
	check(feelings.level > 0.0, "the climax tick raises her build-up")
	check(feelings.level < feelings.peak, "the rise stays under her bond cap")
	check_eq(fidgets._root, 7, "the climax restores the weight shift")
	check_approx(fidgets._tap_next, 0.25, "the climax restores the hoof taps")
	part.afterglow()
	check_approx(excitement._until, 0.0, "the afterglow clears the acted cause")
	check_eq(fidgets._root, -1, "the afterglow suppresses the fidgets again")
	var held := feelings.level
	part.tick(0.1)
	check_approx(feelings.level, held, "an afterglow tick leaves the fade to Kissing")
	part.reset()
	check_approx(excitement._until, 1.25, "the reset after the tick restores the cause")
	check_approx(feelings.level, 0.4, "the reset after the tick restores the level")


## A missing required node keeps the bridge off: it writes nothing and takes no hold.
func _check_missing_required() -> void:
	var scene := _build()
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	var pony: FakePony = scene["pony"]
	var feelings: FakeFeelings = scene["feelings"]
	pony.remove_child(feelings)
	feelings.free()
	var part := PART.new(ctx)
	part.begin()
	check_empty(_holders, "a missing required node takes no hold")
	check_approx(excitement._until, 1.25, "a skipped bridge writes nothing")
	part.tick(0.1, true)
	check_approx(excitement._until, 1.25, "a skipped bridge ticks nothing")
	part.reset()
	check_approx(excitement._until, 1.25, "a no-op reset changes nothing")


## The bond-stage ceiling is clamped to 0..1: an over-range peak holds at the top, an under-range
## one holds her at the floor, and a node without `_peak()` stays uncapped.
func _check_peak_cap() -> void:
	var scene := _build(2.5)
	var ctx: T.Context = scene["ctx"]
	var feelings: FakeFeelings = scene["feelings"]
	var part := PART.new(ctx)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 1.0, "a bond peak above one is clamped to the top", 0.01)
	part.reset()

	scene = _build(-0.5)
	ctx = scene["ctx"]
	feelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 0.0, "a bond peak below zero is clamped to the floor", 0.01)
	part.reset()

	scene = _build(0.85)
	ctx = scene["ctx"]
	feelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 0.85, "an in-range bond peak caps the rise", 0.01)
	part.reset()

	scene = _build(0.0, false)
	ctx = scene["ctx"]
	var quiet: QuietFeelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	part.tick(10.0, true)
	check_approx(quiet.level, 1.0, "feelings without a peak read are uncapped", 0.01)
	part.reset()


## The mod-active gate: an act with Kissing switched off writes nothing until a live settings
## edit starts it.
func _check_mod_inactive() -> void:
	var scene := _build()
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	_mod_active_value = false
	var part := PART.new(ctx)
	part.begin()
	check_approx(excitement._until, 1.25, "an inactive mod writes nothing")
	check_empty(_holders, "an inactive mod takes no hold")
	_mod_active_value = true
	part.apply_live_settings()
	check_approx(excitement._until, 0.0, "a live enable starts the bridge")
	check(_holders.has("kissing"), "a live enable takes the hold")
	part.reset()
	check_empty(_holders, "reset after a live enable gives the hold back")


## The feature flag gates the start the same way.
func _check_feature_off() -> void:
	var scene := _build()
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	C._set_value("kissing_reactions", false)
	var part := PART.new(ctx)
	part.begin()
	check_approx(excitement._until, 1.25, "the feature flag keeps the bridge off")
	C._set_value("kissing_reactions", true)
	part.apply_live_settings()
	check_approx(excitement._until, 0.0, "a live enable starts the flagged bridge")
	part.reset()
