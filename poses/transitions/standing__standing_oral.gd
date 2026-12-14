extends "res://mods/unfplap/poses/transition.gd"
## The standing__standing_oral edge: one authored document, validated by the transition base at registry build.

func document() -> Dictionary:
	return {
	"id": "standing__standing_oral",
	"from": "standing",
	"to": "standing_oral",
	"requires": {
		"features": [
			"anatomy_oral"
		],
		"consent": "oral",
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
			"at": 0.55,
			"to": "mouth"
		}
	},
	"constraints": [
		"contact after base@0.55"
	],
	"events": [
		{
			"at": 0.0,
			"kind": "speech_stop"
		},
		{
			"at": 0.0,
			"kind": "viseme",
			"value": "D"
		}
		]
}
