extends "res://mods/unfplap/tests/support/suite.gd"
## The bed_facesit definition: its own row, asset, driver, scene and presentation policy.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/bed_facesit/test_pose.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.pose(self, "bed_facesit", {
		"display_name": "Face-sit",
		"family": "bed",
		"frame": "bed",
		"settings": "missionary",
		"driver": "poses/defs/bed_facesit.gd",
		"delta": "",
		"asset_suffix": "bed_facesit_pose.json",
		"contact": "face",
		"trims": "sitting",
		"follow": false,
		"eye": "act_body",
		"hands": "facesit",
		"modifiers": "facesit",
		"lean": "forward",
		"public": false,
		"offerable": false,
		"requires_bed": true,
		"forms": ["human"],
		"views": ["desktop"],
		"start": "bed_stand_up",
	}), "the pose definition checks")
	if failures == 0:
		print("POSE_BED_FACESIT_PASS")
	finish()
