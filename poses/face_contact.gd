extends RefCounted
## The bed face-sit contact driver: her seat follows his live mouth, targeting her anus.

const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const POSE := preload("res://mods/unfplap/poses/skeleton_pose.gd")

## The offset eases at this exponential rate; a few centimetres of residual land in a few frames
## without dragging her across the mattress.
const OFFSET_RATE := 9.0
## The extra press the forward lean adds at full W, so the max lean meets her instead of pushing
## the camera through the rump.
const LEAN_PRESS_M := 0.035
## The anatomy stage's unwritten anus point is the zero sentinel; a point this close to the world
## origin is not a provider.
const ANUS_EPS_SQ := 0.0000001

## The pose bindings the driver reads: the act body's posed mouth and her anus. They are held
## weakly, so the driver never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null

## True between `begin()` and `restore()`. The service only ticks it while the view names `face`.
var active := false
## True when `begin()` captured a finite mouth and anus. A missing provider leaves the driver
## active but holds the last offset instead of moving her to an invalid point.
var captured := false

var _frame := Transform3D.IDENTITY
## The captured mouth and the anus-to-mouth direction, in the bed frame at begin.
var _captured_mouth := Vector3.ZERO
var _direction := Vector3.ZERO
## The residual that puts her anus on his mouth, in frame space.
var _base_offset := Vector3.ZERO
## The live eased offset, in frame space.
var _offset := Vector3.ZERO
var _target := Vector3.INF


## Point the driver at the pose bindings. The session binds once at construction and again when
## the Act hands over the filled record.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null


## Capture the live frame, his mouth and her anus point. A missing frame or provider still
## activates the driver, so a later begin can recover; it never writes an offset without a valid
## pair.
func begin(view: POSE_VIEW, frame: Variant) -> bool:
	active = true
	captured = false
	_target = Vector3.INF
	_offset = Vector3.ZERO
	if not frame is Transform3D:
		return false
	_frame = frame as Transform3D
	var mouth := _face_point()
	var anus := _anus_point()
	if not mouth.is_finite() or not anus.is_finite():
		if view != null and mouth.is_finite():
			view.contact_target = mouth
		return false
	var inverse := _frame.affine_inverse()
	var mouth_frame := inverse * mouth
	var anus_frame := inverse * anus
	_captured_mouth = mouth_frame
	_base_offset = mouth_frame - anus_frame
	var gap := _base_offset
	_direction = gap.normalized() if gap.length_squared() > 0.0000001 else Vector3.ZERO
	_offset = _base_offset
	_target = mouth
	captured = true
	if view != null:
		view.contact_target = mouth
	return true


## Follow the live mouth. A missing provider holds the last offset and logs once; it never writes
## an invalid point. The lean press is the only extra motion here: the body sway and sit are the
## face-sit sway modifier's.
func tick(delta: float, view: POSE_VIEW, frame: Variant, pose_node: POSE) -> void:
	if not active or not captured:
		return
	if view == null or view.contact_kind != "face":
		return
	if not frame is Transform3D:
		return
	var mouth := _face_point()
	if not mouth.is_finite():
		_write_offset(pose_node, frame as Transform3D)
		if view != null and _target.is_finite():
			view.contact_target = _target
		return
	_frame = frame as Transform3D
	var step := maxf(delta, 0.0)
	var inverse := _frame.affine_inverse()
	var mouth_frame := inverse * mouth
	var wanted := _base_offset + (mouth_frame - _captured_mouth)
	var lean := 0.0
	if _bindings() != null and _bindings().camera != null:
		lean = maxf(float(_bindings().camera.shot_lean), 0.0)
	if _direction.length_squared() > 0.0:
		wanted += _direction * (LEAN_PRESS_M * lean)
	var blend := 1.0 - exp(-OFFSET_RATE * step)
	_offset = _offset.lerp(wanted, clampf(blend, 0.0, 1.0))
	_write_offset(pose_node, _frame)
	_target = mouth
	view.contact_target = mouth


## Zero the offset and the view's contact target once. A second call is a no-op.
func restore(view: POSE_VIEW, pose_node: POSE) -> void:
	if pose_node != null:
		pose_node.contact_offset = Vector3.ZERO
	if view != null:
		view.contact_target = Vector3.INF
	reset()


## Debug only: the capture state and the applied/base offset lengths, for Show data.
func debug_rows() -> Array[String]:
	return ["face active=%s captured=%s base=%.3f offset=%.3f target=%s" % [
		str(active), str(captured), _base_offset.length(), _offset.length(), str(_target)]]


## Clear the live state without touching the view or a node. `begin()` calls it before a fresh act.
func reset() -> void:
	active = false
	captured = false
	_frame = Transform3D.IDENTITY
	_captured_mouth = Vector3.ZERO
	_direction = Vector3.ZERO
	_base_offset = Vector3.ZERO
	_offset = Vector3.ZERO
	_target = Vector3.INF


func _write_offset(pose_node: POSE, frame: Transform3D) -> void:
	if pose_node == null:
		return
	pose_node.contact_offset = frame.basis * _offset


## His posed mouth, or INF while the act body is absent.
func _face_point() -> Vector3:
	if _bindings() == null or _bindings().pose == null:
		return Vector3.INF
	var body: Variant = _bindings().pose.act_body()
	if body == null or not bool(body.live()):
		return Vector3.INF
	var value: Variant = body.mouth_point()
	return value if value is Vector3 and (value as Vector3).is_finite() else Vector3.INF


## Her live anus point, or INF when the anatomy stage has not written one. The stage's zero
## sentinel is not a world point.
func _anus_point() -> Vector3:
	if _bindings() == null or _bindings().anatomy_stage == null:
		return Vector3.INF
	var value: Vector3 = _bindings().anatomy_stage.opening()
	if not value.is_finite() or value.length_squared() < ANUS_EPS_SQ:
		return Vector3.INF
	return value
