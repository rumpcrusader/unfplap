extends SkeletonModifier3D
## The cowgirl ride. A pony straddling Anon takes her share of the wanted pelvis offset on her own
## hips while his body keeps the rest, so the pair closes the gap from both sides instead of his
## whole body driving her. The authored pose arranges the seat; this sway only adds the live ride,
## so a pose that never becomes steady never gets a second motion on top of its blend.

const PT := preload("res://mods/unfplap/act/pose/types.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The share of the hip offset each spine joint above the pelvis receives, so the waist travels with
## her instead of being left behind.
const SPINE_GRADES: Array[float] = [0.55, 0.3, 0.12]
## The share of the torso rise each spine joint receives; the chest lifts more than the waist.
const RISE_GRADES: Array[float] = [0.4, 0.75, 1.0]
## The bones the write resets each pass, pelvis and spine before the hind legs so a child is always
## read after its parent was restored.
const RESET_BONES: Array[String] = ["pony_hips", "pony_spine1", "pony_spine2", "pony_spine3",
	"pony_femur_L", "pony_tibia_L", "pony_legLower_L", "pony_tarsal_L", "pony_hoof_L",
	"pony_femur_R", "pony_tibia_R", "pony_legLower_R", "pony_tarsal_R", "pony_hoof_R"]
## The hind-leg root at each hip. Its whole global pose is held while the pelvis rides, so the
## authored leg and hoof plant survive and the joint that gives is the hip under her body, not the
## visible knee.
const HELD_BONES: Array[String] = ["pony_femur_L", "pony_femur_R"]
const SPINE_BONES: Array[String] = ["pony_spine1", "pony_spine2", "pony_spine3"]

var mare: Node3D
## The pose bindings the session hands the live view and the wanted offset through. Held weakly, so
## the modifier never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> PT.PoseBindings:
	return _bindings_ref.get_ref() as PT.PoseBindings if _bindings_ref != null else null


## Point the modifier at the pose bindings; the session binds once it installs the modifier.
func bind(bindings: PT.PoseBindings) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null

var _hips := -1
var _spine: Array[int] = []
var _reset: Array[int] = []
var _reset_base: Array[Transform3D] = []
var _held: Array[int] = []
var _held_base: Array[Transform3D] = []
## One reusable slot per spine bone for the base world pose this write reads before the pelvis
## moves; every pass overwrites it so the write never allocates.
var _work: Array[Transform3D] = []
var _cached := false
## The applied ride, smoothed by the spring: the wanted world offset, the pelvis pitch at depth and
## the torso rise at depth.
var _offset := Vector3.ZERO
var _offset_velocity := Vector3.ZERO
var _pitch := 0.0
var _pitch_velocity := 0.0
var _rise := 0.0
var _rise_velocity := 0.0
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## The pose-change hook: a family or profile change drops the cached base and the springs, so the
## next pose never inherits the previous ride. A shared keep is a cheap no-op.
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
	_offset = Vector3.ZERO
	_offset_velocity = Vector3.ZERO
	_pitch = 0.0
	_pitch_velocity = 0.0
	_rise = 0.0
	_rise_velocity = 0.0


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
	# The attached alignment asks for the offset that puts the shaft in her. The write gives her hips
	# the configured share of it, and the act body takes the rest.
	var wanted := Vector3.ZERO
	if bindings.anatomy_stage != null:
		var anon := bindings.anatomy_stage.anon()
		if anon != null:
			wanted = anon.hip_offset()
	var depth := 0.0
	if bindings.readiness != null:
		depth = clampf(bindings.readiness.depth(), 0.0, 1.0)
	var pitch_target := deg_to_rad(C.ride_pitch_deg) * depth
	var rise_target := C.ride_torso_m * depth
	# A critically damped spring is the exact response of a mass on a dashpot; the analytic step is
	# stable for any frame time, which a stiffness-times-delta integration is not at a small
	# smoothing value. One decay per pass drives all three axes.
	var rate := 1.0 / maxf(C.ride_smoothing_s, 0.01)
	var step := clampf(delta, 0.0, 0.5)
	var decay := exp(-rate * step)
	var error := _offset - wanted
	var speed := _offset_velocity + error * rate
	_offset = wanted + (error + speed * step) * decay
	_offset_velocity = (speed - (error + speed * step) * rate) * decay
	var pitch_error := _pitch - pitch_target
	var pitch_speed := _pitch_velocity + pitch_error * rate
	_pitch = pitch_target + (pitch_error + pitch_speed * step) * decay
	_pitch_velocity = (pitch_speed - (pitch_error + pitch_speed * step) * rate) * decay
	var rise_error := _rise - rise_target
	var rise_speed := _rise_velocity + rise_error * rate
	_rise = rise_target + (rise_error + rise_speed * step) * decay
	_rise_velocity = (rise_speed - (rise_error + rise_speed * step) * rate) * decay


## Read the rig once: the bone indices and the local pose every write resets to, plus the world
## pose the lower legs hold while the pelvis rides.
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
	_held.clear()
	_held_base.clear()
	for name: String in HELD_BONES:
		var bone := sk.find_bone(name)
		if bone < 0:
			continue
		_held.append(bone)
		_held_base.append(sk.get_bone_global_pose(bone))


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
	var share := clampf(C.ride_hip_share, 0.0, 1.0)
	var to_local := sk.global_basis.inverse()
	# The wanted offset is Anon's pelvis movement toward her; moving her opening the same way would
	# cancel his share, so her hips take theirs against it and the pair closes from both sides.
	var local := (to_local * _offset) * -share
	if local.length_squared() < 0.0000000001 and absf(_pitch) < 0.00001 and absf(_rise) < 0.00001:
		return
	var hip_pose := sk.get_bone_global_pose(_hips)
	var hip_at := hip_pose.origin
	hip_pose.origin += local
	# The pitch is the one pelvis rotation, so the spine follows it about the same joint instead of
	# counter-rotating at the waist and shearing the mesh there.
	var pitch_basis := Basis.IDENTITY
	if absf(_pitch) > 0.00001:
		var side := (to_local * mare.global_basis.x).normalized()
		if side.length_squared() > 0.5:
			pitch_basis = Basis(side, _pitch)
	hip_pose.basis = pitch_basis * hip_pose.basis
	sk.set_bone_global_pose(_hips, hip_pose)
	# The torso rise is spine-only: her opening keeps riding with the pelvis, not with the chest.
	var up := (to_local * mare.global_basis.y).normalized()
	var lift := up * _rise if up.length_squared() > 0.5 else Vector3.ZERO
	for i: int in _spine.size():
		if _spine[i] < 0:
			continue
		var pose: Transform3D = _work[i]
		pose.origin = hip_at + pitch_basis * (pose.origin - hip_at) + local * SPINE_GRADES[i]
		pose.origin += lift * RISE_GRADES[i]
		pose.basis = pitch_basis * pose.basis
		sk.set_bone_global_pose(_spine[i], pose)
	# The hind-leg roots are restored last, after the pelvis and spine, so the whole leg keeps the
	# authored mattress plant and the joint that follows the ride is the hip under her body.
	for i: int in _held.size():
		sk.set_bone_global_pose(_held[i], _held_base[i])
