extends "body.gd"
## A stable player handle: the game's player rig, the visible body it presents and the typed player
## view. BodyForm and World are inherited from the presentation handle; the rig-targeted writes live
## here because the mare never uses them.

const XrView := preload("xr.gd")

## The rig the game moves, seats and controls; null outside a scene or a suite.
var _rig: Node3D = null
## The avatar/body the game shows for him, else the rig itself.
var _visible: Node3D = null
## One typed view for the bound rig, rebuilt on a retarget.
var _anon_view: World.Anon = null
## The player's XR rig view, rebuilt on a retarget like the player view.
var _xr_view: XrView = null


## Calls `super(body, "", BodyForm.default_form(body))` and keeps the rig.
func _init(rig: Node3D = null, body: Node3D = null) -> void:
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_anon_view = World.Anon.new(_rig)
	_xr_view = XrView.new(_rig)
	super(_visible, "", BodyForm.default_form(_visible))


## Internal: retarget the player rig and visible body. Session/actions only.
func _bind_player(rig: Node3D, body: Node3D) -> void:
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_anon_view = World.Anon.new(_rig)
	_xr_view = XrView.new(_rig)
	_bind(_visible, BodyForm.default_form(_visible))


## The player rig the game moves, seats and controls.
func rig() -> Node3D:
	return _rig if is_instance_valid(_rig) else null


## The player is the rig and the body it shows: a named attachment may sit on either. The shown
## body wins, the rig answers what the avatar does not carry.
func find_attachment(name: String) -> Node:
	var found := super.find_attachment(name)
	if found != null or name.is_empty() or not is_instance_valid(_rig) or _rig == _visible:
		return found
	return _rig.get_node_or_null(name)


## The visible player body (AnonPony avatar, the rig's Body, or the rig).
func visible_body() -> Node3D:
	return _visible if is_instance_valid(_visible) else rig()


## The collision body the game moves for him is the rig, like every other rig-targeted write.
func collision() -> PhysicsBody3D:
	if not is_instance_valid(_rig):
		return null
	return _rig as PhysicsBody3D


## The rig's world transform, the thing the game moves and a scene restore replays.
func rig_transform() -> Transform3D:
	return _rig.global_transform if is_instance_valid(_rig) else Transform3D.IDENTITY


## The rig's heading, radians: the yaw the act's free look and its clamp write.
func rig_yaw() -> float:
	return _rig.rotation.y if is_instance_valid(_rig) else 0.0


## What an act parked on the desktop presentation avatar, given back whole.
class PresentationLease extends RefCounted:
	var processing := true
	var transform := Transform3D.IDENTITY
	var top_level := false
	var driver: Node = null
	var ik: SkeletonModifier3D = null
	var ik_active := true
	var leg_hide: SkeletonModifier3D = null
	var leg_influence := 0.0


## The typed player view for the bound rig.
func anon() -> World.Anon:
	return _anon()


## The visible avatar's skeleton; null when the player has no desktop body.
func avatar_skeleton() -> Skeleton3D:
	var avatar := _anon().body()
	if not is_instance_valid(avatar):
		return null
	return avatar.find_child("Skeleton3D", true, false) as Skeleton3D


## The game's palm-to-wrist offset for one side, with the measured 7 cm default.
func avatar_hand_offset(side: String) -> Transform3D:
	var avatar := _anon().body()
	if is_instance_valid(avatar):
		var key := "left_hand_offset" if side == "left" else "right_hand_offset"
		var value: Variant = avatar.get(key)
		if value is Transform3D and (value as Transform3D).is_finite():
			return value
	var side_sign := -1.0 if side == "left" else 1.0
	return Transform3D(
		Basis(Vector3(0, 0, side_sign), Vector3(side_sign, 0, 0), Vector3(0, 1, 0)),
		Vector3(0.0, 0.0, 0.07))


## The desktop eye relative to the avatar's head bone, from the body's own exports.
func avatar_eye_offset() -> Transform3D:
	var avatar := _anon().body()
	var skeleton := avatar_skeleton()
	if not is_instance_valid(avatar) or skeleton == null:
		return Transform3D.IDENTITY
	var offset: Variant = avatar.get("head_offset")
	var head_offset: Vector3 = offset if offset is Vector3 else Vector3(0, -0.089, 0.083)
	var forward: Variant = avatar.get("desktop_body_forward")
	if forward is float or forward is int:
		head_offset.z -= float(forward)
	var scale_value: Variant = avatar.get("model_scale")
	var model_scale := float(scale_value) if scale_value is float or scale_value is int else 1.0
	var head := skeleton.find_bone("Head")
	var rest := skeleton.get_bone_global_rest(head).basis.orthonormalized() \
		if head >= 0 else Basis.IDENTITY
	var facing := rest.inverse() * Basis(Vector3.UP, PI)
	return Transform3D(facing, -(facing * head_offset * model_scale))


## Show or park the visible avatar; the caller owns the presentation.
func set_avatar_presenting(presenting: bool) -> void:
	var avatar := _anon().body()
	if not is_instance_valid(avatar):
		return
	avatar.visible = presenting
	avatar.process_mode = Node.PROCESS_MODE_INHERIT if presenting \
		else Node.PROCESS_MODE_DISABLED


## The standing VR act asks the player handle for its XR rig instead of walking the rig itself;
## the raw read belongs here, and the returned view follows every retarget.
func xr() -> XrView:
	if _xr_view == null:
		_xr_view = XrView.new(_rig)
	return _xr_view


## Hand the desktop presentation avatar to the act: stop its own process and pose driver, park the
## limb and leg modifiers, and put it in world space on the pose it had. Null without an avatar.
## The body IK is the standing pose driver and the leg hide would collapse the authored legs, so
## both are parked; every other hider stays on.
func take_presentation() -> PresentationLease:
	var avatar := _anon().body()
	if not is_instance_valid(avatar):
		return null
	var lease := PresentationLease.new()
	lease.processing = avatar.is_processing()
	lease.transform = avatar.transform
	lease.top_level = avatar.top_level
	lease.driver = pose_driver()
	set_pose_driver(null)
	var ik: Variant = avatar.get("_body_ik")
	if not is_instance_valid(ik):
		ik = avatar.find_child("BodyIK", true, false)
	if ik is SkeletonModifier3D:
		lease.ik = ik as SkeletonModifier3D
		lease.ik_active = lease.ik.active
		lease.ik.active = false
	var leg: Variant = avatar.find_child("LegHide", true, false)
	if leg is SkeletonModifier3D:
		lease.leg_hide = leg as SkeletonModifier3D
		lease.leg_influence = lease.leg_hide.influence
		lease.leg_hide.influence = 0.0
	# His placement is the act's world placement. The presentation follows the rig, so the body must
	# not ride it: top-level for the act, with the global pose kept on the way in.
	if not avatar.top_level:
		var placed := avatar.global_transform
		avatar.top_level = true
		avatar.global_transform = placed
	avatar.set_process(false)
	return lease


## Give the parked avatar back: pose driver, modifiers, top-level, pose and process.
func return_presentation(lease: PresentationLease) -> void:
	if lease == null:
		return
	if lease.driver != null:
		set_pose_driver(lease.driver)
	if is_instance_valid(lease.leg_hide):
		lease.leg_hide.influence = lease.leg_influence
	if is_instance_valid(lease.ik):
		lease.ik.active = lease.ik_active
	var avatar := _anon().body()
	if is_instance_valid(avatar):
		avatar.top_level = lease.top_level
		avatar.transform = lease.transform
		avatar.set_process(lease.processing)


## The player camera the act uses.
func camera() -> Camera3D:
	return World.camera()


func is_pony() -> bool:
	return _anon().form_is_pony()


func is_young() -> bool:
	return _anon().form_is_young()


func controls_locked() -> bool:
	return _anon().controls_locked()


func set_controls_locked(locked: bool) -> void:
	_anon().set_controls_locked(locked)


func eye_height() -> float:
	return _anon().eye_height()


## The rig's live eye placement field, the crouch-lerped value a placement restores; NAN when the
## rig keeps none. The standing line is `eye_height()`'s, not this one.
func eye_placement() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var value: Variant = _rig.get("_eye_height")
	return float(value) if value is float or value is int else NAN


func set_stand_eye(y: float) -> void:
	_anon().set_stand_eye(y)


func set_eye_height(y: float) -> void:
	_anon().set_eye_height(y)


func set_eye_y(y: float) -> void:
	_anon().set_eye_y(y)


func pitch() -> float:
	return _anon().pitch()


func set_pitch(value: float) -> void:
	_anon().set_pitch(value)


func force_stand_up() -> void:
	_anon().force_stand_up()


func knockdown() -> Object:
	return _anon().knockdown()


func start_knockdown(direction: Vector3) -> bool:
	return _anon().start_knockdown(direction)


func apply_torso_pose(driver: Node, hip: Node3D, facing: Basis) -> void:
	_anon().apply_torso_pose(driver, hip, facing)


func set_rest_hand_targets(driver: Node, left: Node3D, right: Node3D) -> void:
	_anon().set_rest_hand_targets(driver, left, right)


func clear_rest_hand_targets(driver: Node, left: Node3D, right: Node3D) -> void:
	_anon().clear_rest_hand_targets(driver, left, right)


func hand_frame(driver: Node, side: String) -> Transform3D:
	return _anon().hand_frame(driver, side)


func set_hold_target(driver: Node, side: String, frame: Transform3D, kind: String = "hold") -> void:
	_anon().set_hold_target(driver, side, frame, kind)


func clear_hold_target(driver: Node, side: String) -> void:
	_anon().clear_hold_target(driver, side)


func pose_driver() -> Node:
	return _anon().pose_driver()


func set_pose_driver(driver: Node) -> void:
	_anon().set_pose_driver(driver)


func seat() -> Node:
	return _anon().seat()


func sit_on(seat_node: Node3D) -> bool:
	return _anon().sit_on(seat_node)


func toggle_couch_sleep() -> bool:
	return _anon().toggle_couch_sleep()


func couch_sleeping() -> bool:
	return is_instance_valid(_rig) and bool(_rig.get_meta("couch_sleeping", false))


func set_couch_sleeping(value: bool) -> void:
	if not is_instance_valid(_rig):
		return
	if value:
		_rig.set_meta("couch_sleeping", true)
	elif _rig.has_meta("couch_sleeping"):
		_rig.remove_meta("couch_sleeping")


## Player-only markers; these read/write the rig, never the visible body.
func kiss_hold() -> bool:
	return is_instance_valid(_rig) and bool(_rig.get_meta("kiss_hold", false))


func set_kiss_hold(value: bool) -> void:
	if not is_instance_valid(_rig):
		return
	if value:
		_rig.set_meta("kiss_hold", true)
	elif _rig.has_meta("kiss_hold"):
		_rig.remove_meta("kiss_hold")


func q_held() -> bool:
	return _anon().q_held()


func set_q_held(held: bool) -> void:
	_anon().set_q_held(held)


func set_space_hold(seconds: float) -> void:
	_anon().set_space_hold(seconds)


func set_rest_held(held: bool) -> void:
	_anon().set_rest_held(held)


## Put the rig at a transform for a scene restore; never resets its motion.
func set_rig_transform(at: Transform3D) -> void:
	if is_instance_valid(_rig):
		_rig.global_transform = at


## Set the rig's heading; the pitch and roll the game owns are untouched.
func set_rig_yaw(value: float) -> void:
	if is_instance_valid(_rig):
		_rig.rotation.y = value


## Park the rig's own physics while the act drives his pose; the answer is what resume needs.
func park_physics() -> bool:
	if not is_instance_valid(_rig):
		return false
	var was := _rig.is_physics_processing()
	_rig.set_physics_process(false)
	if _rig.get("velocity") != null:
		set_velocity(Vector3.ZERO)
	return was


## Give the rig's physics back the way park_physics found it.
func resume_physics(was: bool) -> void:
	if is_instance_valid(_rig):
		_rig.set_physics_process(was)


## Rig-targeted physical writes; never the visible body. These intentionally override the
## inherited hovering-body methods, so a PlayerBody passed as a Body writes the rig by design.
func set_velocity(velocity: Vector3) -> void:
	if is_instance_valid(_rig) and _rig.get("velocity") != null:
		_rig.velocity = velocity


func reset_physics_interpolation() -> void:
	if is_instance_valid(_rig):
		_rig.reset_physics_interpolation()


func reset_motion(at: Transform3D) -> void:
	if not is_instance_valid(_rig):
		return
	if _rig.has_method("reset_motion"):
		_rig.reset_motion(at)
		return
	_rig.global_transform = at


## The one typed view for the bound rig; an unbound handle answers the view's typed zeroes.
func _anon() -> World.Anon:
	if _anon_view == null:
		_anon_view = World.Anon.new(_rig)
	return _anon_view
