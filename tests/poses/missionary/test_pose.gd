extends "res://mods/unfplap/tests/support/suite.gd"
## The missionary definition: its own row, asset, driver, scene and presentation policy.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/missionary/test_pose.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.pose(self, "missionary", {
		"display_name": "Missionary",
		"family": "bed",
		"frame": "bed",
		"settings": "missionary",
		"driver": "poses/defs/missionary.gd",
		"delta": "",
		"asset_suffix": "missionary_pose.json",
		"contact": "opening",
		"trims": "missionary",
		"follow": true,
		"eye": "act_body",
		"hands": "missionary",
		"modifiers": "missionary",
		"lean": "missionary",
		"public": true,
		"offerable": true,
		"requires_bed": true,
		"forms": ["human", "pony"],
		"views": ["desktop"],
		"start": "bed_stand_up",
	}), "the pose definition checks")
	if failures == 0:
		print("POSE_MISSIONARY_PASS")
	finish()
