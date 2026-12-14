extends SkeletonModifier3D
## The face-sit body response. Her pelvis and spine carry a light lateral sway and sink toward the
## bed on the thrust; the contact driver keeps her anus on his mouth. Anon stays placed, so this is
## a body motion inside the contact offset, not a second slide of the whole pair.

const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The light lateral sway, in metres, and its angular rate.
const SWAY_M := 0.005
const SWAY_RATE := 1.6
## The sit spring's time constant; the travel itself is the debug setting.
const SIT_SMOOTHING_S := 0.12
## The share of the pelvis motion each spine joint receives; the chest follows the sink.
const SPINE_GRADES: Array[float] = [0.8, 0.65, 0.5]
## The bones the write resets each pass: only the pelvis and spine this sway moves.
const RESET_BONES: Array[String] = ["pony_hips", "pony_spine1", "pony_spine2", "pony_spine3"]
const SPINE_BONES: Array[String] = ["pony_spine1", "pony_spine2", "pony_spine3"]

var mare: Node3D
## The pose bindings the session hands the live view and stroke through; held weakly.
var _bindings_ref: WeakRef = null

var _hips := -1
var _spine: Array[int] = []
var _reset: Array[int] = []
var _reset_base: Array[Transform3D] = []
var _work: Array[Transform3D] = []
var _cached := false
## The live sway clock and the spring-smoothed sit.
var _clock := 0.0
var _sit := 0.0
var _sit_velocity := 0.0
var _sit_target := 0.0
## The world axes this pass read: the bed's lateral and down lines.
var _side_dir := Vector3.RIGHT
var _sit_dir := Vector3.DOWN
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## The pose bindings, or null outside the act.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null


## Point the modifier at the pose bindings.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null


## A pose-change hook: a family or profile change drops the cached base and the springs, so the
## next face-sit does not inherit the previous sway. A shared keep is a no-op.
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
	_clock = 0.0
	_sit = 0.0
	_sit_velocity = 0.0
	_sit_target = 0.0
	_side_dir = Vector3.RIGHT
	_sit_dir = Vector3.DOWN


## Only a steady face-sit body acts. The entrance and every authored edge belong to the pose blend.
func _active() -> bool:
	if not is_instance_valid(mare):
		return false
	var bindings := _bindings()
	if bindings == null or bindings.pose_view == null:
		return false
	if bindings.pose != null and not bindings.pose.steady():
		return false
	var view: POSE_VIEW = bindings.pose_view
	return view.active and str(view.id) == CATALOG.BED_FACESIT \
		and str(view.contact_kind) == "face" \
		and int(view.pose_state) == POSE_VIEW.STEADY


func _process_modification_with_delta(delta: float) -> void:
	if not _active():
		return
	PERF.begin("pose_facesit")
	_tick(delta)
	_write(get_skeleton())
	PERF.end("pose_facesit")


## The session's render-time replay: the body bones are rewritten after the modifier pass, so write
## the current sway and sit once more. The springs advance only in the modifier pass.
func apply_render(sk: Skeleton3D) -> void:
	if not _active():
		return
	_write(sk)


## Advance the clock and ease the sit toward its depth target. The bed frame's axes come from the
## live view, so the sway stays in the bed's lateral line whatever way the bed faces.
func _tick(delta: float) -> void:
	var bindings := _bindings()
	if not is_instance_valid(mare) or bindings == null:
		return
	var depth := 0.0
	if bindings.readiness != null:
		depth = clampf(bindings.readiness.depth(), 0.0, 1.0)
	_clock += maxf(delta, 0.0)
	_sit_target = C.facesit_sit_mm / 1000.0 * depth
	var frame_value: Variant = bindings.pose_view.bed_frame
	if frame_value is Transform3D:
		var frame: Transform3D = frame_value
		var side := frame.basis.x.normalized()
		if side.length_squared() > 0.5:
			_side_dir = side
		var down := -frame.basis.y.normalized()
		if down.length_squared() > 0.5:
			_sit_dir = down
	var rate := 1.0 / maxf(SIT_SMOOTHING_S, 0.01)
	var step := clampf(delta, 0.0, 0.5)
	var decay := exp(-rate * step)
	var error := _sit - _sit_target
	var speed := _sit_velocity + error * rate
	_sit = _sit_target + (error + speed * step) * decay
	_sit_velocity = (speed - (error + speed * step) * rate) * decay


func _write(sk: Skeleton3D) -> void:
	if not is_instance_valid(mare) or sk == null:
		return
	if not _cached:
		_cache(sk)
	if _hips < 0:
		return
	var sway := sin(_clock * SWAY_RATE) * SWAY_M
	if absf(sway) < 0.000001 and absf(_sit) < 0.00001:
		return
	var world := _side_dir * sway + _sit_dir * _sit
	var local := sk.global_basis.inverse() * world
	# The skeleton pose persists between frames; restore every bone this sway touches before adding
	# this frame's motion, or the offsets accumulate on every pass and every render replay.
	for i: int in _reset.size():
		sk.set_bone_pose(_reset[i], _reset_base[i])
	for i: int in _spine.size():
		_work[i] = sk.get_bone_global_pose(_spine[i]) if _spine[i] >= 0 else Transform3D.IDENTITY
	var hip_pose := sk.get_bone_global_pose(_hips)
	var hip_at := hip_pose.origin
	hip_pose.origin += local
	sk.set_bone_global_pose(_hips, hip_pose)
	for i: int in _spine.size():
		if _spine[i] < 0:
			continue
		var pose: Transform3D = _work[i]
		pose.origin += local * SPINE_GRADES[i]
		sk.set_bone_global_pose(_spine[i], pose)


## Read the rig once: the bone indices and the local pose every write resets to.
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


## Debug only: the live sway and sit for the show-data rows.
func debug_rows() -> Array[String]:
	return ["face-sit sway=%.4f sit=%.4f side=%s down=%s" % [
		sin(_clock * SWAY_RATE) * SWAY_M, _sit, str(_side_dir), str(_sit_dir)]]
