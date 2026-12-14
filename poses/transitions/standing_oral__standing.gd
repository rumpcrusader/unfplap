extends "res://mods/unfplap/poses/transition.gd"
## The standing_oral__standing edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "standing_oral__standing",
	"from": "standing_oral",
	"to": "standing",
	"requires": {
		"features": [
			"anatomy_oral"
		],
		"forms": [
			"human",
			"pony"
		],
		"views": [
			"desktop",
			"vr"
		]
	},
	"duration": 1.0,
	"easing": "smoothstep",
	"channels": {
		"base": {
			"kind": "delta",
			"duration": 1.0,
			"easing": "smoothstep"
		},
		"anon": {
			"kind": "hold"
		},
		"contact": {
			"kind": "switch",
			"at": 0.0,
			"to": "opening"
		}
	},
	"constraints": []
}
