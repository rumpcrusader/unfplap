extends RefCounted
## Standing Anon body: the hip thrust wrapper, the pelvis-sway follow and palm scale. The runtime
## owns readiness and scoring; this controller only poses the player rig.

const PT := preload("res://mods/unfplap/act/pose/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CameraPart := preload("res://mods/unfplap/act/camera/camera.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANON_THRUST := preload("res://mods/unfplap/act/pose/anon_thrust.gd")
const HIP_THRUST := preload("res://mods/unfplap/act/pose/anon_hip_thrust.gd")
const PALM_SCALE := preload("res://mods/unfplap/act/pose/hands_scale.gd")
const CHEST_BACK := preload("res://mods/unfplap/act/pose/chest_back.gd")
const MOTION := preload("res://mods/unfplap/act/motion.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const THRUST_MAX_M := 0.045
## The pose's forward travel for his hips. No part writes one, so it is the nominal stroke.
const THRUST_TRAVEL := 0.5

## The Act's typed handles and the fixed step, filled once. The wrapper calls this part from the
## player's own driver, outside the pose tick, so the step it reads is the record's. The record is
## held weakly, so the part never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> PT.PoseBindings:
	return _bindings_ref.get_ref() as PT.PoseBindings if _bindings_ref != null else null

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

## The view family check: `standing` covers the public pose and its internal variants.
func _standing_family() -> bool:
	var view: POSE_VIEW = _bindings().pose_view if _bindings() != null else null
	return view != null and str(view.family) == "standing"


func _hip_phase_tick(delta: float) -> void:
	var view := _bindings().pose_view if _bindings() != null else null
	if not _standing_family() or not (view.active or view.afterglow):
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
	var bindings := _bindings()
	# integration: the optional alignment pins the hip target but keeps this old hip-bone
	# backset, so large depths cannot drive his crotch into her.
	if bindings == null or not _standing_family() or not is_instance_valid(_hip_thrust):
		return
	if not facing.is_finite() or facing.z.length_squared() < 0.0001:
		return
	var scale := 1.0
	if bindings.body != null and bindings.body.live():
		scale = clampf(bindings.body.scale(), 0.5, 2.5)
	var travel := THRUST_TRAVEL
	var forward := -facing.z.normalized()
	# With the anatomy part showing, the part asks for the pelvis to move to her entrance. A
	# downward ask rides the act's stance instead, so the game's own IK lowers his whole body and
	# the camera; the bone carries only what the stance did not take.
	var anon := bindings.anatomy_stage.anon() if bindings.anatomy_stage != null else null
	if anon != null and anon.showing():
		var wanted: Vector3 = anon.hip_offset()
		if wanted.is_finite():
			var delta := 0.0
			if bindings.placement != null:
				delta = bindings.placement.trim_stand_eye(wanted.y, bindings.physics_delta)
			_hip_thrust.offset_world = wanted - Vector3.UP * delta
			anon.note_hip_offset(_hip_thrust.offset_world)
			return
	if bindings.placement != null:
		bindings.placement.relax_stand_eye(bindings.physics_delta)
	_hip_thrust.offset_world = forward * hip_offset(_hip_phase, scale, travel)


## Phase-2 Anon body lean: the view goes forward, sideways or down, so his torso folds over her.
## A live lean pins both foot targets; otherwise the stepping feet keep moving.
func apply_anon_lean(hip: Node3D, facing: Basis) -> void:
	var bindings := _bindings()
	if bindings == null or bindings.camera == null or not _standing_family() \
			or not bool(bindings.camera.free_camera_active) or not is_instance_valid(hip):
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
		var camera: CameraPart = bindings.camera
		var lean_scale: float = float(camera.standing_lean_scale)
		var forward_shift: float = MOTION.lean_distance(maxf(float(camera.shot_lean), 0.0), lean_scale) \
			+ float(camera.lean_distance_m) + float(camera.torso_forward)
		hip.global_position -= forward * forward_shift
		var side_shift: float = MOTION.kiss_lateral_offset(float(camera.lean_view_side),
			_kiss_side(), _kiss_amount(), lean_scale, _kiss_side_m())
		hip.global_position -= side * side_shift
		# The kiss and torso angle drop the camera/head; keep the pelvis planted through the hinge.
		hip.global_position.y += float(camera.lean_drop_m) + float(camera.torso_drop)
		hip.global_position += _sway_offset()
		# Keep the game's stepping feet and only pin the lower body while leaning.
		if forward_shift > 0.001 or absf(side_shift) > 0.001 or _kiss_amount() > 0.001:
			if not _lower_captured and left is Node3D and right is Node3D:
				_lower_left = (left as Node3D).global_transform
				_lower_right = (right as Node3D).global_transform
				_lower_captured = true
			if _lower_captured:
				if left is Node3D:
					(left as Node3D).global_transform = _lower_left
				if right is Node3D:
					(right as Node3D).global_transform = _lower_right
		elif _lower_captured:
			_lower_captured = false


## The kiss's lateral distance at Anon's height.
func _kiss_side_m() -> float:
	return C.lean_side * float(_bindings().camera.anon_height_scale)


func _sway_offset() -> Vector3:
	var raw := _bindings().pose.sway_offset() if _bindings().pose != null else Vector3.ZERO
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


func _install_anon_thrust(player: PlayerBody) -> void:
	var avatar := player.avatar()
	var original := player.pose_driver()
	if not is_instance_valid(avatar) or not is_instance_valid(original):
		return
	var driver := ANON_THRUST.new()
	driver.name = "UnfplapAnonThrust"
	driver.original = original
	# The wrapper answers the act's hip and lean itself: its session is this part, which reads the
	# pose bindings and owns the hip target.
	driver.session = self
	driver.player = player
	avatar.add_child(driver)
	player.set_pose_driver(driver)
	_anon_thrust_driver = driver
	var skeleton := player.avatar_skeleton()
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
	_install_palm_scale()


func _install_palm_scale() -> void:
	_remove_palm_scale()
	var factor: float = float(_bindings().camera.palm_scale_factor) if _bindings().camera != null else 1.0
	if is_equal_approx(factor, 1.0):
		return
	var skeleton := _bindings().player.avatar_skeleton() if _bindings().player != null else null
	if not is_instance_valid(skeleton):
		return
	_palm_scale = PALM_SCALE.new()
	_palm_scale.name = "UnfplapPalmScale"
	_palm_scale.skeleton = skeleton
	_palm_scale.factor = factor
	_palm_scale.process_priority = 10
	skeleton.add_child(_palm_scale)


func _refresh_palm_scale() -> void:
	if _bindings() == null or not _standing_family():
		return
	var factor: float = float(_bindings().camera.palm_scale_factor) if _bindings().camera != null else 1.0
	if is_equal_approx(factor, 1.0):
		_remove_palm_scale()
		return
	if is_instance_valid(_palm_scale):
		if not is_equal_approx(_palm_scale.factor, factor):
			_palm_scale.factor = factor
		return
	if _bindings().player != null:
		_install_palm_scale()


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
			and player.pose_driver() == _anon_thrust_driver:
		player.set_pose_driver(_anon_thrust_driver.original)
	if is_instance_valid(_anon_thrust_driver):
		_anon_thrust_driver.session = null
		_anon_thrust_driver.queue_free()
	_anon_thrust_driver = null


## Called after anon_body has set the hip target, through the desktop pose-driver wrapper.
## The hip follows the lightly smoothed mouse depth, so its position is the mouse travel.
func _desktop_pose_driver(player: PlayerBody) -> Node:
	if is_instance_valid(_anon_thrust_driver):
		return _anon_thrust_driver
	return player.pose_driver() if player != null else null


## The body session's kiss reads; zero and inactive outside an act.
func _kiss_amount() -> float:
	var session := _bindings().body_session if _bindings() != null else null
	return session.kiss_amount() if session != null else 0.0


func _kiss_side() -> float:
	var session := _bindings().body_session if _bindings() != null else null
	return session.kiss_side() if session != null else 0.0


## The act's live depth, or zero while no readiness part is bound.
func _depth() -> float:
	return _bindings().readiness.depth() if _bindings() != null and _bindings().readiness != null else 0.0


func _init(bindings: PT.PoseBindings = null) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null


func reset_phase() -> void:
	_hip_phase = 0.0
	_lower_captured = false
	if _bindings() != null and _bindings().placement != null:
		_bindings().placement.reset_stand_eye()


func tick_phase(delta: float) -> void:
	if _bindings() != null:
		_hip_phase_tick(delta)


func install() -> void:
	if _bindings() == null or not WORLD.ready():
		return
	_remove_anon_thrust(_bindings().player)
	if not _standing_family():
		return
	var player := _bindings().player
	if player == null or player.is_pony():
		return
	_install_anon_thrust(player)


func remove() -> void:
	_remove_anon_thrust(_bindings().player if _bindings() != null else null)
	if _bindings() != null and _bindings().placement != null:
		_bindings().placement.reset_stand_eye()


func driver() -> Node:
	return _desktop_pose_driver(_bindings().player) if _bindings() != null else null


func refresh_palm() -> void:
	if _bindings() != null:
		_refresh_palm_scale()
