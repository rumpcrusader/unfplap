extends "res://mods/unfplap/poses/transition.gd"
## The cowgirl__missionary edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "cowgirl__missionary",
	"from": "cowgirl",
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
			"kind": "hold"
		}
	}
}
