extends "res://mods/unfplap/tests/support/suite.gd"
## The bed face-sit contact driver: the begin capture, the zero sentinel, the mouth follow, the
## lean press, the moving-bed carry, the missing-provider hold, the pose-change
## re-capture and the one restore. A node-less facade and fakes only.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/contacts/test_face_contact.gd

const FACE := preload("res://mods/unfplap/poses/face_contact.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")



class FakePoints:
	var mouth := Vector3.ZERO
	var opening := Vector3.ZERO
	var active := true
	var mouth_calls := 0
	var opening_calls := 0

	func live() -> bool:
		return active

	func mouth_point() -> Vector3:
		mouth_calls += 1
		return mouth

	func opening_point() -> Vector3:
		opening_calls += 1
		return opening


## The pose part's act-body handle, over the points this suite already keeps.
class ContactPose extends FAKE_POSE.FakePose:
	var points: FakePoints = null

	func act_body() -> PT.PoseActBody:
		return PT.PoseActBody.new(points) if points != null else null


class FakePoseNode extends "res://mods/unfplap/poses/skeleton_pose.gd":
	pass

func near_v(a: Vector3, b: Vector3, eps := 0.0001) -> bool:
	return a.distance_to(b) <= eps


func offset_of(driver: Variant) -> Vector3:
	return driver.get("_offset") as Vector3


func target_of(driver: Variant) -> Vector3:
	return driver.get("_target") as Vector3


func run() -> void:
	_check_capture()
	_check_zero_opening()
	_check_follow()
	_check_lean()
	_check_moving_bed()
	_check_missing_provider()
	_check_recapture()
	_check_restore()
	if failures == 0:
		print("FACE_CONTACT_PASS")
	finish()


## The anatomy part as this suite needs it: the live points it reads.
class FakeStage extends STAGE:
	var points: FakePoints = null

	func opening() -> Vector3:
		return points.opening_point() if points != null else Vector3.INF


## The bindings each driver holds; the suite keeps them alive for the check's duration.
var _bindings_keep: Array[BINDINGS] = []


func _make(points: FakePoints) -> Variant:
	var stage := FakeStage.new()
	stage.points = points
	var bindings := BINDINGS.new()
	bindings.anatomy_stage = stage
	var pose := ContactPose.new()
	pose.points = points
	bindings.pose = pose
	_bindings_keep.append(bindings)
	var driver: Variant = FACE.new()
	driver.call("bind", bindings)
	return driver


func _view(contact := "face") -> Variant:
	var view: Variant = VIEW.new()
	view.set("contact_kind", contact)
	return view


func _check_capture() -> void:
	var points := FakePoints.new()
	points.mouth = Vector3(0.34, 0.72, -1.2)
	points.opening = Vector3(0.30, 0.66, -1.1)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D(Basis(Vector3.UP, 0.6), Vector3(1.0, 0.62, -2.0))
	check(bool(driver.call("begin", view, frame)), "a face begin captures a finite pair")
	check(bool(driver.get("active")), "the driver is active after begin")
	check(bool(driver.get("captured")), "the driver captured the pair")
	var inverse := frame.affine_inverse()
	var expected := (inverse * points.mouth) - (inverse * points.opening)
	check(near_v(offset_of(driver), expected), "begin stores mouth - opening in frame space")
	check(near_v(target_of(driver), points.mouth), "begin points the view at the mouth")
	check(near_v(view.get("contact_target") as Vector3, points.mouth),
		"the view receives the mouth target")
	check(points.mouth_calls == 1 and points.opening_calls == 1,
		"begin reads the mouth and the opening once")
	var rows: Array[String] = driver.call("debug_rows")
	check(rows.size() == 1 and rows[0].contains("captured=true")
		and rows[0].contains("base=") and rows[0].contains("offset="),
		"the face-contact debug row carries the capture and both offsets")

	var no_frame: Variant = _make(points)
	check(not bool(no_frame.call("begin", _view(), null)), "begin without a frame refuses")
	check(bool(no_frame.get("active")), "a refused begin still activates for a later frame")
	check(not bool(no_frame.get("captured")), "a refused begin captures nothing")


func _check_zero_opening() -> void:
	var points := FakePoints.new()
	points.mouth = Vector3(0.2, 0.3, -0.4)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	var node := FakePoseNode.new()
	check(not bool(driver.call("begin", view, frame)),
		"the zero opening sentinel does not capture")
	check(bool(driver.get("active")), "the zero opening keeps the driver live")
	check(not bool(driver.get("captured")), "the zero opening captures no residual")
	check(near_v(offset_of(driver), Vector3.ZERO), "the zero opening leaves the offset at zero")
	driver.call("tick", 1.0, view, frame, node)
	check(near_v(node.contact_offset, Vector3.ZERO),
		"a missing opening leaves the authored pose in place")
	check(near_v(view.get("contact_target") as Vector3, points.mouth),
		"the missing opening still points the view at his mouth")
	node.free()


func _check_follow() -> void:
	var points := FakePoints.new()
	points.opening = Vector3(0.5, 0.4, 0.3)
	points.mouth = points.opening
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	var node := FakePoseNode.new()
	driver.call("begin", view, frame)
	check(near_v(offset_of(driver), Vector3.ZERO), "a zero residual starts at zero")
	points.mouth = points.opening + Vector3(0.01, 0.0, 0.0)
	driver.call("tick", 1.0, view, frame, node)
	check(offset_of(driver).x > 0.009, "the offset follows the moved mouth")
	check(near_v(node.contact_offset, offset_of(driver)), "the node gets the world offset")
	check(near_v(view.get("contact_target") as Vector3, points.mouth),
		"the view target tracks the mouth")
	var held := offset_of(driver)
	driver.call("tick", 0.0, view, frame, node)
	check(near_v(offset_of(driver), held), "a settled follow does not overshoot")
	node.free()


func _check_lean() -> void:
	var points := FakePoints.new()
	points.opening = Vector3(0.01, 0.0, 0.0)
	points.mouth = Vector3(0.06, 0.0, 0.0)
	var driver: Variant = _make(points)
	var bindings: BINDINGS = _bindings_keep[_bindings_keep.size() - 1]
	var camera := CAMERA.new()
	bindings.camera = camera
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	var node := FakePoseNode.new()
	driver.call("begin", view, frame)
	var base := offset_of(driver)
	check(near_v(base, Vector3(0.05, 0.0, 0.0)), "the follow starts from the captured residual")
	camera.shot_lean = 1.0
	driver.call("tick", 0.5, view, frame, node)
	var pressed := offset_of(driver)
	check(pressed.x > base.x + FACE.LEAN_PRESS_M * 0.9,
		"a full forward lean presses her toward his mouth")
	camera.shot_lean = 0.0
	var idle: Variant = _make(points)
	idle.call("begin", _view(), frame)
	var idle_node := FakePoseNode.new()
	idle.call("tick", 0.5, _view(), frame, idle_node)
	check(near_v(offset_of(idle), base), "a zero lean keeps the captured follow")
	node.free()
	idle_node.free()


func _check_moving_bed() -> void:
	var points := FakePoints.new()
	points.mouth = Vector3(0.2, 0.3, -0.4)
	points.opening = Vector3(0.1, 0.2, -0.3)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame_a := Transform3D(Basis(Vector3.UP, 0.2), Vector3(0.0, 0.6, 0.0))
	var local_mouth := frame_a.affine_inverse() * points.mouth
	var local_opening := frame_a.affine_inverse() * points.opening
	driver.call("begin", view, frame_a)
	var held := offset_of(driver)
	var frame_b := Transform3D(Basis(Vector3.UP, 0.8), Vector3(1.2, 0.9, -0.7)) * frame_a
	points.mouth = frame_b * local_mouth
	points.opening = frame_b * local_opening
	var node := FakePoseNode.new()
	driver.call("tick", 0.0, view, frame_b, node)
	check(near_v(offset_of(driver), held, 0.00001),
		"a moving bed changes the frame but not the frame-space residual")
	check(near_v(node.contact_offset, frame_b.basis * held),
		"the written offset carries with the bed's basis")
	check(near_v(view.get("contact_target") as Vector3, points.mouth),
		"the target follows the moved mouth")
	node.free()


func _check_missing_provider() -> void:
	var points := FakePoints.new()
	points.mouth = Vector3(0.2, 0.3, -0.4)
	points.opening = Vector3(0.1, 0.2, -0.3)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	var node := FakePoseNode.new()
	driver.call("begin", view, frame)
	driver.call("tick", 0.2, view, frame, node)
	var held := offset_of(driver)
	var last_mouth := points.mouth
	points.mouth = Vector3.INF
	driver.call("tick", 0.2, view, frame, node)
	check(near_v(offset_of(driver), held), "a missing provider holds the last offset")
	check(near_v(node.contact_offset, frame.basis * held),
		"a missing provider writes the last valid offset")
	check(near_v(view.get("contact_target") as Vector3, last_mouth),
		"a missing provider keeps the last target")
	driver.call("tick", 0.2, view, frame, node)
	points.mouth = Vector3(0.25, 0.3, -0.4)
	driver.call("tick", 0.2, view, frame, node)
	check(not near_v(offset_of(driver), held), "a valid provider resumes the follow")
	points.mouth = Vector3.INF
	driver.call("tick", 0.2, view, frame, node)
	node.free()


func _check_recapture() -> void:
	var points := FakePoints.new()
	points.opening = Vector3(0.1, 0.2, -0.3)
	points.mouth = points.opening + Vector3(0.02, 0.0, 0.0)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	check(bool(driver.call("begin", view, frame)), "the first pose captures")
	check(near_v(offset_of(driver), Vector3(0.02, 0.0, 0.0)),
		"the first pose drives the residual")
	points.opening += Vector3(0.2, 0.1, 0.0)
	points.mouth = points.opening + Vector3(0.05, 0.0, 0.0)
	check(bool(driver.call("begin", view, frame)), "the settled pose re-captures")
	check(near_v(offset_of(driver), Vector3(0.05, 0.0, 0.0)),
		"the new pair drives the residual")


func _check_restore() -> void:
	var points := FakePoints.new()
	points.mouth = Vector3(0.2, 0.3, -0.4)
	points.opening = Vector3(0.1, 0.2, -0.3)
	var driver: Variant = _make(points)
	var view: Variant = _view()
	var frame := Transform3D.IDENTITY
	var node := FakePoseNode.new()
	driver.call("begin", view, frame)
	driver.call("tick", 0.5, view, frame, node)
	check(node.contact_offset.length() > 0.0, "the node carries a live offset before restore")
	driver.call("restore", view, node)
	check(not bool(driver.get("active")), "restore deactivates the driver")
	check(not bool(driver.get("captured")), "restore drops the capture")
	check(node.contact_offset.is_zero_approx(), "restore zeroes the pose node's offset")
	check(not (view.get("contact_target") as Vector3).is_finite(),
		"restore clears the view's contact target")
	check(near_v(offset_of(driver), Vector3.ZERO), "restore clears the offset")
	driver.call("restore", view, node)
	check(node.contact_offset.is_zero_approx(), "a second restore is a no-op")
	node.free()
