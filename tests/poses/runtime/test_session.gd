extends "res://mods/unfplap/tests/support/suite.gd"
## The pose session: the `anon` act-body install and its live asset pair, the bed frame the bed act
## camera reads, and the session's config, rebuild and contact lifecycle.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/runtime/test_session.gd

const POSES := preload("res://mods/unfplap/poses/session.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CONFIG := preload("res://mods/unfplap/config/api.gd")
const MARE_BODY := preload("res://world/characters/hybrid_mare/body.glb")

const BED_TOP := 0.6
const MISSIONARY_PATH := "res://mods/unfplap/poses/defs/missionary_pose.json"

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
	_check_cowgirl_fanout()
	_check_tick_present()
	_check_bed_frame()
	_check_config_snapshot()
	_check_unmount_rebuild()
	_check_refused_rebuild()
	_check_freed_pose_contact()
	_check_rebind_contacts()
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
	var bindings := BINDINGS.new()
	bindings.camera = CAMERA.new()
	bindings.body = BODY.new(pony, "", null)
	bindings.player = PLAYER_BODY.new(player, avatar)
	bindings.request = Types.ActStartRequest.new()
	bindings.request.bed = bed
	var host := Node.new()
	host.name = "FakeAct"
	root.add_child(host)
	var session: POSES = POSES.new(pony, bindings, host)
	session.set_start(Vector3.ZERO, Vector3.INF)
	check(session.request(CATALOG.MISSIONARY), "the missionary session enters its pose")
	return {
		"session": session, "pony": pony, "player": player,
		"bed": bed, "host": host, "game": game, "bindings": bindings,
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
	var bindings: BINDINGS = made["bindings"]
	var pose: Variant = session._engine._pose_node
	check_same(pose.body, bindings.body, "the evaluator carries her body handle")
	check_same(pose._rig.body, pose.body, "the rig caches the evaluator's body handle")
	_free_bed_session(made)


## A pose edge must fan out by itself: when the cowgirl edge settles, the act body switches to the
## cowgirl profile and the modifier profile swaps the prone sway for the ride, without an unrelated
## settings edit to trigger it.
func _check_cowgirl_fanout() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var before: Variant = session.act_body().node()
	check(before != null and str(before.get("anon_profile")) == "missionary",
		"the bed start installs the missionary act-body profile")
	session.update(0.2)
	check(session.steady(), "the bed start settles before the cowgirl edge")
	check(session.request(CATALOG.COWGIRL), "the cowgirl edge starts from the live missionary act")
	check_eq(str(session.view().camera.get("eye", "")), "act_body",
		"the cowgirl edge holds the source missionary camera")
	var frame := T.Tick.new()
	frame.dt = 1.1
	session.tick(frame)
	check_eq(session.pose_id(), CATALOG.COWGIRL, "the cowgirl edge settles on its target")
	check_eq(str(session.view().camera.get("eye", "")), "act_body",
		"the cowgirl cut adopts the act-body camera")
	var after: Variant = session.act_body().node()
	check(is_same(after, before), "the settled edge keeps the one act-body adapter")
	check(after != null and str(after.get("anon_profile")) == "cowgirl",
		"the settled edge moves the act body to the cowgirl profile")
	check(session._engine._mods._ride_sway != null,
		"the settled edge installs the cowgirl ride sway")
	check(session._engine._mods._prone_sway == null,
		"the settled edge removes the missionary prone sway")
	check(session.request(CATALOG.MISSIONARY), "the reverse edge starts from the settled cowgirl")
	check_eq(str(session.view().camera.get("eye", "")), "act_body",
		"the reverse edge holds the source cowgirl camera")
	frame.dt = 1.1
	session.tick(frame)
	check_eq(session.pose_id(), CATALOG.MISSIONARY, "the reverse edge settles on missionary")
	check_eq(str(session.view().camera.get("eye", "")), "act_body",
		"the reverse cut adopts the missionary act-body camera")
	_free_bed_session(made)


## The Act's fixed step and render pass: `tick` fills the frame's pose group from the live view,
## and `present` reads that view without rewriting the record.
func _check_tick_present() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var frame := T.Tick.new()
	frame.dt = 0.016
	session.tick(frame)
	check_same(frame.pose_view, session.view(), "the fixed step publishes the live view")
	check_eq(frame.pose_id, CATALOG.MISSIONARY, "the fixed step publishes the pose id")
	check_eq(frame.pose_family, "bed", "the fixed step publishes the pose family")
	check_approx(frame.pose_weight, float(session.view().weight),
		"the fixed step publishes the live weight")
	var published := frame.pose_weight
	session.present(frame)
	check_approx(frame.pose_weight, published,
		"the render pass reads the live view, not the record")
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


## The character's stored pose block must survive a transition snapshot. A config read is a copy,
## so clearing or mutating the target side never wipes the settings the next edge reads.
func _check_config_snapshot() -> void:
	var made := _bed_session()
	var bindings: BINDINGS = made["bindings"]
	bindings.mare_id = "minuette"
	var session: POSES = made["session"]
	var engine: Variant = session._engine
	var first: Dictionary = engine._config_for_group("standing")
	var second: Dictionary = engine._config_for_group("standing")
	check(first.has("bow") and first.has("foreleg_spread"),
		"the standing config carries the recipe keys")
	check(not is_same(first, second), "each config read is its own snapshot")
	var bow := float(second.get("bow", -2.0))
	first["bow"] = -1.0
	first["foreleg"] = -1.0
	check(float(second.get("bow", -2.0)) == bow,
		"mutating one snapshot leaves the next read alone")
	var stored: Dictionary = CONFIG.CFG.char("minuette").poses.get("standing", {})
	check(float(stored.get("bow", -2.0)) == bow,
		"the character's stored block keeps its pose values")
	engine._target_config = engine._config_for_group("standing")
	engine._abort_target()
	var after: Dictionary = CONFIG.CFG.char("minuette").poses.get("standing", {})
	check(float(after.get("bow", -2.0)) == bow,
		"clearing the target snapshot leaves the stored block intact")
	check(engine._target_config.is_empty(),
		"the cleared snapshot is the target, not the stored block")
	_free_bed_session(made)


## A real unmount is a partial teardown, not the final clear: the phase and the engine state go back
## to IDLE, the pose id and family stay, and the retained pose rebuilds on the new body.
func _check_unmount_rebuild() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var pony: FakePony = made["pony"]
	var engine: Variant = session._engine
	check_eq(engine._state, POSE_VIEW.STEADY, "the fixture pose is steady")
	check_eq(session.pose_id(), CATALOG.MISSIONARY, "the fixture keeps its pose id")
	session.snapshot_bones()
	check_same(engine._saved_skeleton, pony.skeleton, "the fixture snapshotted her skeleton")
	session.unmount_body()
	check(not engine._started, "the unmount clears the started flag")
	check_eq(engine._state, POSE_VIEW.IDLE, "the unmount resets the engine state")
	check(session.idle(), "the session reports no live pose after the unmount")
	check_null(engine._pose_node, "the unmount drops the old pose node")
	check(engine._saved_skeleton == null, "the unmount clears the old bone snapshot")
	check_eq(session.pose_id(), CATALOG.MISSIONARY, "the unmount keeps the pose id")
	check_eq(session.family(), "bed", "the unmount keeps the pose family")
	check(session.rebuild("", Vector3(1.0, 0.0, 2.0), Vector3(1.0, 0.0, 3.0)),
		"the retained pose rebuilds after the unmount")
	check(engine._started, "the rebuild starts the engine again")
	check_eq(engine._state, POSE_VIEW.STEADY, "the rebuild leaves the engine steady")
	check(session.steady(), "the rebuilt session is steady")
	check(is_instance_valid(engine._pose_node), "the rebuild installs a new pose node")
	check(engine._pose_node.amount == 1.0 and engine._pose_node.target_amount == 1.0,
		"the rebuilt pose starts settled instead of replaying the entrance")
	check(engine._pose_node.get_parent() == pony.skeleton,
		"the rebuilt node lands under the same body skeleton")
	check(engine._saved_skeleton == null, "the rebuild does not take a snapshot")

	# The same path on a replacement body: the new skeleton owns the rebuilt node.
	session.unmount_body()
	var new_pony := FakePony.new()
	new_pony.name = "RebuiltPony"
	var new_skeleton := Skeleton3D.new()
	new_pony.add_child(new_skeleton)
	new_pony.skeleton = new_skeleton
	root.add_child(new_pony)
	session.bind_body(new_pony)
	session.snapshot_bones()
	check(session.rebuild("", Vector3.ZERO, Vector3.INF), "the new body rebuilds the pose")
	check(engine._pose_node.get_parent() == new_skeleton,
		"the rebuilt pose node lands under the new body skeleton")
	check(engine._pose_node.amount == 1.0 and engine._pose_node.target_amount == 1.0,
		"the new body's rebuilt pose also starts settled")
	check_same(engine._saved_skeleton, new_skeleton, "the new body keeps its own snapshot")
	root.remove_child(new_pony)
	new_pony.free()
	_free_bed_session(made)


## A rebuild the engine refuses leaves the session idle, keeps the pose id and never starts.
func _check_refused_rebuild() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var engine: Variant = session._engine
	session.unmount_body()
	var bare := FakePony.new()
	bare.name = "BarePony"
	root.add_child(bare)
	session.bind_body(bare)
	check(not session.rebuild("", Vector3.ZERO, Vector3.INF),
		"a new body without a skeleton refuses the rebuild")
	check(not engine._started, "a refused rebuild leaves the engine unstarted")
	check_eq(engine._state, POSE_VIEW.IDLE, "a refused rebuild leaves the engine idle")
	check(session.idle(), "a refused rebuild leaves the session idle")
	check_eq(session.pose_id(), CATALOG.MISSIONARY, "a refused rebuild keeps the pose id")
	session.bind_body(null)
	root.remove_child(bare)
	bare.free()
	_free_bed_session(made)


## A pose node freed before the unmount must not break the contact restore: the face and oral
## captures are cleared without touching the dead node.
func _check_freed_pose_contact() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var engine: Variant = session._engine
	engine._face_driver.active = true
	engine._oral_turn.active = true
	engine._pose_node.free()
	session.unmount_body()
	check(not engine._started, "a freed pose node still unmounts")
	check_eq(engine._state, POSE_VIEW.IDLE, "a freed pose node still resets the engine state")
	check(not engine._face_driver.active, "a freed pose node still clears the face contact")
	check(not engine._oral_turn.active, "a freed pose node still clears the oral contact")
	check_null(engine._pose_node, "a freed pose node is dropped")
	_free_bed_session(made)


## The contact drivers re-begin only for the contact they serve, after the rebuilt stage points.
func _check_rebind_contacts() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	var view: POSE_VIEW = session.view()
	session.unmount_body()
	check(session.rebuild("", Vector3.ZERO, Vector3.INF), "the contact fixture rebuilds")
	view.contact_kind = "mouth"
	session.rebind_contacts(view)
	check(session._engine._oral_turn.active, "a mouth contact re-begins the oral turn")
	view.contact_kind = "face"
	session.rebind_contacts(view)
	check(session._engine._face_driver.active, "a face contact re-begins the face driver")
	session._engine._face_rebegin = true
	session._engine._face_tick(0.0)
	check(not session._engine._face_rebegin,
		"a completed face edge resolves its re-capture on the next tick")
	view.contact = {"follow": false}
	var face_offset := session._engine._pose_node
	face_offset.contact_offset = Vector3(1.0, 2.0, 3.0)
	session._engine._face_tick(0.0)
	check(face_offset.contact_offset.is_zero_approx(),
		"a no-follow face contact keeps the authored pose")
	view.contact = {}
	view.contact_kind = "body"
	session._engine._oral_turn.reset()
	session._engine._face_driver.reset()
	session.rebind_contacts(view)
	check(not session._engine._oral_turn.active and not session._engine._face_driver.active,
		"a body contact re-begins no driver")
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
