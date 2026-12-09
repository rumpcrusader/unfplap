extends RefCounted
## Standing Anon body: the hip thrust wrapper, the pelvis-sway follow and palm scale. The runtime
## owns readiness and scoring; this controller only poses the player rig.

const T := preload("res://mods/unfplap/act/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANON_THRUST := preload("res://mods/unfplap/act/pose/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/act/pose/anon_hip_thrust.gd")
const PALM_SCALE := preload("res://mods/unfplap/act/pose/hands_scale.gd")
const CHEST_BACK := preload("res://mods/unfplap/act/pose/chest_back.gd")
const MOTION := preload("res://mods/unfplap/act/motion.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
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
var _hip_phase := 0.0
var _anon_thrust_driver: ANON_THRUST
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
func _standing_family(ctx: T.Context) -> bool:
	var view: Variant = ctx.pose_view
	return view != null and str(view.family) == "standing"


func _hip_phase_tick(ctx: T.Context, delta: float) -> void:
	if not _standing_family(ctx) \
			or not (ctx.pose_view.active or ctx.pose_view.afterglow):
		_hip_phase = 0.0
		return
	_hip_phase = MOTION.hip_phase_step(_hip_phase, _depth(ctx), delta)


## Signed forward offset from the base HipsTarget. Positive is toward the fixed rump limit;
## negative is the initial backset behind the base. `travel` is the backset multiplier.
static func hip_offset(phase: float, scale: float, travel: float) -> float:
	var forward_reach := THRUST_MAX_M * clampf(scale, 0.5, 2.5)
	var backset := forward_reach * maxf(0.0, travel)
	return forward_reach - backset * (1.0 - clampf(phase, 0.0, 1.0))


func apply_anon_thrust(_hip: Node3D, facing: Basis) -> void:
	var ctx := _ctx()
	# integration: the optional alignment pins the hip target but keeps this old hip-bone
	# backset, so large depths cannot drive his crotch into her.
	if ctx == null or not _standing_family(ctx) or not is_instance_valid(_hip_thrust):
		return
	if not facing.is_finite() or facing.z.length_squared() < 0.0001:
		return
	var scale := 1.0
	if ctx.mare != null and ctx.mare.live():
		scale = clampf(ctx.mare.scale(), 0.5, 2.5)
	var travel := THRUST_TRAVEL
	var forward := -facing.z.normalized()
	# With the anatomy part showing, the part asks for the pelvis to move to her entrance. A
	# downward ask rides the act's stance instead, so the game's own IK lowers his whole body and
	# the camera; the bone carries only what the stance did not take.
	var anon: Variant = ctx.anatomy_stage.anon() if ctx.anatomy_stage != null else null
	if anon != null and anon.showing():
		var wanted: Vector3 = anon.hip_offset()
		if wanted.is_finite():
			var delta := 0.0
			if ctx.placement != null:
				delta = ctx.placement.trim_stand_eye(wanted.y, float(ctx.physics_delta))
			_hip_thrust.offset_world = wanted - Vector3.UP * delta
			anon.note_hip_offset(_hip_thrust.offset_world)
			return
	if ctx.placement != null:
		ctx.placement.relax_stand_eye(float(ctx.physics_delta))
	_hip_thrust.offset_world = forward * hip_offset(_hip_phase, scale, travel)


## Phase-2 Anon body lean: the view goes forward, sideways or down, so his torso folds over her.
## A live lean pins both foot targets; otherwise the stepping feet keep moving.
func apply_anon_lean(hip: Node3D, facing: Basis) -> void:
	var ctx := _ctx()
	if ctx == null or not _standing_family(ctx) or not bool(ctx.camera.free_camera_active) \
			or not is_instance_valid(hip):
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
		var lean_scale: float = float(ctx.camera.standing_lean_scale)
		var forward_shift: float = MOTION.lean_distance(maxf(float(ctx.camera.shot_lean), 0.0), lean_scale) \
			+ float(ctx.camera.lean_distance_m) + float(ctx.camera.torso_forward)
		hip.global_position -= forward * forward_shift
		var side_shift: float = MOTION.kiss_lateral_offset(float(ctx.camera.lean_view_side),
			_kiss_side(ctx), _kiss_amount(ctx), lean_scale, _kiss_side_m(ctx))
		hip.global_position -= side * side_shift
		# The kiss and torso angle drop the camera/head; keep the pelvis planted through the hinge.
		hip.global_position.y += float(ctx.camera.lean_drop_m) + float(ctx.camera.torso_drop)
		hip.global_position += _sway_offset(ctx)
		# Keep the game's stepping feet and only pin the lower body while leaning.
		if forward_shift > 0.001 or absf(side_shift) > 0.001 or _kiss_amount(ctx) > 0.001:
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
func _kiss_side_m(ctx: T.Context) -> float:
	return C.lean_side * float(ctx.camera.anon_height_scale)


func _sway_offset(ctx: T.Context) -> Vector3:
	var raw := ctx.pose.sway_offset() if ctx.pose != null else Vector3.ZERO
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


func _install_anon_thrust(ctx: T.Context, player: PlayerBody) -> void:
	var avatar := player.anon().body()
	var original := player.anon().pose_driver()
	if not is_instance_valid(avatar) or not is_instance_valid(original):
		return
	var driver := ANON_THRUST.new()
	driver.name = "UnfplapAnonThrust"
	driver.original = original
	# The wrapper answers the act's hip and lean itself: its session is this part, which reads the
	# live context and owns the hip target.
	driver.session = self
	driver.player = player
	avatar.add_child(driver)
	player.anon().set_pose_driver(driver)
	_anon_thrust_driver = driver
	var skeleton := avatar.find_child("Skeleton3D", true, false) as Skeleton3D
	if is_instance_valid(skeleton):
		_hip_thrust = HIP_THRUST.new()
		_hip_thrust.name = "UnfplapHipThrust"
		_hip_thrust.process_priority = 20
		skeleton.add_child(_hip_thrust)
		_chest_back = CHEST_BACK.new()
		_chest_back.name = "UnfplapChestBack"
		_chest_back.player = player
		_chest_back.process_priority = 30
		skeleton.add_child(_chest_back)
	_install_palm_scale(ctx, avatar)


func _install_palm_scale(ctx: T.Context, avatar: Node3D) -> void:
	_remove_palm_scale()
	if not is_instance_valid(avatar):
		return
	var factor: float = float(ctx.camera.palm_scale_factor)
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
	L.debug("standing palm scale=%.2f size=%s", [factor, ctx.camera.size_name])


func _refresh_palm_scale(ctx: T.Context) -> void:
	if not _standing_family(ctx):
		return
	var factor: float = float(ctx.camera.palm_scale_factor)
	if is_equal_approx(factor, 1.0):
		_remove_palm_scale()
		return
	if is_instance_valid(_palm_scale):
		if not is_equal_approx(_palm_scale.factor, factor):
			_palm_scale.factor = factor
		return
	var player := ctx.player
	if player != null:
		_install_palm_scale(ctx, player.anon().body())


func _remove_palm_scale() -> void:
	if is_instance_valid(_palm_scale):
		_palm_scale.active = false
		_palm_scale.restore()
		_palm_scale.queue_free()
	_palm_scale = null


func _remove_anon_thrust(player: PlayerBody) -> void:
	_remove_palm_scale()
	_lower_captured = false
	_lower_body = null
	if is_instance_valid(_hip_thrust):
		_hip_thrust.queue_free()
	_hip_thrust = null
	if is_instance_valid(_chest_back):
		_chest_back.queue_free()
	_chest_back = null
	if player != null and is_instance_valid(_anon_thrust_driver) \
			and player.anon().pose_driver() == _anon_thrust_driver:
		player.anon().set_pose_driver(_anon_thrust_driver.original)
	if is_instance_valid(_anon_thrust_driver):
		_anon_thrust_driver.session = null
		_anon_thrust_driver.queue_free()
	_anon_thrust_driver = null


## Called after anon_body has set the hip target, through the desktop pose-driver wrapper.
## The hip follows the lightly smoothed mouse depth, so its position is the mouse travel.
func _desktop_pose_driver(player: PlayerBody) -> Node:
	if is_instance_valid(_anon_thrust_driver):
		return _anon_thrust_driver
	return player.anon().pose_driver() if player != null else null


## The body session's kiss reads; zero and inactive outside an act.
func _kiss_amount(ctx: T.Context) -> float:
	var session: RefCounted = ctx.body_session
	return session.kiss_amount() if session != null else 0.0


func _kiss_side(ctx: T.Context) -> float:
	var session: RefCounted = ctx.body_session
	return session.kiss_side() if session != null else 0.0


## The act's live depth, or zero while no readiness part is bound.
func _depth(ctx: T.Context) -> float:
	return ctx.readiness.depth() if ctx.readiness != null else 0.0


func _init(ctx: T.Context = null) -> void:
	_ctx_ref = weakref(ctx)


func reset_phase() -> void:
	_hip_phase = 0.0
	_lower_captured = false
	var ctx := _ctx()
	if ctx != null and ctx.placement != null:
		ctx.placement.reset_stand_eye()


func tick_phase(delta: float) -> void:
	var ctx := _ctx()
	if ctx != null:
		_hip_phase_tick(ctx, delta)


func install() -> void:
	var ctx := _ctx()
	if ctx == null or not WORLD.ready():
		return
	_remove_anon_thrust(ctx.player)
	if not _standing_family(ctx):
		return
	var player := ctx.player
	if player == null or bool(ctx.metrics.player_pony):
		return
	_install_anon_thrust(ctx, player)


func remove() -> void:
	var ctx := _ctx()
	_remove_anon_thrust(ctx.player if ctx != null else null)
	if ctx != null and ctx.placement != null:
		ctx.placement.reset_stand_eye()


func driver() -> Node:
	var ctx := _ctx()
	return _desktop_pose_driver(ctx.player) if ctx != null else null


func refresh_palm() -> void:
	var ctx := _ctx()
	if ctx != null:
		_refresh_palm_scale(ctx)
