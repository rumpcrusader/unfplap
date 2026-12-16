extends RefCounted
## The standing shoulder reach: hold, release blend and the smack hand cancellation.

const HT := preload("res://mods/unfplap/act/hands/types.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const ARBITER := preload("res://mods/unfplap/act/hands/arbiter.gd")
const FLANK_PATH := preload("res://mods/unfplap/act/hands/paths/standing.gd")
const PLACEMENT := preload("res://mods/unfplap/act/hands/placement.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Ease the hand from its rest frame onto the shoulder instead of teleporting it.
const REACH_HAND_BLEND_S := 0.35
const REACH_HAND_RELEASE_S := 0.35

## The part, held weakly: it owns this module, so a strong link back would be a cycle.
var _hands_ref: WeakRef = null
## The one claim record and the palm placement engine the hands part shares with the actions.
var _arbiter: ARBITER = null
var _engine: PLACEMENT = null
var _shoulder: MODEL.Side = MODEL.Side.NONE
var _holding := false
var _hand_from := Transform3D.IDENTITY
var _hand_rest := Transform3D.IDENTITY
var _hand_rest_valid := false
var _hand_started := 0
var _returning := false
var _return_from := Transform3D.IDENTITY
var _return_started := 0
var _return_side: MODEL.Side = MODEL.Side.NONE
var _coat := MODEL.CoatContext.new()


func _init(hands: HANDS, arbiter: ARBITER, engine: PLACEMENT) -> void:
	_hands_ref = weakref(hands)
	_arbiter = arbiter
	_engine = engine


## The part, or null once it has released this module.
func _hands() -> HANDS:
	return _hands_ref.get_ref() as HANDS


## Start or hold the shoulder reach on one hand.
func start(side: MODEL.Side, frame: HT.Frame) -> void:
	var hands := _hands()
	if hands == null or side == MODEL.Side.NONE:
		return
	# A side flip is a new reach. `settle` only scheduled the old hand's return, and this start
	# cancels it, so release the old hold here or that hand stays pinned to its old shoulder.
	if _shoulder != MODEL.Side.NONE and _shoulder != side:
		hands.release_hold(_shoulder)
	_returning = false
	_return_side = MODEL.Side.NONE
	_shoulder = side
	_holding = true
	_hand_started = 0
	_arbiter.set_reach(side)
	_hold(frame)


## Release the hold and ease the hand home.
func settle() -> void:
	if _shoulder == MODEL.Side.NONE:
		_holding = false
		return
	var hands := _hands()
	if hands == null:
		_holding = false
		_shoulder = MODEL.Side.NONE
		return
	_arbiter.set_reach(MODEL.Side.NONE)
	var side := _shoulder
	_holding = false
	_return_from = _hand_from
	var current := hands.hand_frame(side)
	if current.is_finite():
		_return_from = current
	if not _hand_rest_valid or not _return_from.is_finite():
		_clear_hand()
		return
	_return_side = side
	_return_started = Time.get_ticks_msec()
	_returning = true


## One tick: ease a released reach home, then hold a live one on the shoulder.
func tick(frame: HT.Frame) -> void:
	if _returning:
		_return_tick(frame)
		return
	if _holding:
		_hold(frame)


func active() -> bool:
	return _holding


func owns(side: MODEL.Side) -> bool:
	return _holding and _shoulder == side


## The smack took the reaching hand: drop the shoulder hold so it does not come back.
func cancel(side: MODEL.Side) -> void:
	if not owns(side):
		return
	_arbiter.set_reach(MODEL.Side.NONE)
	_holding = false
	_clear_hand()
	_shoulder = MODEL.Side.NONE


func reset() -> void:
	_arbiter.set_reach(MODEL.Side.NONE)
	_clear_hand()
	_shoulder = MODEL.Side.NONE
	_holding = false


func _hold(frame: HT.Frame) -> void:
	if _shoulder == MODEL.Side.NONE:
		return
	var hands := _hands()
	if hands == null:
		return
	var body := frame.body
	if body == null or not body.live():
		return
	var shoulder := _shoulder_point(hands, frame, _shoulder)
	if shoulder == null:
		return
	var side := _shoulder
	var reach_key := "reach:" + MODEL.side_key(side)
	var delta := frame.dt if frame.dt > 0.0 else 0.016
	if _engine == null:
		return
	if _hand_started <= 0:
		_engine.reset_hand(side, reach_key)
	var clearance := PLACEMENT.palm_clearance_for(frame.scale, C.hover_m)
	var context := _coat_context(reach_key, delta)
	# Palm flat on the shoulder coat: the shared hull frame keeps the fingers forward with the
	# palm inward.
	var target := _engine.coat_frame(body, side, shoulder.palm, shoulder.outward,
		-body.basis().z, clearance, context)
	if _hand_started <= 0:
		_hand_started = Time.get_ticks_msec()
		_hand_from = Transform3D.IDENTITY
		var from_frame := hands.hand_frame(side)
		if from_frame.is_finite():
			_hand_from = from_frame
		_hand_rest = _hand_from
		_hand_rest_valid = _hand_from.is_finite()
	var target_frame := target
	if _hand_started > 0 and _hand_from.is_finite():
		var t := clampf(float(Time.get_ticks_msec() - _hand_started)
			/ (REACH_HAND_BLEND_S * 1000.0), 0.0, 1.0)
		target_frame = _hand_from.interpolate_with(target, smoothstep(0.0, 1.0, t))
	hands.hold(side, target_frame)


func _return_tick(_frame: HT.Frame) -> void:
	if _return_side == MODEL.Side.NONE:
		_returning = false
		return
	var hands := _hands()
	if hands == null:
		_returning = false
		return
	if not hands.can_hold():
		_returning = false
		return
	var t := clampf(float(Time.get_ticks_msec() - _return_started)
		/ (REACH_HAND_RELEASE_S * 1000.0), 0.0, 1.0)
	if t >= 1.0:
		_returning = false
		hands.release_hold(_return_side)
		_return_side = MODEL.Side.NONE
		_hand_started = 0
		_hand_from = Transform3D.IDENTITY
		return
	var frame := _return_from.interpolate_with(_hand_rest, smoothstep(0.0, 1.0, t))
	hands.hold(_return_side, frame)


func _clear_hand() -> void:
	var side := _shoulder
	if side == MODEL.Side.NONE:
		side = _return_side
	_returning = false
	_return_side = MODEL.Side.NONE
	_hand_started = 0
	_hand_from = Transform3D.IDENTITY
	_hand_rest_valid = false
	if side == MODEL.Side.NONE:
		return
	var hands := _hands()
	if hands != null:
		hands.release_hold(side)


func _shoulder_point(hands: HANDS, _frame: HT.Frame, side: MODEL.Side) -> MODEL.ShoulderPoint:
	if side == MODEL.Side.NONE:
		return null
	var path := hands.path()
	if path == null or not (path is FLANK_PATH):
		return null
	return (path as FLANK_PATH).shoulder_point(side)


func _coat_context(key: String, delta: float) -> MODEL.CoatContext:
	_coat.contact_smooth = MODEL.CONTACT_SMOOTH_S
	_coat.normal_deg_s = MODEL.PALM_NORMAL_DEG_S
	_coat.ignore.clear()
	_coat.state_key = key
	_coat.delta = delta
	return _coat
