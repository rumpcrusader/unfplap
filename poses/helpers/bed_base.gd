extends "res://mods/unfplap/poses/pose_driver.gd"
## Shared bed behaviour: the authored bed-space base plus the live nuzzle and gaze overlays.
## Pose files compose this helper explicitly; it is not a pose and has no identity of its own.

const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const GLANCE_SHARES := [0.30, 0.36, 0.34]

var _config: Dictionary = {}
## Per-skeleton bone lookups, dropped when the skeleton changes.
var _bone_skeleton := 0
var _head_bone := -1
var _spine_bone := -1
var _root_bone := -1
## A pose that keeps her head steady disables the live nuzzle and gaze overlay; the bed base still
## writes the authored neck and neutral head every pass.
var hold_head := false
## The cowgirl's kiss lean: her torso hinge follows the kiss amount before the gaze re-aims the
## neck and head. Other bed poses keep it off.
var kiss_lean := false
## Debug only: the last torso-lean angle this overlay applied.
var debug_lean_deg := 0.0


## This recipe splits its base from its overlays, so a pose with a delta keeps base, delta, overlay.
func splits_base() -> bool:
	return true


func apply(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_config = state.get("config", {})
	if not apply_base(rig, sk, weight, state):
		return
	apply_overlay(rig, sk, weight, state)


## The authored base: the bed-space body and the neutral head. False when the asset or the frame is
## unavailable; the overlay is then skipped too, exactly as the whole-pose path returns.
func apply_base(_rig, sk: Skeleton3D, weight: float, state: Dictionary) -> bool:
	_config = state.get("config", {})
	var authored: AUTHORED = state.get("authored")
	var frame: Variant = state.get("bed_frame")
	if authored == null or not frame is Transform3D or not authored.available:
		return false
	authored.apply_pony(sk, weight, frame as Transform3D, float(state.get("body_scale", 1.0)),
		str(state.get("size_name", "")))
	_ensure_bones(sk)
	_apply_contact_offset(sk, weight, state)
	_neutral_head(sk, weight)
	return true


## Resolve the three fixed bone lookups once per skeleton.
func _ensure_bones(sk: Skeleton3D) -> void:
	var skeleton_id := sk.get_instance_id()
	if skeleton_id == _bone_skeleton:
		return
	_bone_skeleton = skeleton_id
	_head_bone = sk.find_bone("pony_head")
	_spine_bone = sk.find_bone("pony_spine1")
	var root := sk.find_bone("pony_hips")
	while root >= 0:
		var parent := sk.get_bone_parent(root)
		if parent < 0:
			break
		root = parent
	_root_bone = root


## Move her armature root by the driver's world-space residual: the authored placement already sits
## on the bed, so only the live mouth/opening error is left. Weighted so a blend eases it in.
func _apply_contact_offset(sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	var value: Variant = state.get("contact_offset", Vector3.ZERO)
	if not value is Vector3:
		return
	var offset: Vector3 = value
	if not offset.is_finite() or offset.length_squared() < 0.0000001:
		return
	var root := _root_bone
	if root < 0:
		return
	var pose := sk.get_bone_global_pose(root)
	pose.origin += sk.global_basis.inverse() * (offset * clampf(weight, 0.0, 1.0))
	sk.set_bone_global_pose(root, pose)


## The moveable overlays: the nuzzle pulse, the gaze aim and the head level. The two-base form
## calls this after the blended base; the single path calls it from `apply()`.
func apply_overlay(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_config = state.get("config", {})
	debug_lean_deg = 0.0
	if hold_head:
		return
	var pulse := 1.0 if bool(state.get("climaxing", false)) else _nuzzle_pulse(float(state.get("clock", 0.0)))
	if bool(state.get("climaxing", false)):
		pulse = 0.75 + 0.25 * sin(float(state.get("clock", 0.0)) * 4.0)
	var look_point: Vector3 = state.get("look_point", Vector3.ZERO)
	if pulse > 0.001 and look_point.is_finite():
		look_point = _nuzzle_look_point(rig, sk, look_point, pulse)
	if kiss_lean:
		_lean_into_kiss(rig, sk, weight, state, look_point)
	_aim_gaze(rig, sk, weight, look_point)


## The cowgirl's kiss lean: rotate the torso hinge toward Anon's mouth before the gaze solve, so
## her chest, neck and head all lean in and the existing aim then lands her face on his mouth from
## the leaned body instead of twisting her neck from the authored torso. The pelvis is untouched.
func _lean_into_kiss(_rig, sk: Skeleton3D, weight: float, state: Dictionary,
		look_point: Vector3) -> void:
	var amount := clampf(float(state.get("kiss_amount", 0.0)), 0.0, 1.0) \
		* clampf(weight, 0.0, 1.0)
	if amount <= 0.0001 or not look_point.is_finite():
		return
	var max_deg := absf(C.cowgirl_kiss_lean_deg)
	if max_deg <= 0.001:
		return
	_ensure_bones(sk)
	var spine := _spine_bone
	if spine < 0:
		return
	var origin := (sk.global_transform * sk.get_bone_global_pose(spine)).origin
	var to := look_point - origin
	if to.length_squared() < 0.000001:
		return
	var up := Vector3.UP
	var frame: Variant = state.get("bed_frame")
	if frame is Transform3D:
		var frame_up := (frame as Transform3D).basis.y.normalized()
		if frame_up.length_squared() > 0.5:
			up = frame_up
	var direction := to.normalized()
	# The hinge axis is built from world/bed vectors, but the global bone pose is in skeleton
	# space. Without this inverse, a posed or yawed mare hinges around the bed's axis as if it were
	# her own and leans sideways instead of toward the mouth.
	var axis_world := up.cross(direction)
	if axis_world.length_squared() < 0.000001:
		return
	var axis := (sk.global_basis.inverse() * axis_world).normalized()
	var angle := minf(deg_to_rad(max_deg), up.angle_to(direction)) * amount
	if angle <= 0.0001:
		return
	debug_lean_deg = rad_to_deg(angle)
	var pose := sk.get_bone_global_pose(spine)
	pose.basis = Basis(axis, angle) * pose.basis
	sk.set_bone_global_pose(spine, pose)


## The head bone's own rotation comes from the game's lie animation and is not part of the authored
## pose. Reset it so the gaze solve shapes the face from a neutral head.
func _neutral_head(sk: Skeleton3D, weight: float) -> void:
	var head := _head_bone
	if head < 0:
		return
	var rest := sk.get_bone_rest(head).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(head, sk.get_bone_pose_rotation(head).slerp(rest, weight))


## The face frame in world space. The native head and OpenPony mHead bones carry the model's side
## axis on +Z, so their basis.z is not the face direction. The visible face forward is the mare
## model's -Z mapped through the head rest, exactly as the game's own affection pose reads it; the
## neck link only supplies the face origin.
func _head_gaze_frame(rig, sk: Skeleton3D) -> Dictionary:
	if rig.neck.is_empty():
		return {}
	var head: int = rig.neck[rig.neck.size() - 1]
	var world := sk.global_transform * sk.get_bone_global_pose(head)
	# The live pose runs through the Body handle; its face read carries the game pivot, neck link
	# and OpenPony head. Use it first, so a body-cached rig does not fall back to the body forward.
	var body := rig.body as Body
	if body != null:
		var rest := sk.get_bone_global_rest(head).basis.orthonormalized()
		var model := sk.global_basis.orthonormalized().inverse()
		var live := body.face_frame(rest, model, world)
		if live != null:
			return {"origin": live.origin, "forward": live.forward, "up": live.up}
	var face := _face_axes(rig, sk, head)
	var mare: Variant = rig.mare
	if mare != null:
		var link: Variant = mare.get("neck_link")
		if link != null:
			var offsets: Variant = link.get("_offsets")
			if offsets is Array and (offsets as Array).size() >= 3:
				var head_offset: Transform3D = (offsets as Array)[2]
				world = world * head_offset
				return _face_frame(world, face)
		# The link can be absent or mid-rebuild while the face skeleton is already there. Rebuild
		# the same rest offset from the two rigs so the aim never falls back to the raw body head
		# bone, whose forward is sideways.
		var head_sk := _head_skeleton(mare)
		if head_sk != null:
			var m_head := head_sk.find_bone("mHead")
			if m_head >= 0:
				var source_rest: Transform3D = sk.global_transform * sk.get_bone_global_rest(head)
				var target_rest: Transform3D = head_sk.global_transform \
					* head_sk.get_bone_global_rest(m_head)
				world = world * (source_rest.affine_inverse() * target_rest)
				return _face_frame(world, face)
		# A headless/test rig may not have either. Fall back to the body's gaze, then to the body
		# bone.
		var view: Variant = rig.body
		if face.is_empty() and view != null:
			var forward: Vector3 = view.awareness()
			var origin: Vector3 = view.skull_world()
			if forward.length_squared() > 0.000001 and origin.is_finite():
				return {"origin": origin, "forward": forward.normalized(), "up": Vector3.UP}
	return _face_frame(world, face)


## The face's forward and up in world space, from the native head rest and the mare model axes.
## The head bone's own +Z is the model's side axis, not the face.
static func _face_axes(rig, sk: Skeleton3D, head: int) -> Dictionary:
	var mare: Variant = rig.mare
	if not mare is Node3D:
		return {}
	var pivot: Variant = mare.get("pivot")
	var pivot_basis: Basis = (pivot as Node3D).global_basis if pivot is Node3D \
		else (mare as Node3D).global_basis
	var rest := sk.get_bone_global_rest(head).basis.orthonormalized()
	var model := sk.global_basis.orthonormalized().inverse()
	var forward_local := (rest.inverse() * (model * -pivot_basis.z)).normalized()
	var up_local := (rest.inverse() * (model * pivot_basis.y)).normalized()
	var head_world := sk.global_transform * sk.get_bone_global_pose(head)
	var forward := (head_world.basis * forward_local).normalized()
	var up := (head_world.basis * up_local).normalized()
	if not forward.is_finite() or not up.is_finite():
		return {}
	return {"forward": forward, "up": up}


## The face origin with the corrected face axes; the raw bone basis is the fallback only for a rig
## with no model or pivot.
static func _face_frame(world: Transform3D, face: Dictionary) -> Dictionary:
	if not face.is_empty():
		return {"origin": world.origin, "forward": face["forward"], "up": face["up"]}
	return {"origin": world.origin, "forward": world.basis.z.normalized(),
		"up": world.basis.y.normalized()}


## The OpenPony face skeleton, when the game body carries one.
static func _head_skeleton(mare: Variant) -> Skeleton3D:
	if mare == null:
		return null
	var boop: Variant = mare.get("boop_node")
	if boop == null:
		return null
	var value: Variant = boop.get("head_skeleton")
	return value as Skeleton3D


## Swing the neck chain toward the look point by the shortest arc from its current pose, so the bed
## and body orientation drop out. `rotate_free()` because the authored pose exceeds the joint limits.
func _aim_gaze(rig, sk: Skeleton3D, weight: float, look_point: Vector3) -> void:
	if rig.neck.is_empty() or not look_point.is_finite() or weight <= 0.0001:
		return
	var frame := _head_gaze_frame(rig, sk)
	if frame.is_empty():
		return
	var origin: Vector3 = frame["origin"]
	var forward: Vector3 = frame["forward"]
	var to := look_point - origin
	if to.length_squared() < 0.0001 or forward.length_squared() < 0.000001:
		return
	# Blend target: at full weight the residual is zero. Keep the per-frame budget so an early
	# pose blend under-aims instead of snapping the head straight to Anon.
	var desired := forward.angle_to(to) * (1.0 - clampf(weight, 0.0, 1.0))
	# The head origin moves as the neck bends, so one shortest-arc correction leaves a few
	# degrees behind. Re-read the body head + link offset and mop up that residual here; the head
	# skeleton has not updated yet inside this modifier.
	for _step: int in 3:
		frame = _head_gaze_frame(rig, sk)
		if frame.is_empty():
			break
		origin = frame["origin"]
		forward = frame["forward"]
		to = look_point - origin
		if to.length_squared() < 0.0001:
			break
		var error := forward.angle_to(to)
		if error <= desired + 0.0005:
			break
		var axis_world := forward.cross(to)
		if axis_world.length_squared() < 0.0000001:
			break
		var axis := (sk.global_basis.inverse() * axis_world.normalized()).normalized()
		var step_angle := error - desired
		for i: int in rig.neck.size():
			rig.rotate_free(sk, rig.neck[i], axis,
				step_angle * GLANCE_SHARES[mini(i, GLANCE_SHARES.size() - 1)])
	_level_head(rig, sk, weight)


## Roll the head about its own forward axis until her head is level with the world; aiming alone
## fixes only the face direction and leaves the head tilted when the pose rolls the neck.
func _level_head(rig, sk: Skeleton3D, weight: float) -> void:
	if rig.neck.is_empty() or weight <= 0.0001:
		return
	var frame := _head_gaze_frame(rig, sk)
	if frame.is_empty():
		return
	var forward: Vector3 = frame["forward"]
	var up: Vector3 = frame.get("up", Vector3.UP)
	# A face aimed nearly straight down or up has no stable roll reference; leaving the head on its
	# neutral roll is steadier than chasing a collapsing up projection every frame.
	if absf(forward.normalized().dot(Vector3.UP)) > 0.985:
		return
	var target_up := Vector3.UP - forward * Vector3.UP.dot(forward)
	if target_up.length_squared() < 0.0001 or up.length_squared() < 0.000001:
		return
	var angle: float = up.normalized().signed_angle_to(target_up.normalized(), forward)
	if absf(angle) < 0.002:
		return
	# Spread the roll down the neck the same way the aim is spread: rolling the head alone leaves the
	# neck joint twisted (a crooked neck), and three small turns read as one soft tilt.
	var axis := (sk.global_basis.inverse() * forward).normalized()
	var total: float = angle * clampf(weight, 0.0, 1.0)
	for i: int in rig.neck.size():
		rig.rotate_free(sk, rig.neck[i], axis,
			total * GLANCE_SHARES[mini(i, GLANCE_SHARES.size() - 1)])


## A small off-target look for the nuzzle pulse, expressed as an angle at the target distance.
func _nuzzle_look_point(rig, sk: Skeleton3D, look_point: Vector3, pulse: float) -> Vector3:
	var frame := _head_gaze_frame(rig, sk)
	if frame.is_empty():
		return look_point
	var origin: Vector3 = frame["origin"]
	var distance := origin.distance_to(look_point)
	if distance < 0.01:
		return look_point
	var degrees := _value("nuzzle_scale") * 8.0 * clampf(pulse, 0.0, 1.0)
	if absf(degrees) < 0.01:
		return look_point
	var right: Vector3 = (sk.global_basis * rig.right_axis(sk)).normalized()
	var up: Vector3 = (sk.global_basis * rig.up_axis(sk)).normalized()
	var offset: Vector3 = (right + up * 0.25).normalized() * tan(deg_to_rad(degrees)) * distance
	return look_point + offset


func _nuzzle_pulse(clock: float) -> float:
	var period := maxf(0.1, _value("nuzzle_period"))
	var duration := maxf(0.05, _value("nuzzle_duration"))
	var phase := fmod(clock, period)
	if phase > duration:
		return 0.0
	return sin(phase / duration * PI)


func _value(key: String) -> float:
	return float(_config[key])
