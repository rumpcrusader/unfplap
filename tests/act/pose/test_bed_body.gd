extends "res://mods/unfplap/tests/support/suite.gd"
## The act's bed body: a bed family places the player rig nowhere, and once the pose is live the act
## body is installed under the Act with a finite eye and mouth away from the pair. The camera part
## publishes the head clearance the bed view keeps his head out of her skull with.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/pose/test_bed_body.gd

const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const PLACEMENT := preload("res://mods/unfplap/act/pose/placement.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const MARE_BODY := preload("res://world/characters/hybrid_mare/body.glb")
const ANON_BODY := preload("res://player/anon_body.tscn")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const PLAYER_PART := preload("res://mods/unfplap/anatomy/player.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const BODY := preload("res://mods/unfplap/act/body/handle.gd")
const PLAYER_BODY := preload("res://mods/unfplap/act/body/player_body.gd")

const PLAYER_AT := Vector3(5.0, 0.0, 5.0)
const PONY_AT := Vector3(2.0, 0.0, 2.0)
## The authored act body sits on the bed, so his eye is this far from the pair's own spots at least.
const AWAY_M := 0.5
const MISSIONARY_PATH := "res://mods/unfplap/act/pose/missionary_pose.json"
## The bed pose's own frame height: the mattress top of the fixture bed.
const BED_TOP := 0.65

## Scenes a framing fixture instantiated; freed after its check.
var _scenes: Array[Node] = []


class FakeGame extends Node:
	var headset_view := false


class FakePony extends Node3D:
	var skeleton: Variant = null
	var body_scale := 0.66


class FakeAvatar extends Node3D:
	var desktop_pose_driver: Node = null


## The desktop rig with its own game camera: the eye height write the game makes, so the placement's
## eye line lands on a camera the way it does in the scene.
class FakeRig extends Node3D:
	var camera: Camera3D = null
	var _stand_eye: Variant = 1.7
	var _eye_height: Variant = 1.7
	var _pitch: Variant = 0.0
	var velocity := Vector3.ZERO
	var form_driver: Variant = null

	func _physics_process(_delta: float) -> void:
		pass

	func eye_height() -> float:
		return float(_stand_eye)

	func _set_eye_y(y: float) -> void:
		if is_instance_valid(camera):
			camera.position.y = y


## The anatomy handle as a bed act sees it when the part is still on the player rig: it reports a
## pelvis offset far larger than this body could carry.
class FakeAnon extends CORE.AnonBody:
	var offset := Vector3.ZERO
	var applied := Vector3.ZERO

	func _init() -> void:
		super(null)

	func showing() -> bool:
		return true

	func hip_offset() -> Vector3:
		return offset

	func note_hip_offset(value: Vector3) -> void:
		applied = value

	func debug_scale() -> Vector3:
		return Vector3.ONE


## The anatomy part as this suite needs it: the Anon handle without an anatomy act.
class FakeStage extends STAGE:
	var body: CORE.AnonBody = null

	func anon() -> CORE.AnonBody:
		return body


func run() -> void:
	_check_placement_leaves_the_rig()
	_check_install_on_request()
	var made := _bed_body()
	_check_body(made)
	_check_head_clearance(made)
	_check_writers_restored(made)
	_free_bed_body(made)
	await _check_bed_framing()
	if failures == 0:
		print("ACT_BED_BODY_PASS")
	finish()


## The start's own install: `request()` alone must leave a live act body with a finite eye, and a
## second fan-out must not install a second one.
func _check_install_on_request() -> void:
	var made := _bed_body(false)
	var session: POSES = made["session"]
	var body: Variant = session.act_body()
	check(body != null and body.live(), "a fresh request installs the act body")
	var eye: Variant = body.eye_transform() if body != null else null
	check(eye is Transform3D and (eye as Transform3D).origin.is_finite(),
		"the request's install leaves a finite eye")
	var node: Variant = body.node() if body != null else null
	session.pose_changed()
	check(node != null and body != null and body.node() == node,
		"a second pose fan-out installs nothing")
	_free_bed_body(made)


## A bed family with no placed body writes nothing: the player rig stays where the act found it.
func _check_placement_leaves_the_rig() -> void:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
	WORLD.bind_player(player)
	player.global_position = PLAYER_AT
	player.rotation = Vector3(0.0, 0.4, 0.0)
	var mare := Node3D.new()
	root.add_child(mare)
	var ctx := T.Context.new()
	ctx.request = Types.ActStartRequest.new()
	ctx.metrics = Types.ActMetrics.new()
	ctx.request.pose = CATALOG.MISSIONARY
	ctx.mare = BODY.new(mare, "", null)
	ctx.player = PLAYER_BODY.new(player, player)
	var placement := PLACEMENT.new()
	placement.bind(ctx)
	check(not placement.place(), "a bed family with no placed body places nothing")
	check(player.global_position.is_equal_approx(PLAYER_AT)
		and near(player.rotation.y, 0.4),
		"the bed family leaves the player rig untouched")
	placement.release()
	WORLD.unbind()
	for node: Node in [mare, player, game]:
		root.remove_child(node)
		node.free()


## A live missionary session: her, Anon's parked avatar, the bed and the Act the pose parts hang
## under. `fan_out` runs the start's own pose-change fan-out; a start-path check leaves it off.
func _bed_body(fan_out := true) -> Dictionary:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
	player.global_position = PLAYER_AT
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var anon_skeleton := Skeleton3D.new()
	anon_skeleton.name = "Skeleton3D"
	avatar.add_child(anon_skeleton)
	var body_ik := SkeletonModifier3D.new()
	body_ik.name = "BodyIK"
	anon_skeleton.add_child(body_ik)
	var leg_hide := SkeletonModifier3D.new()
	leg_hide.name = "LegHide"
	leg_hide.influence = 0.7
	anon_skeleton.add_child(leg_hide)
	var anon_driver := Node.new()
	anon_driver.name = "FakePoseDriver"
	avatar.add_child(anon_driver)
	avatar.desktop_pose_driver = anon_driver
	var hips := anon_skeleton.add_bone("Hips")
	var spine := anon_skeleton.add_bone("Spine")
	anon_skeleton.set_bone_parent(spine, hips)
	var head := anon_skeleton.add_bone("Head")
	anon_skeleton.set_bone_parent(head, spine)
	anon_skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.55, 0.0)))
	WORLD.bind_player(player)
	var pony := FakePony.new()
	root.add_child(pony)
	pony.global_position = PONY_AT
	var pony_skeleton := Skeleton3D.new()
	pony.add_child(pony_skeleton)
	pony_skeleton.add_bone("pony_hips")
	pony.skeleton = pony_skeleton
	var bed := Node3D.new()
	root.add_child(bed)
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.mare = BODY.new(pony, "", null)
	ctx.player = PLAYER_BODY.new(player, player)
	ctx.request = Types.ActStartRequest.new()
	ctx.metrics = Types.ActMetrics.new()
	ctx.request.bed = bed
	ctx.metrics.player_pony = false
	ctx.headset_view = false
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	# Every writer the act parks, as the game left them: the restore is compared against these.
	var writers := {
		"driver": avatar.desktop_pose_driver,
		"ik": body_ik.active,
		"leg": leg_hide.influence,
		"processing": avatar.is_processing(),
		"top_level": avatar.top_level,
		"transform": avatar.transform,
	}
	var session: POSES = POSES.new(pony, player, ctx, host)
	session.set_start(Vector3.ZERO, Vector3.INF)
	ctx.host.missionary_anon = Callable(session, "act_body")
	check(session.request(CATALOG.MISSIONARY), "the bed pose enters")
	if fan_out:
		session.pose_changed()
	session.write_render_frame(float(pony.body_scale))
	return {
		"session": session, "pony": pony, "player": player, "avatar": avatar,
		"bed": bed, "host": host, "game": game, "ctx": ctx, "writers": writers,
		"released": false,
	}


func _free_bed_body(made: Dictionary) -> void:
	var session: POSES = made["session"]
	if not bool(made["released"]):
		session.release_pose()
	WORLD.unbind()
	for key: String in ["host", "pony", "player", "bed", "game"]:
		var node: Node = made[key]
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


## The installed act body is the bed pose's own: a live handle under the Act, its eye cached by the
## render frame, and an eye and mouth nowhere near the pair the act replaced.
func _check_body(made: Dictionary) -> void:
	var ctx: T.Context = made["ctx"]
	var host: Node = made["host"]
	var pony: Node3D = made["pony"]
	var player: Node3D = made["player"]
	var body: Variant = ctx.host.missionary_body()
	check(body != null and body.live(), "the bed pose installs a live act body")
	var adapter: Node = body.node()
	check(adapter != null and adapter.get_parent() == host,
		"the act body is parented under the Act")
	var eye: Variant = body.eye_transform()
	check(eye is Transform3D and (eye as Transform3D).origin.is_finite(),
		"the act body's placed eye transform is finite")
	var eye_point: Vector3 = (eye as Transform3D).origin
	var mouth: Vector3 = body.mouth_point()
	check(mouth.is_finite(), "the act body's mouth point is finite")
	check(eye_point.distance_to(player.global_position) > AWAY_M,
		"the act body's eye is not the player rig")
	check(eye_point.distance_to(pony.global_position) > AWAY_M,
		"the act body's eye is not the mare's own spot")
	check(mouth.distance_to(eye_point) > 0.0 and mouth.distance_to(eye_point) < 0.5,
		"the mouth is his own eye-to-mouth offset")
	var avatar: Node3D = made["avatar"]
	check(body.node() != avatar and avatar.visible,
		"his own body is posed, not a second avatar")
	check(avatar.top_level, "the act body is top-level for the act")
	check(not avatar.is_processing(), "the act body's own process is parked")
	var ik: SkeletonModifier3D = avatar.find_child("BodyIK", true, false)
	check(ik != null and not ik.active, "the body IK is parked for the act")
	var leg: SkeletonModifier3D = avatar.find_child("LegHide", true, false)
	check(leg != null and is_zero_approx(leg.influence), "the leg hide is held at zero")
	check(avatar.desktop_pose_driver == null, "the pose driver is detached")
	check(not avatar.transform.is_equal_approx(made["writers"]["transform"]),
		"the body is placed at the authored spot, not left standing")


## The act gives every writer back: the parked process, IK, leg hide, pose driver, top level and
## the body's own transform, compared with the values the fixture set before the start.
func _check_writers_restored(made: Dictionary) -> void:
	var session: POSES = made["session"]
	var avatar: Node3D = made["avatar"]
	var writers: Dictionary = made["writers"]
	session.release_pose()
	made["released"] = true
	check(is_equal_approx(float(writers["ik"]), 1.0) and avatar.find_child("BodyIK", true, false).active,
		"the body IK's active state is restored")
	var leg: SkeletonModifier3D = avatar.find_child("LegHide", true, false)
	check(near(float(writers["leg"]), leg.influence),
		"the leg hide's influence is restored: %.2f" % leg.influence)
	check(avatar.desktop_pose_driver == writers["driver"], "the pose driver is restored")
	check(avatar.is_processing() == bool(writers["processing"]),
		"the body's own process is restored")
	check(avatar.top_level == bool(writers["top_level"]), "the body's top level is restored")
	check(avatar.transform.is_equal_approx(writers["transform"]),
		"the body's transform is restored")


## The camera part publishes the bed head clearance the view keeps the eye out of her head with.
func _check_head_clearance(made: Dictionary) -> void:
	var ctx: T.Context = made["ctx"]
	var camera := CAMERA.new()
	camera.wire(ctx, null, CAMERA_VIEW.new(ctx))
	camera.call("_refresh")
	check(camera.head_clearance > 0.0,
		"the camera part publishes the bed head clearance")
	check(near(camera.head_clearance, camera.call("_head_clearance_now")),
		"the published clearance is the size preset's pad")


## The live bed framing against her real posed body: the placement puts his own body on the bed,
## then shapes the rig's own camera to his eye. The game camera is the only camera in the tree, it
## sits at the authored eye looking at her face at the authored yaw and pitch, the clamp holds, and
## the release gives the rig back.
func _check_bed_framing() -> void:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var player := FakeRig.new()
	player.name = "FakePlayer"
	root.add_child(player)
	player.camera = Camera3D.new()
	player.add_child(player.camera)
	player.camera.position = Vector3(0.0, 1.7, 0.0)
	player.global_position = PLAYER_AT
	var avatar: Node3D = ANON_BODY.instantiate()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	WORLD.bind_player(player)
	var pony := FakePony.new()
	pony.body_scale = 1.0
	root.add_child(pony)
	# The bed act's bed is where she lies, so the frame the pose is composed in is her own spot.
	pony.global_position = Vector3.ZERO
	var scene: Node = MARE_BODY.instantiate()
	root.add_child(scene)
	_scenes.append(scene)
	await process_frame
	var pony_skeleton: Skeleton3D = null
	for node: Node in scene.find_children("*", "Skeleton3D", true, false):
		pony_skeleton = node as Skeleton3D
		break
	pony.add_child(scene)
	pony.skeleton = pony_skeleton
	var bed := Node3D.new()
	root.add_child(bed)
	bed.set_meta("mattress_top", BED_TOP)
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.mare = BODY.new(pony, "", null)
	ctx.player = PLAYER_BODY.new(player, player)
	ctx.request = Types.ActStartRequest.new()
	ctx.metrics = Types.ActMetrics.new()
	ctx.request.bed = bed
	ctx.request.pose = CATALOG.MISSIONARY
	ctx.metrics.player_pony = false
	ctx.headset_view = false
	ctx.viewport = root
	var anon := FakeAnon.new()
	var anatomy_stage := FakeStage.new()
	anatomy_stage.body = anon
	ctx.anatomy_stage = anatomy_stage
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	var session: POSES = POSES.new(pony, player, ctx, host)
	ctx.pose = session
	session.set_start(Vector3.ZERO, Vector3.INF)
	ctx.host.missionary_anon = Callable(session, "act_body")
	session.request(CATALOG.MISSIONARY)
	ctx.pose_view = session.view()
	var frame: Transform3D = session.view().bed_frame
	var to_frame := frame.affine_inverse()
	session.write_render_frame(float(pony.body_scale))
	var asset: Variant = AUTHORED.new()
	check(str(asset.call("load_file", MISSIONARY_PATH)).is_empty(),
		"the missionary asset loads for the framing check")
	asset.call("apply_pony", pony_skeleton, 1.0, frame, float(pony.body_scale), "canon")
	pony_skeleton.force_update_all_bone_transforms()
	var hips := to_frame * _bone_world(pony_skeleton, "pony_hips")
	var head := to_frame * _bone_world(pony_skeleton, "pony_head")
	var body: Variant = ctx.host.missionary_body()
	check(body != null and body.live(), "the framing fixture installs the act body")
	var eye_value: Variant = body.eye_transform()
	check(eye_value is Transform3D, "the framing fixture caches his eye")
	if not (eye_value is Transform3D) or not hips.is_finite() or not head.is_finite():
		_free_framing(game, player, pony, bed, host, session)
		return
	var eye: Vector3 = to_frame * (eye_value as Transform3D).origin
	# Her opening: between the hind femurs, the point the anatomy shows at.
	var left := to_frame * _bone_world(pony_skeleton, "pony_femur_L")
	var right := to_frame * _bone_world(pony_skeleton, "pony_femur_R")
	var opening := (left + right) * 0.5
	check(eye.distance_to(opening) > 0.35,
		"his eye is not at her opening: %.2f m" % eye.distance_to(opening))
	check(eye.y > hips.y + 0.3, "his eye is above her hips: %.2f m" % (eye.y - hips.y))
	check((eye - hips).dot((head - hips).normalized()) > 0.0,
		"his eye is on her head side of her hips: %s" % str(eye - hips))
	# The placement: his body is already there, so the rig is shaped to the eye it landed at.
	var placement := PLACEMENT.new()
	placement.bind(ctx)
	var eye_before := float(player.get("_stand_eye"))
	var pitch_before := float(player.get("_pitch"))
	check(placement.place(), "the bed placement places the rig")
	var cam: Camera3D = player.camera
	check(_camera_count(root) == 1, "the game camera is the only camera in the tree")
	check(cam.global_position.distance_to((eye_value as Transform3D).origin) < 0.01,
		"the game camera sits at his authored eye: %.3f m" % cam.global_position.distance_to(
			(eye_value as Transform3D).origin))
	var forward := -cam.global_basis.z
	var face: Vector3 = ctx.camera.missionary_face_point()
	var toward := (face - cam.global_position).normalized()
	check(forward.dot(toward) > 0.8, "the rig camera faces her face: %.2f" % forward.dot(toward))
	var authored: Vector3 = placement.call("_authored_look")
	check(near(player.rotation.y, PLACEMENT.yaw_for(Vector3(authored.x, 0.0, authored.z))),
		"the rig's yaw is his authored facing")
	check(near(cam.rotation.x, asin(authored.y)),
		"the rig camera's pitch is the authored look: %.3f vs %.3f" % [
			cam.rotation.x, asin(authored.y)])
	check(near(float(player.get("_stand_eye")),
		(eye_value as Transform3D).origin.y - player.global_position.y),
		"the eye line is his eye above the floor")
	check(not player.is_physics_processing(), "the act body holds the rig out of physics")
	# The authored look path moves and turns the camera from his eye: rest is the start shot, a
	# forward lean is the front shot and its authored travel. The path owns the camera, so the bed
	# clamp leaves it alone.
	var look: Variant = session.view().authored
	var look_shots: Dictionary = look.get("shots") if look != null else {}
	ctx.camera.camera_owned = true
	ctx.camera.camera = cam
	ctx.camera.free_camera_active = true
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	ctx.camera.bob = 0.0
	var look_view := CAMERA_VIEW.new(ctx)
	look_view.call("capture_base")
	look_view.call("tick")
	check(cam.global_basis.is_equal_approx(_shot_world(frame, look_shots, "start")),
		"the bed look starts at the authored start shot")
	var eye_at := cam.global_position
	var start_at: Vector3 = (look_shots["start"] as Transform3D).origin
	ctx.camera.shot_lean = 1.0
	look_view.call("tick")
	check(cam.global_basis.is_equal_approx(_shot_world(frame, look_shots, "front")),
		"a forward lean takes the authored front shot")
	check(cam.global_position.is_equal_approx(eye_at + frame.basis
		* (((look_shots["front"] as Transform3D).origin - start_at) * pony.body_scale)),
		"a forward lean takes the authored front travel")
	ctx.camera.shot_lean = 0.0
	ctx.camera.bob = 0.04
	look_view.call("tick")
	check(cam.global_position.is_equal_approx(eye_at + cam.global_basis.y.normalized() * 0.04),
		"the thrust bob dips the bed camera")
	ctx.camera.bob = 0.0
	look_view.call("tick")
	check(cam.global_position.is_equal_approx(eye_at),
		"the bed camera returns to his eye when the bob settles")
	look_view.call("clamp_look")
	check(cam.global_basis.is_equal_approx(_shot_world(frame, look_shots, "start")),
		"the bed clamp leaves the authored look alone")
	# The release gives the eye line back; the scene snapshot owns the spot, and the act body's own
	# release is what puts the rig back under physics.
	var rig_placed := player.transform
	placement.release()
	check(near(float(player.get("_stand_eye")), eye_before) and near(float(player.get("_pitch")), pitch_before),
		"the release gives the eye line and the aim back")
	check(player.transform.is_equal_approx(rig_placed),
		"the bed exit's spot comes back from the scene snapshot, not the placement")
	check(not player.is_physics_processing(), "the rig stays held until the act body lets go")
	session.release_pose()
	check(player.is_physics_processing(), "the act body's release thaws the rig")
	_check_attached_seat(avatar, frame, opening)
	_free_framing(game, player, pony, bed, host, session)


## D7's measurement: with his own body posed on the bed, his Hips are where her entrance needs
## them, so the attached alignment seats the shaft with a small pelvis offset and the tip follows
## the stroke. That is what makes the bed holder and its zero offset unnecessary.
func _check_attached_seat(avatar: Node3D, frame: Transform3D, opening_bed: Vector3) -> void:
	var skeleton: Skeleton3D = avatar.find_child("Skeleton3D", true, false)
	if skeleton == null:
		return
	var hips_bone := skeleton.find_bone("Hips")
	var head_bone := skeleton.find_bone("Head")
	if hips_bone < 0 or head_bone < 0:
		return
	var hips_world := skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone)
	var opening := frame * opening_bed
	var rear := (hips_world.origin - opening).normalized()
	var up: Vector3 = frame.basis.y.normalized()
	var part: Node = PLAYER_PART.new()
	root.add_child(part)
	part.set_process(false)
	part.set_physics_process(false)
	var instance: Node = load(PLAYER_PART.MESH_PATH).instantiate()
	var meshes: Array = instance.find_children("*", "MeshInstance3D", true, false)
	var part_mesh: MeshInstance3D = meshes[0] if not meshes.is_empty() else instance as MeshInstance3D
	if instance != part_mesh:
		instance.queue_free()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.global_transform = hips_world
	holder.add_child(part_mesh)
	part_mesh.visible = true
	# The live chain is a BoneAttachment on his Hips: the mesh's local place is expressed in the
	# hips' rest frame, so the part rotates with his pelvis the way it does in the act.
	part.set("_mesh", part_mesh)
	part.set("_skeleton", skeleton)
	part.set("_bone_inverse", skeleton.get_bone_global_rest(hips_bone).affine_inverse())
	part.set("_scale", 1.0)
	part.set("_setting_scale", 1.0)
	part.set("_part_length_scale", 1.0)
	part.call("_load_place")
	part.call("_apply_place")
	part.call("set_aim", rear, opening)
	var offsets: Array[float] = []
	var followed := 0.0
	for penetration: float in [0.0, 0.06, 0.12]:
		# The live frame order: the authored pose is written fresh, last frame's offset rides his
		# hips, and the aim asks for this frame's offset from the un-offset pivot.
		var applied := Vector3.ZERO
		for _i in 40:
			holder.global_position = hips_world.origin + applied
			part.set("hip_offset_applied", applied)
			part.call("track", opening, rear, up, penetration, 0.016, holder, true)
			applied = part.call("hip_offset_wanted")
		holder.global_position = hips_world.origin + applied
		offsets.append(applied.length())
		var tip: Vector3 = part.call("tip_center")
		followed = maxf(followed, absf(tip.distance_to(opening - rear * penetration)))
	check(offsets[0] < 0.25, "the attached bed alignment needs a small pelvis offset: %.3f m" % offsets[0])
	check(followed < 0.03, "the attached tip follows the stroke: %.3f m off" % followed)
	check(near(offsets[2] - offsets[0], 0.12, 0.03),
		"the pelvis carries the stroke: %.3f m for 0.12 m of penetration" % (offsets[2] - offsets[0]))
	part.free()
	holder.free()


## Every camera in the scene: a bed act must have exactly the game's one.
func _camera_count(node: Node) -> int:
	var count := 1 if node is Camera3D else 0
	for child: Node in node.get_children():
		count += _camera_count(child)
	return count


## One authored shot's world basis in the live bed frame.
func _shot_world(frame: Transform3D, shots: Dictionary, id: String) -> Basis:
	var shot: Transform3D = shots[id]
	return (frame.basis * shot.basis).orthonormalized()


## One bone's world origin, or an infinite point when the rig has no such bone.
func _bone_world(sk: Skeleton3D, name: String) -> Vector3:
	var bone := sk.find_bone(name) if sk != null else -1
	if bone < 0:
		return Vector3.INF
	return sk.global_transform * sk.get_bone_global_pose(bone).origin


func _free_framing(game: Node, player: Node, pony: Node, bed: Node, host: Node,
		session: POSES) -> void:
	session.release_pose()
	WORLD.unbind()
	for scene: Node in _scenes:
		if is_instance_valid(scene):
			root.remove_child(scene)
			scene.free()
	_scenes.clear()
	for node: Node in [host, pony, player, bed, game]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()
