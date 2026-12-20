extends SkeletonModifier3D
## The unfplap-owned tail spring for Lively Manes and Tails thrusts. The standing tail pose, the
## bed tail lay and Lively's own tail layer rewrite the chain before this modifier runs, so the
## spring bends the chain progressively from the planted root toward the tip on top of whichever
## base pose they wrote. Each thrust adds an angular impulse to the live spring state, so
## overlapping thrusts continue the current swish instead of resetting or snapping.

const Body := preload("res://mods/unfplap/body/body.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Undamped natural frequency and decay rate of the spring; the thrust impulse gives the visible
## first swing, and the spring carries the existing displacement into the next thrust.
const FREQ_HZ := 2.2
const DECAY := 4.0
## Angular velocity impulses, radians per second at full weight and strength. Both axes move so
## the tail both bounces and swishes; alternating the yaw impulse keeps the swish from sticking
## to one side across a steady cadence.
const PITCH_IMPULSE := 2.1
const YAW_IMPULSE := 1.35
const MAX_PITCH_VEL := 6.5
const MAX_YAW_VEL := 4.5
const STILL_ANGLE := 0.001
const STILL_VEL := 0.01
const MAX_STEP := 0.008
const MAX_STEPS := 32
const MIN_DURATION := 0.000001

var mare: Body = null
var _bones: Array[int] = []
var _weights: Array[float] = []
var _cached := false
var _pitch := 0.0
var _pitch_vel := 0.0
var _yaw := 0.0
var _yaw_vel := 0.0
var _side := 1.0
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## Add one thrust's angular impulse to the running spring without touching its current pose.
func thrust(weight: float) -> void:
	var amount := clampf(weight, 0.0, 1.0)
	if amount <= 0.001:
		return
	_pitch_vel = clampf(_pitch_vel + amount * PITCH_IMPULSE,
		-MAX_PITCH_VEL, MAX_PITCH_VEL)
	_yaw_vel = clampf(_yaw_vel + amount * YAW_IMPULSE * _side,
		-MAX_YAW_VEL, MAX_YAW_VEL)
	_side = -_side


## Drop the wave on a pose change; the next write starts from rest.
func reset() -> void:
	_pitch = 0.0
	_pitch_vel = 0.0
	_yaw = 0.0
	_yaw_vel = 0.0
	_side = 1.0


## True while the spring still holds displacement or motion worth applying.
func is_moving() -> bool:
	return absf(_pitch) > STILL_ANGLE or absf(_pitch_vel) > STILL_VEL \
		or absf(_yaw) > STILL_ANGLE or absf(_yaw_vel) > STILL_VEL


## A family or profile change resets the running spring; a shared keep leaves it alone.
func pose_changed(view: POSE_VIEW) -> void:
	if view == null:
		return
	var family := view.family
	var profile := str(view.modifiers.get("profile", ""))
	if _hook_seen and family == _hook_family and profile == _hook_profile:
		return
	_hook_seen = true
	_hook_family = family
	_hook_profile = profile
	reset()
	_cached = false


func _process_modification_with_delta(delta: float) -> void:
	_tick(delta)
	_write(get_skeleton())


func _tick(delta: float) -> void:
	if not is_moving():
		_pitch = 0.0
		_pitch_vel = 0.0
		_yaw = 0.0
		_yaw_vel = 0.0
		return
	var span := float(C.lively_manes_and_tails_thrust_duration)
	if absf(span) < MIN_DURATION:
		span = MIN_DURATION
	var step_time := maxf(delta, 0.0) / span
	if step_time <= 0.0:
		return
	var steps := clampi(ceili(step_time / MAX_STEP), 1, MAX_STEPS)
	var h := step_time / float(steps)
	var omega := TAU * FREQ_HZ
	var stiffness := omega * omega
	var damping := 2.0 * DECAY
	for _i: int in steps:
		_pitch_vel += (-stiffness * _pitch - damping * _pitch_vel) * h
		_pitch += _pitch_vel * h
		_yaw_vel += (-stiffness * _yaw - damping * _yaw_vel) * h
		_yaw += _yaw_vel * h
	if not is_moving():
		_pitch = 0.0
		_pitch_vel = 0.0
		_yaw = 0.0
		_yaw_vel = 0.0


func _write(sk: Skeleton3D) -> void:
	if sk == null or not is_moving() or mare == null or not mare.live():
		return
	if not _cached:
		_cache(sk)
	if _bones.is_empty():
		return
	var gain := float(C.lively_manes_and_tails_thrust_tail_strength)
	var pitch := _pitch * gain
	var yaw := _yaw * gain
	if absf(pitch) < 0.0000001 and absf(yaw) < 0.0000001:
		return
	var to_sk := sk.global_basis.inverse()
	var body_basis := mare.basis()
	var right := (to_sk * body_basis.x).normalized()
	var up := (to_sk * body_basis.y).normalized()
	if right.length_squared() < 0.5 or up.length_squared() < 0.5:
		return
	for i: int in _bones.size():
		var weight := _weights[i]
		if weight <= 0.0:
			continue
		var bone := _bones[i]
		var pose := sk.get_bone_global_pose(bone)
		pose.basis = Basis(right, pitch * weight) * Basis(up, yaw * weight) * pose.basis
		sk.set_bone_global_pose(bone, pose)


func _cache(sk: Skeleton3D) -> void:
	_cached = true
	_bones.clear()
	_weights.clear()
	var tail := mare.tail()
	if tail.root() != null:
		return
	var chain := tail.chain_of(sk)
	if chain == null or chain.bones.size() < 2:
		return
	var span := float(chain.bones.size() - 1)
	for i: int in chain.bones.size():
		_bones.append(chain.bones[i])
		_weights.append(float(i) / span)
