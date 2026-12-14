extends "res://mods/unfplap/tests/support/suite.gd"
## The cowgirl definition: its own row, asset, driver, scene and presentation policy.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/cowgirl/test_pose.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.pose(self, "cowgirl", {
		"display_name": "Cowgirl",
		"family": "bed",
		"frame": "bed",
		"settings": "missionary",
		"driver": "poses/defs/cowgirl.gd",
		"delta": "",
		"asset_suffix": "cowgirl_pose.json",
		"contact": "opening",
		"trims": "cowgirl",
		"follow": true,
		"eye": "act_body",
		"hands": "cowgirl",
		"modifiers": "cowgirl",
		"lean": "forward",
		"public": false,
		"offerable": false,
		"requires_bed": true,
		"forms": ["human"],
		"views": ["desktop"],
		"start": "bed_stand_up",
	}), "the pose definition checks")
	if failures == 0:
		print("POSE_COWGIRL_PASS")
	finish()
