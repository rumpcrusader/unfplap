extends Node
## The ten-second aftercare beat. It is parented to the mare's body and driven by a tween, so it
## outlives the Act without an engine frame callback in this module.

const TAIL := preload("../pose/tail_pose.gd")
const WORLD := preload("../../world/api.gd")
const LOG := preload("../../shared/log.gd")

## The node's name, so a second start does not stack a second beat on the body.
const NODE_NAME := "UnfplapAftercare"
const DURATION := 10.0
const FADE := 0.6
const OWNER := "unfplap:aftercare"
## Aftercare keeps the tail raised straight (no aside), with smaller periodic flicks.
const TAIL_LIFT := 0.34
const TAIL_FLICK_AMPLITUDE := 0.55
const FLICK_MIN := 1.4
const FLICK_MAX := 2.4

var pony: Node3D = null
var body_language := true

var _done := false
var _fading := false
var _elapsed := 0.0
var _nav: Node = null
var _nav_owner := ""
var _nav_wander := true
var _tail: TAIL = null
var _flick_clock := 0.0


## Start the beat: the mark, the tail, the navigator hold and the one tween.
func run() -> void:
	if _done:
		return
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		_finish()
		return
	pony.set_meta("sex_aftercare", true)
	if body_language:
		var hair := WORLD.pony(pony).hair_skeleton()
		if hair != null:
			_tail = TAIL.new()
			_tail.name = "UnfplapAftercareTail"
			_tail.mare = pony
			_tail.aside_angle = 0.0
			_tail.lift_angle = TAIL_LIFT
			_tail.flick_amplitude = TAIL_FLICK_AMPLITUDE
			_tail.amount = 0.0
			_tail.target_amount = 1.0
			hair.add_child(_tail)
			_flick_clock = randf_range(FLICK_MIN, FLICK_MAX)
	var lease := WORLD.navigator(pony)
	_nav = lease.node()
	if _nav != null:
		_nav_owner = lease.owner()
		_nav_wander = lease.wander()
		lease.stay()
		lease.set_owner(OWNER)
		lease.set_wander(false)
	var tween := create_tween()
	tween.tween_method(_step, 0.0, DURATION + FADE, DURATION + FADE)
	tween.tween_callback(_finish)


func _step(elapsed: float) -> void:
	if _done:
		return
	var dt := clampf(elapsed - _elapsed, 0.0, 0.1)
	_elapsed = elapsed
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		_finish()
		return
	if elapsed >= DURATION:
		if not _fading:
			_fading = true
			if is_instance_valid(_tail):
				_tail.target_amount = 0.0
		return
	_hold_nav()
	_flick_clock -= dt
	if _flick_clock <= 0.0 and is_instance_valid(_tail):
		_tail.flick(1)
		_flick_clock = randf_range(FLICK_MIN, FLICK_MAX)


func _hold_nav() -> void:
	if _nav == null or not is_instance_valid(_nav):
		return
	var lease := WORLD.navigator(pony)
	if lease.owner() != OWNER:
		lease.stay()
		lease.set_owner(OWNER)
		lease.set_wander(false)


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(pony):
		pony.remove_meta("sex_aftercare")
		if _nav != null and is_instance_valid(_nav):
			var lease := WORLD.navigator(pony)
			if lease.owner() == OWNER:
				lease.set_owner(_nav_owner)
				lease.set_wander(_nav_wander)
	_nav = null
	if is_instance_valid(_tail):
		_tail.queue_free()
		_tail = null
	queue_free()
