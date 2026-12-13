extends RefCounted
## Latch, stroke phase and contact credit for both palms.

const T := preload("res://mods/unfplap/act/types.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const ARBITER := preload("res://mods/unfplap/act/hands/arbiter.gd")
const PLACEMENT := preload("res://mods/unfplap/act/hands/placement.gd")
const ANCHORS := preload("res://mods/unfplap/act/hands/paths/anchors.gd")
const DEBUG_DRAW := preload("res://mods/unfplap/act/hands/debug_draw.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The part, held weakly: it owns this module, so a strong link back would be a cycle.
var _hands_ref: WeakRef = null
## The one claim record and the palm placement engine the hands part shares with the actions.
var _arbiter: ARBITER = null
var _engine: PLACEMENT = null
var _debug: DEBUG_DRAW = null
var _contexts: Array[MODEL.CaressContext] = [MODEL.CaressContext.new(), MODEL.CaressContext.new()]
var _active: Array[bool] = [false, false]
var _latched: Array[bool] = [false, false]
var _key_down: Array[bool] = [false, false]
var _moving: Array[bool] = [true, true]
var _move_key_down: Array[bool] = [false, false]
var _phase: Array[float] = [0.0, 0.0]
var _touch_seconds := 0.0
var _oral_was_active := false
var _oral_from: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _oral_started: Array[int] = [0, 0]
## Hands whose contact path still needs a warm build, one hand per tick while the act starts.
var _warm_sides: Array[MODEL.Side] = [MODEL.Side.LEFT, MODEL.Side.RIGHT]
var _profile: MODEL.CaressProfile = null
var _profile_size := ""
var _profile_scale := -1.0

## The frame measured once per tick and once per render: both hands read these, so the engine
## never asks the config or her body again per palm. The lean is the shot's displayed value,
## because the palm must follow the camera the player is looking through.
var _frame_scale := 1.0
var _frame_lean := 0.0
var _frame_size := 1.0
var _frame_oval := Vector2.ZERO
var _frame_hover := 0.0
var _frame_profile: MODEL.CaressProfile = null
var _frame_debug := false
var _frame_delta := 0.016
var _frame_contact := "none"
## The wrist reach is a bone-length read off her shoulder, so it is measured at most once per
## hand and frame and dropped with the frame.
var _reaches: Array[MODEL.ReachInfo] = [null, null]
var _reach_measured: Array[bool] = [false, false]
var _touch := MODEL.TouchStep.new()


func _init(hands: HANDS, arbiter: ARBITER, engine: PLACEMENT) -> void:
	_hands_ref = weakref(hands)
	_arbiter = arbiter
	_engine = engine


## The part, or null once it has released this module.
func _hands() -> HANDS:
	return _hands_ref.get_ref() as HANDS


## One fixed step: latch and stroke both palms, then credit the caress's contact time. The keys
## arrive on the frame, so this module has no raw input read of its own.
func tick(tick: T.Tick) -> void:
	var hands := _hands()
	if hands == null:
		return
	var body := tick.body
	if body == null or tick.pose_family not in ["bed", "standing"]:
		end()
		_oral_was_active = false
		return
	ANCHORS.prefit_tick(body, body.coat())
	_measure(tick)
	_oral_tick(hands)
	warm(tick)
	# Hold-X auto settings owns A/D and Z/C, so the keys freeze while the layer is open.
	var keys: Array[bool] = [tick.input_caress_left, tick.input_caress_right]
	var motion_keys: Array[bool] = [
		tick.input_caress_move_left, tick.input_caress_move_right,
	]
	for index in 2:
		var side := MODEL.side_at(index)
		if not tick.frozen:
			var held: bool = keys[index]
			var pressed := held and not _key_down[index]
			_key_down[index] = held
			if pressed:
				_latched[index] = not _latched[index]
			var move_held: bool = motion_keys[index]
			var move_pressed := move_held and not _move_key_down[index]
			_move_key_down[index] = move_held
			if move_pressed:
				_moving[index] = not _moving[index]
		# The slapping hand owns the hold target during its swing, and the reaching hand owns it
		# while its shoulder hold is live; a re-press starts after either.
		if not _arbiter.caress_allowed(side):
			continue
		if _latched[index]:
			if not _active[index]:
				start(side)
			_phase[index] = MODEL.caress_phase_step(_phase[index], _moving[index], tick.dt)
		elif _active[index]:
			end_side(side)
	_touch_tick(tick)


## The render-time palm write. The caress target is read from her posed bones, so it belongs after
## the pose write: written on the fixed step, the hand stepped at the physics rate against a body
## and a camera drawn at the render rate, and it shimmered on the coat whenever the two differ.
func present(tick: T.Tick) -> void:
	var hands := _hands()
	if hands == null:
		return
	_measure(tick)
	for index in 2:
		if not _active[index]:
			continue
		var side := MODEL.side_at(index)
		# The slapping hand owns the hold target during its swing, and the reaching hand owns it
		# while its shoulder hold is live.
		if not _arbiter.caress_allowed(side):
			continue
		_set_hand(tick, side, true)


## Capture the live hand frame when the oral turn starts or ends, so the hand eases, not snaps.
func _oral_tick(hands: HANDS) -> void:
	var oral := _frame_contact == "mouth"
	if oral == _oral_was_active:
		return
	_oral_was_active = oral
	for index in 2:
		if not _active[index]:
			continue
		var frame := hands.hand_frame(MODEL.side_at(index))
		if frame.is_finite():
			_oral_from[index] = frame
			_oral_started[index] = Time.get_ticks_msec()


## Count a held caress as one touch per `CARESS_TOUCH_SECONDS` of contact.
func _touch_tick(tick: T.Tick) -> void:
	MODEL.caress_touch_step(_touch_seconds, any_active(), tick.dt, _touch)
	_touch_seconds = _touch.seconds
	if _touch.events > 0:
		tick.hand_touch_kind = "caress"


## Begin a held caress on one hand.
func start(side: MODEL.Side) -> void:
	var index := MODEL.side_index(side)
	if index < 0:
		return
	var hands := _hands()
	if hands == null:
		return
	_active[index] = true
	_latched[index] = true
	_phase[index] = 0.0
	_arbiter.set_caress(side, true)
	_engine.reset_hand(side)


func end_side(side: MODEL.Side) -> void:
	var index := MODEL.side_index(side)
	if index < 0 or not _active[index]:
		return
	var hands := _hands()
	_arbiter.set_caress(side, false)
	_engine.reset_hand(side)
	if hands != null:
		hands.release_hold(side)
	_active[index] = false
	_latched[index] = false
	_phase[index] = 0.0
	_oral_started[index] = 0


func end() -> void:
	end_side(MODEL.Side.LEFT)
	end_side(MODEL.Side.RIGHT)
	for index in 2:
		_key_down[index] = false
		_moving[index] = true
		_move_key_down[index] = false
		_phase[index] = 0.0
	_touch_seconds = 0.0


func active(side: MODEL.Side) -> bool:
	var index := MODEL.side_index(side)
	return index >= 0 and _active[index]


func any_active() -> bool:
	return _active[0] or _active[1]


## Warm one contact path per tick, so the first A/D of an act does not build it.
func warm(tick: T.Tick) -> void:
	if _warm_sides.is_empty():
		return
	if tick.pose_family not in ["bed", "standing"]:
		return
	# The background fit fills the cache one area per tick; build each hand only when it is ready.
	var body := tick.body
	if body == null or ANCHORS.prefit_pending(body):
		return
	var side: MODEL.Side = _warm_sides.pop_front()
	_set_hand(tick, side, false)


## Re-arm the warm-up queue for both hands after a path change.
func warm_paths() -> void:
	_warm_sides.clear()
	_warm_sides.append(MODEL.Side.LEFT)
	_warm_sides.append(MODEL.Side.RIGHT)


func reset() -> void:
	end()
	_oral_was_active = false
	for index in 2:
		_oral_from[index] = Transform3D.IDENTITY
		_oral_started[index] = 0
	warm_paths()
	_profile = null
	_profile_size = ""
	_profile_scale = -1.0
	_reaches[0] = null
	_reaches[1] = null
	_reach_measured[0] = false
	_reach_measured[1] = false
	if _debug != null:
		_debug.debug_clear()


## Warm or write one hand's palm frame. The oral blend and the hold write stay on this one path,
## so a warmed hand and a live one place through the same code.
func _set_hand(tick: T.Tick, side: MODEL.Side, apply: bool) -> void:
	var hands := _hands()
	if hands == null:
		return
	var body := tick.body
	if body == null or not body.live():
		return
	var path := hands.path(tick)
	if path == null:
		return
	var target := _engine.frame(body, path, side, _context(side))
	if not target.is_finite() or target.origin.length_squared() < 0.0001:
		return
	if not apply:
		return
	var index := MODEL.side_index(side)
	var oral_started := _oral_started[index]
	if oral_started > 0:
		var elapsed := float(Time.get_ticks_msec() - oral_started) / 1000.0
		if elapsed >= MODEL.CARESS_ORAL_BLEND_S:
			_oral_started[index] = 0
		else:
			target = MODEL.caress_oral_blend(_oral_from[index], target, elapsed)
	hands.hold(side, target)
	if _frame_debug:
		if _debug == null:
			_debug = DEBUG_DRAW.new()
		var debug := _engine.debug_state(side)
		if debug != null:
			_debug.debug_draw(body, hands.hand_frame(side), path, side, debug, target)


## Measure the frame both hands read. The fallback delta keeps a caller that has no fixed-step
## frame on the act's own step instead of a stale frame length.
func _measure(tick: T.Tick) -> void:
	_frame_scale = tick.hand_scale
	_frame_lean = clampf(tick.shot_lean, -1.0, 1.0)
	_frame_size = tick.size_scale
	_frame_oval = Vector2(C.oval_across_m, C.oval_up_m) * _frame_scale
	_frame_hover = PLACEMENT.palm_clearance_for(_frame_scale, C.hover_m)
	_frame_profile = _caress_profile(tick)
	_frame_debug = C.caress_debug
	_frame_delta = tick.dt if tick.dt > 0.0 else 0.016
	_frame_contact = tick.pose_contact
	_reaches[0] = null
	_reaches[1] = null
	_reach_measured[0] = false
	_reach_measured[1] = false


## One hand's engine values: the shared frame above and this hand's own phase, reach and side.
func _context(side: MODEL.Side) -> MODEL.CaressContext:
	var index := MODEL.side_index(side)
	if index < 0:
		return _contexts[0]
	var context := _contexts[index]
	context.lean = _frame_lean
	context.phase = _phase[index]
	context.scale = _frame_scale
	context.size = _frame_size
	context.oval = _frame_oval
	context.hover = _frame_hover
	context.profile = _frame_profile
	context.reach = _reach(index)
	context.delta = _frame_delta
	context.contact_smooth = MODEL.CONTACT_SMOOTH_S
	context.normal_deg_s = MODEL.PALM_NORMAL_DEG_S
	context.debug = _frame_debug
	return context


## The wrist reach of one hand, read at most once per hand and frame.
func _reach(index: int) -> MODEL.ReachInfo:
	if _reach_measured[index]:
		return _reaches[index]
	_reach_measured[index] = true
	var hands := _hands()
	_reaches[index] = hands.reach_info(MODEL.side_at(index)) if hands != null else null
	return _reaches[index]


func _caress_profile(tick: T.Tick) -> MODEL.CaressProfile:
	var size := C.pony_size
	var height := tick.same_height_scale
	if _profile == null or _profile_size != size or not is_equal_approx(_profile_scale, height):
		_profile = MODEL.caress_profile_for(size)
		if size == "same height":
			_profile = _profile.scaled(height)
		_profile_size = size
		_profile_scale = height
	return _profile



