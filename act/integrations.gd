extends RefCounted
## The act's integrations part: the one seam that calls the Kissing bridge in the act's fixed order
## and forwards thrusts to Lively Manes and Tails. It owns the act-level Beat hold. One per act,
## driven by the Act's fixed step.
##
## The typed handles arrive once in `bind`: her stable body, the meter the bridge reads, the
## scene lease whose Beat the bridge takes and the pose whose mane and tail springs answer the
## thrust. The part never sees the Act's context.

const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
const LIVELY_MANES_AND_TAILS := preload("res://mods/unfplap/integrations/lively_manes_and_tails.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

## The Kissing compatibility gate is world-scoped: one read per world, refreshed by a live
## settings edit or a world change.
static var _kissing_gate_world := 0
static var _kissing_gate_checked := false
static var _kissing_gate_value := false

## Her stable body handle: the bridge resolves its nodes through it.
var _mare: BODY = null
## The meter the bridge's build-up reads.
var _readiness: READINESS = null
## The scene lease whose Beat the bridge takes and gives back.
var _hold: HOLD = null
## The pose whose mane and tail springs answer a thrust for Lively's reactions.
var _pose: PT.Pose = null
var _bridge := KISSING.new()
var _lively_manes_and_tails := LIVELY_MANES_AND_TAILS.new()
var _frame := KISSING.Frame.new()
var _begun := false
var _active := false
var _held := false
var _afterglow := false


## Bind the act's typed handles once, before `begin`. A missing meter or lease is a quiet no-op
## row, not a refused start.
func bind(readiness: READINESS, mare: BODY, hold: HOLD, pose: PT.Pose = null) -> void:
	_readiness = readiness
	_mare = mare
	_hold = hold
	_pose = pose


## Start the bridge for a new act. Idempotent.
func begin() -> void:
	if _begun:
		return
	_begun = true
	_afterglow = false
	_lively_manes_and_tails._warm(_mare.hair_skeleton() if _mare != null else null)
	if _mare == null or not _kissing_compatible():
		return
	_start()


## The Kissing pack gate, read once per world and refreshed by a settings edit.
func _kissing_compatible(force := false) -> bool:
	var root := WORLD.world_root()
	var world_id := root.get_instance_id() if is_instance_valid(root) else 0
	if force or not _kissing_gate_checked or world_id != _kissing_gate_world:
		_kissing_gate_checked = true
		_kissing_gate_world = world_id
		_kissing_gate_value = KISSING.compatible()
	return _kissing_gate_value


## Drop the cached world gate; tests and a world lifecycle edit use it.
static func _reset_gates() -> void:
	_kissing_gate_checked = false
	_kissing_gate_world = 0
	_kissing_gate_value = false


## Per-tick bridge facts and one bridge tick. Idempotent and allocation-free after the first tick.
func tick(delta: float, climax := false) -> void:
	if not _begun or not _active:
		return
	_frame.afterglow = _afterglow
	_frame.climax = climax
	_frame.affection_kind = _mare.affection_kind() if _mare != null else ""
	_frame.mood = _readiness.mood() if _readiness != null else ""
	_frame.satisfaction = _readiness.satisfaction() if _readiness != null else 0.0
	_frame.seconds_since_stroke = _readiness.seconds_since_stroke() if _readiness != null else 0.0
	_bridge.tick(delta, _frame)


## Let Kissing's own hold and fade run. Idempotent.
func afterglow() -> void:
	if not _begun or _afterglow or not _active:
		return
	_afterglow = true
	_bridge.afterglow()


## One thrust's Lively reaction: the pack's existing tail motion and the act's mane and tail
## spring jolts layered on the current pose. All stay gated by the integration bridge's own pack
## and debug checks.
func thrust(weight: float) -> void:
	if _mare == null or not _mare.live():
		return
	var hair := _mare.hair_skeleton()
	if hair == null:
		return
	if _lively_manes_and_tails.thrust(hair, weight) and _pose != null:
		_pose.hair_jolt(weight)
		_pose.tail_jolt(weight)


## Re-read the mod state and the feature flag, and start or stop the bridge live.
func apply_live_settings() -> void:
	if not _begun:
		return
	_lively_manes_and_tails.refresh()
	if _mare == null:
		return
	var wanted := _kissing_compatible(true)
	if _active and (not wanted or not _bridge.available()):
		_stop()
	elif not _active and wanted:
		_start()


## Restore every saved value, give the Beat back and forget the act. Idempotent.
func reset() -> void:
	if not _begun and not _held:
		return
	_stop()
	_begun = false
	_afterglow = false


func _start() -> bool:
	_bridge.begin(_mare)
	if not _bridge.available():
		_bridge.reset()
		return false
	if _hold != null:
		_hold.hold_beat(KISSING.MOD_ID)
	_held = true
	_active = true
	return true


func _stop() -> void:
	if _held and _hold != null:
		_hold.release_beat(KISSING.MOD_ID)
	_held = false
	_bridge.reset()
	_active = false
