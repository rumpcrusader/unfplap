extends "res://mods/unfplap/poses/pose_driver.gd"
## standing: the standing helper composed explicitly with this pose's own row.

const STANDING := preload("res://mods/unfplap/poses/helpers/standing_base.gd")

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

var _standing := STANDING.new()


## The bake's reference row, forwarded from the shared standing helper.
static func reference_config() -> Dictionary:
	return STANDING.reference_config()


static func apply_reference(rig, sk: Skeleton3D, weight: float, config: Dictionary) -> void:
	STANDING.new().apply_reference(rig, sk, weight, config)


func splits_base() -> bool:
	return _standing.splits_base()


func apply(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_standing.apply(rig, sk, weight, state)


func apply_base(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> bool:
	return _standing.apply_base(rig, sk, weight, state)


func apply_overlay(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_standing.apply_overlay(rig, sk, weight, state)


func spec() -> Dictionary:
	return {
		"id": CATALOG.STANDING,
		"display_name": "Standing",
		"family": "standing",
		"frame": "ground",
		"asset": "poses/defs/standing_pose.json",
		"delta": "",
		"driver": "poses/defs/standing.gd",
		"start": {"setup": "standing_place"},
		"settings_group": "standing",
		"anon": {"mode": "player_body", "profile": "standing"},
		"contact": {"kind": "opening", "trims": "standing"},
		"camera": {"eye": "player"},
		"hands": {"path": "standing"},
		"afterglow": {"close_window": true},
		"presentation": {"lean": "standing"},
		"scene": {"frame": "ground", "requires_bed": false, "sources": [], "stool": true, "standing_free": true},
		"modifiers": {"profile": "standing"},
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"public": true,
		"offerable": true,
	}
