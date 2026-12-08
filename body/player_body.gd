extends "handle.gd"
## A stable player handle: the game's player rig, the visible body it presents, the typed player
## view and the per-player anatomy node. BodyForm and World are inherited from the presentation
## handle; the rig-targeted writes live here because the mare never uses them.

const AnonAnatomy := preload("../anatomy/anon/node.gd")

## The rig the game moves, seats and controls; null outside a scene or a suite.
var _rig: Node3D = null
## The avatar/body the game shows for him, else the rig itself.
var _visible: Node3D = null
## One typed view for the bound rig, rebuilt on a retarget.
var _anon_view: World.Anon = null


## Calls `super(body, "", BodyForm.default_form(body))` and keeps the rig.
func _init(rig: Node3D = null, body: Node3D = null) -> void:
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_anon_view = World.Anon.new(_rig)
	super(_visible, "", BodyForm.default_form(_visible))


## Internal: retarget the player rig and visible body. Session/actions only.
func _bind_player(rig: Node3D, body: Node3D) -> void:
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_anon_view = World.Anon.new(_rig)
	_bind(_visible, BodyForm.default_form(_visible))


## The player rig the game moves, seats and controls.
func rig() -> Node3D:
	return _rig if is_instance_valid(_rig) else null


## The visible player body (AnonPony avatar, the rig's Body, or the rig).
func visible_body() -> Node3D:
	return _visible if is_instance_valid(_visible) else rig()


## The rig's world transform, the thing the game moves and a scene restore replays.
func rig_transform() -> Transform3D:
	return _rig.global_transform if is_instance_valid(_rig) else Transform3D.IDENTITY


## The typed player view for the bound rig.
func anon() -> World.Anon:
	return _anon()


## The player camera the act uses.
func camera() -> Camera3D:
	return World.camera()


## The per-player anatomy node (cast to the anon node), or null when off.
func anatomy() -> Node:
	if not is_instance_valid(_rig):
		return null
	return _rig.get_node_or_null(AnonAnatomy.NODE_NAME) as AnonAnatomy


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


## Rig-targeted physical writes; never the visible body. These intentionally override the
## inherited hovering-body methods, so a PlayerBody passed as a Body writes the rig by design.
func set_velocity(velocity: Vector3) -> void:
	if is_instance_valid(_rig):
		World.set_velocity(_rig, velocity)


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
