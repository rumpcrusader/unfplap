extends Node
## HEAT -- node, attached to the mare. The optional cycle: a fact plus a presentation. The anatomy
## reads `phase()`; Heat never calls into anatomy.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CYCLE_STATE := preload("res://mods/unfplap/shared/cycle_state.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## The name the roster parents it under.
const NODE_NAME := "UnfplapHeat"
## No cycle.
const OFF := "none"
const PHASE_POLL_S := 0.5
## The fixed idle wink and rest values; no settings row produces them.
const WINK_MIN_S := 12.0
const WINK_MAX_S := 24.0
const REST_OPEN := 0.15

var _pony: Node3D
var _enabled := true
var _wink_min := 0.0
var _wink_max := 0.0
var _rest_open := 0.0
var _phase := ""
var _phase_left := 0.0
var _wink_left := 0.0
var _wink_beats := 0
var _listener := func() -> void: _snapshot()


func _init(pony: Node3D) -> void:
	_pony = pony


func _ready() -> void:
	_snapshot()
	CHANGE.on_changed(_listener)
	set_process(true)


func _exit_tree() -> void:
	CHANGE.off_changed(_listener)


func _process(delta: float) -> void:
	PERF.begin("heat_process")
	if is_instance_valid(_pony):
		_phase_left -= delta
		if _phase_left <= 0.0:
			_phase_left = PHASE_POLL_S
			var current := phase(_pony)
			if current != _phase:
				_phase = current
				_wink_left = _interval() if current == CYCLE.HEAT else 0.0
				_wink_beats = 0
			if current == CYCLE.HEAT:
				_wink_left -= PHASE_POLL_S
				if _wink_left <= 0.0:
					_wink_left = _interval()
					_wink_beats = CYCLE.wink_burst_count(randf())
	PERF.end("heat_process")


## The cycle phase, for the callers that hold a pony rather than this node. The argument is ignored:
## the node only answers for the mare it was built for.
func phase(_pony_arg: Node) -> String:
	if not is_instance_valid(_pony):
		return OFF
	var relations := WORLD.relationship()
	return CYCLE_STATE.phase(_pony, _enabled, relations.day(relations.bonds_of(_pony)))


## The idle rest the anatomy node may present.
func rest_open() -> float:
	return _rest_open if phase(_pony) == CYCLE.HEAT else 0.0


## Consume one scheduled wink burst, in beats; zero means no wink this frame.
func take_wink() -> int:
	var value := _wink_beats
	_wink_beats = 0
	return value


func _snapshot() -> void:
	_enabled = C.estrus_cycle
	_wink_min = maxf(WINK_MIN_S, 0.05)
	_wink_max = maxf(WINK_MAX_S, 0.05)
	_rest_open = clampf(REST_OPEN, 0.0, 1.0)


func _interval() -> float:
	return CYCLE.wink_interval(_wink_min, _wink_max)
