extends "res://mods/unfplap/tests/support/suite.gd"
## The cowgirl__missionary edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/cowgirl__missionary/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "cowgirl__missionary", {
		"from": "cowgirl",
		"to": "missionary",
		"duration": 1.0,
		"contact": "",
		"contact_kind": "hold",
		"forms": ["human"],
		"views": ["desktop"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_COWGIRL__MISSIONARY_PASS")
	finish()
