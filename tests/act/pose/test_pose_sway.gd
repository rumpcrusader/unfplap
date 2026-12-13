extends "res://mods/unfplap/tests/support/suite.gd"
## The pose modifiers' sway and the standing live overlay: the body sway follows depth outside the
## oral segment, the prone sway slides and nods, and the standing recipe breathes, leans and holds
## still on the oral contact.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/pose/test_pose_sway.gd

const BODY_SWAY := preload("res://mods/unfplap/act/pose/body_sway.gd")
const PRONE_SWAY := preload("res://mods/unfplap/act/pose/prone_sway.gd")
const RECIPE := preload("res://mods/unfplap/act/pose/standing_recipe.gd")
const RIG := preload("res://mods/unfplap/act/pose/pose_rig.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const PT := preload("res://mods/unfplap/act/pose/types.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")



## The depth the sway follows, set directly: the stroke tracker is the real part's business.
class FakeReadiness extends READINESS:
	var depth_value := 1.0

	func depth() -> float:
		return depth_value


func run() -> void:
	_check_body_sway()
	_check_prone_sway()
	_check_standing_life()
	finish()


## The standing sway holds at its base while the oral segment owns the act and returns afterwards.
func _check_body_sway() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	for bone_name: String in ["pony_hips", "pony_upperArm_L", "pony_upperArm_R",
			"pony_femur_L", "pony_femur_R"]:
		skeleton.add_bone(bone_name)
	var bindings := PT.PoseBindings.new()
	bindings.readiness = FakeReadiness.new()
	var view: RefCounted = VIEW.new()
	view.contact_kind = "opening"
	view.active = true
	bindings.pose_view = view
	var sway: BODY_SWAY = BODY_SWAY.new()
	sway.mare = mare
	sway.bind(bindings)
	root.add_child(mare)
	root.add_child(skeleton)
	skeleton.add_child(sway)

	var hips := skeleton.find_bone("pony_hips")
	var base := skeleton.get_bone_pose(hips).origin
	for _i: int in 4:
		sway.call("_apply", 0.05)
	check(sway.offset().length() > 0.0001,
		"a regular thrust sways the body and publishes its offset")
	check(skeleton.get_bone_pose(hips).origin.distance_to(base) > 0.0001,
		"the pelvis leaves its base on a regular thrust")

	# The pose evaluator rewrites the 30 body bones after the modifier pass; the session replays
	# the sway from the render write, so the offset survives to the rendered frame.
	var replayed := skeleton.get_bone_pose(hips).origin
	skeleton.set_bone_pose_position(hips, base)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_pose(hips).origin.is_equal_approx(replayed),
		"the render replay restores the pelvis offset after the pose write")
	check(sway.offset().length() > 0.0001,
		"the render replay keeps the published world offset")
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_pose(hips).origin.is_equal_approx(replayed),
		"a repeated render replay does not accumulate the offset")

	view.contact_kind = "mouth"
	sway.call("_apply", 0.05)
	check(sway.offset() == Vector3.ZERO,
		"oral publishes a zero sway offset")
	check(is_zero_approx(float(sway.get("_offset"))) and is_zero_approx(float(sway.get("_velocity"))),
		"oral holds the sway spring at rest")
	check(skeleton.get_bone_pose(hips).origin.is_equal_approx(base),
		"oral leaves the pelvis at its base")
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_pose(hips).origin.is_equal_approx(base)
		and sway.offset() == Vector3.ZERO,
		"the oral render replay keeps the pelvis and published offset at rest")

	view.contact_kind = "opening"
	for _i: int in 4:
		sway.call("_apply", 0.05)
	check(sway.offset().length() > 0.0001,
		"the sway returns after the oral release")

	skeleton.remove_child(sway)
	sway.free()
	root.remove_child(skeleton)
	root.remove_child(mare)
	skeleton.free()
	mare.free()


## The prone sway follows raw depth, replays its slide and nod after the pose write, and holds
## still outside the active states.
func _check_prone_sway() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	for bone_name: String in ["pony_spine1", "pony_neck2", "pony_head"]:
		skeleton.add_bone(bone_name)
	skeleton.set_bone_parent(1, 0)
	skeleton.set_bone_parent(2, 1)
	skeleton.set_bone_pose_position(1, Vector3(0.0, 0.2, 0.0))
	skeleton.set_bone_pose_position(2, Vector3(0.0, 0.1, 0.0))
	var bindings := PT.PoseBindings.new()
	bindings.readiness = FakeReadiness.new()
	var view: RefCounted = VIEW.new()
	view.active = true
	bindings.pose_view = view
	var sway: SkeletonModifier3D = PRONE_SWAY.new()
	sway.mare = mare
	sway.bind(bindings)
	root.add_child(mare)
	root.add_child(skeleton)
	skeleton.add_child(sway)

	var spine := skeleton.find_bone("pony_spine1")
	var neck := skeleton.find_bone("pony_neck2")
	var head := skeleton.find_bone("pony_head")
	var base_spine := skeleton.get_bone_pose(spine).origin
	var base_neck := skeleton.get_bone_pose_rotation(neck)
	var base_head := skeleton.get_bone_pose_rotation(head)
	for _i: int in 4:
		sway.call("_apply", 0.05)
	check(skeleton.get_bone_pose(spine).origin.distance_to(base_spine) > 0.0001,
		"a regular thrust slides the prone body along the bed")
	check(not skeleton.get_bone_pose_rotation(head).is_equal_approx(base_head),
		"a regular thrust nods the head")

	# The pose evaluator rewrites the 30 body bones after the modifier pass; the session replays
	# the slide and nod from the render write, so they survive to the rendered frame.
	var replayed_spine := skeleton.get_bone_pose(spine).origin
	skeleton.set_bone_pose_position(spine, base_spine)
	skeleton.set_bone_pose_rotation(neck, base_neck)
	skeleton.set_bone_pose_rotation(head, base_head)
	sway.call("apply_render", skeleton)
	var replayed_head := skeleton.get_bone_pose_rotation(head)
	check(skeleton.get_bone_pose(spine).origin.is_equal_approx(replayed_spine),
		"the render replay restores the prone slide after the pose write")
	check(not replayed_head.is_equal_approx(base_head),
		"the render replay applies the prone nod after the pose write")
	skeleton.set_bone_pose_position(spine, base_spine)
	skeleton.set_bone_pose_rotation(neck, base_neck)
	skeleton.set_bone_pose_rotation(head, base_head)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_pose(spine).origin.is_equal_approx(replayed_spine)
		and skeleton.get_bone_pose_rotation(head).is_equal_approx(replayed_head),
		"a repeated render replay does not accumulate the prone pose")

	view.active = false
	view.afterglow = true
	skeleton.set_bone_pose_position(spine, base_spine)
	skeleton.set_bone_pose_rotation(neck, base_neck)
	skeleton.set_bone_pose_rotation(head, base_head)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_pose(spine).origin.is_equal_approx(base_spine)
		and skeleton.get_bone_pose_rotation(head).is_equal_approx(base_head),
		"the render replay holds still outside the active states")

	skeleton.remove_child(sway)
	sway.free()
	root.remove_child(skeleton)
	root.remove_child(mare)
	skeleton.free()
	mare.free()


## The standing recipe's live layer: breath and a side lean move the spine, weight zero and the
## mouth contact hold it still, and a rewritten base gets the same layer again.
func _check_standing_life() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	root.add_child(mare)
	root.add_child(skeleton)
	_add_rest(skeleton, "pony_hips", "", Vector3.ZERO)
	_add_rest(skeleton, "pony_spine1", "pony_hips", Vector3(0.0, 0.2, 0.0))
	_add_rest(skeleton, "pony_spine2", "pony_spine1", Vector3(0.0, 0.18, 0.0))
	_add_rest(skeleton, "pony_spine3", "pony_spine2", Vector3(0.0, 0.16, 0.0))
	_add_rest(skeleton, "pony_neck1", "pony_spine3", Vector3(0.0, 0.15, 0.0))
	_add_rest(skeleton, "pony_neck2", "pony_neck1", Vector3(0.0, 0.14, 0.0))
	_add_rest(skeleton, "pony_head", "pony_neck2", Vector3(0.0, 0.12, 0.0))
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var rig: Variant = RIG.new()
	rig.call("cache", mare, skeleton)
	var recipe: Variant = RECIPE.new()
	var base := _bone_poses(skeleton)
	var state := {
		"config": {},
		"head_back": 0.0,
		"clock": 0.0,
		"contact_kind": "opening",
		"glance_turn": 0.0,
		"satisfaction": 0.0,
		"breath_clock": 0.0,
	}
	recipe.call("apply_overlay", rig, skeleton, 0.0, state)
	check(_poses_equal(_bone_poses(skeleton), base),
		"the zero-weight live layer leaves the standing base alone")

	var hips := skeleton.find_bone("pony_hips")
	var chest := skeleton.find_bone("pony_spine3")
	var max_side := 0.0
	var max_depth := 0.0
	for step: int in 24:
		_restore_bones(skeleton, base)
		state["clock"] = float(step) * 0.85
		state["breath_clock"] = float(step) * 0.85
		recipe.call("apply_overlay", rig, skeleton, 1.0, state)
		skeleton.force_update_all_bone_transforms()
		var offset := skeleton.get_bone_global_pose(chest).origin \
			- skeleton.get_bone_global_pose(hips).origin
		max_side = maxf(max_side, absf(offset.x))
		max_depth = maxf(max_depth, absf(offset.z))
	check(max_side > 0.002, "the live layer leans the spine to the side")
	check(max_depth > 0.001, "the live layer breathes the spine fore and aft")

	var neck := skeleton.find_bone("pony_neck2")
	var head := skeleton.find_bone("pony_head")
	state["clock"] = 6.0
	state["breath_clock"] = 6.0
	_restore_bones(skeleton, base)
	state["glance_turn"] = 1.0
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	var look_left := skeleton.get_bone_global_pose(chest).basis.z
	var neck_left := skeleton.get_bone_global_pose(neck).basis.z
	var neck_local := skeleton.get_bone_pose_rotation(neck).get_angle()
	var head_full := skeleton.get_bone_pose_rotation(head).get_angle()
	_restore_bones(skeleton, base)
	state["glance_turn"] = -1.0
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	var look_right := skeleton.get_bone_global_pose(chest).basis.z
	var neck_right := skeleton.get_bone_global_pose(neck).basis.z
	var chest_turn := look_left.angle_to(look_right)
	var neck_turn := neck_left.angle_to(neck_right)
	check(chest_turn > 0.25, "the glance still turns the chest")
	check(chest_turn < 0.5, "the chest takes only a small share of the glance chain")
	check(neck_turn > 0.8 and neck_turn > chest_turn * 2.0,
		"the neck chain continues the glance past the chest")
	check(neck_local < 0.55, "each chain joint keeps a small local angle")
	check(head_full > 0.08, "a full glance adds the head's chin lift")
	_restore_bones(skeleton, base)
	state["glance_turn"] = 0.65
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	var head_half := skeleton.get_bone_pose_rotation(head).get_angle()
	check(head_half > 0.1 and head_half < head_full,
		"an ordinary side glance keeps its own chin share")
	check(signf(look_left.x) != signf(look_right.x),
		"the two glance sides turn the torso opposite ways")
	# A neck already pitched by the standing curve is rebased before the glance, so the chin and
	# head yaw are not added on top of an already-clamped local rotation.
	_restore_bones(skeleton, base)
	for name: String in ["pony_neck1", "pony_neck2", "pony_head"]:
		var bone := skeleton.find_bone(name)
		var pitched := skeleton.get_bone_pose(bone)
		pitched.basis = Basis(Vector3.RIGHT, 0.45) * pitched.basis
		skeleton.set_bone_pose(bone, pitched)
	skeleton.force_update_all_bone_transforms()
	state["glance_turn"] = 1.0
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	check(skeleton.get_bone_pose_rotation(head).get_angle() < 0.6,
		"the glance rebases the standing neck before adding its chin and yaw")
	state["glance_turn"] = 0.0

	_restore_bones(skeleton, base)
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	var first := _bone_poses(skeleton)
	_restore_bones(skeleton, base)
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	check(_poses_equal(_bone_poses(skeleton), first),
		"a rewritten base gets the same live layer, not an accumulated one")

	var max_breath := 0.0
	for step: int in 12:
		state["breath_clock"] = float(step) * 0.4
		state["satisfaction"] = 0.0
		_restore_bones(skeleton, base)
		recipe.call("apply_overlay", rig, skeleton, 1.0, state)
		skeleton.force_update_all_bone_transforms()
		var calm := skeleton.get_bone_global_pose(chest).origin
		state["satisfaction"] = 1.0
		_restore_bones(skeleton, base)
		recipe.call("apply_overlay", rig, skeleton, 1.0, state)
		skeleton.force_update_all_bone_transforms()
		var warm := skeleton.get_bone_global_pose(chest).origin
		max_breath = maxf(max_breath, calm.distance_to(warm))
	check(max_breath > 0.0005, "satisfaction deepens the live breath")
	state["satisfaction"] = 0.0

	_restore_bones(skeleton, base)
	state["contact_kind"] = "mouth"
	recipe.call("apply_overlay", rig, skeleton, 1.0, state)
	skeleton.force_update_all_bone_transforms()
	check(_poses_equal(_bone_poses(skeleton), base),
		"the mouth contact holds the live layer still")

	root.remove_child(skeleton)
	root.remove_child(mare)
	skeleton.free()
	mare.free()


func _add_rest(sk: Skeleton3D, name: String, parent_name: String, at: Vector3) -> void:
	var bone := sk.add_bone(name)
	if not parent_name.is_empty():
		sk.set_bone_parent(bone, sk.find_bone(parent_name))
	sk.set_bone_rest(bone, Transform3D(Basis.IDENTITY, at))


func _bone_poses(sk: Skeleton3D) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in sk.get_bone_count():
		out.append(sk.get_bone_pose(i))
	return out


func _restore_bones(sk: Skeleton3D, poses: Array[Transform3D]) -> void:
	for i: int in mini(sk.get_bone_count(), poses.size()):
		sk.set_bone_pose(i, poses[i])


func _poses_equal(a: Array[Transform3D], b: Array[Transform3D]) -> bool:
	if a.size() != b.size():
		return false
	for i: int in a.size():
		if not a[i].is_equal_approx(b[i]):
			return false
	return true
