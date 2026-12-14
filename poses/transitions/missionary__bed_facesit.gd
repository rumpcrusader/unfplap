extends "res://mods/unfplap/poses/transition.gd"
## The missionary__bed_facesit edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "missionary__bed_facesit",
	"from": "missionary",
	"to": "bed_facesit",
	"requires": {
		"forms": [
			"human"
		],
		"views": [
			"desktop"
		]
	},
	"duration": 1.0,
	"easing": "smoothstep",
	"channels": {
		"base": {
			"kind": "blend",
			"duration": 1.0
		},
		"anon": {
			"kind": "blend",
			"duration": 1.0,
			"profile": "facesit"
		},
		"contact": {
			"kind": "switch",
			"at": 0.55,
			"to": "face"
		}
	},
	"constraints": [
		"contact after base@0.55"
	]
}
