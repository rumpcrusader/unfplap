extends RefCounted
## Pure per-act tolerance. A disliked touch/talk adds distress, a liked one subtracts, and slow
## time decay forgives a little. Warnings are one-shot per act; the stop threshold ends the act.
## No scene access.

const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

var tier := "normal"
var distress := 0.0
var warning_stage := 0
var stopped := false
var last_dislike := ""
var _decay_left := 0.0


## The live rules, read at use from the config fields so a settings edit is picked up at once.
static func rules() -> Dictionary:
	return {
		"decay_amount": C.tolerance_decay_amount,
		"decay_seconds": C.decay_seconds,
		"dislike_amount": C.dislike_amount,
		"forgiving_warning": C.forgiving_warning,
		"like_relief": C.like_relief,
		"normal_cooldown_s": C.normal_cooldown_s,
		"normal_stop": C.normal_stop,
		"normal_warning_1": C.normal_warning_1,
		"normal_warning_2": C.normal_warning_2,
		"strict_cooldown_s": C.strict_cooldown_s,
		"strict_stop": C.strict_stop,
		"strict_warning": C.strict_warning,
	}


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
	distress += float(rules()["dislike_amount"])
	return event()


## Every actual liked touch/talk buys back some tolerance. It never replays an old warning.
func observe_like(_kind: String) -> void:
	if stopped:
		return
	distress = maxf(0.0, distress - float(rules()["like_relief"]))


## Slow forgiveness while the act continues. No warning is emitted by decay.
func tick(delta: float) -> void:
	if stopped:
		return
	var limits := rules()
	var period := float(limits["decay_seconds"])
	if period <= 0.0:
		return
	_decay_left += maxf(0.0, delta)
	while _decay_left >= period:
		_decay_left -= period
		distress = maxf(0.0, distress - float(limits["decay_amount"]))


func event() -> Dictionary:
	if stopped:
		return {}
	var limits := rules()
	match tier:
		"forgiving":
			if warning_stage < 1 and distress >= float(limits["forgiving_warning"]):
				warning_stage = 1
				return {"warning": 1, "distress": distress}
		"strict":
			if warning_stage < 1 and distress >= float(limits["strict_warning"]):
				warning_stage = 1
				return {"warning": 1, "distress": distress}
			if distress >= float(limits["strict_stop"]):
				stopped = true
				return {"stop": true, "distress": distress, "kind": last_dislike}
		_:
			if warning_stage < 1 and distress >= float(limits["normal_warning_1"]):
				warning_stage = 1
				return {"warning": 1, "distress": distress}
			if warning_stage < 2 and distress >= float(limits["normal_warning_2"]):
				warning_stage = 2
				return {"warning": 2, "distress": distress}
			if distress >= float(limits["normal_stop"]):
				stopped = true
				return {"stop": true, "distress": distress, "kind": last_dislike}
	return {}


## Sex-only cooldown after a stop. Forgiving never stops, so it has none.
func cooldown_seconds() -> float:
	var limits := rules()
	match tier:
		"strict":
			return float(limits["strict_cooldown_s"])
		"normal":
			return float(limits["normal_cooldown_s"])
		_:
			return 0.0
