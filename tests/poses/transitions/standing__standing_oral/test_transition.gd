extends "res://mods/unfplap/tests/support/suite.gd"
## The standing__standing_oral edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/standing__standing_oral/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "standing__standing_oral", {
		"from": "standing",
		"to": "standing_oral",
		"duration": 1.0,
		"contact": "mouth",
		"contact_kind": "switch",
		"forms": ["human", "pony"],
		"views": ["desktop", "vr"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_STANDING__STANDING_ORAL_PASS")
	finish()
