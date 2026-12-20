extends "res://mods/unfplap/tests/support/suite.gd"
## The Lively Manes and Tails direct bridge: the pack gate, the existing motion choice, the
## threshold and debug flag, the runtime layer order and the pack's mane setting.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_lively_manes_and_tails.gd

const BRIDGE := preload("res://mods/unfplap/integrations/lively_manes_and_tails.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## The game's registry autoload: one installed Lively pack row and its active switch.
class FakeModsHost extends Node:
	var version := "2.0.0"
	var active := true
	var pack_rows_calls := 0

	func pack_rows() -> Array[Dictionary]:
		pack_rows_calls += 1
		if version.is_empty():
			return []
		return [{"ids": ["lively_manes_and_tails"], "version": version, "mounted": true,
			"declared": {"lively_manes_and_tails": {"version": version}}}]

	func is_active(query: String) -> bool:
		return active and query == "lively_manes_and_tails"

	func api_of(query: String) -> int:
		return 1 if query == "lively_manes_and_tails" else 0


## One pony node carrying the hair skeleton and the pack's tail layer the bridge touches.
class FakePony extends Node3D:
	var hair_skeleton: Skeleton3D = null


## The unmodified pack's node: only its public group, force method, config and layer name are used.
class FakeLively extends Node:
	var config: Dictionary = {"manes": true}
	var calls: Array = []
	var tracked: Array = []
	var accept := true
	var ponies_calls := 0
	var chains: Node = null

	func force(pony: Node, motion: String) -> bool:
		calls.append([pony, motion])
		return accept

	func ponies() -> Array:
		ponies_calls += 1
		return tracked


class FakeChains extends Node:
	var forgotten: Array = []

	func forget(pony: Node) -> void:
		forgotten.append(pony)


var _host: FakeModsHost
var _real_mods: Node
var _previous := true
var _previous_motion := "auto"
var _pony: FakePony
var _mod: FakeLively
var _layer: Node


func before() -> void:
	_previous = C.lively_manes_and_tails_thrust_jiggle
	_previous_motion = C.lively_manes_and_tails_thrust_motion
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	C._set_value("lively_manes_and_tails_thrust_motion", "auto")
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = FakeModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)


func teardown() -> void:
	C._set_value("lively_manes_and_tails_thrust_jiggle", _previous)
	C._set_value("lively_manes_and_tails_thrust_motion", _previous_motion)
	_free_scene()
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"


func run() -> void:
	_check_compatible()
	_check_motion()
	_check_thrust()
	_check_cache_recovery()
	_check_gates()
	_check_skip_mane_chains()
	_check_mane_chain_modes()
	if failures == 0:
		print("LIVELY_MANES_AND_TAILS_PASS")
	finish()


func _check_compatible() -> void:
	check_eq(BRIDGE.VERIFIED_VERSION, "2.0.0", "the bridge pins the pack build it was verified with")
	_host.version = "1.9.9"
	check(not BRIDGE.compatible(), "an older Lively pack stays off")
	_host.version = "2.0.0"
	check(BRIDGE.compatible(), "the verified Lively pack runs")
	_host.version = "2.0.1"
	check(BRIDGE.compatible(), "a newer Lively pack keeps running")
	_host.version = "2.0.0"
	_host.active = false
	check(not BRIDGE.compatible(), "a switched-off Lively pack stays off")
	_host.active = true
	_host.version = ""
	check(not BRIDGE.compatible(), "a Lively pack with no readable version stays off")
	_host.version = "dev"
	check(not BRIDGE.compatible(), "a Lively pack with an unreadable version stays off")
	_host.version = "2.0.0"


func _check_motion() -> void:
	C._set_value("lively_manes_and_tails_thrust_motion", "auto")
	check_eq(BRIDGE.motion_for(0.2), "swish_quick", "a light thrust takes the quick swish")
	check_eq(BRIDGE.motion_for(BRIDGE.MEDIUM_AT - 0.01), "swish_quick",
		"below the medium cut the quick swish holds")
	check_eq(BRIDGE.motion_for(BRIDGE.MEDIUM_AT), "swish_slow",
		"the medium motion starts at its cut")
	check_eq(BRIDGE.motion_for(0.5), "swish_slow", "a medium thrust takes the slow swish")
	check_eq(BRIDGE.motion_for(BRIDGE.STRONG_AT - 0.01), "swish_slow",
		"below the hard cut the slow swish holds")
	check_eq(BRIDGE.motion_for(BRIDGE.STRONG_AT), "lash", "the hard motion starts at its cut")
	check_eq(BRIDGE.motion_for(0.9), "lash", "a hard thrust takes the stronger whip")
	for motion: String in ["swish_quick", "swish_slow", "lash", "surprise", "wag"]:
		C._set_value("lively_manes_and_tails_thrust_motion", motion)
		check_eq(BRIDGE.motion_for(0.2), motion,
			"the fixed %s choice overrides the light band" % motion)
		check_eq(BRIDGE.motion_for(1.0), motion,
			"the fixed %s choice overrides the heavy band" % motion)
	C._set_value("lively_manes_and_tails_thrust_motion", "auto")


func _build_scene() -> void:
	_free_scene()
	_pony = FakePony.new()
	_pony.name = "LivelyMare"
	var hair := Skeleton3D.new()
	hair.name = "HairSkeleton"
	_pony.add_child(hair)
	_pony.hair_skeleton = hair
	_layer = Node.new()
	_layer.name = "LivelyManesAndTailsLayer"
	_layer.process_priority = 0
	hair.add_child(_layer)
	root.add_child(_pony)
	_mod = FakeLively.new()
	_mod.name = "LivelyManesAndTails"
	_mod.add_to_group("lively_manes_and_tails")
	_mod.tracked = [_pony]
	root.add_child(_mod)


func _free_scene() -> void:
	for node: Node in [_pony, _mod]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
	_pony = null
	_mod = null
	_layer = null


func _check_thrust() -> void:
	_host.version = "2.0.0"
	_host.active = true
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	_build_scene()
	var bridge := BRIDGE.new()
	var hair := _pony.hair_skeleton
	var rows_before := _host.pack_rows_calls
	var ponies_before := _mod.ponies_calls
	check(bridge.thrust(hair, 0.5), "a live pack and thrust allow the spring jolts")
	check_eq(_mod.calls.size(), 1, "one thrust calls the pack once")
	check_eq(_mod.calls[0][1], "swish_slow", "a medium thrust plays the pack's slow swish")
	check_eq(_host.pack_rows_calls - rows_before, 1, "the first thrust reads the pack gate once")
	check_eq(_mod.ponies_calls - ponies_before, 1,
		"the first thrust resolves the tracked pony once")
	check_eq(_layer.process_priority, 21, "the pack's layer runs after the act's tail modifiers")
	check(bridge.thrust(hair, 0.9), "a hard thrust also allows the spring jolts")
	check_eq(_mod.calls[1][1], "lash", "the hard thrust plays the pack's stronger whip")
	check(bridge.thrust(hair, 0.2), "a light thrust also allows the spring jolts")
	check_eq(_mod.calls[2][1], "swish_quick", "the light thrust plays the pack's quick swish")
	C._set_value("lively_manes_and_tails_thrust_motion", "wag")
	check(bridge.thrust(hair, 0.2), "a fixed motion still allows the spring jolts")
	check_eq(_mod.calls[3][1], "wag", "the fixed motion overrides the weight band at use")
	C._set_value("lively_manes_and_tails_thrust_motion", "auto")
	check_eq(_host.pack_rows_calls - rows_before, 1,
		"repeated thrusts reuse the cached pack gate")
	check_eq(_mod.ponies_calls - ponies_before, 1,
		"repeated thrusts reuse the tracked pony")
	bridge.refresh()
	check(bridge.thrust(hair, 0.5), "a refreshed bridge still answers a thrust")
	check_eq(_host.pack_rows_calls - rows_before, 2, "refresh re-reads the pack gate")
	check_eq(_mod.ponies_calls - ponies_before, 2, "refresh re-resolves the tracked pony")
	var calls_before := _mod.calls.size()
	check(not bridge.thrust(hair, 0.01), "a tiny stroke leaves the pack and the mane alone")
	check_eq(_mod.calls.size(), calls_before, "a tiny stroke calls nothing")
	_mod.config["manes"] = false
	check(not bridge.thrust(hair, 0.5), "Lively's manes setting keeps the spring jolts off")
	check_eq(_mod.calls.size(), calls_before + 1, "the tail reaction still reaches the pack")
	_mod.config["manes"] = true
	_mod.accept = false
	check(not bridge.thrust(hair, 0.5), "a refused pack motion asks for no spring jolt")
	_mod.accept = true


func _check_cache_recovery() -> void:
	_host.version = "2.0.0"
	_host.active = true
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	_build_scene()
	var bridge := BRIDGE.new()
	var hair := _pony.hair_skeleton
	check(bridge.thrust(hair, 0.5), "a thrust warms the cache")
	var changed_hair := Skeleton3D.new()
	changed_hair.name = "ChangedHair"
	_pony.add_child(changed_hair)
	var changed_layer := Node.new()
	changed_layer.name = "LivelyManesAndTailsLayer"
	changed_hair.add_child(changed_layer)
	_pony.hair_skeleton = changed_hair
	var ponies_before := _mod.ponies_calls
	check(bridge.thrust(changed_hair, 0.5), "a changed hair skeleton still reaches the pony")
	check_eq(_mod.ponies_calls, ponies_before + 1,
		"a hair skeleton change rescans the tracked pony")
	check_eq(_mod.calls.back()[0], _pony, "the changed hair resolves to her pony")
	check_eq(changed_layer.process_priority, 21,
		"the changed hair's layer is raised for the thrust")
	var other := FakePony.new()
	other.name = "OtherLivelyMare"
	var other_hair := Skeleton3D.new()
	other_hair.name = "OtherHair"
	other.add_child(other_hair)
	other.hair_skeleton = other_hair
	root.add_child(other)
	_mod.tracked = [other]
	ponies_before = _mod.ponies_calls
	check(bridge.thrust(other_hair, 0.5), "a new body carrying the hair still resolves")
	check_eq(_mod.ponies_calls, ponies_before + 1, "a body change rescans the tracked pony")
	check_eq(_mod.calls.back()[0], other, "the new body is the one forced")
	other.get_parent().remove_child(other)
	other.free()
	if _mod.get_parent() != null:
		_mod.get_parent().remove_child(_mod)
	_mod.free()
	_mod = null
	var rows_before := _host.pack_rows_calls
	check(not bridge.thrust(changed_hair, 0.5), "a missing pack node stays off")
	check_eq(_host.pack_rows_calls, rows_before,
		"a missing pack node does not re-read the cached gate")
	_mod = FakeLively.new()
	_mod.name = "LivelyManesAndTailsReplacement"
	_mod.add_to_group("lively_manes_and_tails")
	_mod.tracked = [_pony]
	root.add_child(_mod)
	var replacement_ponies := _mod.ponies_calls
	check(bridge.thrust(changed_hair, 0.5), "a replaced pack node resolves from the group")
	check_eq(_host.pack_rows_calls, rows_before,
		"a replaced pack node keeps the cached pack gate")
	check_eq(_mod.ponies_calls, replacement_ponies + 1,
		"a replaced pack node rescans its ponies")
	check_eq(_mod.calls.back()[0], _pony, "the replacement node reaches her pony")


## A freshly spawned borrowed body stays out of the pack's mane-chain builder; the pack's gate
## and a missing chain node leave the call a quiet no-op.
func _check_skip_mane_chains() -> void:
	_host.version = "2.0.0"
	_host.active = true
	_build_scene()
	var chains := FakeChains.new()
	chains.name = "LivelyManesAndTailsChains"
	_mod.add_child(chains)
	_mod.chains = chains
	BRIDGE.skip_mane_chains(_pony)
	check_eq(chains.forgotten.size(), 1, "a borrowed body is dropped from the mane-chain builder")
	check_same(chains.forgotten[0], _pony, "the pack is asked to forget that borrowed body")
	chains.forgotten.clear()
	_host.version = "1.9.9"
	BRIDGE.skip_mane_chains(_pony)
	check_empty(chains.forgotten, "an older Lively pack is not asked to forget the body")
	_host.version = "2.0.0"
	_host.active = false
	BRIDGE.skip_mane_chains(_pony)
	check_empty(chains.forgotten, "a switched-off Lively pack is not asked to forget the body")
	_host.active = true
	_mod.chains = null
	BRIDGE.skip_mane_chains(_pony)
	_mod.remove_from_group("lively_manes_and_tails")
	_mod.chains = chains
	BRIDGE.skip_mane_chains(_pony)
	check_empty(chains.forgotten, "a missing pack node leaves the body alone")


## A chain Lively built while the game had parked her follows the hair skeleton's mode again,
## without forcing a mode over the parent or touching unrelated skeletons.
func _check_mane_chain_modes() -> void:
	_host.version = "2.0.0"
	_host.active = true
	_build_scene()
	var hair := _pony.hair_skeleton
	var chain := Skeleton3D.new()
	chain.name = "LMTMane_mane"
	hair.add_child(chain)
	var other := Skeleton3D.new()
	other.name = "OtherMane"
	hair.add_child(other)
	hair.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	other.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	BRIDGE.sync_mane_chain_modes(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS,
		"a parked mane chain follows a resumed hair skeleton")
	check_eq(other.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"an unrelated skeleton keeps its mode")
	hair.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	BRIDGE.sync_mane_chain_modes(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"the chain follows a parent parked again")
	var bridge := BRIDGE.new()
	bridge.refresh()
	hair.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var rows_before := _host.pack_rows_calls
	bridge.repair_mane_chains(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS,
		"the act-boundary repair follows the parent's mode")
	check_eq(_host.pack_rows_calls, rows_before + 1, "the act-boundary repair reads the pack gate once")
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_host.version = "1.9.9"
	bridge.refresh()
	bridge.repair_mane_chains(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"an older Lively pack leaves the chain alone")
	check_eq(_host.pack_rows_calls, rows_before + 2, "a refresh re-reads the pack gate once")
	bridge.repair_mane_chains(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"the cached off gate keeps the chain alone")
	check_eq(_host.pack_rows_calls, rows_before + 2,
		"the cached off gate keeps the chain alone without a reread")
	_host.version = "2.0.0"
	BRIDGE.sync_mane_chain_modes(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS,
		"a static repair checks the live pack gate")
	chain.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_host.active = false
	BRIDGE.sync_mane_chain_modes(hair)
	check_eq(chain.modifier_callback_mode_process,
		Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL,
		"a switched-off pack leaves the chain alone")
	_host.active = true


func _check_gates() -> void:
	_build_scene()
	var bridge := BRIDGE.new()
	var hair := _pony.hair_skeleton
	C._set_value("lively_manes_and_tails_thrust_jiggle", false)
	check(not bridge.thrust(hair, 0.5), "the debug switch keeps the bridge off")
	check_empty(_mod.calls, "the debug switch calls no pack motion")
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	_host.version = "1.9.9"
	bridge.refresh()
	check(not bridge.thrust(hair, 0.5), "an older pack stays off")
	var rows_before := _host.pack_rows_calls
	_host.version = "2.0.0"
	check(not bridge.thrust(hair, 0.5), "the gate stays cached until refreshed")
	check_eq(_host.pack_rows_calls, rows_before, "a cached off gate calls no pack rows again")
	_host.active = false
	bridge.refresh()
	check(not bridge.thrust(hair, 0.5), "a switched-off pack stays off")
	_host.active = true
	bridge.refresh()
	check(bridge.thrust(hair, 0.5), "the enabled pack runs again after refresh")
	_mod.calls.clear()
	C._set_value("lively_manes_and_tails_thrust_jiggle", false)
	check(not bridge.thrust(hair, 0.5), "the live debug switch stops a warm bridge")
	check_empty(_mod.calls, "the live debug switch calls no pack motion")
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)
	if _mod.get_parent() != null:
		_mod.get_parent().remove_child(_mod)
	_mod.free()
	_mod = null
	check(not bridge.thrust(hair, 0.5), "a missing pack node stays off")
