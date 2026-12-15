extends "res://mods/unfplap/poses/pose_driver.gd"
## missionary: the bed helper composed explicitly with this pose's own row.

const BED := preload("res://mods/unfplap/poses/helpers/bed_base.gd")

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

var _bed := BED.new()


func splits_base() -> bool:
	return _bed.splits_base()


func apply(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_bed.apply(rig, sk, weight, state)


func apply_base(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> bool:
	return _bed.apply_base(rig, sk, weight, state)


func apply_overlay(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_bed.apply_overlay(rig, sk, weight, state)


func spec() -> Dictionary:
	return {
		"id": CATALOG.MISSIONARY,
		"display_name": "Missionary",
		"family": "bed",
		"frame": "bed",
		"asset": "poses/defs/missionary_pose.json",
		"delta": "",
		"driver": "poses/defs/missionary.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"anon": {"mode": "act_body", "profile": "missionary"},
		"contact": {"kind": "opening", "trims": "missionary"},
		"camera": {"eye": "act_body"},
		"hands": {"path": "missionary"},
		"afterglow": {"close_window": false},
		"presentation": {"lean": "missionary"},
		"scene": {"frame": "bed", "requires_bed": true, "sources": ["bed_side", "already_lying", "cradle"], "stool": false, "standing_free": false},
		"modifiers": {"profile": "missionary"},
		"forms": ["human", "pony"],
		"views": ["desktop"],
		"cycle_next": "cowgirl",
		"public": true,
		"offerable": true,
	}
