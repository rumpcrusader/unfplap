extends Node
## Drives the hair-only thrust wave on Lively Manes and Tails' built mane chains. It finds those
## chain skeletons under the hair skeleton and attaches one wave modifier after each chain's
## ManeRig, so the mane mesh jolts while the body's neck and head stay still.

const MANE_WAVE := preload("res://mods/unfplap/poses/mane_wave.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const LIVELY_MANES_AND_TAILS := preload("res://mods/unfplap/integrations/lively_manes_and_tails.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MANE_SKELETON := "LMTMane_*"
const WAVE_NODE := "UnfplapManeWave"
const WAVE_META := &"unfplap_mane_wave"
const WAVE_PRIORITY := 20

var mare: Node3D
var _helpers: Array = []
var _scan_wait := 0.0
var _hair_mode := -1


func _physics_process(delta: float) -> void:
	PERF.begin("hair_jolt")
	_prune()
	_sync_mode()
	if _helpers.is_empty():
		_scan_wait -= delta
		if _scan_wait <= 0.0:
			_scan_wait = 0.5
			_sync_helpers()
	else:
		_push_settings()
	PERF.end("hair_jolt")


func _exit_tree() -> void:
	_clear_helpers()


## Start or refresh the thrust wave on every mane chain.
func thrust(weight: float) -> void:
	if not is_instance_valid(mare):
		return
	if _helpers.is_empty():
		_sync_helpers()
	_push_settings()
	if _helpers.is_empty() and weight > 0.0:
		_sync_helpers()
		_push_settings()
	for helper: Variant in _helpers:
		if is_instance_valid(helper):
			helper.call("thrust", weight)


## The pose-change hook: a new family or profile drops the wave and rescans the mane chains.
func pose_changed(view: POSE_VIEW) -> void:
	if view == null:
		return
	for helper: Variant in _helpers:
		if is_instance_valid(helper):
			helper.call("reset")


func _sync_helpers() -> void:
	var hair := get_parent() as Skeleton3D
	if hair == null or not is_instance_valid(mare):
		return
	_hair_mode = hair.modifier_callback_mode_process
	LIVELY_MANES_AND_TAILS.sync_mane_chain_modes(hair)
	var found := hair.find_children(MANE_SKELETON, "Skeleton3D", true, false)
	for node: Node in found:
		var chain := node as Skeleton3D
		if chain == null or chain.has_meta(WAVE_META):
			continue
		var wave: SkeletonModifier3D = MANE_WAVE.new()
		wave.name = WAVE_NODE
		wave.process_priority = WAVE_PRIORITY
		wave.set("pony", mare)
		chain.set_meta(WAVE_META, true)
		chain.add_child(wave)
		_helpers.append(wave)
	_push_settings()


func _prune() -> void:
	for i: int in range(_helpers.size() - 1, -1, -1):
		if not is_instance_valid(_helpers[i]):
			_helpers.remove_at(i)


func _sync_mode() -> void:
	if _helpers.is_empty():
		return
	var hair := get_parent() as Skeleton3D
	if hair == null:
		return
	var mode := hair.modifier_callback_mode_process
	if mode == _hair_mode:
		return
	_hair_mode = mode
	LIVELY_MANES_AND_TAILS.sync_mane_chain_modes(hair)


func _push_settings() -> void:
	var gain := float(C.lively_manes_and_tails_thrust_mane_strength)
	var duration := float(C.lively_manes_and_tails_thrust_duration)
	var pattern := str(C.lively_manes_and_tails_thrust_mane_pattern)
	for helper: Variant in _helpers:
		if is_instance_valid(helper):
			helper.set("gain", gain)
			helper.set("duration", duration)
			helper.set("pattern", pattern)


func _clear_helpers() -> void:
	for helper: Variant in _helpers:
		if not is_instance_valid(helper):
			continue
		var parent := (helper as Node).get_parent()
		if parent != null:
			parent.remove_meta(WAVE_META)
		(helper as Node).queue_free()
	_helpers.clear()
