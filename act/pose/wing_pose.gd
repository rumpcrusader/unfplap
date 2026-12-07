extends SkeletonModifier3D
## The standing wing pose: the small two-wing sweep and the near wing's fold over Anon while she
## leans. Runs after the game's WingTuck modifier, which owns the base wing pose.

const PERF := preload("res://mods/unfplap/shared/perf.gd")

## The near wing's forward swing and downward drop from the held half-open pose. The closed fold
## keeps the open mesh, so the drop lays it over his shoulder instead of across his chest.
const FOLD_SWING_DEG := 132.0
const FOLD_DROP_DEG := 38.0

var amount := 0.0
var angle_deg := 10.0
## Which wing folds over him: +1 her left, -1 her right, 0 neither.
var fold_side := 0.0
## How far the near wing is over him: 0 is the held half-open pose, 1 the full wing-over.
var fold := 0.0
var _left := -1
var _right := -1


func setup(skeleton: Skeleton3D, degrees: float) -> void:
	angle_deg = degrees
	_left = skeleton.find_bone("pony_WingBase_L")
	_right = skeleton.find_bone("pony_WingBase_R")


func _process_modification_with_delta(_delta: float) -> void:
	PERF.begin("wing_pose")
	var skeleton := get_skeleton()
	if skeleton != null:
		_apply(skeleton)
	PERF.end("wing_pose")


## The sweep and the fold in one pass, the fold on top of the sweep. The suites call this without
## a playing skeleton modifier.
func _apply(skeleton: Skeleton3D) -> void:
	if absf(amount) >= 0.001:
		var angle := deg_to_rad(angle_deg * amount)
		# Rotate the wing roots around the body up axis; opposite signs sweep both wings back.
		_sweep(skeleton, _left, -angle)
		_sweep(skeleton, _right, angle)
	if absf(fold) < 0.001 or absf(fold_side) < 0.5:
		return
	var side := 1.0 if fold_side > 0.0 else -1.0
	var root := _left if side > 0.0 else _right
	if root < 0:
		return
	# The roots point out and back. Turning the near root away from its side carries it forward
	# across her front; the down turn about the body's forward axis then lays it over him.
	var pose := skeleton.get_bone_global_pose(root)
	var swing := Basis(Vector3.UP, -side * deg_to_rad(FOLD_SWING_DEG * fold))
	var drop := Basis(Vector3.FORWARD, side * deg_to_rad(FOLD_DROP_DEG * fold))
	pose.basis = drop * swing * pose.basis
	skeleton.set_bone_global_pose(root, pose)


func _sweep(skeleton: Skeleton3D, bone: int, angle: float) -> void:
	if bone < 0:
		return
	var pose := skeleton.get_bone_global_pose(bone)
	pose.basis = Basis(Vector3.UP, angle) * pose.basis
	skeleton.set_bone_global_pose(bone, pose)
