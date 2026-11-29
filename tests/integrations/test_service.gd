extends "res://mods/unfplap/tests/support/suite.gd"
## The act's integrations part without a world: begin resolves and saves each provider binding,
## one policy tick writes through them, a missing provider is skipped, reset restores every saved
## value, and the bond-stage ceiling read clamps to the context's range.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/integrations/test_service.gd

const PART := preload("res://mods/unfplap/act/integrations.gd")
const ACTION := preload("res://mods/unfplap/integrations/action.gd")
const CONTEXT := preload("res://mods/unfplap/integrations/context.gd")
const ACT_FACTS := preload("res://mods/unfplap/shared/act_facts.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const ACT_STATE := preload("res://mods/unfplap/shared/act_state.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## One pony body with the Kissing bridge's nodes, named as the catalog's binding paths expect.
class FakePony extends Node3D:
	var excitement: Node = null
	var skeleton: Node = null


## The game's excitement cause; its `_until` is the value the provider writes and restores.
class FakeExcitement extends Node:
	var _until := 1.25


## Kissing's build-up level and the bond-stage ceiling the act reads.
class FakeFeelings extends Node:
	var level := 0.4
	var peak := 0.85

	func _peak() -> float:
		return peak


## Feelings without the optional `_peak()` read: the provider stays uncapped.
class QuietFeelings extends Node:
	var level := 0.4


## The weight-shift root and hoof-tap clock the climax restores.
class FakeFidgets extends Node3D:
	var _root := 7
	var _tap_next := 0.25


## The pose read model one context value carries.
class FakeView extends RefCounted:
	var family := "bed"


## A provider the part is fed directly: one tick writes one action, for the loop's own contract.
class StepPolicy extends RefCounted:
	var started := 0
	var ticks := 0

	func available(_context: RefCounted) -> bool:
		return true

	func holds_excitement() -> bool:
		return false

	func start_actions(_context: RefCounted, _out: Array) -> void:
		started += 1

	func tick_actions(_context: RefCounted, _delta: float, out: Array) -> void:
		ticks += 1
		out.append(ACTION.set_value("excitement", "_until", 0.75))

	func afterglow_actions(_context: RefCounted, _out: Array) -> void:
		pass


var _scene: Dictionary = {}
var _holders: Array[String] = []
var _kissing_previous := true


func before() -> void:
	_kissing_previous = C.kissing_reactions
	C._set_value("kissing_reactions", true)


func teardown() -> void:
	C._set_value("kissing_reactions", _kissing_previous)
	_free_scene()


func run() -> void:
	_check_begin_reset()
	_check_policy_tick()
	_check_missing_provider()
	_check_peak_cap()
	_check_fake_provider_tick()
	if failures == 0:
		print("INTEGRATIONS_SERVICE_PASS")
	finish()


## A pony with the pack's nodes and the act facts that read them.
## The readiness the policy reads: the values this suite sets, without the scoring that produces
## them. The real part computes depth and mood from strokes, which a policy tick does not need.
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
	var skeleton := Node3D.new()
	skeleton.name = "Skeleton"
	pony.add_child(skeleton)
	pony.skeleton = skeleton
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
	var facts := ACT_FACTS.new()
	var ctx: T.Context = T.Context.new()
	ctx.facts = facts
	var readiness := FakeReadiness.new()
	ctx.readiness = readiness
	facts.pony = pony
	facts.pose_view = FakeView.new()
	facts.state = ACT_STATE.State.ACTIVE
	ctx.host.hold_excitement = Callable(self, "_hold")
	ctx.host.release_excitement = Callable(self, "_release")
	ctx.host.mod_enabled = Callable(self, "_mod_active")
	_scene = {
		"pony": pony, "excitement": excitement, "beat": beat, "skeleton": skeleton,
		"feelings": feelings, "affection": affection, "facts": facts, "ctx": ctx, "readiness": readiness,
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
	return false


## begin resolves the bindings and saves the originals; reset puts every one back and is
## idempotent.
func _check_begin_reset() -> void:
	var scene := _build()
	var facts: ACT_FACTS = scene["facts"]
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var part := PART.new(ctx)
	part.begin()
	part.begin()
	check_eq(part.active_ids(), ["kissing"], "the installed provider starts once")
	check_approx(excitement._until, 0.0, "the start clears the game's excitement cause")
	check_approx(feelings.level, 0.4, "the start leaves her level to the act")
	check(_holders.has("kissing"), "the provider takes the started excitement hold")
	part.reset()
	check_empty(part.active_ids(), "reset stops every provider")
	check_approx(excitement._until, 1.25, "reset restores the saved cause")
	check_approx(feelings.level, 0.4, "reset restores the saved level")
	check_empty(_holders, "reset gives the excitement hold back")
	part.reset()
	check_approx(excitement._until, 1.25, "reset is idempotent")


## One live tick runs the policy and writes its actions through the resolved bindings.
func _check_policy_tick() -> void:
	var scene := _build()
	var facts: ACT_FACTS = scene["facts"]
	var ctx: T.Context = scene["ctx"]
	var readiness: FakeReadiness = scene["readiness"]
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var part := PART.new(ctx)
	part.begin()
	facts.state = ACT_STATE.State.CLIMAX
	readiness.mood_value = "climax"
	part.tick(0.1)
	check_approx(excitement._until, 0.5, "the tick gives Kissing the acted cause")
	check(feelings.level > 0.0, "the climax tick raises her build-up")
	check(feelings.level < feelings.peak, "the rise stays under her bond cap")
	part.afterglow()
	check_approx(excitement._until, 0.0, "the afterglow clears the acted cause")
	var held := feelings.level
	part.tick(0.1)
	check_approx(feelings.level, held, "an afterglow tick leaves the fade to Kissing")
	part.reset()
	check_approx(excitement._until, 1.25, "the reset after the tick restores the cause")


## A provider with a missing required binding is skipped, and the world-only catalog entry never
## becomes a per-act provider.
func _check_missing_provider() -> void:
	var scene := _build()
	var facts: ACT_FACTS = scene["facts"]
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	var pony: FakePony = scene["pony"]
	var feelings: FakeFeelings = scene["feelings"]
	pony.remove_child(feelings)
	feelings.free()
	var part := PART.new(ctx)
	part.begin()
	check_empty(part.active_ids(), "a missing required binding keeps the provider off")
	check(not part.active_ids().has("pantyhose"),
		"the world-only catalog entry is no per-act provider")
	check_approx(excitement._until, 1.25, "a skipped provider writes nothing")
	part.reset()
	check_approx(excitement._until, 1.25, "a no-op reset changes nothing")


## The bond-stage ceiling is clamped to 0..1: an over-range peak holds at the top, an under-range
## one holds her at the floor, and a node without `_peak()` stays uncapped.
func _check_peak_cap() -> void:
	var scene := _build(2.5)
	var facts: ACT_FACTS = scene["facts"]
	var ctx: T.Context = scene["ctx"]
	var feelings: FakeFeelings = scene["feelings"]
	var part := PART.new(ctx)
	part.begin()
	facts.state = ACT_STATE.State.CLIMAX
	part.tick(10.0)
	check_approx(feelings.level, 1.0, "a bond peak above one is clamped to the top", 0.01)
	part.reset()

	scene = _build(-0.5)
	facts = scene["facts"]
	ctx = scene["ctx"]
	feelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	facts.state = ACT_STATE.State.CLIMAX
	part.tick(10.0)
	check_approx(feelings.level, 0.0, "a bond peak below zero is clamped to the floor", 0.01)
	part.reset()

	scene = _build(0.85)
	facts = scene["facts"]
	ctx = scene["ctx"]
	feelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	facts.state = ACT_STATE.State.CLIMAX
	part.tick(10.0)
	check_approx(feelings.level, 0.85, "an in-range bond peak caps the rise", 0.01)
	part.reset()

	scene = _build(0.0, false)
	facts = scene["facts"]
	ctx = scene["ctx"]
	var quiet: QuietFeelings = scene["feelings"]
	part = PART.new(ctx)
	part.begin()
	facts.state = ACT_STATE.State.CLIMAX
	part.tick(10.0)
	check_approx(quiet.level, 1.0, "a provider without a peak read is uncapped", 0.01)
	part.reset()


## The part's own loop: one injected provider state starts, ticks once and writes one action, and
## reset restores the value it saved. The providers array is the only injection seam; the part
## offers no public way to feed a provider.
func _check_fake_provider_tick() -> void:
	var scene := _build()
	var facts: ACT_FACTS = scene["facts"]
	var ctx: T.Context = scene["ctx"]
	var excitement: FakeExcitement = scene["excitement"]
	var policy := StepPolicy.new()
	var state := PART.ProviderState.new()
	state.id = "fake"
	state.policy = policy
	state.context = CONTEXT.new()
	state.binding_specs = {"excitement": [{"property": "excitement"}]}
	state.required = ["excitement"]
	var part := PART.new(ctx)
	part._providers.clear()
	part._providers.append(state)
	part.begin()
	check_eq(part.active_ids(), ["fake"], "the injected provider starts")
	check_eq(policy.started, 1, "start runs the policy once")
	check_eq(policy.ticks, 0, "start does not tick the policy")
	part.tick(0.1)
	check_eq(policy.ticks, 1, "one tick runs the policy once")
	check_approx(excitement._until, 0.75, "the tick writes its action through the binding")
	part.reset()
	check_approx(excitement._until, 1.25, "reset restores what the tick saved")
	check_empty(part.active_ids(), "reset stops the injected provider")
