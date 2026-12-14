extends SkeletonModifier3D
## Missionary: lay the visible tail flat on the mattress and straighten it, on whichever chain the
## skeleton owns. The tail stays out of the authored pose because tail rigs differ. The chain turns
## onto the bed plane and its root is never moved. The held afterglow lifts and flicks the same
## chain, because the bed profile installs this modifier instead of the standing tail.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const RIG := preload("res://mods/unfplap/body/pose_rig.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const Body := preload("res://mods/unfplap/body/body.gd")

const FADE_SECONDS := 0.25
## The afterglow's lift off the mattress and its flick, the bed's share of the standing tail's two
## motions: a laid tail cannot use the standing modifier, so it carries them here.
const LIFT_ANGLE := 0.42
const LIFT_FADE := 0.4
const FLICK_SECONDS := 0.9
const FLICK_AMPLITUDE := 0.55

var mare: Body
## The pose bindings the session hands the live bed frame through. Absent outside a missionary act,
## and held weakly so the modifier never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null



## Point the modifier at the pose bindings; the session binds once it installs the modifier.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null

var amount := 0.0
var target_amount := 1.0
var lift_amount := 0.0
var lift_target := 0.0

var _bones: Array[int] = []
var _saved: Dictionary = {}
var _cached := false
## A tail living off the game skeletons: its own root is turned and restored instead.
var _root: Node3D
var _root_saved := Transform3D.IDENTITY
var _root_direction := Vector3.BACK
var _root_ready := false
var _flick_time := -1.0
var _flick_cycles := 2.0
var _hook_family := ""
var _hook_profile := ""
var _hook_seen := false


## The pose-change hook: a shared keep leaves the chain, the saved bones and the fade alone. A
## family/profile change only resets the hook cache; the service restores the bones before a remove.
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


func _ready() -> void:
	_cache()


func _cache() -> void:
	_cached = true
	_bones.clear()
	_root = mare.tail().root() if mare != null else null
	_root_ready = is_instance_valid(_root)
	if _root_ready:
		_root_saved = _root.transform
		_root_direction = mare.tail().direction(_root)
	var sk := get_skeleton()
	if sk == null:
		return
	var chain := mare.tail().chain_of(sk) if mare != null else null
	if chain != null:
		for bone: int in chain.bones:
			_bones.append(bone)
			if not _saved.has(bone):
				_saved[bone] = sk.get_bone_pose(bone)


## Hand the tail chain back as the game left it before the act; its own motion resumes next frame.
func restore_tail() -> void:
	var sk := get_skeleton()
	if sk != null:
		for bone: Variant in _saved:
			sk.set_bone_pose(int(bone), _saved[bone])
	if _root_ready and is_instance_valid(_root):
		_root.transform = _root_saved
		_root_ready = false
	_flick_time = -1.0


## The afterglow's two quick swings off the mattress; the same call the standing tail takes.
func flick(times := 2) -> void:
	_flick_cycles = float(maxi(1, times))
	_flick_time = 0.0


func _flick_angle(delta: float) -> float:
	if _flick_time < 0.0:
		return 0.0
	_flick_time += delta
	var t := _flick_time / FLICK_SECONDS
	if t >= 1.0:
		_flick_time = -1.0
		return 0.0
	return sin(t * TAU * _flick_cycles) * FLICK_AMPLITUDE * sin(t * PI)


func _process_modification_with_delta(delta: float) -> void:
	PERF.begin("tail_lay")
	_apply(delta)
	PERF.end("tail_lay")


func _apply(delta: float) -> void:
	if mare == null or not mare.live():
		return
	if not _cached:
		_cache()
	if _root_ready and not is_instance_valid(_root):
		_root_ready = false
	if _bones.is_empty() and not _root_ready:
		return
	if amount <= 0.0 and target_amount <= 0.0:
		return
	amount = move_toward(amount, target_amount, delta / maxf(FADE_SECONDS, 0.01))
	lift_amount = move_toward(lift_amount, lift_target, delta / maxf(LIFT_FADE, 0.01))
	var flick := _flick_angle(delta)
	if amount <= 0.001:
		return
	var world_back := Vector3.ZERO
	var frame: Variant = _bindings().pose_view.bed_frame \
			if _bindings() != null and _bindings().pose_view != null else null
	if frame is Transform3D:
		world_back = -(frame as Transform3D).basis.z
	else:
		world_back = -mare.basis().z
	world_back.y = 0.0
	if world_back.length_squared() < 0.000001:
		return
	world_back = world_back.normalized()
	var weight := smoothstep(0.0, 1.0, amount)
	var lift := (LIFT_ANGLE * smoothstep(0.0, 1.0, lift_amount) + flick) \
		* smoothstep(0.0, 1.0, maxf(lift_amount, 0.0))
	if _root_ready and is_instance_valid(_root):
		_lay_root(weight, world_back, lift)
		return
	var sk := get_skeleton()
	if sk == null:
		return
	var to_sk := sk.global_transform.affine_inverse()
	var target := (to_sk.basis * world_back).normalized()
	var up := (to_sk.basis * Vector3.UP).normalized()
	var lift_axis := target.cross(up)
	if lift_axis.length_squared() > 0.000001:
		lift_axis = lift_axis.normalized()
	else:
		lift_axis = Vector3.ZERO
	for i: int in _bones.size():
		var bone := _bones[i]
		var pose := sk.get_bone_global_pose(bone)
		var direction: Vector3
		if i + 1 < _bones.size():
			direction = sk.get_bone_global_pose(_bones[i + 1]).origin - pose.origin
		else:
			direction = pose.basis.z
		if direction.length_squared() < 0.000001:
			continue
		var turn := Quaternion(direction.normalized(), target)
		pose.basis = Basis(Quaternion.IDENTITY.slerp(turn, weight)) * pose.basis
		if lift_axis != Vector3.ZERO:
			# The same rotation on every link curls the chain up and lets it fall back, the
			# bed's version of the standing tail's lift and flick.
			pose.basis = Basis(lift_axis, lift * (1.0 - float(i) * 0.10)) * pose.basis
		RIG.set_global(sk, bone, pose)


## Turn a custom tail root toward the bed frame, the same target the bone path uses.
func _lay_root(weight: float, world_back: Vector3, lift: float) -> void:
	var parent := _root.get_parent() as Node3D
	var parent_basis := Basis.IDENTITY
	if is_instance_valid(parent):
		parent_basis = parent.global_transform.basis
	var direction := (_root_saved.basis * _root_direction).normalized()
	var target := (parent_basis.inverse() * world_back).normalized()
	if direction.length_squared() < 0.000001 or target.length_squared() < 0.000001:
		return
	var turn := Quaternion(direction, target)
	var rotation := Basis(Quaternion.IDENTITY.slerp(turn, weight))
	var up := (parent_basis.inverse() * Vector3.UP).normalized()
	var lift_axis := target.cross(up)
	if lift_axis.length_squared() > 0.000001:
		rotation = Basis(lift_axis.normalized(), lift) * rotation
	_root.transform = Transform3D(rotation * _root_saved.basis, _root_saved.origin)
