extends "res://mods/unfplap/tests/support/suite.gd"
## The missionary__cowgirl edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/missionary__cowgirl/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "missionary__cowgirl", {
		"from": "missionary",
		"to": "cowgirl",
		"duration": 1.0,
		"contact": "",
		"contact_kind": "hold",
		"forms": ["human"],
		"views": ["desktop"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_MISSIONARY__COWGIRL_PASS")
	finish()
