extends RefCounted
## Pure per-act tolerance. A disliked touch/talk adds distress, a liked one subtracts, and slow
## time decay forgives a little. Warnings are one-shot per act; the stop threshold ends the act.
## No scene access.

const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")

## The fixed neglect rules; no settings row produces them.
const DECAY_AMOUNT := 1.0
const DECAY_SECONDS := 25.0
const DISLIKE_AMOUNT := 1.0
const FORGIVING_WARNING := 4.0
const LIKE_RELIEF := 1.0
const NORMAL_STOP := 10.0
const NORMAL_WARNING_1 := 1.0
const NORMAL_WARNING_2 := 4.0
const STRICT_STOP := 3.0
const STRICT_WARNING := 1.0

var tier := "normal"
var distress := 0.0
var warning_stage := 0
var stopped := false
var last_dislike := ""
var _decay_left := 0.0


func reset(tolerance: String) -> void:
	tier = PREFERENCES.tolerance_tier(tolerance)
	distress = 0.0
	warning_stage = 0
	stopped = false
	last_dislike = ""
	_decay_left = 0.0


## Every actual disliked touch/talk adds to the meter and may produce a warning or a stop.
func observe_dislike(kind: String) -> Dictionary:
	if stopped:
		return {}
	last_dislike = kind
	distress += DISLIKE_AMOUNT
	return event()


## Every actual liked touch/talk buys back some tolerance. It never replays an old warning.
func observe_like(_kind: String) -> void:
	if stopped:
		return
	distress = maxf(0.0, distress - LIKE_RELIEF)


## Slow forgiveness while the act continues. No warning is emitted by decay.
func tick(delta: float) -> void:
	if stopped:
		return
	var period := DECAY_SECONDS
	_decay_left += maxf(0.0, delta)
	while _decay_left >= period:
		_decay_left -= period
		distress = maxf(0.0, distress - DECAY_AMOUNT)


func event() -> Dictionary:
	if stopped:
		return {}
	match tier:
		"forgiving":
			if warning_stage < 1 and distress >= FORGIVING_WARNING:
				warning_stage = 1
				return {"warning": 1, "distress": distress}
		"strict":
			if warning_stage < 1 and distress >= STRICT_WARNING:
				warning_stage = 1
				return {"warning": 1, "distress": distress}
			if distress >= STRICT_STOP:
				stopped = true
				return {"stop": true, "distress": distress, "kind": last_dislike}
		_:
			if warning_stage < 1 and distress >= NORMAL_WARNING_1:
				warning_stage = 1
				return {"warning": 1, "distress": distress}
			if warning_stage < 2 and distress >= NORMAL_WARNING_2:
				warning_stage = 2
				return {"warning": 2, "distress": distress}
			if distress >= NORMAL_STOP:
				stopped = true
				return {"stop": true, "distress": distress, "kind": last_dislike}
	return {}
