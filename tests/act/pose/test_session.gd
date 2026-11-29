extends "res://mods/unfplap/tests/support/suite.gd"
## The pose session's act body and bed space: the `anon` act-body install and its live asset pair,
## and the bed frame follow the bed act camera reads.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/pose/test_session.gd

const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const MARE_BODY := preload("res://world/characters/hybrid_mare/body.glb")

const BED_TOP := 0.6
const MISSIONARY_PATH := "res://mods/unfplap/act/pose/missionary_pose.json"

## Scenes this suite instantiated; freed at the end of their check.
var _scenes: Array[Node] = []


class FakeGame extends Node:
	var headset_view := false


class FakePony extends Node3D:
	var skeleton: Variant = null
	var body_scale := 0.66


class FakeAvatar extends Node3D:
	var desktop_pose_driver: Node = null


func run() -> void:
	_check_anon_pair()
	_check_bed_frame()
	await _check_bed_head_side()
	if failures == 0:
		print("POSE_SESSION_PASS")
	finish()


## A live missionary session on a bed: her with a body skeleton, Anon's parked avatar and the bed
## the pose frame is seeded from.
func _bed_session() -> Dictionary:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var player := Node3D.new()
	player.name = "FakePlayer"
	root.add_child(player)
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
	var pony_skeleton := Skeleton3D.new()
	pony.add_child(pony_skeleton)
	pony_skeleton.add_bone("pony_hips")
	pony.skeleton = pony_skeleton
	var bed := Node3D.new()
	root.add_child(bed)
	var ctx: T.Context = T.Context.new()
	ctx.camera = CAMERA.new(ctx)
	ctx.mare = pony
	ctx.request = Types.ActStartRequest.new()
	ctx.metrics = Types.ActMetrics.new()
	ctx.request.bed = bed
	ctx.metrics.player_pony = false
	ctx.headset_view = false
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	var session: POSES = POSES.new(pony, player, ctx, host)
	session.set_start(Vector3.ZERO, Vector3.INF)
	ctx.host.missionary_anon = Callable(session, "act_body")
	check(session.request(CATALOG.MISSIONARY), "the missionary session enters its pose")
	return {
		"session": session, "pony": pony, "player": player,
		"bed": bed, "host": host, "game": game, "ctx": ctx,
	}


func _free_bed_session(made: Dictionary) -> void:
	var session: POSES = made["session"]
	session.release_pose()
	WORLD.unbind()
	for key: String in ["host", "pony", "player", "bed", "game"]:
		var node: Node = made[key]
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


## The `act_body` channel installs one adapter under the Act and binds the live authored pair at
## full weight; a steady fan-out keeps it.
## The `act_body` channel installs one adapter under the Act and binds the live authored pair at
## full weight; a steady fan-out keeps it. The install is the begin's own, not a later edge's.
func _check_anon_pair() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var host: Node = made["host"]
	var body: POSES.PoseActBody = session.act_body()
	check(body.live(), "a fresh request installs the act body")
	var adapter: Node = body.node()
	check(adapter != null and adapter.get_parent() == host,
		"the adapter is parented under the Act host")
	var live: Variant = session.view().authored
	check(live != null and is_same(adapter.get("from_asset"), live)
		and is_same(adapter.get("to_asset"), live),
		"the installed pair is the live authored asset twice")
	check(is_equal_approx(float(adapter.get("asset_weight")), 1.0),
		"the installed pair is bound at full weight")
	check(str(adapter.get("anon_profile")) == "missionary",
		"the installed profile is the spec's own")
	session.pose_changed()
	check(session.act_body().node() == adapter,
		"a steady fan-out keeps the adapter instead of installing another")
	_free_bed_session(made)


## The bed frame follows the bed the act started on, the view carries it, and the pose-start leave
## clears it.
func _check_bed_frame() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var bed: Node3D = made["bed"]
	var view: RefCounted = session.view()
	check(view.bed_frame is Transform3D, "the bed begin seeds the live bed frame")
	var start: Transform3D = view.bed_frame
	check(near(start.origin.y, BED_TOP), "the bed frame sits on the mattress top")
	bed.global_position = Vector3(1.0, 0.0, 0.0)
	session.follow_space("bed")
	check((view.bed_frame as Transform3D).origin.is_equal_approx(
		start.origin + Vector3(1.0, 0.0, 0.0)),
		"the bed frame follows the bed")
	check((view.bed_frame as Transform3D).basis.is_equal_approx(start.basis),
		"a carried bed frame keeps its axes")
	var carried: Transform3D = view.bed_frame
	session.follow_space("bed")
	check((view.bed_frame as Transform3D).is_equal_approx(carried),
		"a still bed leaves the frame alone")
	session.leave_pose_start()
	check(view.bed_frame == null, "the pose-start leave clears the view's bed frame")
	_free_bed_session(made)


## The live bed frame's own axes against her real posed body: her head and neck lie along the
## frame's +Z (the pillow side), so every bed shot is composed against that axis.
func _check_bed_head_side() -> void:
	var made := _bed_session()
	var view: RefCounted = made["session"].view()
	var frame: Transform3D = view.bed_frame
	var sk := await _mare_skeleton()
	check(sk != null, "the mare body has a skeleton")
	if sk != null:
		var asset: Variant = AUTHORED.new()
		check(str(asset.call("load_file", MISSIONARY_PATH)).is_empty(),
			"the missionary asset loads for the frame check")
		asset.call("apply_pony", sk, 1.0, frame, 1.0, "canon")
		sk.force_update_all_bone_transforms()
		var hips := _bone_world(sk, "pony_hips")
		var head := _neck_world(sk)
		check(hips.is_finite(), "the posed hips are finite")
		check((head - hips).dot(frame.basis.z) > 0.15,
			"the live bed frame's +Z is her head side: %s" % str(head - hips))
		check(absf((head - hips).dot(frame.basis.x)) < 0.15,
			"her body lies along the frame's long axis: %s" % str(head - hips))
	for scene: Node in _scenes:
		if is_instance_valid(scene):
			root.remove_child(scene)
			scene.free()
	_scenes.clear()
	_free_bed_session(made)


## One bone's world origin, or an infinite point when the rig has no such bone.
func _bone_world(sk: Skeleton3D, name: String) -> Vector3:
	var bone := sk.find_bone(name)
	if bone < 0:
		return Vector3.INF
	return sk.global_transform * sk.get_bone_global_pose(bone).origin


## The middle of her neck chain in world space, which is the head point the bed camera aims at.
func _neck_world(sk: Skeleton3D) -> Vector3:
	var first := _bone_world(sk, "pony_neck1")
	var second := _bone_world(sk, "pony_neck2")
	if first.is_finite() and second.is_finite():
		return (first + second) * 0.5
	return second


## One instantiated mare body; the suite frees it after the check.
func _mare_skeleton() -> Skeleton3D:
	var scene: Node = MARE_BODY.instantiate()
	root.add_child(scene)
	_scenes.append(scene)
	await process_frame
	for node: Node in scene.find_children("*", "Skeleton3D", true, false):
		return node as Skeleton3D
	return null
