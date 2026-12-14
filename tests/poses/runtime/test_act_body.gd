extends "res://mods/unfplap/tests/support/suite.gd"
## The act-body adapter's authored pair: the placement blend, the local-rest bone blend, the
## cowgirl anchor, the borrowed avatar state and the service-bound pair setter. A bare Anon
## skeleton keeps it off every game scene.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/runtime/test_act_body.gd

const ACT_BODY := preload("res://mods/unfplap/poses/missionary_anon.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const ACT_BODY_HOST := preload("res://mods/unfplap/poses/act_body_host.gd")
const POSES := preload("res://mods/unfplap/poses/session.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const ANON_NODE := preload("res://mods/unfplap/anatomy/anon/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const HIPS := "Hips"
const SPINE := "Spine"
const NECK := "Neck"
const HEAD := "Head"
const LEFT_HAND := "LeftHand"
const RIGHT_HAND := "RightHand"
const ANON_BONES := [HIPS, SPINE, NECK, HEAD, LEFT_HAND, RIGHT_HAND]


class FakeAvatar extends Node3D:
	var desktop_pose_driver: Node = null


## The authored act body the hip-share check needs: an act-body mode and no bones, so only the
## pelvis motion is observed.
class FakeAsset extends AUTHORED:
	func active_anon_mode() -> String:
		return "act_body"

	func active_anon_bones() -> Dictionary:
		return {}

	func active_anon_transform() -> Transform3D:
		return Transform3D.IDENTITY

	func place_origin(world_point: Vector3, _world_frame: Transform3D,
			_body_scale: float) -> Vector3:
		return world_point


## The live anatomy node as the act body reads it: a wanted pelvis offset and the value it noted.
class FakeAnon extends ANON_NODE:
	var offset := Vector3.ZERO
	var applied := Vector3.ZERO

	func _init() -> void:
		pass

	func hip_offset() -> Vector3:
		return offset

	func note_hip_offset(value: Vector3) -> void:
		applied = value


## The anatomy stage as the act body needs it: one live Anon node and nothing else.
class FakeStage extends STAGE:
	var body: ANON_NODE = null
	var opening_at := Vector3.INF

	func anon() -> ANON_NODE:
		return body

	func opening() -> Vector3:
		return opening_at


## The live meter depth the face-sit stroke reads.
class FakeReadiness extends RefCounted:
	var depth_value := 0.0

	func depth() -> float:
		return depth_value


## The adapter as the handle sees it: the cached eye and the authored points.
class FakeActBody extends ACT_BODY:
	var eye: Variant = Transform3D(Basis(Vector3.UP, 0.2), Vector3(1.0, 2.0, 3.0))
	var palms := 0

	func eye_transform() -> Variant:
		return eye if active else null

	func mouth_point() -> Vector3:
		return Vector3(0.1, 0.2, 0.3)

	func refresh_palm() -> void:
		palms += 1


## A host whose `node()` is a bare node with no eye of its own: the handle still answers the eye.
class BareNodeHost extends ACT_BODY_HOST:
	var bare: Node = null

	func node() -> Node:
		return bare


## A kiss camera that answers the one read the reach uses.
class FakeKissCamera extends CAMERA:
	var amount := 0.0

	func _init() -> void:
		pass

	func kiss_amount() -> float:
		return amount


## Her mouth as the act body reads it.
class FakeMouthBody extends BODY:
	var mouth_at := Vector3.INF

	func _init() -> void:
		pass

	func mouth_point() -> Vector3:
		return mouth_at


## The pose bindings around an empty record: the body reads the act's player handle and height.
func _bindings() -> BINDINGS:
	var bindings := BINDINGS.new()
	bindings.camera = CAMERA.new()
	bindings.player = PLAYER_BODY.new(WORLD.player_rig(), WORLD.player_body())
	return bindings


func run() -> void:
	_check_placement()
	_check_bones()
	_check_pair()
	_check_cowgirl_anchor()
	_check_face_sit_stroke()
	_check_kiss_reach()
	_check_handle()
	_check_restore_ownership()
	if failures == 0:
		print("ACT_BODY_PASS")
	finish()


## Two placements: the basis slerps, the origin lerps, and a non-finite side returns the other.
func _check_placement() -> void:
	var from := Transform3D(Basis(Vector3.UP, 0.4), Vector3(0.0, 0.1, 0.0))
	var to := Transform3D(Basis(Vector3.UP, -0.4), Vector3(1.0, 0.3, 0.0))
	var at_zero := ACT_BODY.blend_placement(from, to, 0.0)
	var at_half := ACT_BODY.blend_placement(from, to, 0.5)
	var at_one := ACT_BODY.blend_placement(from, to, 1.0)
	check(at_zero.basis.get_rotation_quaternion().angle_to(
		from.basis.get_rotation_quaternion()) < 0.001
		and at_zero.origin.is_equal_approx(from.origin),
		"weight zero lands on the from placement")
	check(_angle(at_half.basis) < 0.001 and at_half.origin.is_equal_approx(Vector3(0.5, 0.2, 0.0)),
		"weight half slerps the basis and lerps the origin")
	check(at_one.basis.get_rotation_quaternion().angle_to(
		to.basis.get_rotation_quaternion()) < 0.001
		and at_one.origin.is_equal_approx(to.origin),
		"weight one lands on the to placement")
	var broken := Transform3D(Basis.IDENTITY, Vector3(INF, 0.0, 0.0))
	check(ACT_BODY.blend_placement(broken, to, 0.5).is_equal_approx(to),
		"a non-finite from side returns the to placement")
	check(ACT_BODY.blend_placement(from, broken, 0.5).is_equal_approx(from),
		"a non-finite to side returns the from placement")


## One observable skeleton with distinct rest transforms for every Anon bone.
func _skeleton() -> Skeleton3D:
	var sk := Skeleton3D.new()
	root.add_child(sk)
	for i: int in ANON_BONES.size():
		var bone := sk.add_bone(str(ANON_BONES[i]))
		sk.set_bone_parent(bone, -1 if i == 0 else sk.find_bone(str(ANON_BONES[i - 1])))
	for i: int in ANON_BONES.size():
		sk.set_bone_rest(i, Transform3D(Basis(Vector3.UP, 0.05 * (i + 1)),
			Vector3(0.01 * (i + 1), 0.0, 0.0)))
	sk.reset_bone_poses()
	return sk


func _free_skeleton(sk: Skeleton3D) -> void:
	root.remove_child(sk)
	sk.free()


func _entry(angle: float, position: Vector3) -> Dictionary:
	return {"rotation": Quaternion(Vector3.RIGHT, angle), "position": position}


## The local-rest pose the entry describes, for the expected values.
func _local(sk: Skeleton3D, name: String, entry: Dictionary) -> Transform3D:
	var bone := sk.find_bone(name)
	var rest := sk.get_bone_rest(bone)
	var rotation: Quaternion = entry["rotation"]
	var position: Vector3 = entry["position"]
	return Transform3D(rest.basis * Basis(rotation), rest.basis * position + rest.origin)


func _angle(basis: Basis) -> float:
	return absf(basis.get_rotation_quaternion().get_angle())


## The two authored blocks blend per bone: shared bones at the midpoint, one-sided bones keep their
## side, a missing bone is left alone, the rest scale is restored and a non-finite entry is skipped.
func _check_bones() -> void:
	var sk := _skeleton()
	var from_bones := {
		HIPS: _entry(0.4, Vector3(0.0, 0.1, 0.0)),
		SPINE: _entry(0.2, Vector3(0.02, 0.0, 0.0)),
		LEFT_HAND: _entry(0.1, Vector3.ZERO),
		"NoSuchBone": _entry(0.3, Vector3.ZERO),
	}
	var to_bones := {
		HIPS: _entry(-0.3, Vector3(0.0, 0.3, 0.0)),
		SPINE: _entry(-0.1, Vector3(0.04, 0.0, 0.0)),
		HEAD: _entry(0.5, Vector3(0.0, 0.0, 0.02)),
		RIGHT_HAND: _entry(-0.2, Vector3.ZERO),
	}
	var hips := sk.find_bone(HIPS)
	var spine := sk.find_bone(SPINE)
	var head := sk.find_bone(HEAD)
	var left := sk.find_bone(LEFT_HAND)
	var right := sk.find_bone(RIGHT_HAND)
	var from_hips := _local(sk, HIPS, from_bones[HIPS])
	var to_hips := _local(sk, HIPS, to_bones[HIPS])
	sk.set_bone_pose_scale(hips, Vector3.ONE * 2.0)
	ACT_BODY.blend_anon_bones(sk, from_bones, to_bones, 0.0)
	check(sk.get_bone_pose_rotation(hips).is_equal_approx(from_hips.basis.get_rotation_quaternion()),
		"weight zero lands on the from bone rotation")
	check(sk.get_bone_pose_position(hips).is_equal_approx(from_hips.origin),
		"weight zero lands on the from bone position")
	check(sk.get_bone_pose_scale(hips).is_equal_approx(sk.get_bone_rest(hips).basis.get_scale()),
		"the blend restores the rest scale")
	ACT_BODY.blend_anon_bones(sk, from_bones, to_bones, 0.5)
	var midpoint := from_hips.basis.orthonormalized().slerp(
		to_hips.basis.orthonormalized(), 0.5)
	check(sk.get_bone_pose_rotation(hips).is_equal_approx(midpoint.get_rotation_quaternion()),
		"weight half slerps the two local-rest rotations")
	check(sk.get_bone_pose_position(hips).is_equal_approx(
		from_hips.origin.lerp(to_hips.origin, 0.5)),
		"weight half lerps the two local-rest positions")
	ACT_BODY.blend_anon_bones(sk, from_bones, to_bones, 1.0)
	check(sk.get_bone_pose_rotation(hips).is_equal_approx(to_hips.basis.get_rotation_quaternion()),
		"weight one lands on the to bone rotation")
	check(sk.get_bone_pose_position(spine).is_equal_approx(_local(sk, SPINE, to_bones[SPINE]).origin),
		"weight one carries the to spine")
	check(sk.get_bone_pose_rotation(head).is_equal_approx(
		_local(sk, HEAD, to_bones[HEAD]).basis.get_rotation_quaternion()),
		"a to-only bone uses the to side")
	check(sk.get_bone_pose_rotation(left).is_equal_approx(
		_local(sk, LEFT_HAND, from_bones[LEFT_HAND]).basis.get_rotation_quaternion()),
		"a from-only bone uses the from side")
	check(sk.get_bone_pose_rotation(right).is_equal_approx(
		_local(sk, RIGHT_HAND, to_bones[RIGHT_HAND]).basis.get_rotation_quaternion()),
		"a bone present on only one side still writes")
	# A non-finite entry is skipped: the bone keeps the pose it already had.
	var before := sk.get_bone_pose(hips)
	var bad := {HIPS: _entry(0.2, Vector3(INF, 0.0, 0.0))}
	ACT_BODY.blend_anon_bones(sk, bad, {}, 1.0)
	check(sk.get_bone_pose(hips).is_equal_approx(before),
		"a non-finite authored entry is skipped")
	_free_skeleton(sk)


## The pair setter stores the two assets and clamps the weight; the same pair is a no-op, a changed
## pair updates, and remove clears the pair with the rest of the state.
func _check_pair() -> void:
	var body := ACT_BODY.new()
	var asset_a := AUTHORED.new()
	var asset_b := AUTHORED.new()
	var other := AUTHORED.new()
	body.set_pose_assets(other, other, -2.0)
	check(is_zero_approx(body.asset_weight), "the setter clamps a negative weight")
	body.set_pose_assets(other, other, 3.0)
	check(is_equal_approx(body.asset_weight, 1.0), "the setter clamps an oversized weight")
	body.set_pose_assets(asset_a, asset_b, 1.0)
	body.remove()
	check(body.from_asset == null and body.to_asset == null and is_equal_approx(body.asset_weight, 1.0),
		"remove clears the asset pair and the weight")
	body.free()


## The cowgirl profile anchors Anon on the bed: at steady the whole wanted pelvis offset is left
## to the rider, and only an unfinished edge eases part of it back onto his body. Another profile
## keeps the whole offset on Anon.
func _check_cowgirl_anchor() -> void:
	var game := Node.new()
	game.name = "FakeGame"
	root.add_child(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	avatar.add_child(skeleton)
	for i: int in ANON_BONES.size():
		var bone := skeleton.add_bone(str(ANON_BONES[i]))
		skeleton.set_bone_parent(bone, -1 if i == 0 else skeleton.find_bone(str(ANON_BONES[i - 1])))
	skeleton.reset_bone_poses()
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	var anon := FakeAnon.new()
	anon.offset = Vector3(0.02, 0.0, 0.01)
	var stage := FakeStage.new()
	stage.body = anon
	var bindings := _bindings()
	bindings.anatomy_stage = stage
	var body := ACT_BODY.new()
	check(body.install(bindings), "the act body installs for the cowgirl anchor")
	var asset := FakeAsset.new()
	asset.available = true
	body.set_pose_assets(asset, asset, 1.0)
	body.anon_profile = "cowgirl"
	body.anon_weight = 1.0

	body.apply(Transform3D.IDENTITY, 1.0)
	check(anon.applied.is_equal_approx(Vector3.ZERO),
		"a steady cowgirl leaves Anon no pelvis offset to apply")

	body.anon_weight = 0.5
	body.apply(Transform3D.IDENTITY, 1.0)
	var half_share := anon.offset * 0.5
	var half_expected := half_share + Vector3.UP * (half_share.length() * ACT_BODY.HIP_UP_SHARE)
	check(anon.applied.is_equal_approx(half_expected),
		"the cowgirl anchor eases with the edge weight instead of snapping")

	body.anon_weight = 0.0
	body.apply(Transform3D.IDENTITY, 1.0)
	var full := anon.offset
	var full_expected := full + Vector3.UP * (full.length() * ACT_BODY.HIP_UP_SHARE)
	check(anon.applied.is_equal_approx(full_expected),
		"an edge start leaves the whole wanted offset on Anon's body")

	body.anon_profile = "missionary"
	body.anon_weight = 1.0
	body.apply(Transform3D.IDENTITY, 1.0)
	check(anon.applied.is_equal_approx(full_expected),
		"another profile keeps the whole wanted offset on Anon's body")

	# The constant cowgirl lift is separate from the alignment: zero leaves the authored pelvis,
	# and a positive setting raises only his Hips.
	anon.offset = Vector3.ZERO
	body.anon_profile = "cowgirl"
	body.anon_weight = 1.0
	var lift_before := float(C.cowgirl_anon_lift_mm)
	C._set_value("cowgirl_anon_lift_mm", 0.0)
	skeleton.reset_bone_poses()
	body.apply(Transform3D.IDENTITY, 1.0)
	var hips := skeleton.find_bone(HIPS)
	var hips_zero := skeleton.get_bone_global_pose(hips).origin
	C._set_value("cowgirl_anon_lift_mm", 20.0)
	skeleton.reset_bone_poses()
	body.apply(Transform3D.IDENTITY, 1.0)
	var hips_lift := skeleton.get_bone_global_pose(hips).origin
	check(near(hips_zero.y, 0.0, 0.001) and near(hips_lift.y - hips_zero.y, 0.02, 0.001),
		"the cowgirl Anon lift raises his pelvis by the setting and zero leaves it still")
	C._set_value("cowgirl_anon_lift_mm", lift_before)

	body.remove()
	body.free()
	WORLD.unbind()
	anon.free()
	root.remove_child(player)
	player.free()
	root.remove_child(game)
	game.free()


## The face-sit stroke: her anatomy part is parked, so the meter drives his neck and head toward
## her anus and leaves his pelvis alone. A pullback returns the authored head.
func _check_face_sit_stroke() -> void:
	var game := Node.new()
	game.name = "FakeFaceGame"
	root.add_child(game)
	var player := Node3D.new()
	player.name = "FakeFacePlayer"
	root.add_child(player)
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	avatar.add_child(skeleton)
	for i: int in ANON_BONES.size():
		var bone := skeleton.add_bone(str(ANON_BONES[i]))
		skeleton.set_bone_parent(bone, -1 if i == 0 else skeleton.find_bone(str(ANON_BONES[i - 1])))
	skeleton.reset_bone_poses()
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	var anon := FakeAnon.new()
	anon.offset = Vector3(0.03, 0.0, 0.01)
	var stage := FakeStage.new()
	stage.body = anon
	var readiness := FakeReadiness.new()
	var bindings := _bindings()
	bindings.anatomy_stage = stage
	bindings.readiness = readiness
	var body := ACT_BODY.new()
	check(body.install(bindings), "the act body installs for the face-sit stroke")
	var asset := FakeAsset.new()
	asset.available = true
	body.set_pose_assets(asset, asset, 1.0)
	body.anon_profile = "facesit"
	body.anon_weight = 1.0
	var head := skeleton.find_bone(HEAD)
	var rest_head := skeleton.get_bone_global_pose(head).origin
	stage.opening_at = rest_head + Vector3(0.0, 0.0, -1.0)
	readiness.depth_value = 0.0
	body.apply(Transform3D.IDENTITY, 1.0)
	check(anon.applied.is_equal_approx(Vector3.ZERO),
		"the face-sit never hands the parked part a pelvis offset")
	check(skeleton.get_bone_global_pose(head).origin.is_equal_approx(rest_head),
		"a face-sit pullback leaves his authored head alone")
	readiness.depth_value = 1.0
	body.apply(Transform3D.IDENTITY, 1.0)
	var stroked := skeleton.get_bone_global_pose(head).origin
	var moved := stroked - rest_head
	var expected := Vector3(0.0, ACT_BODY.FACE_STROKE_UP_M, -ACT_BODY.FACE_STROKE_M)
	check(moved.distance_to(expected) < 0.004,
		"a full face-sit stroke moves his head by the stroke travel")
	check(moved.z < 0.0 and moved.y > 0.0,
		"the face-sit stroke carries his head toward her anus and up")
	check(anon.applied.is_equal_approx(Vector3.ZERO),
		"the face-sit stroke leaves his pelvis on the authored pose")
	body.remove()
	body.free()
	WORLD.unbind()
	anon.free()
	root.remove_child(player)
	player.free()
	root.remove_child(game)
	game.free()


## The cowgirl kiss reach: a full kiss moves his head and neck toward her mouth by the configured
## distance; zero reach, a zero kiss or another profile leaves the authored pose alone.
func _check_kiss_reach() -> void:
	var game := Node.new()
	game.name = "FakeKissGame"
	root.add_child(game)
	var player := Node3D.new()
	player.name = "FakeKissPlayer"
	root.add_child(player)
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	avatar.add_child(skeleton)
	for i: int in ANON_BONES.size():
		var bone := skeleton.add_bone(str(ANON_BONES[i]))
		skeleton.set_bone_parent(bone, -1 if i == 0 else skeleton.find_bone(str(ANON_BONES[i - 1])))
	skeleton.reset_bone_poses()
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	var bindings := _bindings()
	var camera := FakeKissCamera.new()
	bindings.camera = camera
	var mouth := FakeMouthBody.new()
	bindings.body = mouth
	var body := ACT_BODY.new()
	check(body.install(bindings), "the act body installs for the kiss reach")
	var asset := FakeAsset.new()
	asset.available = true
	body.set_pose_assets(asset, asset, 1.0)
	body.anon_profile = "cowgirl"
	body.anon_weight = 1.0
	var reach_before := float(C.cowgirl_kiss_reach_cm)
	var head := skeleton.find_bone(HEAD)

	camera.amount = 0.0
	body.apply(Transform3D.IDENTITY, 1.0)
	var at_zero := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	mouth.mouth_at = at_zero + Vector3(1.0, 0.0, 0.0)
	C._set_value("cowgirl_kiss_reach_cm", 10.0)
	camera.amount = 1.0
	body.apply(Transform3D.IDENTITY, 1.0)
	var at_full := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	var moved := at_full - at_zero
	check(near(moved.length(), 0.1, 0.002),
		"a full cowgirl kiss moves his head by the configured reach")
	check(moved.normalized().dot(Vector3.RIGHT) > 0.99,
		"the reach travels along the line to her mouth")

	skeleton.reset_bone_poses()
	camera.amount = 1.0
	C._set_value("cowgirl_kiss_reach_cm", 0.0)
	body.apply(Transform3D.IDENTITY, 1.0)
	var zero_start := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	mouth.mouth_at = zero_start + Vector3(0.0, 0.0, 1.0)
	body.apply(Transform3D.IDENTITY, 1.0)
	var zero_end := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	check(zero_end.is_equal_approx(zero_start),
		"a zero reach leaves the authored head alone")

	skeleton.reset_bone_poses()
	body.anon_profile = "missionary"
	C._set_value("cowgirl_kiss_reach_cm", 10.0)
	camera.amount = 1.0
	body.apply(Transform3D.IDENTITY, 1.0)
	var other_start := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	mouth.mouth_at = other_start + Vector3(1.0, 0.0, 0.0)
	body.apply(Transform3D.IDENTITY, 1.0)
	var other_end := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	check(other_end.is_equal_approx(other_start),
		"the kiss reach never leaves the cowgirl profile")

	C._set_value("cowgirl_kiss_reach_cm", reach_before)
	body.remove()
	body.free()
	WORLD.unbind()
	root.remove_child(player)
	player.free()
	root.remove_child(game)
	game.free()


## The act-body handle: live, node, eye, mouth, row, palm and transform, plus the placed eye
## transform the bed view reads. The eye comes from the adapter, not from the node the handle shows.
func _check_handle() -> void:
	var bare := Node.new()
	var host := BareNodeHost.new(null, root)
	host.bare = bare
	var body := FakeActBody.new()
	body.active = true
	host._body = body
	var handle: POSES.PoseActBody = POSES.PoseActBody.new(host)
	check(handle.live(), "the act body handle reads live")
	check(handle.node() == bare, "the handle exposes the host's node")
	check(handle.eye_transform() is Transform3D
		and (handle.eye_transform() as Transform3D).is_equal_approx(body.eye),
		"the handle reads his placed eye transform")
	check(handle.mouth_point().is_equal_approx(Vector3(0.1, 0.2, 0.3)),
		"the handle reads his mouth")
	check(handle.transform() == Transform3D.IDENTITY,
		"a body without an avatar reports no transform")
	handle.refresh_palm()
	check(body.palms == 1, "the handle refreshes the palm")
	body.active = false
	check(not handle.live() and handle.eye_transform() == null,
		"an inactive body reports not live and no eye")
	host._body = null
	check(not handle.live() and handle.node() == bare and handle.eye_transform() == null,
		"a released body's handle is empty")
	body.free()
	bare.free()


## The act body borrows the pose, never the presentation's hold: the frame parks the avatar before
## the body installs and releases it before the body is removed, so remove leaves the enabled state.
func _check_restore_ownership() -> void:
	var game := Node.new()
	game.name = "FakeGame"
	root.add_child(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	avatar.add_child(skeleton)
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	avatar.visible = false
	avatar.process_mode = Node.PROCESS_MODE_DISABLED
	var body := ACT_BODY.new()
	check(body.install(_bindings()), "the act body installs on the parked avatar")
	check(avatar.visible, "the act body shows the parked avatar for the act")
	# The frame's release has already re-enabled the presentation when the teardown runs.
	avatar.visible = true
	avatar.process_mode = Node.PROCESS_MODE_INHERIT
	body.remove()
	check(avatar.visible and avatar.process_mode == Node.PROCESS_MODE_INHERIT,
		"remove leaves the presentation's visibility and process mode alone")
	body.free()
	WORLD.unbind()
	root.remove_child(player)
	player.free()
	root.remove_child(game)
	game.free()
