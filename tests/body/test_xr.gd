extends "res://mods/unfplap/tests/support/suite.gd"
## The player's XR rig view: the avatar and its hip tracker target, the headset camera, the rig
## origin, the tracked controllers, the live gate and the empty answers on an unbound rig.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_xr.gd

const XR_VIEW := preload("res://mods/unfplap/body/xr.gd")


class FakeAvatar extends Node3D:
	var _hip_target: Node3D = null


var _rigs: Array[Node3D] = []


func run() -> void:
	_check_empty()
	_check_bound()
	_check_missing()
	if failures == 0:
		print("BODY_XR_PASS")
	finish()


func teardown() -> void:
	for rig: Node3D in _rigs:
		if is_instance_valid(rig):
			rig.free()


## A rig with the avatar and, optionally, the nested XR pieces the view resolves.
func _make_rig(avatar := true, camera := true, origin := true, hands := true) -> Node3D:
	var rig := Node3D.new()
	root.add_child(rig)
	_rigs.append(rig)
	var parts := Node3D.new()
	parts.name = "RigParts"
	rig.add_child(parts)
	if avatar:
		var body := FakeAvatar.new()
		body.name = "AnonBody"
		rig.add_child(body)
		var hips := Node3D.new()
		hips.name = "_hip_target"
		body.add_child(hips)
		body._hip_target = hips
	if camera:
		var head := XRCamera3D.new()
		head.name = "Head"
		parts.add_child(head)
	if origin:
		var at := XROrigin3D.new()
		at.name = "Origin"
		parts.add_child(at)
	if hands:
		var left := XRController3D.new()
		left.name = "Left"
		left.tracker = &"left_hand"
		parts.add_child(left)
		var right := XRController3D.new()
		right.name = "Right"
		right.tracker = &"right_hand"
		parts.add_child(right)
		var chest := XRController3D.new()
		chest.name = "Chest"
		chest.tracker = &"chest"
		parts.add_child(chest)
	return rig


func _check_empty() -> void:
	var view := XR_VIEW.new()
	check_null(view.avatar(), "an unbound XR view has no avatar")
	check_null(view.hip_target(), "an unbound XR view has no hip target")
	check_null(view.camera(), "an unbound XR view has no headset camera")
	check_null(view.origin(), "an unbound XR view has no rig origin")
	check_null(view.left(), "an unbound XR view has no left hand")
	check_null(view.right(), "an unbound XR view has no right hand")
	check(not view.live(), "an unbound XR view is not live")


func _check_bound() -> void:
	var rig := _make_rig()
	var view := XR_VIEW.new(rig)
	var body := rig.get_node("AnonBody") as FakeAvatar
	check_same(view.avatar(), body, "the view reads the avatar under the rig")
	check_same(view.hip_target(), body.get_node("_hip_target"),
		"the view reads the avatar's hip target")
	check_same(view.camera(), rig.get_node("RigParts/Head"),
		"the view finds the headset camera below the rig")
	check_same(view.origin(), rig.get_node("RigParts/Origin"),
		"the view finds the rig origin below the rig")
	check_same(view.left(), rig.get_node("RigParts/Left"),
		"the view matches the left tracked controller")
	check_same(view.right(), rig.get_node("RigParts/Right"),
		"the view matches the right tracked controller")
	check(view.live(), "an avatar, camera and origin make the view live")


func _check_missing() -> void:
	var no_avatar := _make_rig(false)
	check_null(XR_VIEW.new(no_avatar).avatar(), "a rig with no avatar reads none")
	check(not XR_VIEW.new(no_avatar).live(), "a rig with no avatar is not live")
	var no_camera := _make_rig(true, false)
	check_null(XR_VIEW.new(no_camera).camera(), "a rig with no headset camera reads none")
	check(not XR_VIEW.new(no_camera).live(), "a rig with no headset camera is not live")
	var no_origin := _make_rig(true, true, false)
	check_null(XR_VIEW.new(no_origin).origin(), "a rig with no origin reads none")
	check(not XR_VIEW.new(no_origin).live(), "a rig with no origin is not live")
	var bare := _make_rig(true, false, false, false)
	var bare_view := XR_VIEW.new(bare)
	check(bare_view.avatar() != null and not bare_view.live(),
		"an avatar alone still answers but is not live")
	check_null(bare_view.left(), "a rig with no controllers reads no left hand")
	check_null(bare_view.right(), "a rig with no controllers reads no right hand")
