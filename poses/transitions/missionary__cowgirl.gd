extends "res://mods/unfplap/poses/transition.gd"
## The missionary__cowgirl edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "missionary__cowgirl",
	"from": "missionary",
	"to": "cowgirl",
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
			"profile": "cowgirl"
		},
		"contact": {
			"kind": "hold"
		}
	}
}
