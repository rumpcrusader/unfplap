extends "res://mods/unfplap/poses/pose_driver.gd"
## cowgirl: the bed helper composed explicitly with this pose's own row.

const BED := preload("res://mods/unfplap/poses/helpers/bed_base.gd")

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

var _bed := BED.new()


func _init() -> void:
	_bed.kiss_lean = true


## Debug only: the torso-lean angle the last overlay pass applied.
func debug_kiss_lean_deg() -> float:
	return _bed.debug_lean_deg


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
		"id": CATALOG.COWGIRL,
		"display_name": "Cowgirl",
		"family": "bed",
		"frame": "bed",
		"asset": "poses/defs/cowgirl_pose.json",
		"delta": "",
		"driver": "poses/defs/cowgirl.gd",
		"start": {"setup": "bed_stand_up"},
		"settings_group": "missionary",
		"anon": {"mode": "act_body", "profile": "cowgirl"},
		"contact": {"kind": "opening", "trims": "cowgirl"},
		"camera": {"eye": "act_body"},
		"hands": {"path": "cowgirl"},
		"afterglow": {"close_window": false},
		"presentation": {"lean": "forward"},
		"scene": {"frame": "bed", "requires_bed": true, "sources": ["bed_side", "cradle"], "stool": false, "standing_free": false},
		"modifiers": {"profile": "cowgirl"},
		"forms": ["human"],
		"views": ["desktop"],
		"cycle_next": "bed_facesit",
		"public": false,
		"offerable": false,
	}
