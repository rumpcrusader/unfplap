extends Node
## Short post-stop posture: a tucked tail for 20 seconds. It owns no navigator and no
## aftercare state, so the pony can stand, walk or talk normally while it fades.

const TAIL_CHAIN := preload("res://mods/unfplap/act/pose/tail_chain.gd")
const TAIL := preload("res://mods/unfplap/act/pose/tail_pose.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const Body := preload("res://mods/unfplap/act/body/handle.gd")
const DURATION := 20.0
const TUCK_LIFT := -0.34

var body: Body = null
var runtime: Node

var _left := DURATION
var _fade := 0.0
var _done := false
var _tail: TAIL


func _ready() -> void:
	if body == null or not body.live():
		queue_free()
		return
	var pony := body.node()
	var found: Dictionary = TAIL_CHAIN.resolve(pony)
	if found.is_empty():
		return
	var skeleton: Skeleton3D = found["skeleton"]
	_tail = TAIL.new()
	_tail.name = "UnfplapTuckedTail"
	_tail.mare = pony
	_tail.aside_angle = 0.0
	_tail.lift_angle = TUCK_LIFT
	_tail.flick_amplitude = 0.0
	_tail.base_pivot = true
	_tail.amount = 0.0
	_tail.target_amount = 1.0
	_tail.process_priority = 20
	skeleton.add_child(_tail)


func _physics_process(delta: float) -> void:
	if _done:
		return
	PERF.begin("tail_tuck_physics")
	if body == null or not body.live():
		_finish()
	elif _fade > 0.0:
		_fade -= delta
		if _fade <= 0.0:
			_finish()
	else:
		_left -= delta
		if _left <= 0.0:
			_fade = 1.0
			if is_instance_valid(_tail):
				_tail.target_amount = 0.0
	PERF.end("tail_tuck_physics")


func _finish() -> void:
	if _done:
		return
	_done = true
	if is_instance_valid(_tail):
		_tail.restore_tail()
		_tail.queue_free()
		_tail = null
	queue_free()


func _exit_tree() -> void:
	if not _done:
		_finish()
