extends SkeletonModifier3D
## The standing wing pose: the small two-wing sweep and the near wing's own tuck at her side while
## she leans. Runs after the game's WingTuck modifier, which owns the base wing pose.

const PERF := preload("res://mods/unfplap/shared/perf.gd")
const WingTuck := preload("res://mods/unfplap/shared/wing_tuck.gd")

var amount := 0.0
var angle_deg := 10.0
## Which wing tucks at her side: +1 her left, -1 her right, 0 neither.
var fold_side := 0.0
## How far the near wing is tucked: 0 is the held half-open pose, 1 the authored folded pose.
var fold := 0.0
var _left := -1
var _right := -1
## The authored tuck rows for each side, in the order of `_tuck_left_pose`/`_tuck_right_pose`.
var _tuck_left: Array[int] = []
var _tuck_right: Array[int] = []
var _tuck_left_pose: Array[Quaternion] = []
var _tuck_right_pose: Array[Quaternion] = []


func setup(skeleton: Skeleton3D, degrees: float, rows: WingTuck) -> void:
	angle_deg = degrees
	_left = skeleton.find_bone("pony_WingBase_L")
	_right = skeleton.find_bone("pony_WingBase_R")
	_tuck_left.clear()
	_tuck_right.clear()
	_tuck_left_pose.clear()
	_tuck_right_pose.clear()
	for i: int in rows.names.size():
		var bone_name := rows.names[i]
		var side := 0
		if bone_name.ends_with("_L"):
			side = 1
		elif bone_name.ends_with("_R"):
			side = -1
		else:
			continue
		var bone := skeleton.find_bone(bone_name)
		if bone < 0:
			continue
		# The game's own WingTuck builds each row from the wing bone's rest rotation, so the act
		# tucks to the authored pose instead of inventing a second wing pose.
		var rest := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
		var tuck := rest * rows.rotations[i]
		if side > 0:
			_tuck_left.append(bone)
			_tuck_left_pose.append(tuck)
		else:
			_tuck_right.append(bone)
			_tuck_right_pose.append(tuck)


func _process_modification_with_delta(_delta: float) -> void:
	PERF.begin("wing_pose")
	var skeleton := get_skeleton()
	if skeleton != null:
		_apply(skeleton)
	PERF.end("wing_pose")


## The sweep and the tuck in one pass, the tuck on top of the sweep. The suites call this without
## a playing skeleton modifier.
func _apply(skeleton: Skeleton3D) -> void:
	if absf(amount) >= 0.001:
		var angle := deg_to_rad(angle_deg * amount)
		# Rotate the wing roots around the body up axis; opposite signs sweep both wings back.
		_sweep(skeleton, _left, -angle)
		_sweep(skeleton, _right, angle)
	if absf(fold) < 0.001 or absf(fold_side) < 0.5:
		return
	if fold_side > 0.0:
		_tuck(skeleton, _tuck_left, _tuck_left_pose)
	else:
		_tuck(skeleton, _tuck_right, _tuck_right_pose)


## Blend the selected wing's bones from the held pose toward the authored tuck, leaving the other
## wing's bones untouched.
func _tuck(skeleton: Skeleton3D, bones: Array[int], poses: Array[Quaternion]) -> void:
	var weight := clampf(fold, 0.0, 1.0)
	for i: int in bones.size():
		var bone := bones[i]
		var current := skeleton.get_bone_pose_rotation(bone)
		skeleton.set_bone_pose_rotation(bone, current.slerp(poses[i], weight))


func _sweep(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, angle) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
