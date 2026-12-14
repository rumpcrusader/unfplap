extends SkeletonModifier3D
## Standing body sway on the thrust stroke. The pelvis, chest, neck
## and head move fore/aft with raw depth while both hind-femur and foreleg chains are pinned back
## to their original origins, so the hooves stay planted. The pelvis motion also publishes its
## world offset, which the standing Anon body applies to its pinned hip so the two move together.
##

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")

const BODY_SWAY_MAX_M := 0.035
const SWAY_STIFFNESS := 90.0
const SWAY_DAMPING := 16.0

var mare: Node3D
## The pose bindings the modifier reads; the session binds once it installs the modifier. They are
## held weakly, so the modifier never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null

## The pelvis offset this modifier wrote, in world space. The standing Anon placement reads it so
## his hips follow the body the sway moved.
var _world_offset := Vector3.ZERO


## Point the modifier at the pose bindings; the session binds once it installs the modifier.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null


## The offset the last modifier pass wrote, in world space.
func offset() -> Vector3:
	return _world_offset

var _hips := -1
var _roots: Array[int] = []
var _cached := false
var _base_local_origin := Vector3.ZERO
var _offset := 0.0
var _velocity := 0.0
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


func _process_modification_with_delta(delta: float) -> void:
	PERF.begin("body_sway")
	_apply(delta)
	PERF.end("body_sway")


## The session's render-time replay: the body bones are rewritten after the modifier pass, so
## write the current offset once more. The spring advances only in the modifier pass.
func apply_render(sk: Skeleton3D) -> void:
	_write(sk)


func _exit_tree() -> void:
	_world_offset = Vector3.ZERO


## Re-read the hips origin and the limb roots on the next pass, so the sway caches from the live
## plant instead of undoing it.
func reset_base() -> void:
	_cached = false


## The pose-change hook: a family or modifier-profile change invalidates the cached plant, so the
## sway never inherits a stale base from the previous pose. A shared keep is a cheap no-op.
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
	reset_base()


func _apply(delta: float) -> void:
	_tick(delta)
	_write(get_skeleton())


func _tick(delta: float) -> void:
	if not is_instance_valid(mare) or _bindings() == null:
		return
	var depth_value: float = _bindings().readiness.depth() if _bindings().readiness != null else 0.0
	# The body rocks back on the inward stroke and forward on the outward one. The spring gives it
	# inertia instead of following the mouse depth directly.
	var target := -clampf(float(depth_value), 0.0, 1.0) * BODY_SWAY_MAX_M
	# The oral segment keeps her body still: the spring rests at its base and publishes a zero
	# offset, so Anon's pinned hip does not inherit a stale rock.
	if _bindings().pose_view != null and str(_bindings().pose_view.contact_kind) == "mouth":
		target = 0.0
		_offset = 0.0
		_velocity = 0.0
	var accel := -SWAY_STIFFNESS * (_offset - target) - SWAY_DAMPING * _velocity
	_velocity += accel * delta
	_offset += _velocity * delta


func _write(sk: Skeleton3D) -> void:
	if not is_instance_valid(mare) or _bindings() == null or sk == null:
		return
	if not _cached:
		_hips = sk.find_bone("pony_hips")
		_roots.clear()
		for side: String in ["L", "R"]:
			for bone_name: String in ["pony_upperArm_" + side, "pony_femur_" + side]:
				var root := sk.find_bone(bone_name)
				if root >= 0:
					_roots.append(root)
		if _hips >= 0:
			_base_local_origin = sk.get_bone_pose(_hips).origin
		_cached = true
	if _hips < 0 or _roots.is_empty():
		return
	# The skeleton pose persists between frames. Reset the pelvis's local origin before applying
	# this frame's offset, or the translation would accumulate every modifier pass.
	var base := sk.get_bone_pose(_hips)
	base.origin = _base_local_origin
	sk.set_bone_pose(_hips, base)
	var forward := (sk.global_basis.inverse() * -mare.global_basis.z).normalized()
	if forward.length_squared() < 0.000001:
		return
	var saved: Array[Transform3D] = []
	for root: int in _roots:
		saved.append(sk.get_bone_global_pose(root))
	if absf(_offset) > 0.00001:
		var body := sk.get_bone_global_pose(_hips)
		body.origin += forward * _offset
		sk.set_bone_global_pose(_hips, body)
		_world_offset = sk.global_transform.basis * (forward * _offset)
	else:
		_world_offset = Vector3.ZERO
	# Restore every limb root after the pelvis move so the hooves stay on the ground.
	for i: int in _roots.size():
		var root := sk.get_bone_global_pose(_roots[i])
		root.origin = saved[i].origin
		sk.set_bone_global_pose(_roots[i], root)
