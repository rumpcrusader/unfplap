extends Node
## ANATOMY -- the internal per-act shell. It owns only the shape response to a thrust, the wink
## pulse and the fluid; the act's phase, targets, contact and cadence stay with the act. It never
## reads a pose view or a player part, so it cannot tell a bed act from a standing one.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const PERF := preload("../../../shared/perf.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const FLUID := preload("res://mods/unfplap/anatomy/mare/shell/fluid.gd")

## The two openings a thrust may select; values mirror the mare node's public enum.
enum Opening { NONE, VULVA, ANUS }

const WINKING_REST_OPEN := 0.6
const WINKING_OPEN_AT := 0.3
const WINKING_HUG_RATE := 45.0
const WINKING_FILL_RATE := 16.0
const WINKING_STRETCH_RADIUS := 0.05
const WINKING_STRETCH_MAX := 1.4
const HOLE_SWAP_S := 0.9
## Her own act wink beat, layered on the live shape drive. One beat is the old act wink; three
## make the old climax pulse train.
const WINK_BEAT_S := 0.45
const WINK_OPEN := 0.25
const PONY_FLUID_COLOR := Color(0.9, 0.93, 1.0, 0.72)

var anatomy: CONTROLLER
var _depth := 0.0
var _anal := false
var _hole_mix := 0.0
var _fill := 0.0
var _wide := 0.0
## The open/close pulse train `wink(beats)` armed, and its remaining seconds.
var _wink_left := 0.0
var _wink_total := 0.0
var _wink_beats := 0.0


func setup(anatomy_node: CONTROLLER) -> void:
	anatomy = anatomy_node
	reset()


func reset() -> void:
	_depth = 0.0
	_anal = false
	_hole_mix = 0.0
	_fill = 0.0
	_wide = 0.0
	_wink_left = 0.0
	_wink_total = 0.0
	_wink_beats = 0.0
	if is_instance_valid(anatomy):
		anatomy.clear_penetration_params()
		anatomy.animate(0.0, 1.0)


## The stroke depth the controller's placement trim follows; clamped like the shape drive.
func depth() -> float:
	return _depth


## One act frame from purpose-neutral thrust values. `shaft_radius` is world metres; the shell
## converts it against the live mesh scale. `Opening.NONE` relaxes the shell without shaping a
## shaft, which is what a face, mouth or afterglow frame asks for.
func advance(delta: float, opening: int, depth: float, shaft_radius: float) -> void:
	_depth = clampf(depth, 0.0, 1.0)
	if not is_instance_valid(anatomy):
		return
	var mesh: MeshInstance3D = anatomy.winking_mesh()
	if not is_instance_valid(mesh):
		return
	if opening == Opening.NONE:
		_relax(delta)
		return
	_anal = opening == Opening.ANUS
	_active_tick(delta, shaft_radius, mesh)


## Arm a pulse train of open/close beats on top of the live shape drive. The act decides when and
## how many beats; this module only owns the timing.
func wink(beats: int) -> void:
	if beats <= 0:
		return
	_wink_left = WINK_BEAT_S * float(beats)
	_wink_total = _wink_left
	_wink_beats = float(beats)


## The deformed hole point at the current opening mix; INF when there is no live shell.
func opening_point() -> Vector3:
	if not is_instance_valid(anatomy):
		return Vector3.INF
	var value := anatomy.hole_point(_hole_mix)
	return value if value.is_finite() else Vector3.INF


## The opening's outward normal from the coat line; ZERO when the anatomy cannot answer.
func opening_axis() -> Vector3:
	if not is_instance_valid(anatomy):
		return Vector3.ZERO
	var value := anatomy.hole_rear()
	if value.is_finite() and value.length_squared() > 0.000001:
		return value.normalized()
	return Vector3.BACK


## One climax fluid event: the old spray cone and the drip that follows the live opening.
func fluid_burst(point: Vector3, direction: Vector3) -> void:
	if not C.anatomy_fluid:
		return
	var fluid := _fluid_node()
	if not is_instance_valid(fluid):
		return
	var target := point if point.is_finite() else opening_point()
	if not target.is_finite():
		return
	var out := direction
	if not out.is_finite() or out.length_squared() <= 0.000001:
		out = opening_axis()
	fluid.spray(target, out, 26, 1.0, 0.0075, PONY_FLUID_COLOR)
	fluid.drip(Callable(self, "opening_point"), 2.5, 7.0, 0.007, PONY_FLUID_COLOR)


## The act is over: let the shell close over a moment and drop every act-driven shape.
func end() -> void:
	if not is_instance_valid(anatomy):
		return
	anatomy.animate(1.0, 1.5)
	anatomy.clear_part()


func teardown() -> void:
	_depth = 0.0
	_anal = false
	_hole_mix = 0.0
	_fill = 0.0
	_wide = 0.0
	_wink_left = 0.0
	_wink_total = 0.0
	_wink_beats = 0.0


func _active_tick(delta: float, shaft_radius: float, mesh: MeshInstance3D) -> void:
	var frame: Transform3D = mesh.global_transform
	var mesh_scale := maxf(frame.basis.get_scale().x, 0.001)
	var world_radius := maxf(shaft_radius, 0.0)
	# A shaft radius is world metres; the width and the grip solve live in mesh space. A radius of
	# zero is the metered fallback the old part path used when it had no part to measure.
	var width := world_radius / mesh_scale if world_radius > 0.0 \
		else _depth * WINKING_STRETCH_RADIUS
	var wide := minf(width / WINKING_STRETCH_RADIUS, WINKING_STRETCH_MAX)
	_wide = lerpf(_wide, wide, 1.0 - exp(-delta * WINKING_HUG_RATE))
	_fill = lerpf(_fill, smoothstep(0.0, WINKING_OPEN_AT, wide),
		1.0 - exp(-delta * WINKING_FILL_RATE))
	_hole_mix = _hole_mix_step(_hole_mix, _anal, HOLE_SWAP_S, delta)
	var front := _front(_hole_mix)
	var closed := _closed_for(_fill, _hole_mix, WINKING_REST_OPEN)
	closed = _pulse_closed(delta, closed)
	PERF.begin("act_shell_shape")
	anatomy.set_fill(_fill)
	anatomy.drive(closed)
	PERF.end("act_shell_shape")
	var grip_world := _wide * WINKING_STRETCH_RADIUS * mesh_scale
	PERF.begin("act_shell_grip")
	anatomy.set_grip(grip_world * front)
	PERF.end("act_shell_grip")
	PERF.begin("act_shell_anal")
	anatomy.set_anal_grip(grip_world * _hole_mix)
	PERF.end("act_shell_anal")


## A relaxed shell: no fill, no grip, no shaft shaping; the resting lips stay as they are.
func _relax(delta: float) -> void:
	_fill = 0.0
	_wide = 0.0
	anatomy.set_fill(0.0)
	var closed := _pulse_closed(delta, WINKING_REST_OPEN)
	anatomy.drive(closed)
	anatomy.set_grip(0.0)
	anatomy.set_anal_grip(0.0)


## Decrement the armed pulse and layer one beat's open/close onto `closed`.
func _pulse_closed(delta: float, closed: float) -> float:
	if _wink_left <= 0.0:
		return closed
	_wink_left = maxf(_wink_left - delta, 0.0)
	var beat := _wink_beat(_wink_left, _wink_total, _wink_beats)
	return lerpf(closed, WINK_OPEN if closed > 0.5 else 0.85, beat)


## The vulva-only share of the shape drive; 1 at rest, 0 turned to the anal hole.
static func _front(hole_mix: float) -> float:
	return 1.0 - clampf(hole_mix, 0.0, 1.0)


## The hole-swap mix after one tick, eased toward the selected opening.
static func _hole_mix_step(current: float, anal: bool, swap_s: float, delta: float) -> float:
	return move_toward(current, 1.0 if anal else 0.0, delta / maxf(swap_s, 0.001))


## The closed blend-shape value: 1 shut, 0 open, kept gripping through the climax.
static func _closed_for(fill: float, hole_mix: float, rest_open: float) -> float:
	return 1.0 - (1.0 - rest_open * (1.0 - clampf(fill, 0.0, 1.0))) * _front(hole_mix)


## One open/close pulse layered on the live shape drive, from the remaining seconds of the beat.
static func _wink_beat(remaining: float, total: float, beats: float) -> float:
	if total <= 0.0 or beats <= 0.0:
		return 0.0
	return absf(sin((1.0 - clampf(remaining / total, 0.0, 1.0)) * PI * beats))


func _fluid_node() -> FLUID:
	if not is_instance_valid(anatomy):
		return null
	return anatomy.fluid()
