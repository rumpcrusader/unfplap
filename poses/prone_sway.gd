extends SkeletonModifier3D
## Missionary lying-body response. The standing body_sway modifier is intentionally not reused:
## a pony on a bed slides a little along the mattress on each thrust and nods her head, instead
## of rocking her chest forward and back over planted hooves.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")

const SLIDE_M := 0.022
const SLIDE_STIFFNESS := 62.0
const SLIDE_DAMPING := 14.0
const NOD_DEG := 3.0
const NOD_STIFFNESS := 70.0
const NOD_DAMPING := 15.0
## Flip if the slide should follow the other end of the bed on a given body orientation.
const SLIDE_SIGN := -1.0

var mare: Node3D
## The pose bindings the session hands the live view state and depth through. Held weakly, so the
## modifier never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null



## Point the modifier at the pose bindings; the session binds once it installs the modifier.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null

## Host boundary: the modifier reports one timed chunk and writes no scene value back.

var _spine := -1
var _base_local_origin := Vector3.ZERO
var _cached := false
var _slide := 0.0
var _slide_velocity := 0.0
var _nod := 0.0
var _nod_velocity := 0.0
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## The pose-change hook: a family or profile change drops the cached local origin and the springs,
## so the next pose does not inherit the previous slide or nod. A shared keep is a cheap no-op.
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
	_slide = 0.0
	_slide_velocity = 0.0
	_nod = 0.0
	_nod_velocity = 0.0


func _process_modification_with_delta(delta: float) -> void:
	var view: Variant = _bindings().pose_view if _bindings() != null else null
	if not is_instance_valid(mare) or view == null or not view.active:
		return
	PERF.begin("pose_prone")
	_apply(delta)
	PERF.end("pose_prone")


## The session's render-time replay: the body bones are rewritten after the modifier pass, so
## write the current slide and nod once more. The springs advance only in the modifier pass.
func apply_render(sk: Skeleton3D) -> void:
	var view: Variant = _bindings().pose_view if _bindings() != null else null
	if not is_instance_valid(mare) or view == null or not view.active:
		return
	_write(sk)


func _apply(delta: float) -> void:
	_tick(delta)
	_write(get_skeleton())


func _tick(delta: float) -> void:
	if not is_instance_valid(mare) or _bindings() == null:
		return
	var depth_value: float = _bindings().readiness.depth() if _bindings().readiness != null else 0.0
	var depth := clampf(float(depth_value), 0.0, 1.0)
	var slide_target := SLIDE_SIGN * depth * SLIDE_M
	var slide_accel := -SLIDE_STIFFNESS * (_slide - slide_target) - SLIDE_DAMPING * _slide_velocity
	_slide_velocity += slide_accel * delta
	_slide += _slide_velocity * delta
	var nod_target := -deg_to_rad(NOD_DEG) * depth
	var nod_accel := -NOD_STIFFNESS * (_nod - nod_target) - NOD_DAMPING * _nod_velocity
	_nod_velocity += nod_accel * delta
	_nod += _nod_velocity * delta


func _write(sk: Skeleton3D) -> void:
	if not is_instance_valid(mare) or sk == null:
		return
	if absf(_slide) < 0.00001 and absf(_slide_velocity) < 0.00001 \
			and absf(_nod) < 0.00001 and absf(_nod_velocity) < 0.00001:
		return
	if not _cached:
		_spine = sk.find_bone("pony_spine1")
		if _spine >= 0:
			_base_local_origin = sk.get_bone_pose(_spine).origin
		_cached = true
	if _spine < 0:
		return
	# The skeleton pose persists between frames; reset the spine origin before adding this
	# frame's slide, or the offset accumulates every modifier pass.
	var base := sk.get_bone_pose(_spine)
	base.origin = _base_local_origin
	sk.set_bone_pose(_spine, base)
	var forward := (sk.global_basis.inverse() * -mare.global_basis.z).normalized()
	if forward.length_squared() > 0.5:
		var body := sk.get_bone_global_pose(_spine)
		body.origin += forward * _slide
		sk.set_bone_global_pose(_spine, body)
	var right := (sk.global_basis.inverse() * mare.global_basis.x).normalized()
	if right.length_squared() < 0.5:
		return
	var neck := sk.find_bone("pony_neck2")
	var head := sk.find_bone("pony_head")
	if neck >= 0:
		var neck_pose := sk.get_bone_global_pose(neck)
		neck_pose.basis = Basis(right, _nod * 0.35) * neck_pose.basis
		sk.set_bone_global_pose(neck, neck_pose)
	if head >= 0:
		var head_pose := sk.get_bone_global_pose(head)
		head_pose.basis = Basis(right, _nod * 0.65) * head_pose.basis
		sk.set_bone_global_pose(head, head_pose)
