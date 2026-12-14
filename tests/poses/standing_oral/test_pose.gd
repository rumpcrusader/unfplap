extends "res://mods/unfplap/tests/support/suite.gd"
## The standing_oral definition: its own row, asset, driver, scene and presentation policy.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/standing_oral/test_pose.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.pose(self, "standing_oral", {
		"display_name": "Standing oral",
		"family": "standing",
		"frame": "ground",
		"settings": "standing",
		"driver": "poses/helpers/standing_base.gd",
		"delta": "poses/defs/standing_oral.gd",
		"asset_suffix": "standing_pose.json",
		"contact": "mouth",
		"trims": "standing",
		"follow": true,
		"eye": "player",
		"hands": "oral",
		"modifiers": "standing",
		"lean": "standing",
		"public": false,
		"offerable": false,
		"requires_bed": false,
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
		"start": "standing_place",
	}), "the pose definition checks")
	if failures == 0:
		print("POSE_STANDING_ORAL_PASS")
	finish()
