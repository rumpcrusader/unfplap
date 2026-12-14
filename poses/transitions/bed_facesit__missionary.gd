extends "res://mods/unfplap/poses/transition.gd"
## The bed_facesit__missionary edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "bed_facesit__missionary",
	"from": "bed_facesit",
	"to": "missionary",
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
			"profile": "missionary"
		},
		"contact": {
			"kind": "switch",
			"at": 0.0,
			"to": "opening"
		}
	}
}
