extends "res://mods/unfplap/tests/support/suite.gd"
## Pose isolation: a pose change drops every runtime value the target row does not define. The
## camera lean and shot, the face contact, the anatomy trim, the hand path, the act-body profile,
## the modifiers and the pose-node overlay must equal a fresh target start; only the authored
## channels, the config and the target spec cross the boundary.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/runtime/test_isolation.gd

const POSES := preload("res://mods/unfplap/poses/session.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const BED_TOP := 0.6


class FakeGame extends Node:
	var headset_view := false


class FakePony extends Node3D:
	var skeleton: Variant = null
	var hair_skeleton: Skeleton3D = null
	var body_scale := 0.66


class FakeAvatar extends Node3D:
	var desktop_pose_driver: Node = null


var _previous_jiggle := false


func before() -> void:
	_previous_jiggle = C.lively_manes_and_tails_thrust_jiggle
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)


func teardown() -> void:
	C._set_value("lively_manes_and_tails_thrust_jiggle", _previous_jiggle)


func run() -> void:
	_check_transition_equals_fresh_face_sit()
	_check_cowgirl_to_facesit()
	_check_fresh_cowgirl_installs_target_only()
	_check_no_hair_skips_jolt()
	_check_hair_jolt_off()
	if failures == 0:
		print("POSE_ISOLATION_PASS")
	finish()


## A live missionary session on a bed: her with a body skeleton, Anon's parked avatar and the bed
## the pose frame is seeded from.
func _bed_session(with_hair := true) -> Dictionary:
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
	if with_hair:
		var hair := Skeleton3D.new()
		hair.name = "HairSkeleton"
		pony.add_child(hair)
		var hair_chest := hair.add_bone("mChest")
		var hair_neck := hair.add_bone("mNeck")
		hair.set_bone_parent(hair_neck, hair_chest)
		var hair_head := hair.add_bone("mHead")
		hair.set_bone_parent(hair_head, hair_neck)
		pony.hair_skeleton = hair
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
	return {
		"session": session, "pony": pony, "player": player, "bed": bed,
		"host": host, "game": game, "bindings": bindings,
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


## Dirty every live source value, then transition. The settled target must read exactly like a
## session that began on that row.
func _check_transition_equals_fresh_face_sit() -> void:
	var anatomy_before := C.anatomy_mode
	C._set_value("anatomy_mode", "act")
	var source := _bed_session()
	var session: POSES = source["session"]
	check(session.request(CATALOG.MISSIONARY), "the isolation source enters missionary")
	session.update(0.2)
	check(session.steady(), "the isolation source settles")
	_dirty(session, source)
	check(session.request_pose(CATALOG.BED_FACESIT).ok, "the face-sit edge starts")
	check_eq(session.pose_id(), CATALOG.BED_FACESIT,
		"the accepted edge publishes its target id at once")
	check_eq(session.view().from_contact_kind, "opening",
		"the face-sit edge holds the source contact for the camera")
	session.tick(1.1)
	check_eq(session.pose_id(), CATALOG.BED_FACESIT, "the face-sit edge settles on its target")

	var fresh := _bed_session()
	var fresh_session: POSES = fresh["session"]
	check(fresh_session.request(CATALOG.BED_FACESIT), "a fresh face-sit session enters")
	fresh_session.update(0.2)

	check_eq(session.view().contact_kind, "face", "the settled face-sit owns the face contact")
	check_eq(session.view().from_contact_kind, "none",
		"the face-sit cut clears the source-contact hold")
	check_eq(fresh_session.view().contact_kind, "face",
		"the fresh face-sit owns the same face contact")
	check(session.view().contact_target == Vector3.INF
		and fresh_session.view().contact_target == Vector3.INF,
		"the source contact target does not survive the cut")
	check(session.view().facing.is_equal_approx(Basis.IDENTITY)
		and near(session.view().facing_amount, 0.0),
		"the source facing does not survive the cut")
	check(near(session.view().glance_turn, 0.0) and near(session.view().glance_face, 0.0),
		"the source glance does not survive the cut")
	check_eq(str(session.view().camera.get("eye", "")), "act_body",
		"the face-sit cut adopts its act-body eye")
	var contact_rows: Array[String] = session.debug_diagnostics().debug_contact_rows()
	check(contact_rows.size() >= 3 and contact_rows[0].contains("kind=face")
		and contact_rows[2].contains("captured="),
		"the debug contact rows carry the kind, the root offset and the face capture")
	var pose: Variant = session._engine._pose_node
	check((pose.contact_offset as Vector3).is_zero_approx()
		and near(float(pose.head_back), 0.0) and near(float(pose.glance_turn), 0.0),
		"the pose-node overlay starts clean")
	var camera_part: CAMERA = source["bindings"].camera
	check(near(camera_part.lean_forward, 0.0) and near(camera_part.lean_side, 0.0)
		and near(camera_part.lean_view_forward, 0.0)
		and near(camera_part.lean_view_side, 0.0),
		"the source camera lean does not survive the cut")
	check(near(camera_part.bob, 0.0) and near(camera_part.back, 0.0),
		"the source shot smoothing does not survive the cut")
	check(not camera_part.view._shot_valid and camera_part.view._shot_weights.is_empty(),
		"the source authored look path does not survive the cut")
	_check_profile(session, "facesit", "facesit", "the transitioned face-sit installs its profile")
	_check_profile(fresh_session, "facesit", "facesit", "the fresh face-sit installs its profile")
	check(is_same(session.view().contact, fresh_session.view().contact)
		and is_same(session.view().camera, fresh_session.view().camera)
		and is_same(session.view().hands, fresh_session.view().hands)
		and is_same(session.view().anon, fresh_session.view().anon)
		and is_same(session.view().modifiers, fresh_session.view().modifiers),
		"the settled row's spec profiles are the fresh row's own")
	_free_bed_session(source)
	_free_bed_session(fresh)

	# And back: the missionary target must not inherit the face-sit contact or its depth-driven
	# prone sway springs; it keeps its own live act-body eye.
	var back := _bed_session()
	var back_session: POSES = back["session"]
	check(back_session.request(CATALOG.MISSIONARY), "the reverse source enters missionary")
	back_session.update(0.2)
	check(back_session.request_pose(CATALOG.BED_FACESIT).ok, "the face-sit leg starts")
	back_session.tick(1.1)
	_dirty(back_session, back)
	check(back_session.request_pose(CATALOG.MISSIONARY).ok, "the reverse edge starts")
	check_eq(back_session.view().from_contact_kind, "face",
		"the reverse edge holds the face-sit camera contact")
	back_session.tick(1.1)
	check_eq(back_session.pose_id(), CATALOG.MISSIONARY,
		"the reverse edge settles on missionary")
	check_eq(back_session.view().contact_kind, "opening",
		"the face contact does not survive into missionary")
	check_eq(back_session.view().from_contact_kind, "none",
		"the reverse cut clears the source-contact hold")
	check_eq(str(back_session.view().camera.get("eye", "")), "rig",
		"missionary restores its rig camera base")
	_check_profile(back_session, "missionary", "missionary",
		"the reverse cut installs the missionary profile")
	_free_bed_session(back)
	C._set_value("anatomy_mode", anatomy_before)


## The Z cycle's middle hop: the live cowgirl edge reaches the face-sit and settles on its contact.
func _check_cowgirl_to_facesit() -> void:
	var anatomy_before := C.anatomy_mode
	C._set_value("anatomy_mode", "act")
	var made := _bed_session()
	var session: POSES = made["session"]
	check(session.request(CATALOG.COWGIRL), "the cycle hop enters the cowgirl")
	session.update(0.2)
	check(session.steady(), "the cowgirl settles before the face-sit hop")
	check(session.request_pose(CATALOG.BED_FACESIT).ok,
		"the cowgirl to face-sit edge starts")
	session.tick(1.1)
	check_eq(session.pose_id(), CATALOG.BED_FACESIT,
		"the cowgirl to face-sit edge settles on the face-sit")
	check_eq(session.view().contact_kind, "face",
		"the cowgirl to face-sit edge switches to the face contact")
	_free_bed_session(made)
	C._set_value("anatomy_mode", anatomy_before)


## A fresh cowgirl start installs only its own modifier profile; the family-wide bed install must
## not leave the prone sway or the bed tail lay behind.
func _check_fresh_cowgirl_installs_target_only() -> void:
	var made := _bed_session()
	var session: POSES = made["session"]
	check(session.request(CATALOG.COWGIRL), "a fresh cowgirl session enters")
	session.update(0.2)
	_check_profile(session, "cowgirl", "cowgirl", "the fresh cowgirl installs its profile")
	check_eq(str(session.act_body().node().get("anon_profile")), "cowgirl",
		"the fresh cowgirl's act body holds its own profile")
	_free_bed_session(made)


## A pony without a hair skeleton still enters and runs without the mane or tail spring jolts; a
## pony with hair installs the tail spring and dropping the extras removes it.
func _check_no_hair_skips_jolt() -> void:
	var made := _bed_session(false)
	var session: POSES = made["session"]
	check(session.request(CATALOG.MISSIONARY), "a pony without hair still enters missionary")
	session.update(0.2)
	var mods: Variant = session._engine._mods
	check(not is_instance_valid(mods._hair_jolt),
		"a missing hair skeleton skips the mane spring jolt safely")
	check(not is_instance_valid(mods._tail_jolt),
		"a missing hair skeleton skips the tail spring safely")
	_free_bed_session(made)

	var with_hair := _bed_session()
	var hair_session: POSES = with_hair["session"]
	check(hair_session.request(CATALOG.MISSIONARY), "a pony with hair enters missionary")
	hair_session.update(0.2)
	var hair_mods: Variant = hair_session._engine._mods
	check(is_instance_valid(hair_mods._tail_jolt), "a pony with hair installs the tail spring")
	hair_mods.remove_extras()
	check(not is_instance_valid(hair_mods._tail_jolt), "removing extras drops the tail spring")
	_free_bed_session(with_hair)


## The Lively mane jolt stays off unless its swap is enabled, so an act does not scan or touch
## Lively's chains by default.
func _check_hair_jolt_off() -> void:
	C._set_value("lively_manes_and_tails_thrust_jiggle", false)
	var made := _bed_session()
	var session: POSES = made["session"]
	check(session.request(CATALOG.MISSIONARY), "an act still enters with the Lively jolt off")
	session.update(0.2)
	var mods: Variant = session._engine._mods
	check(not is_instance_valid(mods._hair_jolt),
		"the Lively jolt stays off until its debug switch is enabled")
	_free_bed_session(made)
	C._set_value("lively_manes_and_tails_thrust_jiggle", true)


## Dirty the camera, the contact, the facing and the pose-node overlay of a live source pose.
func _dirty(session: POSES, made: Dictionary) -> void:
	var camera_part: CAMERA = made["bindings"].camera
	camera_part.lean_forward = 1.0
	camera_part.lean_side = 1.0
	camera_part.lean_view_forward = 1.0
	camera_part.lean_view_side = 1.0
	camera_part.bob = 0.4
	camera_part.back = 0.3
	camera_part.view._shot_valid = true
	camera_part.view._shot_weights.resize(camera_part.view.SHOT_IDS.size())
	session.view().contact_target = Vector3(1.0, 2.0, 3.0)
	session.view().facing = Basis(Vector3.UP, 0.4)
	session.view().facing_amount = 1.0
	session.view().glance_turn = 1.0
	session.view().glance_face = 1.0
	var pose: Variant = session._engine._pose_node
	pose.contact_offset = Vector3(1.0, 0.0, 0.0)
	pose.head_back = 1.0
	pose.glance_turn = 1.0


## The live modifier and act-body owners are the target row's only.
func _check_profile(session: POSES, profile: String, anon_profile: String, label: String) -> void:
	var mods: Variant = session._engine._mods
	var tail: bool = is_instance_valid(mods._tail)
	var tail_lay: bool = is_instance_valid(mods._tail_lay)
	var prone: bool = is_instance_valid(mods._prone_sway)
	var ride: bool = is_instance_valid(mods._ride_sway)
	var body_sway: bool = is_instance_valid(mods._body_sway)
	var hair_jolt: bool = is_instance_valid(mods._hair_jolt)
	var tail_jolt: bool = is_instance_valid(mods._tail_jolt)
	var pose_node: Variant = session._engine._pose_node
	if is_instance_valid(pose_node):
		for node_value: Variant in [mods._body_sway, mods._prone_sway, mods._ride_sway]:
			if not is_instance_valid(node_value):
				continue
			var sway_node := node_value as Node
			check(sway_node.process_priority > pose_node.process_priority,
				label + " sway runs after the authored pose")
	match profile:
		"facesit":
			check(not tail_lay and not prone and not ride and not body_sway, label)
		"cowgirl":
			check(not tail_lay and not prone and ride and not body_sway, label)
		"missionary":
			check(not ride and not body_sway, label)
		_:
			check(false, label)
	check(hair_jolt, label + " installs the mane spring jolt")
	check(tail_jolt, label + " installs the tail spring")
	check_eq(str(session.act_body().node().get("anon_profile")), anon_profile,
		label + " act body")
