extends SkeletonModifier3D
## The cowgirl ride. She drives the stroke: her pelvis travels the measured shaft while Anon holds
## his place on the bed. Each leg bends so its hoof point stays put while the pelvis and spine move;
## the authored pose lays the pair out, and this sway only adds the live ride, so a pose that never
## becomes steady never gets a second motion on top of its blend.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The share of the seat each spine joint above the pelvis receives. The chest follows at half the
## pelvis travel, so her torso rides with the sink without collapsing onto him.
const SPINE_GRADES: Array[float] = [0.8, 0.65, 0.5]
## The share of the torso rise each spine joint receives; the chest lifts more than the waist.
const RISE_GRADES: Array[float] = [0.4, 0.75, 1.0]
## The bones the write resets each pass: only the pelvis and spine this sway moves. Every limb is
## a child of one of them, so the legs and tail ride with the pelvis instead of being pinned.
const RESET_BONES: Array[String] = ["pony_hips", "pony_spine1", "pony_spine2", "pony_spine3"]
const SPINE_BONES: Array[String] = ["pony_spine1", "pony_spine2", "pony_spine3"]
## The nominal shaft length when the anatomy is off, matching the stroke scale's own fallback. The
## ride then spans the same distance the stroke meter does, with no authored penetration to remove.
const FALLBACK_STROKE_M := 0.2

var mare: Node3D
## The pose bindings the session hands the live view and the anatomy offsets through. Held weakly,
## so the modifier never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null


## Point the modifier at the pose bindings; the session binds once it installs the modifier.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null

var _hips := -1
var _spine: Array[int] = []
var _reset: Array[int] = []
var _reset_base: Array[Transform3D] = []
## One reusable slot per spine bone for the base world pose this write reads before the pelvis
## moves; every pass overwrites it so the write never allocates.
var _work: Array[Transform3D] = []
var _cached := false
## One planted-end entry per leg: the two bones the solve writes, the hoof/hand target it holds,
## and the measured segment lengths and end direction. Built once per pose, read every pass.
var _plants: Array[Dictionary] = []
## The applied ride, smoothed by the spring: the pelvis pitch at depth, the torso rise at depth and
## the seat travel along the shaft.
var _pitch := 0.0
var _pitch_velocity := 0.0
var _rise := 0.0
var _rise_velocity := 0.0
var _seat := 0.0
var _seat_velocity := 0.0
## The stroke measured off the live part when the ride first settles: its visible length and how
## much of it the authored pose already has inside her. The ride lifts that authored penetration
## away at the top and returns it at full depth, so full dive is fully seated.
var _stroke_length := 0.0
var _authored_penetration := 0.0
var _measured := false
## The live anatomy values this pass read, kept for the debug rows.
var _wanted := Vector3.ZERO
var _seat_dir := Vector3.ZERO
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## The pose-change hook: a family or profile change drops the cached base, the measured stroke and
## the springs, so the next pose never inherits the previous ride. A shared keep is a cheap no-op.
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
	_cached = false
	_pitch = 0.0
	_pitch_velocity = 0.0
	_rise = 0.0
	_rise_velocity = 0.0
	_seat = 0.0
	_seat_velocity = 0.0
	_stroke_length = 0.0
	_authored_penetration = 0.0
	_measured = false
	_wanted = Vector3.ZERO
	_seat_dir = Vector3.ZERO


## Only a steady cowgirl act rides. The entrance and every authored edge belong to the pose blend,
## so the sway stays out of them and out of every other pose.
func _active() -> bool:
	if not is_instance_valid(mare):
		return false
	var bindings := _bindings()
	if bindings == null or bindings.pose_view == null:
		return false
	# The session's entrance and exit phases and the authored edge both settle the pose; the ride
	# must not cache a mid-entrance base or add a second motion on top of a blend.
	if bindings.pose != null and not bindings.pose.steady():
		return false
	var view: POSE_VIEW = bindings.pose_view
	return view.active and str(view.id) == CATALOG.COWGIRL \
		and int(view.pose_state) == POSE_VIEW.STEADY


func _process_modification_with_delta(delta: float) -> void:
	if not _active():
		return
	PERF.begin("pose_ride")
	_tick(delta)
	_write(get_skeleton())
	PERF.end("pose_ride")


## The session's render-time replay: the body bones are rewritten after the modifier pass, so write
## the current ride once more. The springs advance only in the modifier pass.
func apply_render(sk: Skeleton3D) -> void:
	if not _active():
		return
	_write(sk)


func _tick(delta: float) -> void:
	var bindings := _bindings()
	if not is_instance_valid(mare) or bindings == null:
		return
	if not _measured:
		_measure_stroke(bindings)
	var depth := 0.0
	if bindings.readiness != null:
		depth = clampf(bindings.readiness.depth(), 0.0, 1.0)
	var pitch_target := deg_to_rad(C.ride_pitch_deg) * depth
	var rise_target := C.ride_torso_m * depth
	var seat_target := 0.0
	if _measured and _stroke_length > 0.001:
		# Full depth is the whole shaft inside her, measured from the tip at the authored entrance.
		# The authored pose may already seat part of him; lift exactly that part away at the top.
		var seated := _stroke_length * depth
		seat_target = clampf(seated - _authored_penetration,
			-_authored_penetration, _stroke_length - _authored_penetration)
	_wanted = _wanted_offset(bindings)
	_seat_dir = _seat_direction(bindings)
	# A critically damped spring is the exact response of a mass on a dashpot; the analytic step is
	# stable for any frame time, which a stiffness-times-delta integration is not at a small
	# smoothing value. One decay per pass drives all three axes.
	var rate := 1.0 / maxf(C.ride_smoothing_s, 0.01)
	var step := clampf(delta, 0.0, 0.5)
	var decay := exp(-rate * step)
	var pitch_error := _pitch - pitch_target
	var pitch_speed := _pitch_velocity + pitch_error * rate
	_pitch = pitch_target + (pitch_error + pitch_speed * step) * decay
	_pitch_velocity = (pitch_speed - (pitch_error + pitch_speed * step) * rate) * decay
	var rise_error := _rise - rise_target
	var rise_speed := _rise_velocity + rise_error * rate
	_rise = rise_target + (rise_error + rise_speed * step) * decay
	_rise_velocity = (rise_speed - (rise_error + rise_speed * step) * rate) * decay
	var seat_error := _seat - seat_target
	var seat_speed := _seat_velocity + seat_error * rate
	_seat = seat_target + (seat_error + seat_speed * step) * decay
	_seat_velocity = (seat_speed - (seat_error + seat_speed * step) * rate) * decay


## Measure the ride once from the authored pose: the visible shaft length and how much of it is
## already inside her. The part is the authority; without a part the nominal stroke length stands
## in, and an enabled part that is not showing yet is retried next pass.
func _measure_stroke(bindings: BINDINGS) -> void:
	var anon: Variant = _anon(bindings)
	if anon == null:
		_stroke_length = FALLBACK_STROKE_M
		_authored_penetration = 0.0
		_measured = true
		return
	if not anon.showing():
		return
	var root: Vector3 = anon.root_now()
	var tip: Vector3 = anon.tip_world()
	if not root.is_finite() or not tip.is_finite():
		return
	var shaft: Vector3 = tip - root
	var length: float = shaft.length()
	if length <= 0.001:
		return
	var opening := Vector3.INF
	if bindings.anatomy_stage != null:
		opening = bindings.anatomy_stage.opening()
	if not opening.is_finite() or opening.length_squared() < 0.000001:
		return
	var along: float = (opening - root).dot(shaft / length)
	_stroke_length = length
	_authored_penetration = clampf(length - along, 0.0, length)
	_measured = true


## The wanted pelvis offset the anatomy would ask of Anon, or zero. The ride reads it only to
## report and to fall back on for the seat direction; it never translates the pelvis with it.
func _wanted_offset(bindings: BINDINGS) -> Vector3:
	var anon: Variant = _anon(bindings)
	if anon == null:
		return Vector3.ZERO
	var wanted: Vector3 = anon.hip_offset()
	return wanted if wanted.is_finite() else Vector3.ZERO


## The seat's world direction: down the live shaft, so she sinks onto Anon instead of traveling
## across the mattress. A hidden or absent part falls back through the wanted offset to the body's
## own down axis.
func _seat_direction(bindings: BINDINGS) -> Vector3:
	var anon: Variant = _anon(bindings)
	if anon != null:
		var root: Vector3 = anon.root_now()
		var tip: Vector3 = anon.tip_world()
		if root.is_finite() and tip.is_finite():
			var shaft: Vector3 = tip - root
			if shaft.length_squared() > 0.000001:
				return -shaft.normalized()
		var wanted: Vector3 = anon.hip_offset()
		if wanted.length_squared() > 0.000001:
			return -wanted.normalized()
	if is_instance_valid(mare):
		var down := -mare.global_basis.y.normalized()
		if down.length_squared() > 0.5:
			return down
	return Vector3.DOWN


## The live Anon anatomy node, or null when the anatomy is off or absent.
func _anon(bindings: BINDINGS) -> Variant:
	if bindings.anatomy_stage == null:
		return null
	return bindings.anatomy_stage.anon()


## Read the rig once: the bone indices and the local pose every write resets to, plus the foreleg
## target and segment lengths the solve holds while the pelvis rides.
func _cache(sk: Skeleton3D) -> void:
	_cached = true
	_hips = sk.find_bone("pony_hips")
	_reset.clear()
	_reset_base.clear()
	for name: String in RESET_BONES:
		var bone := sk.find_bone(name)
		if bone < 0:
			continue
		_reset.append(bone)
		_reset_base.append(sk.get_bone_pose(bone))
	_spine.clear()
	for name: String in SPINE_BONES:
		_spine.append(sk.find_bone(name))
	_work.resize(_spine.size())
	_plants.clear()
	for side: String in ["L", "R"]:
		_cache_plant(sk, "pony_upperArm_" + side, "pony_lowerArm_" + side,
			"pony_hand_" + side)
		_cache_plant(sk, "pony_femur_" + side, "pony_tibia_" + side, "pony_hoof_" + side)


## Cache one leg's planted end: the two bones the solve rotates, the hoof/hand point it holds, and
## the end's direction in the lower bone. A missing or degenerate chain is skipped.
func _cache_plant(sk: Skeleton3D, upper_name: String, lower_name: String,
		end_name: String) -> void:
	var upper := sk.find_bone(upper_name)
	var lower := sk.find_bone(lower_name)
	var end := sk.find_bone(end_name)
	if upper < 0 or lower < 0 or end < 0:
		return
	var upper_g := sk.get_bone_global_pose(upper)
	var lower_g := sk.get_bone_global_pose(lower)
	var end_g := sk.get_bone_global_pose(end)
	var upper_len := upper_g.origin.distance_to(lower_g.origin)
	var lower_len := lower_g.origin.distance_to(end_g.origin)
	if upper_len < 0.001 or lower_len < 0.001:
		return
	_plants.append({
		"upper": upper,
		"lower": lower,
		"end": end,
		"upper_len": upper_len,
		"lower_len": lower_len,
		"end_in_lower": lower_g.affine_inverse() * end_g.origin,
		"end_basis": end_g.basis,
		"target": end_g.origin,
	})


func _write(sk: Skeleton3D) -> void:
	if not is_instance_valid(mare) or sk == null:
		return
	if not _cached:
		_cache(sk)
	if _hips < 0:
		return
	# The skeleton pose persists between frames; restore every bone this sway touches before adding
	# this frame's ride, or the offsets would accumulate on every pass and on every render replay.
	for i: int in _reset.size():
		sk.set_bone_pose(_reset[i], _reset_base[i])
	# Setting a bone's global pose does not refresh its children, so the spine base globals are read
	# before the pelvis moves.
	for i: int in _spine.size():
		_work[i] = sk.get_bone_global_pose(_spine[i]) if _spine[i] >= 0 else Transform3D.IDENTITY
	var local := Vector3.ZERO
	if absf(_seat) > 0.00001 and _seat_dir.length_squared() > 0.5:
		local = sk.global_basis.inverse() * (_seat_dir * _seat)
	if local.length_squared() < 0.0000000001 and absf(_pitch) < 0.00001 and absf(_rise) < 0.00001:
		return
	var hip_pose := sk.get_bone_global_pose(_hips)
	var hip_at := hip_pose.origin
	hip_pose.origin += local
	# The pitch is the one pelvis rotation, so the spine follows it about the same joint instead of
	# counter-rotating at the waist and shearing the mesh there.
	var pitch_basis := Basis.IDENTITY
	if absf(_pitch) > 0.00001:
		var side := (sk.global_basis.inverse() * mare.global_basis.x).normalized()
		if side.length_squared() > 0.5:
			pitch_basis = Basis(side, _pitch)
	hip_pose.basis = pitch_basis * hip_pose.basis
	sk.set_bone_global_pose(_hips, hip_pose)
	# The torso rise is spine-only: her opening keeps riding with the pelvis, not with the chest.
	var up := (sk.global_basis.inverse() * mare.global_basis.y).normalized()
	var lift := up * _rise if up.length_squared() > 0.5 else Vector3.ZERO
	for i: int in _spine.size():
		if _spine[i] < 0:
			continue
		var pose: Transform3D = _work[i]
		pose.origin = hip_at + pitch_basis * (pose.origin - hip_at) + local * SPINE_GRADES[i]
		pose.origin += lift * RISE_GRADES[i]
		pose.basis = pitch_basis * pose.basis
		sk.set_bone_global_pose(_spine[i], pose)
	# Only the hooves are fixed; the pelvis and spine carry the rest of her, tail included. Each leg
	# solve bends from the moving root to its authored point.
	_solve_legs(sk)
	# The anatomy part measures its wanted offset from Anon's pelvis. Reporting the seat as the
	# effective pelvis travel keeps that request from growing as she rides; it never moves him.
	if absf(_seat) > 0.00001 and _seat_dir.length_squared() > 0.5:
		var bindings := _bindings()
		if bindings != null:
			var anon: Variant = _anon(bindings)
			if anon != null:
				anon.note_hip_offset(-_seat_dir * _seat)


## Hold each hoof at its authored point with a two-bone solve from the live root. The upper and
## lower bones rotate; the wrist/hand and lower-leg local poses stay authored, so the hoof point
## stays planted while the pelvis rides.
func _solve_legs(sk: Skeleton3D) -> void:
	for entry: Dictionary in _plants:
		var upper: int = int(entry["upper"])
		var lower: int = int(entry["lower"])
		var end: int = int(entry["end"])
		if upper < 0 or lower < 0 or end < 0:
			continue
		var upper_g := sk.get_bone_global_pose(upper)
		var shoulder := upper_g.origin
		var target: Vector3 = entry["target"]
		var to_target := target - shoulder
		var raw := to_target.length()
		var upper_len: float = entry["upper_len"]
		var lower_len: float = entry["lower_len"]
		if raw < 0.001 or upper_len < 0.001 or lower_len < 0.001:
			continue
		var dir := to_target / raw
		var distance := clampf(raw, absf(upper_len - lower_len) + 0.0001,
			upper_len + lower_len - 0.0001)
		var cos_a := clampf((upper_len * upper_len + distance * distance
			- lower_len * lower_len) / (2.0 * upper_len * distance), -1.0, 1.0)
		var bend := acos(cos_a)
		var lower_g0 := sk.get_bone_global_pose(lower)
		var pole := lower_g0.origin - shoulder
		pole -= dir * pole.dot(dir)
		if pole.length_squared() < 0.000001:
			var up := (sk.global_basis.inverse() * mare.global_basis.y).normalized()
			pole = up - dir * up.dot(dir)
		if pole.length_squared() < 0.000001:
			var side := (sk.global_basis.inverse() * mare.global_basis.x).normalized()
			pole = side - dir * side.dot(dir)
		if pole.length_squared() < 0.000001:
			continue
		pole = pole.normalized()
		var elbow := shoulder + (dir * cos(bend) + pole * sin(bend)) * upper_len
		var lower_offset := sk.get_bone_pose_position(lower)
		var upper_axis := (upper_g.basis * lower_offset).normalized()
		var elbow_dir := (elbow - shoulder).normalized()
		if upper_axis.dot(elbow_dir) < -0.9999:
			continue
		var q1 := Quaternion(upper_axis, elbow_dir)
		sk.set_bone_global_pose(upper,
			Transform3D(Basis(q1) * upper_g.basis, upper_g.origin))
		var lower_g := sk.get_bone_global_pose(lower)
		var end_in_lower: Vector3 = entry["end_in_lower"]
		var end_vec := lower_g.basis * end_in_lower
		var target_dir := target - lower_g.origin
		if end_vec.length_squared() < 0.000001 or target_dir.length_squared() < 0.000001:
			continue
		if end_vec.normalized().dot(target_dir.normalized()) < -0.9999:
			continue
		var q2 := Quaternion(end_vec.normalized(), target_dir.normalized())
		sk.set_bone_global_pose(lower,
			Transform3D(Basis(q2) * lower_g.basis, lower_g.origin))
		# Keep the hoof itself flat and still at the point the leg actually reached; only the leg
		# bends. The end origin is left where the chain put it, so a reach limit slides the hoof
		# instead of stretching the end bone.
		var end_basis: Basis = entry["end_basis"]
		var end_g := sk.get_bone_global_pose(end)
		sk.set_bone_global_pose(end, Transform3D(end_basis, end_g.origin))


## Debug only: the measured stroke, the live seat and the cowgirl kiss gap for the show-data rows.
func debug_rows() -> Array[String]:
	var out: Array[String] = []
	out.append("ride stroke=%.3f authored=%.3f seat=%.3f dir=%s wanted=%s" % [
		_stroke_length, _authored_penetration, _seat, str(_seat_dir), str(_wanted)])
	out.append("cowgirl vulva_drop=%.1fmm palm=%.1f°" % [
		C.cowgirl_vulva_drop_mm, C.cowgirl_palm_angle_deg])
	var sk := get_skeleton()
	if sk != null and not _plants.is_empty():
		var worst := 0.0
		for entry: Dictionary in _plants:
			var end := int(entry["end"])
			if end >= 0:
				worst = maxf(worst,
					sk.get_bone_global_pose(end).origin.distance_to(entry["target"]))
		out.append("hoof error=%.4f m" % worst)
	var bindings := _bindings()
	if bindings != null and bindings.body != null and bindings.pose != null:
		var mouth := bindings.body.mouth_point()
		if not mouth.is_finite():
			mouth = bindings.body.face_point(MOTION.FACE_FORWARD_SHARE)
		var act: Variant = bindings.pose.act_body()
		var his: Vector3 = act.mouth_point() if act != null else Vector3.INF
		if mouth.is_finite() and his.is_finite():
			var amount: float = float(bindings.camera.kiss_amount()) if bindings.camera != null else 0.0
			out.append("kiss gap=%.3f reach=%.3f amount=%.2f" % [
				mouth.distance_to(his), C.cowgirl_kiss_reach_cm / 100.0, amount])
	return out
