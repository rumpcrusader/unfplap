extends RefCounted
## The body's wings: hold, spread, flutter and the afterglow fold. It is one of the body
## presentation modules `BodyPresentation` owns; it drives the body's wing view, the standing wing
## pose modifier and the one integration whose own wing mesh it animates itself.

const WingPose := preload("../../body/wing_pose.gd")
const CustomWings := preload("../../integrations/changelings_wings.gd")
const Body := preload("../../body/body.gd")
const Kiss := preload("kiss.gd")

const READINESS_MAX := 100.0
const WING_FADE_SECONDS := 2.20
const WING_FLICK_DECAY := 1.80
const WING_FLICK_MIN := 0.10
const WING_FLICK_MAX := 0.24
const WING_SPREAD_SECONDS := 8.0
const WING_DROOP_SECONDS := 40.0
const WING_DROOP_AMOUNT := 0.35
const WING_JITTER_AMOUNT := 0.04
const WING_JITTER_MIN := 1.6
const WING_JITTER_MAX := 4.0
const WING_JITTER_FADE := 0.8
const WING_STANDING_HOLD := 0.65
const WING_STANDING_SPREAD := 0.25
const WING_AFTERGLOW_RETURN_SECONDS := 6.0
const WING_FLUTTER_COOLDOWN_S := 1.80
const WING_SWEEP_DEG := 10.0
## The side lean starts the fold, and a plain full lean holds this share of it; the standing kiss
## completes the rest on its latched side.
const WING_FOLD_LEAN_MIN := 0.20
const WING_FOLD_LEAN_SHARE := 0.60
const WING_FOLD_RISE_S := 0.45
const WING_FOLD_FALL_S := 0.80
## The open mesh becomes the folded mesh only at the end of the tuck, with a little hysteresis so
## the switch does not flicker at the smoothing edge.
const WING_FOLD_SHOW := 0.98
const WING_FOLD_HIDE := 0.85

## The stable body the wings drive; the node is read at use.
var body: Body = null
## The act's processed-time clock; unbound outside an act reads as zero.
var clock := Callable()
## The body's kiss: the fold follows its eased amount and keeps its latched side through release.
var kiss: Kiss = null

var _winged := false
var _wing_clock := 0.0
var _flutter_clock := 0.0
var _wing_hold := false
var _wing_flick := 0.0
var _wing_hold_value := 1.0
## The value the wing node was last asked to hold; an unchanged ask skips the setter call.
var _wing_hold_sent := -1.0
var _wing_hold_started := false
var _wing_jitter := 0.0
var _wing_jitter_goal := 0.0
var _wing_jitter_clock := 0.0
var _last_wing_flutter := -1000.0
var _wing_pose: WingPose
var _fold := 0.0
var _fold_side := 0.0
## The side whose folded mesh is showing instead of its open mesh; 0 while neither is switched.
var _folded_side := 0.0
var _wing_returning := false
var _wing_return_done := false
var _wing_return_progress := 0.0
var _wing_return_from_tuck := 0.0
var _wing_return_from_half := 0.0
## The integration's own-mesh wings; null while the act drives the game wing node.
var _custom: CustomWings = null
var _custom_tried := false
## The values last written to the wing pose modifier, so a steady tick writes nothing.
var _pose_amount := -1.0
var _pose_fold := -1.0
var _pose_fold_side := -1.0


## One wing part per act, bound to the body handle, the act clock and the body's kiss.
func _init(body_in: Body = null, clock_in := Callable(), kiss_in: Kiss = null) -> void:
	body = body_in
	clock = clock_in
	kiss = kiss_in


func reset() -> void:
	_release_custom()
	_winged = body != null and body.wings().has_wings()
	_wing_clock = 0.0
	_flutter_clock = randf_range(1.0, 3.0)
	_wing_hold = false
	_wing_flick = 0.0
	_wing_hold_value = 1.0
	_wing_hold_sent = -1.0
	_wing_hold_started = false
	_wing_jitter = 0.0
	_wing_jitter_goal = 0.0
	_wing_jitter_clock = 0.0
	_last_wing_flutter = -1000.0
	_fold = 0.0
	_fold_side = 0.0
	_wing_returning = false
	_wing_return_done = false
	_wing_return_progress = 0.0
	_pose_amount = -1.0
	_pose_fold = -1.0
	_pose_fold_side = -1.0
	_clear_wing_pose()


## Per-tick wing presentation. The Act still owns readiness and the clock. `family` is the pose
## view's family: `bed` keeps the stock spread progression, standing holds the half-open pose and
## tucks the near wing at her side on the live lean. `lean_side` is the camera's smoothed side lean.
func tick(delta: float, family: String, satisfaction: float, act_seconds: float,
		lean_side: float) -> void:
	if body == null or not body.live():
		return
	if family == "standing" and _ensure_custom():
		_custom.tick(delta)
		return
	if not _winged:
		return
	if _wing_returning:
		_wing_return_tick(delta)
		return
	var wing_view := body.wings()
	if not wing_view.live():
		_clear_wing_pose()
		return
	_wing_flick = move_toward(_wing_flick, 0.0, delta / WING_FLICK_DECAY)
	_tick_fold(delta, family, lean_side)
	if not _wing_hold:
		_wing_hold = wing_view.hold("unfplap", 1.0)
		if _wing_hold:
			_wing_hold_sent = 1.0
	if _wing_hold:
		var level := sqrt(clampf(satisfaction / READINESS_MAX, 0.0, 1.0))
		var spread_t := smoothstep(0.0, 1.0, clampf(act_seconds / WING_SPREAD_SECONDS, 0.0, 1.0))
		var base_target := 1.0 - spread_t
		if family != "bed":
			base_target = clampf(WING_STANDING_HOLD - level * spread_t * WING_STANDING_SPREAD,
				0.0, 1.0)
		var droop := clampf(act_seconds / WING_DROOP_SECONDS, 0.0, 1.0) * WING_DROOP_AMOUNT
		_wing_jitter_clock -= delta
		if _wing_jitter_clock <= 0.0:
			_wing_jitter_goal = randf_range(-WING_JITTER_AMOUNT, WING_JITTER_AMOUNT)
			_wing_jitter_clock = randf_range(WING_JITTER_MIN, WING_JITTER_MAX)
		_wing_jitter = move_toward(_wing_jitter, _wing_jitter_goal, delta / WING_JITTER_FADE)
		var target_hold := clampf(base_target + droop + _wing_flick + _wing_jitter, 0.0, 1.0)
		if not _wing_hold_started:
			_wing_hold_value = 1.0
			_wing_hold_started = true
		_wing_hold_value = move_toward(_wing_hold_value, target_hold, delta / WING_FADE_SECONDS)
		if not is_equal_approx(_wing_hold_value, _wing_hold_sent):
			_wing_hold_sent = _wing_hold_value
			wing_view.hold("unfplap", _wing_hold_value)
		_ensure_wing_pose(family)
		return
	# Fallback when the half-open wing pose is unavailable.
	if satisfaction >= READINESS_MAX * 0.75:
		_wing_clock -= delta
		if _wing_clock <= 0.0:
			_wing_clock = 2.0
			wing_view.spread(4.0)
		return
	_flutter_clock -= delta
	if _flutter_clock <= 0.0:
		var now := _now()
		if now - _last_wing_flutter >= WING_FLUTTER_COOLDOWN_S:
			wing_view.flutter()
			_last_wing_flutter = now
		_flutter_clock = randf_range(4.8, 9.2)


## A thrust sets the wing flick and occasionally flutters them. Keeping this here means the impact
## fan-out does not need to know about wing state.
func on_thrust(impact: float) -> void:
	_wing_flick = lerpf(WING_FLICK_MIN, WING_FLICK_MAX, impact)
	if is_instance_valid(_custom):
		return
	if not _winged or _wing_hold or body == null:
		return
	var now := _now()
	if now - _last_wing_flutter < WING_FLUTTER_COOLDOWN_S:
		return
	var wing_view := body.wings()
	if not wing_view.live():
		return
	wing_view.flutter()
	_last_wing_flutter = now


func release() -> void:
	_release_custom()
	_fold = 0.0
	_fold_side = 0.0
	if _wing_returning:
		if body != null:
			body.wings().set_process(true)
		_wing_returning = false
		_wing_return_done = false
		_wing_return_progress = 0.0
		_clear_wing_pose()
		_wing_hold = false
		_wing_hold_sent = -1.0
		_wing_hold_started = false
		return
	if _wing_hold and body != null:
		body.wings().release_hold("unfplap")
	_clear_wing_pose()
	_wing_hold = false
	_wing_hold_sent = -1.0
	_wing_hold_started = false


## Afterglow: drive the return fold while the held state owns the tick. The part has no engine
## frame, so the Afterglow state calls this once per fixed step.
func afterglow_tick(delta: float) -> void:
	if is_instance_valid(_custom):
		_custom.afterglow_tick(delta)
		return
	if _wing_returning:
		_wing_return_tick(delta)


## Afterglow: clear the act's wing hold, then drive the same WingTuck blend to a full fold
## over WING_AFTERGLOW_RETURN_SECONDS. The game's own release path only takes 0.3 s.
func begin_afterglow() -> void:
	_fold = 0.0
	_fold_side = 0.0
	if is_instance_valid(_custom):
		_custom.begin_afterglow(WING_AFTERGLOW_RETURN_SECONDS)
		return
	if not _winged or body == null:
		return
	var wing_view := body.wings()
	if not wing_view.live():
		return
	_clear_wing_pose()
	wing_view.release_hold("unfplap")
	wing_view.set_open(false)
	_wing_return_from_tuck = wing_view.tuck()
	_wing_return_from_half = wing_view.half()
	_wing_return_progress = 0.0
	_wing_return_done = false
	_wing_returning = true
	wing_view.set_opened(false)
	wing_view.set_process(false)
	_wing_hold = false
	_wing_hold_sent = -1.0
	_wing_hold_started = false


func _wing_return_tick(delta: float) -> void:
	if body == null:
		_wing_returning = false
		_wing_return_done = false
		return
	var wing_view := body.wings()
	if not wing_view.live():
		_wing_returning = false
		_wing_return_done = false
		return
	if _wing_return_done:
		return
	_wing_return_progress = minf(1.0,
		_wing_return_progress + delta / maxf(WING_AFTERGLOW_RETURN_SECONDS, 0.001))
	var eased := smoothstep(0.0, 1.0, _wing_return_progress)
	wing_view.set_tuck(lerpf(_wing_return_from_tuck, 1.0, eased))
	wing_view.set_half(lerpf(_wing_return_from_half, 0.0, eased))
	wing_view.set_opened(false)
	wing_view.set_process(false)
	if _wing_return_progress >= 1.0:
		_wing_return_done = true
		# The wing node's own process finalizes the fold: hides the open meshes, shows folded.
		wing_view.set_process(true)


## The fold target: the live side lean eases it in, and the kiss's eased amount completes it on
## its latched side. A side change waits for the old fold to open rather than crossing her body.
func _tick_fold(delta: float, family: String, lean_side: float) -> void:
	if family != "standing":
		_fold = 0.0
		_fold_side = 0.0
		return
	var desired_side := 0.0
	var target := 0.0
	var lean := clampf(absf(lean_side), 0.0, 1.0)
	if lean > WING_FOLD_LEAN_MIN:
		# Anon leaning left folds her left wing; the act's lean sign is his, not hers.
		desired_side = -signf(lean_side)
		target = smoothstep(WING_FOLD_LEAN_MIN, 1.0, lean) * WING_FOLD_LEAN_SHARE
	if kiss != null:
		var amount := clampf(kiss.amount(), 0.0, 1.0)
		if amount > 0.0:
			if absf(kiss.side()) > 0.001:
				desired_side = -signf(kiss.side())
			target = maxf(target, amount)
	if desired_side == 0.0:
		target = 0.0
	elif _fold <= 0.001:
		_fold_side = desired_side
	elif signf(_fold_side) != signf(desired_side):
		target = 0.0
	var duration := WING_FOLD_RISE_S if target > _fold else WING_FOLD_FALL_S
	_fold = move_toward(_fold, target, delta / duration)
	if _fold <= 0.001 and target <= 0.001:
		_fold_side = 0.0


func _ensure_wing_pose(family: String) -> void:
	if family != "standing" or not _wing_hold or body == null:
		_clear_wing_pose()
		return
	var skeleton := body.skeleton()
	if skeleton == null:
		return
	if not is_instance_valid(_wing_pose):
		var offsets := body.wings().tuck_offsets()
		var pose := WingPose.new()
		pose.name = "UnfplapWingPose"
		skeleton.add_child(pose)
		pose.setup(skeleton, WING_SWEEP_DEG, offsets)
		_wing_pose = pose
		_pose_amount = -1.0
		_pose_fold = -1.0
		_pose_fold_side = -1.0
	var last := skeleton.get_child_count() - 1
	if _wing_pose.get_index() != last:
		skeleton.move_child(_wing_pose, last)
	if _pose_amount != 1.0:
		_wing_pose.amount = 1.0
		_pose_amount = 1.0
	if _pose_fold != _fold:
		_wing_pose.fold = _fold
		_pose_fold = _fold
	if _pose_fold_side != _fold_side:
		_wing_pose.fold_side = _fold_side
		_pose_fold_side = _fold_side
	_tick_fold_mesh(body.wings())


## The game's own hold shows both open meshes every tick, so the selected side's folded mesh is
## reapplied here while the tuck is at its end.
func _tick_fold_mesh(wing_view: Variant = null) -> void:
	if body == null:
		return
	var view: Variant = wing_view if wing_view != null else body.wings()
	if not bool(view.live()):
		return
	if _folded_side != 0.0:
		if _fold <= WING_FOLD_HIDE:
			_clear_side_fold()
		else:
			view.set_side_folded(_folded_side, true)
		return
	if _fold >= WING_FOLD_SHOW and absf(_fold_side) > 0.5:
		_folded_side = _fold_side
		view.set_side_folded(_folded_side, true)


func _clear_side_fold() -> void:
	if _folded_side != 0.0 and body != null:
		body.wings().set_side_folded(_folded_side, false)
	_folded_side = 0.0


func _clear_wing_pose() -> void:
	_clear_side_fold()
	if is_instance_valid(_wing_pose):
		_wing_pose.queue_free()
	_wing_pose = null
	_pose_amount = -1.0
	_pose_fold = -1.0
	_pose_fold_side = -1.0


## Try the own-mesh flutter once for this act; a failed attach leaves the stock path in place.
func _ensure_custom() -> bool:
	if is_instance_valid(_custom):
		return true
	if _custom_tried or body == null:
		return false
	_custom_tried = true
	var skeleton := body.skeleton()
	if skeleton == null:
		return false
	var helper := CustomWings.new()
	if not helper.attach(skeleton, body.id()):
		return false
	_custom = helper
	return true


## Restore the own-mesh flutter and re-arm the try for the next act or body.
func _release_custom() -> void:
	if is_instance_valid(_custom):
		_custom.release()
	_custom = null
	_custom_tried = false


## The act's processed time; an unbound clock reads as zero.
func _now() -> float:
	return float(clock.call()) if clock.is_valid() else 0.0
