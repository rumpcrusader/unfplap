extends "res://mods/unfplap/tests/support/suite.gd"
## The bed_facesit__missionary edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/bed_facesit__missionary/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "bed_facesit__missionary", {
		"from": "bed_facesit",
		"to": "missionary",
		"duration": 1.0,
		"contact": "opening",
		"contact_kind": "switch",
		"forms": ["human"],
		"views": ["desktop"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_BED_FACESIT__MISSIONARY_PASS")
	finish()
