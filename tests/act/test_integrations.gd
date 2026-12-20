extends "res://mods/unfplap/tests/support/suite.gd"
## The act's integrations seam with the real Kissing bridge: begin resolves the required nodes and
## takes the Beat, one tick writes the build-up, a missing node skips the start, reset restores
## every saved value, and the bond-stage ceiling read clamps to the context's range.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_integrations.gd

const PART := preload("res://mods/unfplap/act/integrations.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## One pony body with the Kissing bridge's nodes, named as the bridge looks them up.
class FakePony extends Node3D:
	var excitement: Node = null
	var skeleton: Node = null
	var hair_skeleton: Skeleton3D = null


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


## The act-level Beat hold the bridge takes: one owner row, released exactly once.
class FakeHold extends HOLD:
	var held: Array[String] = []

	func _init() -> void:
		pass

	func hold_beat(owner: String) -> void:
		if not held.has(owner):
			held.append(owner)

	func release_beat(owner: String) -> void:
		held.erase(owner)


## The weight-shift root and hoof-tap clock the climax restores.
class FakeFidgets extends Node3D:
	var _root := 7
	var _tap_next := 0.25


## The pose read model one context value carries.
class FakeView extends RefCounted:
	var family := "bed"


## The game's registry autoload: the one row the version gate reads and the active pack switch.
class FakeModsHost extends Node:
	var rows: Array[Dictionary] = []
	var active := false
	var active_id := KISSING.MOD_ID
	var pack_rows_calls := 0

	func pack_rows() -> Array[Dictionary]:
		pack_rows_calls += 1
		return rows

	func is_active(id: String) -> bool:
		return active and id == active_id

	func api_of(_id: String) -> int:
		return 1


## The pack node Lively Manes and Tails puts in the tree; the bridge calls its public force.
class FakeLively extends Node:
	var calls: Array = []
	var tracked: Array = []
	var ponies_calls := 0

	func force(pony: Node, motion: String) -> bool:
		calls.append([pony, motion])
		return true

	func ponies() -> Array:
		ponies_calls += 1
		return tracked


## The pose handle the act's Lively seam asks for the mane and tail spring jolts.
class JoltPose extends FAKE_POSE.FakePose:
	var jolts: Array[float] = []
	var tail_jolts: Array[float] = []

	func hair_jolt(weight: float) -> void:
		jolts.append(weight)

	func tail_jolt(weight: float) -> void:
		tail_jolts.append(weight)


var _scene: Dictionary = {}
var _hold: FakeHold
var _kissing_previous := true
var _host: FakeModsHost
var _real_mods: Node


func before() -> void:
	_kissing_previous = C.kissing_reactions
	C._set_value("kissing_reactions", true)
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = FakeModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)
	_set_mod_active(true)


func teardown() -> void:
	C._set_value("kissing_reactions", _kissing_previous)
	_set_mod_active(false)
	_free_scene()
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"


## The game's registry is the bridge's one enable read: the suite installs the row the loader
## would carry for an installed and enabled Kissing pack.
func _set_mod_active(active: bool, version := "1.2.18") -> void:
	_host.active_id = KISSING.MOD_ID
	_host.active = active
	_host.rows = []
	if version.is_empty():
		return
	_host.rows.append({
		"ids": ["kissing"], "version": version, "mounted": true,
		"declared": {"kissing": {"version": version}},
	})


func run() -> void:
	_check_begin_reset()
	_check_policy_tick()
	_check_missing_required()
	_check_peak_cap()
	_check_mod_inactive()
	_check_mod_old_version()
	_check_feature_off()
	_check_lively_thrust()
	_check_lively_chain_modes()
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
	_hold = FakeHold.new()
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
	var readiness := FakeReadiness.new()
	var mare := BODY.new(pony, "", null)
	_scene = {
		"pony": pony, "excitement": excitement, "beat": beat, "skeleton": skeleton,
		"fidgets": fidgets, "feelings": feelings, "affection": affection, "mare": mare,
		"readiness": readiness,
	}
	return _scene


func _free_scene() -> void:
	var pony: Variant = _scene.get("pony")
	if pony is Node and is_instance_valid(pony):
		(pony as Node).free()
	_scene = {}


## One integrations part bound to the scene's typed handles, as the Act node binds it.
func _part(scene: Dictionary, pose: PT.Pose = null) -> PART:
	var part := PART.new()
	part.bind(scene["readiness"], scene["mare"], _hold, pose)
	return part




## begin resolves the nodes and saves the originals; reset puts every one back and is idempotent.
func _check_begin_reset() -> void:
	var scene := _build()
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var fidgets: FakeFidgets = scene["fidgets"]
	var part := _part(scene)
	part.begin()
	part.begin()
	check_approx(excitement._until, 0.0, "the start clears the game's excitement cause")
	check_approx(feelings.level, 0.4, "the start leaves her level to the act")
	check(_hold.held.has("kissing"), "the bridge takes the started excitement hold")
	check_eq(fidgets._root, -1, "the start suppresses the weight shift")
	check_approx(fidgets._tap_next, 1.0e9, "the start suppresses the hoof taps")
	part.reset()
	check_approx(excitement._until, 1.25, "reset restores the saved cause")
	check_approx(feelings.level, 0.4, "reset restores the saved level")
	check_eq(fidgets._root, 7, "reset restores the saved weight shift")
	check_approx(fidgets._tap_next, 0.25, "reset restores the saved hoof-tap clock")
	check_empty(_hold.held, "reset gives the excitement hold back")
	part.reset()
	check_approx(excitement._until, 1.25, "reset is idempotent")


## One live tick writes through the resolved nodes; the climax restores the fidgets, the afterglow
## hands the fade back and suppresses them again.
func _check_policy_tick() -> void:
	var scene := _build()
	var readiness: FakeReadiness = scene["readiness"]
	var excitement: FakeExcitement = scene["excitement"]
	var feelings: FakeFeelings = scene["feelings"]
	var fidgets: FakeFidgets = scene["fidgets"]
	var part := _part(scene)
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
	var excitement: FakeExcitement = scene["excitement"]
	var pony: FakePony = scene["pony"]
	var feelings: FakeFeelings = scene["feelings"]
	pony.remove_child(feelings)
	feelings.free()
	var part := _part(scene)
	part.begin()
	check_empty(_hold.held, "a missing required node takes no hold")
	check_approx(excitement._until, 1.25, "a skipped bridge writes nothing")
	part.tick(0.1, true)
	check_approx(excitement._until, 1.25, "a skipped bridge ticks nothing")
	part.reset()
	check_approx(excitement._until, 1.25, "a no-op reset changes nothing")


## The bond-stage ceiling is clamped to 0..1: an over-range peak holds at the top, an under-range
## one holds her at the floor, and a node without `_peak()` stays uncapped.
func _check_peak_cap() -> void:
	var scene := _build(2.5)
	var feelings: FakeFeelings = scene["feelings"]
	var part := _part(scene)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 1.0, "a bond peak above one is clamped to the top", 0.01)
	part.reset()

	scene = _build(-0.5)
	feelings = scene["feelings"]
	part = _part(scene)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 0.0, "a bond peak below zero is clamped to the floor", 0.01)
	part.reset()

	scene = _build(0.85)
	feelings = scene["feelings"]
	part = _part(scene)
	part.begin()
	part.tick(10.0, true)
	check_approx(feelings.level, 0.85, "an in-range bond peak caps the rise", 0.01)
	part.reset()

	scene = _build(0.0, false)
	var quiet: QuietFeelings = scene["feelings"]
	part = _part(scene)
	part.begin()
	part.tick(10.0, true)
	check_approx(quiet.level, 1.0, "feelings without a peak read are uncapped", 0.01)
	part.reset()


## The mod-active gate: an act with Kissing switched off writes nothing until a live settings
## edit starts it.
func _check_mod_inactive() -> void:
	var scene := _build()
	var excitement: FakeExcitement = scene["excitement"]
	_set_mod_active(false)
	var part := _part(scene)
	part.begin()
	check_approx(excitement._until, 1.25, "an inactive mod writes nothing")
	check_empty(_hold.held, "an inactive mod takes no hold")
	_set_mod_active(true)
	part.apply_live_settings()
	check_approx(excitement._until, 0.0, "a live enable starts the bridge")
	check(_hold.held.has("kissing"), "a live enable takes the hold")
	part.reset()
	check_empty(_hold.held, "reset after a live enable gives the hold back")


## A readable but older pack is the same quiet no-op as a switched-off one; a live upgrade at the
## verified version starts the bridge.
func _check_mod_old_version() -> void:
	var scene := _build()
	var excitement: FakeExcitement = scene["excitement"]
	_set_mod_active(true, "1.2.17")
	var part := _part(scene)
	part.begin()
	check_approx(excitement._until, 1.25, "an older mod writes nothing")
	check_empty(_hold.held, "an older mod takes no hold")
	_set_mod_active(true, "1.2.18")
	part.apply_live_settings()
	check_approx(excitement._until, 0.0, "the verified version starts the bridge")
	check(_hold.held.has("kissing"), "the verified version takes the hold")
	part.reset()
	check_empty(_hold.held, "reset after the verified version gives the hold back")


## The feature flag gates the start the same way.
func _check_feature_off() -> void:
	var scene := _build()
	var excitement: FakeExcitement = scene["excitement"]
	C._set_value("kissing_reactions", false)
	var part := _part(scene)
	part.begin()
	check_approx(excitement._until, 1.25, "the feature flag keeps the bridge off")
	C._set_value("kissing_reactions", true)
	part.apply_live_settings()
	check_approx(excitement._until, 0.0, "a live enable starts the flagged bridge")
	part.reset()


## One thrust reaches the unedited Lively pack's force and the pose's mane and tail spring jolts; the
## debug flag and a missing pack leave all three alone.
func _check_lively_thrust() -> void:
	var scene := _build()
	var pony: FakePony = scene["pony"]
	var hair := Skeleton3D.new()
	hair.name = "HairSkeleton"
	pony.add_child(hair)
	pony.hair_skeleton = hair
	var pose := JoltPose.new()
	var part := _part(scene, pose)
	var previous := C.lively_manes_and_tails_thrust_jiggle
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	_set_lively_active("2.0.0")
	var lively := FakeLively.new()
	lively.name = "LivelyManesAndTails"
	lively.add_to_group("lively_manes_and_tails")
	lively.tracked = [pony]
	root.add_child(lively)
	var rows_before := _host.pack_rows_calls
	var ponies_before := lively.ponies_calls
	part.begin()
	part.thrust(0.6)
	check_eq(lively.calls.size(), 1, "a thrust calls the Lively pack once")
	check_eq(lively.calls[0][1], "swish_slow", "the bridge uses the pack's medium swish")
	check_eq(pose.jolts.size(), 1, "a thrust asks the pose for the mane spring jolt")
	check_approx(pose.jolts[0], 0.6, "the mane spring jolt takes the thrust weight")
	check_eq(pose.tail_jolts.size(), 1, "a thrust asks the pose for the tail spring")
	check_approx(pose.tail_jolts[0], 0.6, "the tail spring takes the thrust weight")
	check_eq(_host.pack_rows_calls - rows_before, 1,
		"the first thrust reads the Lively pack gate once")
	check_eq(lively.ponies_calls - ponies_before, 1,
		"the first thrust resolves the Lively pony once")
	part.thrust(0.6)
	part.thrust(0.6)
	check_eq(_host.pack_rows_calls - rows_before, 1,
		"repeated thrusts reuse the Lively pack gate")
	check_eq(lively.ponies_calls - ponies_before, 1,
		"repeated thrusts reuse the tracked Lively pony")
	check_eq(lively.calls.size(), 3, "every repeated thrust still reaches the pack")
	part.apply_live_settings()
	part.thrust(0.6)
	check_eq(_host.pack_rows_calls - rows_before, 2,
		"a live settings edit refreshes the Lively pack gate")
	check_eq(lively.ponies_calls - ponies_before, 2,
		"a live settings edit refreshes the tracked Lively pony")
	part.reset()
	part.thrust(0.6)
	check_eq(_host.pack_rows_calls - rows_before, 3,
		"reset clears the cached Lively pack gate")
	check_eq(lively.ponies_calls - ponies_before, 3,
		"reset clears the cached Lively pony")
	lively.calls.clear()
	pose.jolts.clear()
	pose.tail_jolts.clear()
	C._set_value("lively_manes_and_tails_thrust_jiggle", false)
	part.thrust(0.6)
	check_empty(lively.calls, "the debug switch stops the Lively reaction")
	check_empty(pose.jolts, "the debug switch stops the mane spring jolt")
	check_empty(pose.tail_jolts, "the debug switch stops the tail spring")
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	lively.get_parent().remove_child(lively)
	lively.free()
	part.thrust(0.6)
	check_empty(pose.jolts, "a missing Lively pack leaves the mane spring jolt alone")
	check_empty(pose.tail_jolts, "a missing Lively pack leaves the tail spring alone")
	C._set_value("lively_manes_and_tails_thrust_jiggle", previous)
	_set_mod_active(false)


## The act boundary repairs Lively's copied mane-chain mode even with the thrust reactions off,
## re-syncs at exit, and follows a body swap to the new hair skeleton.
func _check_lively_chain_modes() -> void:
	var scene := _build()
	var pony: FakePony = scene["pony"]
	var hair := Skeleton3D.new()
	hair.name = "HairSkeleton"
	hair.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	pony.add_child(hair)
	pony.hair_skeleton = hair
	var chain := Skeleton3D.new()
	chain.name = "LMTMane_mane"
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	hair.add_child(chain)
	var previous := C.lively_manes_and_tails_thrust_jiggle
	C._set_value("lively_manes_and_tails_thrust_jiggle", false)
	_set_lively_active("2.0.0")
	var part := _part(scene)
	part.begin()
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS,
		"act begin repairs a parked mane chain with the reactions off")
	hair.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	part.reset()
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"act exit puts the mane chain back on the hair skeleton's mode")
	var changed := Skeleton3D.new()
	changed.name = "ChangedHair"
	changed.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	pony.add_child(changed)
	var changed_chain := Skeleton3D.new()
	changed_chain.name = "LMTMane_mane"
	changed_chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	changed.add_child(changed_chain)
	pony.hair_skeleton = changed
	part.begin()
	check_eq(changed_chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS,
		"a body rebind repairs the new hair skeleton's mane chain")
	part.reset()
	C._set_value("lively_manes_and_tails_thrust_jiggle", previous)
	_set_mod_active(false)


## The game's registry row for the Lively pack, matching its own active id.
func _set_lively_active(version: String, active := true) -> void:
	_host.active_id = "lively_manes_and_tails"
	_host.active = active
	_host.rows = []
	if version.is_empty():
		return
	_host.rows.append({
		"ids": ["lively_manes_and_tails"], "version": version, "mounted": true,
		"declared": {"lively_manes_and_tails": {"version": version}},
	})
