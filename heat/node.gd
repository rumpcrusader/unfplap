extends Node
## HEAT -- node, attached to the mare. The optional cycle: a fact plus a presentation. The initiator
## and the act read `phase()` here; the wink and rest it schedules leave as signals, and the mares
## roster hands them to her anatomy node, so neither node preloads or polls the other.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CYCLE_STATE := preload("res://mods/unfplap/heat/cycle_state.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## A scheduled idle wink burst, in beats; emitted only for a nonzero burst.
signal wink_ready(beats: int)
## The idle resting openness the anatomy node presents; emitted when the phase changes it.
signal rest_changed(open: float)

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
var _phase := ""
var _phase_left := 0.0
var _wink_left := 0.0
var _wink_beats := 0
## The rest last pushed, so a phase that keeps its value emits nothing.
var _rest := 0.0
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
			_refresh_phase()
			if _phase == CYCLE.HEAT:
				_wink_left -= PHASE_POLL_S
				if _wink_left <= 0.0:
					_wink_left = _interval()
					_wink_beats = CYCLE.wink_burst_count(randf())
					if _wink_beats > 0:
						wink_ready.emit(_wink_beats)
	PERF.end("heat_process")


## The cycle phase of the mare this node was built for; a caller holding a different pony resolves
## that pony's own heat node.
func phase() -> String:
	if not is_instance_valid(_pony):
		return OFF
	var relations := WORLD.relationship()
	return CYCLE_STATE.phase(_pony, _enabled, relations.day(relations.bonds_of(_pony)))


## Adopt the phase the poll just read. A changed phase reschedules the idle wink and pushes the rest
## it implies; a steady one emits nothing.
func _refresh_phase() -> void:
	var current := phase()
	if current == _phase:
		return
	_phase = current
	_wink_left = _interval() if current == CYCLE.HEAT else 0.0
	_wink_beats = 0
	_push_rest()


## The one rest value the phase implies, pushed only when it differs from the last one.
func _push_rest() -> void:
	var value := REST_OPEN if _phase == CYCLE.HEAT else 0.0
	if is_equal_approx(value, _rest):
		return
	_rest = value
	rest_changed.emit(value)


## The settings snapshot. Before the first poll adopted the phase, the read waits: a node wired
## after its `_ready` must still push the rest it starts with.
func _snapshot() -> void:
	_enabled = C.estrus_cycle
	if not _phase.is_empty():
		_refresh_phase()


func _interval() -> float:
	return CYCLE.wink_interval(WINK_MIN_S, WINK_MAX_S)
