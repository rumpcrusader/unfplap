extends "res://mods/unfplap/tests/support/suite.gd"
## The missionary__bed_facesit edge: its own document, endpoints, requirements and live channels.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/poses/transitions/missionary__bed_facesit/test_transition.gd

const CASE := preload("res://mods/unfplap/tests/poses/support/pose_case.gd")

func run() -> void:
	check(CASE.transition(self, "missionary__bed_facesit", {
		"from": "missionary",
		"to": "bed_facesit",
		"duration": 1.0,
		"contact": "face",
		"contact_kind": "switch",
		"forms": ["human"],
		"views": ["desktop"],
	}), "the transition definition checks")
	if failures == 0:
		print("POSE_TRANSITION_MISSIONARY__BED_FACESIT_PASS")
	finish()
