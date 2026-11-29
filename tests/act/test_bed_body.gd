extends "res://mods/unfplap/tests/support/suite.gd"
## The act's bed body: a bed family places the player rig nowhere, and once the pose is live the act
## body is installed under the Act with a finite eye and mouth away from the pair. The camera part
## publishes the head clearance the bed view keeps his head out of her skull with.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_bed_body.gd

const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const PLACEMENT := preload("res://mods/unfplap/act/pose/placement.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const FACTS := preload("res://mods/unfplap/shared/act_facts.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const MARE_BODY := preload("res://world/characters/hybrid_mare/body.glb")
const ANON_BODY := preload("res://player/anon_body.tscn")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")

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
	var made := _bed_body()
	_check_body(made)
	_check_head_clearance(made)
	_free_bed_body(made)
	await _check_bed_framing()
	if failures == 0:
		print("ACT_BED_BODY_PASS")
	finish()


## A bed family writes nothing: the player rig stays where the act found it.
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
	ctx.request.pose = CATALOG.MISSIONARY
	ctx.mare = mare
	var placement := PLACEMENT.new()
	placement.bind(ctx)
	check(not placement.place(), "a bed family places nothing")
	check(player.global_position.is_equal_approx(PLAYER_AT)
		and near(player.rotation.y, 0.4),
		"the bed family leaves the player rig untouched")
	placement.release()
	WORLD.unbind()
	for node: Node in [mare, player, game]:
		root.remove_child(node)
		node.free()


## A live missionary session: her, Anon's parked avatar, the bed and the Act the pose parts hang
## under.
func _bed_body() -> Dictionary:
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
	var facts: RefCounted = FACTS.new()
	var ctx: T.Context = T.Context.new()
	ctx.facts = facts
	facts.pony = pony
	facts.bed = bed
	facts.player_pony = false
	facts.headset_view = false
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	var session: POSES = POSES.new(pony, player, ctx, host)
	session.set_start(Vector3.ZERO, Vector3.INF)
	ctx.host.missionary_anon = Callable(session, "act_body")
	check(session.request(CATALOG.MISSIONARY), "the bed pose enters")
	session.pose_changed()
	session.write_render_frame(float(pony.body_scale))
	return {
		"session": session, "facts": facts, "pony": pony, "player": player,
		"bed": bed, "host": host, "game": game, "ctx": ctx,
	}


func _free_bed_body(made: Dictionary) -> void:
	var session: POSES = made["session"]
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
	var facts: RefCounted = made["facts"]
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
	var eye_point: Vector3 = body.eye_point()
	var mouth: Vector3 = body.mouth_point()
	check(eye_point.is_finite() and mouth.is_finite(),
		"the act body's eye and mouth points are finite")
	check(eye_point.distance_to(player.global_position) > AWAY_M,
		"the act body's eye is not the player rig")
	check(eye_point.distance_to(pony.global_position) > AWAY_M,
		"the act body's eye is not the mare's own spot")
	check(mouth.distance_to(eye_point) > 0.0 and mouth.distance_to(eye_point) < 0.5,
		"the mouth is his own eye-to-mouth offset")


## The camera part publishes the bed head clearance the view keeps the eye out of her head with.
func _check_head_clearance(made: Dictionary) -> void:
	var facts: RefCounted = made["facts"]
	var ctx: T.Context = made["ctx"]
	var camera := CAMERA.new()
	camera.wire(ctx, null, CAMERA_VIEW.new(ctx))
	camera.call("_publish")
	check(float(facts.head_clearance) > 0.0,
		"the camera part publishes the bed head clearance")
	check(near(float(facts.head_clearance), camera.head_clearance_m()),
		"the published clearance is the size preset's pad")


## The live bed framing against her real posed body: his eye sits over her, not at her opening, on
## her head side of her hips, and the view carries her head for the rest shot and the forward lean.
func _check_bed_framing() -> void:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
	player.global_position = PLAYER_AT
	var avatar: Node3D = ANON_BODY.instantiate()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	WORLD.bind_player(player)
	var pony := FakePony.new()
	pony.body_scale = 1.0
	root.add_child(pony)
	pony.global_position = PONY_AT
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
	var facts: RefCounted = FACTS.new()
	var ctx: T.Context = T.Context.new()
	ctx.facts = facts
	facts.pony = pony
	facts.bed = bed
	facts.player_pony = false
	facts.headset_view = false
	facts.viewport = root
	var anon := FakeAnon.new()
	var anatomy_stage := FakeStage.new()
	anatomy_stage.body = anon
	ctx.anatomy_stage = anatomy_stage
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	var session: POSES = POSES.new(pony, player, ctx, host)
	session.set_start(Vector3.ZERO, Vector3.INF)
	ctx.host.missionary_anon = Callable(session, "act_body")
	session.request(CATALOG.MISSIONARY)
	session.pose_changed()
	facts.pose_view = session.view()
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
	var camera := CAMERA.new()
	var view := CAMERA_VIEW.new(ctx)
	camera.wire(ctx, null, view)
	camera.call("_publish")
	view.call("mount")
	view.call("write_eye")
	var cam: Camera3D = view.call("view")
	check(cam != null, "the bed view mounts")
	if cam != null:
		var at := to_frame * cam.global_position
		check(at.distance_to(eye) < 0.001, "the view sits at his eye: %s" % str(at))
		var forward := -cam.global_basis.z
		var toward := (frame.basis * (head - at)).normalized()
		check(forward.dot(toward) > 0.8,
			"the rest shot faces her head: %.2f" % forward.dot(toward))
		# A pelvis offset measured from a part that is not on this body must not move his eye: the
		# head is pinned, so the view stays on the authored shot.
		var before := cam.global_position
		anon.offset = Vector3(1.87, 0.0, 0.0)
		session.write_render_frame(float(pony.body_scale))
		view.call("write_eye")
		check(anon.applied.length() > 1.0, "the reported pelvis offset reaches this body")
		check(cam.global_position.distance_to(before) < 0.02,
			"a foreign pelvis offset leaves the eye alone: %.3f m" % [
				cam.global_position.distance_to(before)])
		anon.offset = Vector3.ZERO
		session.write_render_frame(float(pony.body_scale))
		facts.shot_lean_forward = 1.0
		view.call("write_eye")
		forward = -cam.global_basis.z
		toward = (frame.basis * (head - (to_frame * cam.global_position))).normalized()
		check(forward.dot(toward) > 0.3,
			"the forward lean still carries her: %.2f" % forward.dot(toward))
		facts.shot_lean_forward = 0.0
	view.call("unmount")
	_free_framing(game, player, pony, bed, host, session)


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
