extends SkeletonModifier3D
## A royal presented body's kiss reach. The stock kiss pose lowers her head only as far as its
## neck reach allows and expects the body to step for the rest; the act pins her body, so a tall
## or long form stops short of Anon's lips. This modifier runs after the stock pose and before the
## foreleg pin: it bows the front gently, then finishes the neck and head reach to the same mouth
## target. It eases in and out with the kiss and leaves an ordinary body untouched.

const Rig := preload("../pose/pose_rig.gd")
const Body := preload("../../body/handle.gd")
const PERF := preload("../../shared/perf.gd")
const EASE := 0.6
const BOW_MAX_DEG := 14.0
const BOW_STEP_DEG := 1.0
const PASSES := 12
const NECK_STEP_DEG := 5.0
const HEAD_STEP_DEG := 5.0
const AT_TARGET_M := 0.012

## The stable body the reach holds; the rig reads her view, joint limits and basis from it.
var body: Body = null
## The stock affection the pose and target come from.
var affection: Node = null
## True while the act's stock kiss is live.
var want := false
var weight := 0.0
var debug := ""

var _rig := Rig.new()
var _head := -1
var _spine: Array[int] = []
var _neck: Array[int] = []


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null or body == null or not body.live():
		return
	if not _rig.cached:
		_rig.cache_body(body, sk)
	_head = sk.find_bone("pony_head")
	_spine = _rig.spine.duplicate()
	_neck = _rig.neck.duplicate()


func _process_modification_with_delta(delta: float) -> void:
	PERF.begin("kiss_reach")
	_apply(delta)
	PERF.end("kiss_reach")


func _apply(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _head < 0 or body == null or not body.live() \
			or not is_instance_valid(affection):
		return
	var live := want and str(affection.get("kind")) == "kiss"
	weight = move_toward(weight, 1.0 if live else 0.0, delta / EASE)
	if weight <= 0.0:
		return
	var pose: Variant = affection.get("pose")
	var target: Variant = affection.get("target")
	if pose == null or not target is Vector3 or not (target as Vector3).is_finite():
		return
	var mouth: Variant = pose.get("mouth_in_head")
	if not mouth is Vector3 or not (mouth as Vector3).is_finite():
		return
	var mouth_in_head := mouth as Vector3
	var goal: Vector3 = sk.global_transform.affine_inverse() * (target as Vector3)
	var before := {}
	for bone: int in _spine + _neck:
		before[bone] = sk.get_bone_pose_rotation(bone)
	_lower_front(sk, goal, mouth_in_head)
	for _pass: int in PASSES:
		for bone: int in _neck:
			_ccd(sk, bone, goal, mouth_in_head)
	if weight < 1.0:
		for bone: int in before:
			sk.set_bone_pose_rotation(bone, (before[bone] as Quaternion).slerp(
				sk.get_bone_pose_rotation(bone), weight))


## Pitch her back down about her side axis, shared over the spine, while her lips are still above
## his mouth. The foreleg pin that runs after this keeps the hooves planted.
func _lower_front(sk: Skeleton3D, goal: Vector3, mouth_in_head: Vector3) -> void:
	if _spine.is_empty():
		return
	var hips := sk.get_bone_global_pose(_spine[0]).origin
	var neck_base := sk.get_bone_global_pose(_neck[0] if not _neck.is_empty() else _head).origin
	var forward := neck_base - hips
	forward.y = 0.0
	if forward.length_squared() < 0.000001:
		return
	var side := forward.normalized().cross(Vector3.UP).normalized()
	if side.length_squared() < 0.000001:
		return
	var step := deg_to_rad(BOW_STEP_DEG) / float(_spine.size())
	var bowed := 0.0
	while bowed < deg_to_rad(BOW_MAX_DEG):
		var lips := sk.get_bone_global_pose(_head) * mouth_in_head
		if lips.y <= goal.y + AT_TARGET_M:
			return
		var moved := false
		for bone: int in _spine:
			var was := sk.get_bone_pose_rotation(bone)
			_rig.rotate_orthonormal(sk, bone, side, -step)
			if not was.is_equal_approx(sk.get_bone_pose_rotation(bone)):
				moved = true
		if not moved:
			return
		bowed += step * float(_spine.size())
	debug = "bow=%.1f" % rad_to_deg(bowed)


## One CCD step: turn `bone` so her lips move toward the goal, at most its step.
func _ccd(sk: Skeleton3D, bone: int, goal: Vector3, mouth_in_head: Vector3) -> void:
	var lips := sk.get_bone_global_pose(_head) * mouth_in_head
	var at := sk.get_bone_global_pose(bone).origin
	var from := lips - at
	var to := goal - at
	if from.length_squared() < 0.000001 or to.length_squared() < 0.000001:
		return
	var axis := from.cross(to)
	if axis.length_squared() < 0.0000000001:
		return
	var step := deg_to_rad(HEAD_STEP_DEG if bone == _head else NECK_STEP_DEG)
	_rig.rotate_orthonormal(sk, bone, axis.normalized(), minf(from.angle_to(to), step))
