extends RefCounted
## Standing Anon body: the hip thrust wrapper, the pelvis-sway follow and palm scale. The runtime
## owns readiness and scoring; this controller only poses the player rig.

const T := preload("res://mods/unfplap/act/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANON_THRUST := preload("res://mods/unfplap/act/pose/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/act/pose/anon_hip_thrust.gd")
const PALM_SCALE := preload("res://mods/unfplap/shared/hands_scale.gd")
const CHEST_BACK := preload("res://mods/unfplap/act/pose/chest_back.gd")
const MOTION := preload("res://mods/unfplap/shared/act_motion.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/pose/standing_anon")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const THRUST_MAX_M := 0.045
## The pose's forward travel for his hips. No part writes one, so it is the nominal stroke.
const THRUST_TRAVEL := 0.5

var _ctx_ref: WeakRef = null


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null
var pony: Variant
var _hip_phase := 0.0
var _anon_thrust_driver: ANON_THRUST
var _anon_thrust_original: Node
var _anon_thrust_avatar: Node3D
var _hip_thrust: HIP_THRUST
var _palm_scale: PALM_SCALE
var _chest_back: CHEST_BACK
var _lower_left := Transform3D.IDENTITY
var _lower_right := Transform3D.IDENTITY
var _lower_captured := false
## The AnonBody that owns the foot targets. The hip target sits under the skeleton, so the walk up
## must skip it and find the body node.
var _lower_body: Node

## The view family check: `standing` covers the public pose and the internal standing_test.
func _standing_family() -> bool:
	var view: Variant = _ctx().pose_view if _ctx() != null else null
	return view != null and str(view.family) == "standing"


func _hip_phase_tick(delta: float) -> void:
	var view: Variant = _ctx().pose_view if _ctx() != null else null
	if not _standing_family() or view == null or not (view.active or view.afterglow):
		_hip_phase = 0.0
		return
	_hip_phase = MOTION.hip_phase_step(_hip_phase, _depth(), delta)


## Signed forward offset from the base HipsTarget. Positive is toward the fixed rump limit;
## negative is the initial backset behind the base. `travel` is the backset multiplier.
static func hip_offset(phase: float, scale: float, travel: float) -> float:
	var forward_reach := THRUST_MAX_M * clampf(scale, 0.5, 2.5)
	var backset := forward_reach * maxf(0.0, travel)
	return forward_reach - backset * (1.0 - clampf(phase, 0.0, 1.0))


func apply_anon_thrust(_hip: Node3D, facing: Basis) -> void:
	# integration: the optional alignment pins the hip target but keeps this old hip-bone
	# backset, so large depths cannot drive his crotch into her.
	if not _standing_family() or not is_instance_valid(_hip_thrust):
		return
	if not facing.is_finite() or facing.z.length_squared() < 0.0001:
		return
	var scale := 1.0
	if _ctx() != null and _ctx().mare != null and _ctx().mare.live():
		scale = clampf(_ctx().mare.scale(), 0.5, 2.5)
	var travel := THRUST_TRAVEL
	var forward := -facing.z.normalized()
	var ctx := _ctx()
	# With the anatomy part showing, the part asks for the pelvis to move to her entrance. A
	# downward ask rides the act's stance instead, so the game's own IK lowers his whole body and
	# the camera; the bone carries only what the stance did not take.
	var anon: Variant = ctx.anatomy_stage.anon() if ctx != null and ctx.anatomy_stage != null else null
	if anon != null and anon.showing():
		var wanted: Vector3 = anon.hip_offset()
		if wanted.is_finite():
			var delta := 0.0
			if ctx.placement != null:
				delta = ctx.placement.trim_stand_eye(wanted.y, float(ctx.physics_delta))
			_hip_thrust.offset_world = wanted - Vector3.UP * delta
			anon.note_hip_offset(_hip_thrust.offset_world)
			return
	if ctx != null and ctx.placement != null:
		ctx.placement.relax_stand_eye(float(ctx.physics_delta))
	_hip_thrust.offset_world = forward * hip_offset(_hip_phase, scale, travel)


## Phase-2 Anon body lean: the view goes forward, sideways or down, so his torso folds over her.
## A live lean pins both foot targets; otherwise the stepping feet keep moving.
func apply_anon_lean(hip: Node3D, facing: Basis) -> void:
	if not _standing_family() or not bool(_ctx().camera.free_camera_active) or not is_instance_valid(hip):
		return
	var forward := -facing.z.normalized()
	var side := facing.x.normalized()
	var body := _lower_body_of(hip)
	# A rig without the body's foot targets (tests, odd overrides) still gets the unplanted lean.
	if body == null:
		body = hip.get_parent()
	if body != null:
		var left: Variant = body.get("_left_foot")
		var right: Variant = body.get("_right_foot")
		var lean_scale: float = float(_ctx().camera.standing_lean_scale)
		var forward_shift: float = MOTION.lean_distance(maxf(float(_ctx().camera.shot_lean), 0.0), lean_scale) \
			+ float(_ctx().camera.lean_distance_m) + float(_ctx().camera.torso_forward)
		hip.global_position -= forward * forward_shift
		var side_shift: float = MOTION.kiss_lateral_offset(float(_ctx().camera.lean_view_side),
			_kiss_side(), _kiss_amount(), lean_scale, _kiss_side_m())
		hip.global_position -= side * side_shift
		# The kiss and torso angle drop the camera/head; keep the pelvis planted through the hinge.
		hip.global_position.y += float(_ctx().camera.lean_drop_m) + float(_ctx().camera.torso_drop)
		hip.global_position += _sway_offset()
		# Keep the game's stepping feet and only pin the lower body while leaning.
		if forward_shift > 0.001 or absf(side_shift) > 0.001 or _kiss_amount() > 0.001:
			if not _lower_captured and left is Node3D and right is Node3D:
				_lower_left = (left as Node3D).global_transform
				_lower_right = (right as Node3D).global_transform
				_lower_captured = true
				L.debug("standing lower body pinned")
			if _lower_captured:
				if left is Node3D:
					(left as Node3D).global_transform = _lower_left
				if right is Node3D:
					(right as Node3D).global_transform = _lower_right
		elif _lower_captured:
			_lower_captured = false
			L.debug("standing lower body released")


## The kiss's lateral distance at Anon's height.
func _kiss_side_m() -> float:
	return C.lean_side * float(_ctx().camera.anon_height_scale)


func _sway_offset() -> Vector3:
	if _ctx() == null:
		return Vector3.ZERO
	var raw := _ctx().pose.sway_offset() if _ctx().pose != null else Vector3.ZERO
	return raw if raw.is_finite() else Vector3.ZERO


## The AnonBody above the hip target that owns both foot targets. The hip target is parented to
## the skeleton, so walk up to the body node and cache it for the act.
func _lower_body_of(hip: Node3D) -> Node:
	if is_instance_valid(_lower_body) and _lower_body.get("_left_foot") != null:
		return _lower_body
	var node: Node = hip.get_parent()
	for _step: int in 8:
		if not is_instance_valid(node):
			break
		if node.get("_left_foot") != null and node.get("_right_foot") != null:
			_lower_body = node
			return node
		node = node.get_parent()
	return null


func _install_anon_thrust() -> void:
	_remove_anon_thrust()
	var player := _ctx().player if _ctx() != null else null
	if not _standing_family() or bool(_ctx().metrics.player_pony) or not WORLD.ready() \
			or player == null or not is_instance_valid(player.rig()):
		return
	var rig := player.rig()
	var avatar := rig.find_child("AnonBody", true, false) as Node3D
	if not is_instance_valid(avatar):
		return
	var original := player.anon().pose_driver()
	if not is_instance_valid(original):
		return
	var driver := ANON_THRUST.new()
	driver.name = "UnfplapAnonThrust"
	driver.original = original
	# The wrapper answers the act's hip and lean itself: its session is this part, which reads the
	# live context and owns the hip target.
	driver.session = self
	driver.player = player
	rig.add_child(driver)
	player.anon().set_pose_driver(driver)
	_anon_thrust_driver = driver
	_anon_thrust_original = original
	_anon_thrust_avatar = avatar
	var skeleton := avatar.find_child("Skeleton3D", true, false) as Skeleton3D
	if is_instance_valid(skeleton):
		_hip_thrust = HIP_THRUST.new()
		_hip_thrust.name = "UnfplapHipThrust"
		_hip_thrust.process_priority = 20
		skeleton.add_child(_hip_thrust)
		_chest_back = CHEST_BACK.new()
		_chest_back.name = "UnfplapChestBack"
		_chest_back.player = rig
		_chest_back.process_priority = 30
		skeleton.add_child(_chest_back)
	_install_palm_scale(avatar)


func _install_palm_scale(avatar: Node3D) -> void:
	_remove_palm_scale()
	if not is_instance_valid(avatar):
		return
	var factor: float = float(_ctx().camera.palm_scale_factor)
	if is_equal_approx(factor, 1.0):
		return
	var skeleton := avatar.find_child("Skeleton3D", true, false) as Skeleton3D
	if not is_instance_valid(skeleton):
		L.debug("standing palm scale skipped: no skeleton")
		return
	_palm_scale = PALM_SCALE.new()
	_palm_scale.name = "UnfplapPalmScale"
	_palm_scale.skeleton = skeleton
	_palm_scale.factor = factor
	_palm_scale.process_priority = 10
	skeleton.add_child(_palm_scale)
	L.debug("standing palm scale=%.2f size=%s", [factor, _ctx().camera.size_name])


func _refresh_palm_scale() -> void:
	if not _standing_family() or not is_instance_valid(_anon_thrust_avatar):
		return
	var factor: float = float(_ctx().camera.palm_scale_factor)
	if is_equal_approx(factor, 1.0):
		_remove_palm_scale()
		return
	if is_instance_valid(_palm_scale):
		if not is_equal_approx(_palm_scale.factor, factor):
			_palm_scale.factor = factor
		return
	_install_palm_scale(_anon_thrust_avatar)


func _remove_palm_scale() -> void:
	if is_instance_valid(_palm_scale):
		_palm_scale.active = false
		_palm_scale.restore()
		_palm_scale.queue_free()
	_palm_scale = null


func _remove_anon_thrust() -> void:
	_remove_palm_scale()
	_lower_captured = false
	_lower_body = null
	if is_instance_valid(_hip_thrust):
		_hip_thrust.queue_free()
	_hip_thrust = null
	if is_instance_valid(_chest_back):
		_chest_back.queue_free()
	_chest_back = null
	if is_instance_valid(_anon_thrust_avatar) and is_instance_valid(_anon_thrust_original) \
			and _ctx() != null and _ctx().player != null \
			and _ctx().player.anon().pose_driver() == _anon_thrust_driver:
		_ctx().player.anon().set_pose_driver(_anon_thrust_original)
	if is_instance_valid(_anon_thrust_driver):
		_anon_thrust_driver.session = null
		_anon_thrust_driver.queue_free()
	_anon_thrust_driver = null
	_anon_thrust_original = null
	_anon_thrust_avatar = null


## Called after anon_body has set the hip target, through the desktop pose-driver wrapper.
## The hip follows the lightly smoothed mouse depth, so its position is the mouse travel.

func _desktop_pose_driver() -> Node:
	if is_instance_valid(_anon_thrust_driver):
		return _anon_thrust_driver
	var player := _ctx().player if _ctx() != null else null
	if not WORLD.ready() or player == null or not is_instance_valid(player.rig()):
		return null
	var avatar: Node = player.rig().find_child("AnonBody", true, false)
	if not is_instance_valid(avatar):
		return null
	return player.anon().pose_driver()


## Read the live scene handles from the typed act view. The runtime rewrites the view before
## it hands the controller out, so this is a copy, not a read of the runtime node.
func _sync() -> void:
	if _ctx() == null:
		pony = null
		return
	pony = _ctx().mare.node() if _ctx().mare != null else null


## The body session's kiss reads; zero and inactive outside an act.
func _kiss_amount() -> float:
	var session: RefCounted = _ctx().body_session if _ctx() != null else null
	return session.kiss_amount() if session != null else 0.0


func _kiss_side() -> float:
	var session: RefCounted = _ctx().body_session if _ctx() != null else null
	return session.kiss_side() if session != null else 0.0


## The act's live depth, or zero while no readiness part is bound.
func _depth() -> float:
	return _ctx().readiness.depth() if _ctx() != null and _ctx().readiness != null else 0.0


func _init(ctx: T.Context = null) -> void:
	_ctx_ref = weakref(ctx)


func reset_phase() -> void:
	_hip_phase = 0.0
	_lower_captured = false
	if _ctx() != null and _ctx().placement != null:
		_ctx().placement.reset_stand_eye()


func tick_phase(delta: float) -> void:
	_sync()
	_hip_phase_tick(delta)


func install() -> void:
	_sync()
	_install_anon_thrust()


func remove() -> void:
	_remove_anon_thrust()
	if _ctx() != null and _ctx().placement != null:
		_ctx().placement.reset_stand_eye()


func driver() -> Node:
	_sync()
	return _desktop_pose_driver()


func refresh_palm() -> void:
	_sync()
	_refresh_palm_scale()


