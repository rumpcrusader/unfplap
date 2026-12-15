extends "res://mods/unfplap/tests/support/suite.gd"
## The pose modifiers' sway and the standing live overlay: the body sway follows depth outside the
## oral segment, the prone sway slides and nods, the ride sway takes her share of the cowgirl
## stroke, and the standing recipe breathes, leans and holds still on the oral contact.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/runtime/test_sway.gd

const BODY_SWAY := preload("res://mods/unfplap/poses/body_sway.gd")
const PRONE_SWAY := preload("res://mods/unfplap/poses/prone_sway.gd")
const RIDE_SWAY := preload("res://mods/unfplap/poses/ride_sway.gd")
const FACESIT_SWAY := preload("res://mods/unfplap/poses/facesit_sway.gd")
const RECIPE := preload("res://mods/unfplap/poses/defs/standing.gd")
const RIG := preload("res://mods/unfplap/body/pose_rig.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const ACT_STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const ANON_NODE := preload("res://mods/unfplap/anatomy/anon/node.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG



## The depth the sway follows, set directly: the stroke tracker is the real part's business.
class FakeReadiness extends READINESS:
	var depth_value := 1.0

	func depth() -> float:
		return depth_value


## The live anatomy node as the ride reads it: a visible shaft and an opening without a shell
## behind it, plus the wanted offset the ride takes onto her pelvis.
class FakeAnon extends ANON_NODE:
	var wanted := Vector3(0.0, 0.0, 0.02)
	var root := Vector3.ZERO
	var tip := Vector3(0.0, 0.2, 0.0)

	func _init() -> void:
		pass

	func showing() -> bool:
		return true

	func shaft_length_m() -> float:
		return root.distance_to(tip)

	func root_now() -> Vector3:
		return root

	func tip_world() -> Vector3:
		return tip

	func hip_offset() -> Vector3:
		return wanted


## The anatomy stage as the ride needs it: one live Anon node and the live opening point.
class FakeStage extends ACT_STAGE:
	var body: ANON_NODE = null
	var opening_point := Vector3(0.0, 0.2, 0.0)

	func anon() -> ANON_NODE:
		return body

	func opening() -> Vector3:
		return opening_point


func run() -> void:
	_check_body_sway()
	_check_prone_sway()
	_check_ride_sway()
	_check_facesit_sway()
	_check_standing_life()
	finish()


## The standing sway holds at its base while the oral segment owns the act and returns afterwards.
func _check_body_sway() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	for bone_name: String in ["pony_hips", "pony_upperArm_L", "pony_upperArm_R",
			"pony_femur_L", "pony_femur_R"]:
		skeleton.add_bone(bone_name)
	var bindings := BINDINGS.new()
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
	var bindings := BINDINGS.new()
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


## The face-sit body sway: her pelvis carries the 5 mm lateral sway and sinks on the debug travel,
## the spine follows, and only a steady face-sit writes.
func _check_facesit_sway() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	root.add_child(mare)
	root.add_child(skeleton)
	_add_rest(skeleton, "pony_hips", "", Vector3.ZERO)
	_add_rest(skeleton, "pony_spine1", "pony_hips", Vector3(0.0, 0.2, 0.0))
	_add_rest(skeleton, "pony_spine2", "pony_spine1", Vector3(0.0, 0.18, 0.0))
	_add_rest(skeleton, "pony_spine3", "pony_spine2", Vector3(0.0, 0.16, 0.0))
	skeleton.reset_bone_poses()
	var readiness := FakeReadiness.new()
	readiness.depth_value = 1.0
	var bindings := BINDINGS.new()
	bindings.readiness = readiness
	var view: RefCounted = VIEW.new()
	view.id = CATALOG.BED_FACESIT
	view.family = "bed"
	view.active = true
	view.pose_state = VIEW.STEADY
	view.contact_kind = "face"
	view.bed_frame = Transform3D.IDENTITY
	bindings.pose_view = view
	var sway: SkeletonModifier3D = FACESIT_SWAY.new()
	sway.mare = mare
	sway.bind(bindings)
	skeleton.add_child(sway)
	var base := _bone_poses(skeleton)
	var sit_before := float(C.facesit_sit_mm)
	C._set_value("facesit_sit_mm", 30.0)
	for _i: int in 8:
		sway.call("_process_modification_with_delta", 0.05)
	var hips := skeleton.find_bone("pony_hips")
	var spine := skeleton.find_bone("pony_spine1")
	var hip_delta := skeleton.get_bone_global_pose(hips).origin - base[hips].origin
	check(hip_delta.x > 0.0015, "the face-sit sways her pelvis to the side")
	check(hip_delta.y < -0.02, "the face-sit sits her down on the thrust")
	check(skeleton.get_bone_global_pose(spine).origin.distance_to(base[spine].origin) > 0.0001,
		"the face-sit sway carries up her spine")
	var replayed := skeleton.get_bone_global_pose(hips).origin
	_restore_bones(skeleton, base)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_global_pose(hips).origin.is_equal_approx(replayed),
		"the render replay restores the face-sit sway")
	_restore_bones(skeleton, base)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_global_pose(hips).origin.is_equal_approx(replayed),
		"a repeated render replay does not accumulate the sway")
	view.id = CATALOG.MISSIONARY
	_restore_bones(skeleton, base)
	sway.call("_process_modification_with_delta", 0.05)
	check(_poses_equal(_bone_poses(skeleton), base),
		"a non-face-sit pose writes no face-sit sway")
	view.id = CATALOG.BED_FACESIT
	view.pose_state = VIEW.TRANSITIONING
	_restore_bones(skeleton, base)
	sway.call("_process_modification_with_delta", 0.05)
	check(_poses_equal(_bone_poses(skeleton), base),
		"a face-sit edge writes no sway")
	C._set_value("facesit_sit_mm", sit_before)
	skeleton.remove_child(sway)
	sway.free()
	root.remove_child(skeleton)
	skeleton.free()
	root.remove_child(mare)
	mare.free()



## The cowgirl ride: the standing alignment vector moves her pelvis and fades up the spine, the
## pitch and torso rise move the spine, the fore hooves hold Anon's chest, the rest of her body
## rides with the pelvis, and the render replay repeats the write without accumulating it. Outside
## a steady cowgirl act nothing writes.
func _check_ride_sway() -> void:
	var mare := Node3D.new()
	var skeleton := Skeleton3D.new()
	root.add_child(mare)
	root.add_child(skeleton)
	_add_rest(skeleton, "pony_hips", "", Vector3.ZERO)
	_add_rest(skeleton, "pony_spine1", "pony_hips", Vector3(0.0, 0.2, 0.0))
	_add_rest(skeleton, "pony_spine2", "pony_spine1", Vector3(0.0, 0.18, 0.0))
	_add_rest(skeleton, "pony_spine3", "pony_spine2", Vector3(0.0, 0.16, 0.0))
	for side: String in ["L", "R"]:
		var across := 0.12 if side == "L" else -0.12
		_add_rest(skeleton, "pony_shoulder_" + side, "pony_spine3", Vector3(across, 0.02, 0.0))
		_add_rest(skeleton, "pony_upperArm_" + side, "pony_shoulder_" + side,
			Vector3(0.02, -0.02, 0.0))
		_add_rest(skeleton, "pony_lowerArm_" + side, "pony_upperArm_" + side,
			Vector3(0.08, -0.08, 0.04))
		_add_rest(skeleton, "pony_wrist_" + side, "pony_lowerArm_" + side,
			Vector3(-0.04, 0.02, 0.03))
		_add_rest(skeleton, "pony_hand_" + side, "pony_wrist_" + side,
			Vector3(-0.02, 0.02, 0.01))
		_add_rest(skeleton, "pony_femur_" + side, "pony_hips", Vector3(across, -0.06, 0.02))
		_add_rest(skeleton, "pony_tibia_" + side, "pony_femur_" + side,
			Vector3(across * 0.5, -0.12, -0.06))
		_add_rest(skeleton, "pony_legLower_" + side, "pony_tibia_" + side,
			Vector3(0.0, -0.1, 0.08))
		_add_rest(skeleton, "pony_tarsal_" + side, "pony_legLower_" + side,
			Vector3(0.0, -0.08, 0.04))
		_add_rest(skeleton, "pony_hoof_" + side, "pony_tarsal_" + side,
			Vector3(0.0, -0.04, 0.03))
	skeleton.reset_bone_poses()
	var anon := FakeAnon.new()
	var stage := FakeStage.new()
	stage.body = anon
	var readiness := FakeReadiness.new()
	readiness.depth_value = 0.0
	var bindings := BINDINGS.new()
	bindings.readiness = readiness
	bindings.anatomy_stage = stage
	var view: RefCounted = VIEW.new()
	view.id = CATALOG.COWGIRL
	view.family = "bed"
	view.active = true
	view.pose_state = VIEW.STEADY
	view.modifiers = {"profile": "cowgirl"}
	bindings.pose_view = view
	var sway: SkeletonModifier3D = RIDE_SWAY.new()
	sway.mare = mare
	sway.bind(bindings)
	skeleton.add_child(sway)
	var base := _bone_poses(skeleton)
	# The shipped values are tuned for the act; the check pins its own so the assertions read the
	# seat and not the defaults. Every value is restored before the suite ends.
	var pitch_before := float(C.ride_pitch_deg)
	var smoothing_before := float(C.ride_smoothing_s)
	var rise_before := float(C.ride_torso_m)
	C._set_value("ride_pitch_deg", 0.0)
	C._set_value("ride_smoothing_s", 0.05)
	C._set_value("ride_torso_m", 0.0)

	var hips := skeleton.find_bone("pony_hips")
	var spine := skeleton.find_bone("pony_spine1")
	var upper := skeleton.find_bone("pony_upperArm_L")
	var hand := skeleton.find_bone("pony_hand_L")
	var femur := skeleton.find_bone("pony_femur_L")
	var tibia := skeleton.find_bone("pony_tibia_L")
	var hoof := skeleton.find_bone("pony_hoof_L")
	var base_hips := skeleton.get_bone_global_pose(hips).origin
	var base_spine := skeleton.get_bone_global_pose(spine).origin
	var base_spine_basis := skeleton.get_bone_global_pose(spine).basis
	var base_upper := skeleton.get_bone_global_pose(upper)
	var base_hand := skeleton.get_bone_global_pose(hand)
	var base_femur := skeleton.get_bone_global_pose(femur)
	var base_tibia := skeleton.get_bone_global_pose(tibia).origin
	var base_hoof := skeleton.get_bone_global_pose(hoof).origin
	# The fake wanted offset is the standing-alignment vector. Anon stays placed, so her pelvis
	# moves by its negation and meets him where the standing pose would have put his hips.
	for _i: int in 8:
		sway.call("_process_modification_with_delta", 0.05)
	var opening_wanted := anon.wanted
	check(skeleton.get_bone_global_pose(hips).origin.distance_to(base_hips) > 0.015
		and skeleton.get_bone_global_pose(spine).origin.distance_to(base_spine) > 0.0001,
		"the wanted offset moves her pelvis and spine to meet him")
	var opening_shift := skeleton.get_bone_global_pose(hips).origin - base_hips
	check(opening_shift.normalized().dot(-opening_wanted.normalized()) > 0.99,
		"her pelvis takes the opposite of the standing alignment vector")

	# The full wanted vector is the seat: a deep alignment sinks her the whole distance. Anon's
	# wanted offset points up to her opening, so her pelvis takes the matching downward vector.
	anon.wanted = Vector3(0.0, 0.2, 0.0)
	readiness.depth_value = 1.0
	_restore_bones(skeleton, base)
	for _i: int in 8:
		sway.call("_process_modification_with_delta", 0.05)
	check(skeleton.get_bone_global_pose(hips).origin.distance_to(base_hips) > 0.15,
		"the full wanted vector seats her by its own length")
	var hip_delta := skeleton.get_bone_global_pose(hips).origin - base_hips
	var seat_down := -anon.wanted.normalized()
	check(hip_delta.normalized().dot(seat_down) > 0.99,
		"the seat follows the standing alignment, not a separate shaft measure")
	check(skeleton.get_bone_global_pose(spine).origin.distance_to(base_spine) > 0.0001,
		"the seat carries a graded share up her spine")
	check(skeleton.get_bone_global_pose(hoof).origin.distance_to(base_hoof) < 0.002,
		"the hind hoof points stay planted while the pelvis sinks")
	check(skeleton.get_bone_global_pose(femur).origin.distance_to(base_femur.origin) > 0.0001
		and skeleton.get_bone_global_pose(tibia).origin.distance_to(base_tibia) > 0.0001,
		"the hind legs bend with the pelvis around the planted hooves")
	check(skeleton.get_bone_global_pose(hand).origin.distance_to(base_hand.origin) < 0.002,
		"the foreleg solve keeps the front hooves on Anon's chest")
	check(skeleton.get_bone_global_pose(upper).origin.distance_to(base_upper.origin) > 0.0001,
		"the front upper arm bends as the chest rides with the pelvis")

	# The pose evaluator rewrites the body bones after the modifier pass; the session replays the
	# ride from the render write, so the pelvis and spine writes survive to the rendered frame.
	var replayed_hips := skeleton.get_bone_global_pose(hips).origin
	var replayed_spine := skeleton.get_bone_global_pose(spine).origin
	_restore_bones(skeleton, base)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_global_pose(hips).origin.is_equal_approx(replayed_hips)
		and skeleton.get_bone_global_pose(spine).origin.is_equal_approx(replayed_spine)
		and skeleton.get_bone_global_pose(hand).origin.distance_to(base_hand.origin) < 0.002
		and skeleton.get_bone_global_pose(hoof).origin.distance_to(base_hoof) < 0.002,
		"the render replay restores the seat and both hoof plants after the pose write")
	_restore_bones(skeleton, base)
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_global_pose(hips).origin.is_equal_approx(replayed_hips)
		and skeleton.get_bone_global_pose(spine).origin.is_equal_approx(replayed_spine),
		"a repeated render replay does not accumulate the seat")

	readiness.depth_value = 1.0
	C._set_value("ride_pitch_deg", 5.0)
	C._set_value("ride_torso_m", 0.02)
	_restore_bones(skeleton, base)
	for _i: int in 40:
		sway.call("_process_modification_with_delta", 0.05)
	var pitched := skeleton.get_bone_global_pose(spine)
	check(pitched.origin.distance_to(base_spine) > 0.0001,
		"the torso rise lifts her spine at full depth")
	check(pitched.basis.get_rotation_quaternion().angle_to(
		base_spine_basis.get_rotation_quaternion()) > 0.01,
		"the pelvis pitch carries into her spine")
	check(skeleton.get_bone_global_pose(hips).origin.distance_to(base_hips) > 0.15,
		"the pitch and torso rise ride on the seated depth")
	check(skeleton.get_bone_global_pose(hand).origin.distance_to(base_hand.origin) < 0.002
		and skeleton.get_bone_global_pose(hoof).origin.distance_to(base_hoof) < 0.002,
		"both hoof solves survive the pitch and torso rise")

	# The front pin is a live debug choice: off releases the forehooves to the moving chest while
	# the hind hooves keep their authored plant.
	var pin_before: bool = C.cowgirl_pin_front_hooves
	C._set_value("cowgirl_pin_front_hooves", false)
	_restore_bones(skeleton, base)
	for _i: int in 40:
		sway.call("_process_modification_with_delta", 0.05)
	check(skeleton.get_bone_global_pose(hand).origin.distance_to(base_hand.origin) > 0.002,
		"front pin off lets the forehooves follow the chest")
	check(skeleton.get_bone_global_pose(hoof).origin.distance_to(base_hoof) < 0.002,
		"the hind hooves stay planted with the front pin off")
	C._set_value("cowgirl_pin_front_hooves", pin_before)

	# A live kiss leans the spine in the pose pass; the ride builds on that leaned base instead of
	# resetting it, and a zero kiss lets the normal reset return.
	_restore_bones(skeleton, base)
	view.kiss_amount = 0.0
	sway.call("apply_render", skeleton)
	var plain_basis := skeleton.get_bone_global_pose(spine).basis
	var kiss_lean := Basis(Vector3.RIGHT, 0.2)
	_restore_bones(skeleton, base)
	var leaned_pose := skeleton.get_bone_global_pose(spine)
	leaned_pose.basis = kiss_lean * leaned_pose.basis
	skeleton.set_bone_global_pose(spine, leaned_pose)
	view.kiss_amount = 1.0
	sway.call("apply_render", skeleton)
	var kept_basis := skeleton.get_bone_global_pose(spine).basis
	check(kept_basis.get_rotation_quaternion().angle_to(
		plain_basis.get_rotation_quaternion()) > 0.01,
		"the ride keeps the kiss-leaned spine")
	_restore_bones(skeleton, base)
	var reset_pose := skeleton.get_bone_global_pose(spine)
	reset_pose.basis = kiss_lean * reset_pose.basis
	skeleton.set_bone_global_pose(spine, reset_pose)
	view.kiss_amount = 0.0
	sway.call("apply_render", skeleton)
	check(skeleton.get_bone_global_pose(spine).basis.get_rotation_quaternion().angle_to(
		plain_basis.get_rotation_quaternion()) < 0.001,
		"a zero kiss lets the ride reset the spine")
	view.kiss_amount = 0.0

	view.id = "missionary"
	_restore_bones(skeleton, base)
	sway.call("_process_modification_with_delta", 0.05)
	check(_poses_equal(_bone_poses(skeleton), base),
		"a non-cowgirl pose writes nothing")
	view.id = CATALOG.COWGIRL
	view.pose_state = VIEW.TRANSITIONING
	_restore_bones(skeleton, base)
	sway.call("_process_modification_with_delta", 0.05)
	check(_poses_equal(_bone_poses(skeleton), base),
		"an entrance or edge writes nothing")
	view.pose_state = VIEW.STEADY
	view.active = false
	_restore_bones(skeleton, base)
	sway.call("_process_modification_with_delta", 0.05)
	check(_poses_equal(_bone_poses(skeleton), base),
		"an inactive pose writes nothing")

	C._set_value("ride_pitch_deg", pitch_before)
	C._set_value("ride_smoothing_s", smoothing_before)
	C._set_value("ride_torso_m", rise_before)
	anon.free()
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
