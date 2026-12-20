extends RefCounted
## The direct Lively Manes and Tails bridge: its existing forced tail motions answer each thrust,
## alongside the act's own mane and tail spring jolts. The pack is never edited, and a missing,
## older or switched-off copy leaves the act unchanged.

const WORLD := preload("res://mods/unfplap/world/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MOD_ID := "lively_manes_and_tails"
## The oldest pack build this bridge was verified with.
const VERIFIED_VERSION := "2.0.0"
## The pack's three existing single-tail motions, from lightest to heaviest, plus Auto and the
## two extra motions the debug override can pick.
const AUTO_MOTION := "auto"
const LIGHT_MOTION := "swish_quick"
const MEDIUM_MOTION := "swish_slow"
const STRONG_MOTION := "lash"
const MOTION_OPTIONS := ["auto", "swish_quick", "swish_slow", "lash", "surprise", "wag"]
## The weight cuts for the medium and hard motions.
const MEDIUM_AT := 0.35
const STRONG_AT := 0.68
const MIN_WEIGHT := 0.05
## The pack's tail layer node under her hair skeleton, raised so its added motion follows the
## act's own tail pose instead of being overwritten by it.
const LAYER_NAME := "LivelyManesAndTailsLayer"
const LAYER_PRIORITY := 21
## The mane-chain skeletons the pack builds under a pony's hair skeleton.
const MANE_CHAIN := "LMTMane_*"

var _gate_checked := false
var _compatible := false
var _mod_node: Node = null
var _tracked_pony: Node = null
var _tracked_hair: Skeleton3D = null

## The pinned pack and the live pack row are one gate for every caller.
static func compatible() -> bool:
	return WORLD.mods().compatible(MOD_ID, VERIFIED_VERSION)


## The Lively motion a thrust of `weight` asks for; a fixed debug choice overrides the bands.
static func motion_for(weight: float) -> String:
	var selected := str(C.lively_manes_and_tails_thrust_motion)
	if selected != AUTO_MOTION and selected in MOTION_OPTIONS:
		return selected
	if weight >= STRONG_AT:
		return STRONG_MOTION
	if weight >= MEDIUM_AT:
		return MEDIUM_MOTION
	return LIGHT_MOTION


## Keep the pack's mane-chain builder off a borrowed body before its first pass: its first build
## scans and re-skins the whole hair mesh on the main thread, which stalls for seconds on a body
## swap. The tail layer stays on the body. A missing or older pack, or a missing chain node, is a
## quiet no-op.
static func skip_mane_chains(pony: Node3D) -> void:
	if not is_instance_valid(pony) or not compatible():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var mod := tree.get_first_node_in_group(MOD_ID)
	if mod == null:
		return
	var chains: Variant = mod.get("chains")
	if chains is Node and is_instance_valid(chains) and (chains as Node).has_method("forget"):
		(chains as Node).call("forget", pony)


## Lively copies the hair skeleton's modifier callback mode onto a new mane chain only when it
## builds the chain. A chain built while the game has parked her keeps that manual mode after the
## hair skeleton resumes, so its ManeRig stays at rest while her body moves. Mirror the parent's
## current mode onto the existing chains; never force a mode over the parent's own choice. A
## missing, older or switched-off pack is a quiet no-op.
static func sync_mane_chain_modes(hair: Skeleton3D) -> void:
	if not is_instance_valid(hair) or not compatible():
		return
	_apply_mane_chain_modes(hair)


## The same act-boundary repair through the bridge's cached pack gate, so a thrust after it does
## not re-read the pack rows.
func repair_mane_chains(hair: Skeleton3D) -> void:
	if not is_instance_valid(hair) or not _is_compatible():
		return
	_apply_mane_chain_modes(hair)


static func _apply_mane_chain_modes(hair: Skeleton3D) -> void:
	var mode := hair.modifier_callback_mode_process
	var found := hair.find_children(MANE_CHAIN, "Skeleton3D", true, false)
	for node: Node in found:
		var chain := node as Skeleton3D
		if chain != null and chain.modifier_callback_mode_process != mode:
			chain.modifier_callback_mode_process = mode


## Drop the cached pack gate, node and tracked pony; call when the pack or live settings change.
func refresh() -> void:
	clear()


## Drop every cached lookup so the next thrust re-reads the pack; call when an act ends.
func clear() -> void:
	_gate_checked = false
	_compatible = false
	_mod_node = null
	_tracked_pony = null
	_tracked_hair = null


## Play one thrust's Lively tail swish for the tracked pony carrying `hair`. True when the act's
## mane and tail spring jolts may also fire; false when the pack, the toggle, the stroke or the
## pack's mane setting leaves them alone.
func thrust(hair: Skeleton3D, weight: float) -> bool:
	if not C.lively_manes_and_tails_thrust_jiggle or not _is_compatible():
		return false
	if not is_instance_valid(hair):
		return false
	var amount := clampf(weight, 0.0, 1.0)
	if amount < MIN_WEIGHT:
		return false
	var mod := _cached_mod()
	if mod == null or not mod.has_method("force") or not mod.has_method("ponies"):
		return false
	var pony := _cached_pony_for(mod, hair)
	if pony == null:
		return false
	if not bool(mod.call("force", pony, motion_for(amount))):
		return false
	_raise_layer(hair)
	return _manes_on(mod)


## The cached pack gate; only a refresh or clear makes the next call re-read it.
func _is_compatible() -> bool:
	if not _gate_checked:
		_compatible = compatible()
		_gate_checked = true
	return _compatible


## The live Lively node, cached while it stays valid and in the group; a missing or replaced node
## resolves again from the group.
func _cached_mod() -> Node:
	if is_instance_valid(_mod_node) and _mod_node.is_inside_tree() \
			and _mod_node.is_in_group(MOD_ID):
		return _mod_node
	_mod_node = _mod()
	_tracked_pony = null
	_tracked_hair = null
	return _mod_node


## The Lively-tracked pony carrying `hair`; the cache follows a body or hair-skeleton change and
## only rescans when the hair or the tracked pony stops matching.
func _cached_pony_for(mod: Node, hair: Skeleton3D) -> Node:
	if is_instance_valid(_tracked_hair) and _tracked_hair == hair \
			and is_instance_valid(_tracked_pony) and _tracked_pony.is_inside_tree() \
			and _tracked_pony.get("hair_skeleton") == hair:
		return _tracked_pony
	_tracked_pony = _pony_for(mod, hair)
	_tracked_hair = hair if _tracked_pony != null else null
	return _tracked_pony


## The live Lively node, or null when the pack is not in the tree.
func _mod() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var node := tree.get_first_node_in_group(MOD_ID)
	return node if is_instance_valid(node) else null


## The Lively-tracked pony carrying `hair`; matching the skeleton keeps the bridge off the body
## node and follows a live body change.
func _pony_for(mod: Node, hair: Skeleton3D) -> Node:
	var tracked: Variant = mod.call("ponies")
	if not tracked is Array:
		return null
	for pony: Variant in tracked as Array:
		if pony is Node and is_instance_valid(pony) and pony.get("hair_skeleton") == hair:
			return pony
	return null


## Whether Lively's own mane setting lets the act's spring jolts fire.
func _manes_on(mod: Node) -> bool:
	var config: Variant = mod.get("config")
	if config is Dictionary:
		return bool((config as Dictionary).get("manes", true))
	return true


## Let the pack's tail layer run after the act's tail modifiers while it answers a thrust.
func _raise_layer(hair: Skeleton3D) -> void:
	var layer := hair.get_node_or_null(LAYER_NAME)
	if layer is Node:
		(layer as Node).process_priority = LAYER_PRIORITY
