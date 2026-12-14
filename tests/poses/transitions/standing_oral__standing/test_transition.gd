extends "res://mods/unfplap/tests/support/suite.gd"
## The standing_oral__standing edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/standing_oral__standing/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "standing_oral__standing", {
		"from": "standing_oral",
		"to": "standing",
		"duration": 1.0,
		"contact": "opening",
		"contact_kind": "switch",
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_STANDING_ORAL__STANDING_PASS")
	finish()
