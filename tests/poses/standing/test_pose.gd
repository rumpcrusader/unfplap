extends "res://mods/unfplap/tests/support/suite.gd"
## The standing definition: its own row, asset, driver, scene and presentation policy.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/standing/test_pose.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.pose(self, "standing", {
		"display_name": "Standing",
		"family": "standing",
		"frame": "ground",
		"settings": "standing",
		"driver": "poses/defs/standing.gd",
		"delta": "",
		"asset_suffix": "standing_pose.json",
		"contact": "opening",
		"trims": "standing",
		"follow": true,
		"eye": "player",
		"hands": "standing",
		"modifiers": "standing",
		"lean": "standing",
		"public": true,
		"offerable": true,
		"requires_bed": false,
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"start": "standing_place",
	}), "the pose definition checks")
	if failures == 0:
		print("POSE_STANDING_PASS")
	finish()
