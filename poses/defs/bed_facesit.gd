extends "res://mods/unfplap/poses/pose_driver.gd"
## bed_facesit: the bed helper composed explicitly with this pose's own row.

const BED := preload("res://mods/unfplap/poses/helpers/bed_base.gd")

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

var _bed := BED.new()


func _init() -> void:
	_bed.hold_head = true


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
		"id": CATALOG.BED_FACESIT,
		"display_name": "Face-sit",
		"family": "bed",
		"frame": "bed",
		"asset": "poses/defs/bed_facesit_pose.json",
		"delta": "",
		"driver": "poses/defs/bed_facesit.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"anon": {"mode": "act_body", "profile": "facesit"},
		"contact": {"kind": "face", "trims": "sitting", "follow": false},
		"camera": {"eye": "act_body"},
		"hands": {"path": "facesit"},
		"afterglow": {"close_window": false},
		"presentation": {"lean": "forward"},
		"scene": {"frame": "bed", "requires_bed": true, "sources": [], "stool": false, "standing_free": false},
		"modifiers": {"profile": "facesit"},
		"forms": ["human"],
		"views": ["desktop"],
		"cycle_next": "missionary",
		"public": false,
		"offerable": false,
	}
