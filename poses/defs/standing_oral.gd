extends "res://mods/unfplap/poses/pose_driver.gd"
## Standing oral: the standing helper composed explicitly, plus its own neck-swing delta.

const STANDING := preload("res://mods/unfplap/poses/helpers/standing_base.gd")

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

var _standing := STANDING.new()


func splits_base() -> bool:
	return _standing.splits_base()


func apply(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_standing.apply(rig, sk, weight, state)


func apply_base(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> bool:
	return _standing.apply_base(rig, sk, weight, state)


func apply_overlay(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_standing.apply_overlay(rig, sk, weight, state)


const ORAL_HEAD_COUNTER := 0.75

var _oral_config: Dictionary = {}


## The delta entry point: two neck bones share the pitch and yaw, the head counters them and takes
## the roll. A zero key set leaves the pose untouched.
func apply_delta(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_oral_config = state.get("config", {})
	if rig.neck.size() < 3:
		return
	var pitch := _oral_value("oral_pitch", 0.0) * weight
	var yaw := _oral_value("oral_yaw", 0.0) * weight
	var roll := _oral_value("oral_roll", 0.0) * weight
	if absf(pitch) + absf(yaw) + absf(roll) < 0.0001:
		return
	var right: Vector3 = rig.right_axis(sk)
	var up: Vector3 = rig.up_axis(sk)
	var forward: Vector3 = rig.forward_axis(sk)
	for i: int in 2:
		rig.rotate(sk, rig.neck[i], right, pitch * 0.5)
		rig.rotate(sk, rig.neck[i], up, yaw * 0.5)
	var head: int = rig.neck[2]
	rig.rotate(sk, head, right, -pitch * ORAL_HEAD_COUNTER)
	rig.rotate(sk, head, up, -yaw * ORAL_HEAD_COUNTER)
	rig.rotate(sk, head, forward, roll)


func _oral_value(key: String, fallback: float) -> float:
	var value: Variant = _oral_config.get(key)
	return float(value) if value != null else fallback



func spec() -> Dictionary:
	return {
		"id": CATALOG.STANDING_ORAL,
		"display_name": "Standing oral",
		"family": "standing",
		"frame": "ground",
		"asset": "poses/defs/standing_pose.json",
		"delta": "poses/defs/standing_oral.gd",
		"driver": "poses/helpers/standing_base.gd",
		"start": {"setup": "standing_place"},
		"settings_group": "standing",
		"anon": {"mode": "player_body", "profile": "standing"},
		"contact": {"kind": "mouth", "trims": "standing"},
		"camera": {"eye": "player"},
		"hands": {"path": "oral"},
		"afterglow": {"close_window": false},
		"presentation": {"lean": "standing"},
		"scene": {"frame": "ground", "requires_bed": false, "sources": [], "stool": true, "standing_free": true},
		"modifiers": {"profile": "standing"},
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"public": false,
		"offerable": false,
	}
