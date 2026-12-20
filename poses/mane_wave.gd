extends SkeletonModifier3D
## One Lively Manes and Tails mane chain's thrust spring. ManeRig rewrites the chain every pass;
## this modifier runs after it and bends the chain progressively from the planted root to the
## tips, so the mane edge jolts while the body's neck and head stay still. Each thrust adds an
## angular impulse to the live spring state, so the pose never resets or snaps between thrusts.

const PATTERN_BOUNCE := "edge_bounce"
const PATTERN_SWAY := "edge_sway"
const PATTERN_ALTERNATE := "alternate"

## Undamped natural frequency and decay rate of the spring; the thrust impulse gives the visible
## first swing, and the spring carries the existing displacement into the next thrust.
const FREQ_HZ := 2.2
const DECAY := 4.0
## Angular velocity impulses, radians per second at full weight and strength.
const PITCH_IMPULSE := 1.77
const YAW_IMPULSE := 0.68
const MAX_PITCH_VEL := 6.0
const MAX_YAW_VEL := 2.5
const STILL_ANGLE := 0.001
const STILL_VEL := 0.01
const MAX_STEP := 0.008
const MAX_STEPS := 32

var pony: Node3D
var gain := 1.0
var duration := 1.0
var pattern := PATTERN_BOUNCE
var _bones: Array[int] = []
var _weights: Array[float] = []
var _cached := false
var _pitch := 0.0
var _pitch_vel := 0.0
var _yaw := 0.0
var _yaw_vel := 0.0
var _side := 1.0


## Add one thrust's angular impulse to the running spring without touching its current pose.
func thrust(weight: float) -> void:
	var amount := clampf(weight, 0.0, 1.0)
	if amount <= 0.001:
		return
	match pattern:
		PATTERN_SWAY:
			_yaw_vel = clampf(_yaw_vel + amount * YAW_IMPULSE, -MAX_YAW_VEL, MAX_YAW_VEL)
		PATTERN_ALTERNATE:
			_pitch_vel = clampf(_pitch_vel + amount * PITCH_IMPULSE,
				-MAX_PITCH_VEL, MAX_PITCH_VEL)
			_yaw_vel = clampf(_yaw_vel + amount * YAW_IMPULSE * _side,
				-MAX_YAW_VEL, MAX_YAW_VEL)
			_side = -_side
		_:
			_pitch_vel = clampf(_pitch_vel + amount * PITCH_IMPULSE,
				-MAX_PITCH_VEL, MAX_PITCH_VEL)


## Drop the wave on a pose change; ManeRig rewrites the chain's base pose on its own.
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
	var span := duration
	if absf(span) < 0.000001:
		span = 0.000001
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
	if sk == null or not is_moving() or not is_instance_valid(pony):
		return
	if not _cached:
		_cache(sk)
	if _bones.is_empty():
		return
	var pitch := _pitch * gain
	var yaw := _yaw * gain
	if absf(pitch) < 0.0000001 and absf(yaw) < 0.0000001:
		return
	var to_sk := sk.global_basis.inverse()
	var right := (to_sk * pony.global_basis.x).normalized()
	var up := (to_sk * pony.global_basis.y).normalized()
	if right.length_squared() < 0.5 or up.length_squared() < 0.5:
		return
	for i: int in _bones.size():
		var bone := _bones[i]
		var weight := _weights[i]
		var pose := sk.get_bone_global_pose(bone)
		pose.basis = Basis(right, pitch * weight) * Basis(up, yaw * weight) * pose.basis
		sk.set_bone_global_pose(bone, pose)


func _cache(sk: Skeleton3D) -> void:
	_bones.clear()
	_weights.clear()
	var children: Dictionary = {}
	var roots: Array[int] = []
	for b: int in sk.get_bone_count():
		var parent := sk.get_bone_parent(b)
		if parent < 0:
			roots.append(b)
			continue
		if not children.has(parent):
			children[parent] = []
		(children[parent] as Array).append(b)
	for root: int in roots:
		var queue: Array[int] = [root]
		var depths: Array[int] = [0]
		var order: Array[int] = []
		var level: Array[int] = []
		var head := 0
		while head < queue.size():
			var bone := queue[head]
			var depth := depths[head]
			head += 1
			order.append(bone)
			level.append(depth)
			for kid: Variant in children.get(bone, []):
				queue.append(int(kid))
				depths.append(depth + 1)
		var total := 0
		for depth: int in level:
			if depth > 0:
				total += depth
		if total <= 0:
			continue
		for i: int in order.size():
			var depth := level[i]
			if depth <= 0:
				continue
			_bones.append(order[i])
			_weights.append(float(depth) / float(total))
	_cached = true
