extends "body.gd"
## The player's stable handle, so every player-side read has one owner instead of a typed view over
## the rig. The act makes its own pair when it starts; world-side readers without a handle ask
## `bound()`, which is re-pointed when the world binds another rig or shows another body.

const XrView := preload("xr.gd")
const PonyForm := preload("res://player/pony_form.gd")
const PlayerForm := preload("res://world/life/player_form.gd")
const PlayerHandle := preload("player_body.gd")

## The rig the game moves, seats and controls; null outside a scene or a suite.
var _rig: Node3D = null
## The avatar/body the game shows for him, else the rig itself.
var _visible: Node3D = null
## The desktop AnonBody found under the rig, cached while it stays valid under the same rig.
var _avatar: Node3D = null
## The live form driver found in the form group for the rig, cached while it stays valid and bound.
var _form_driver: Node = null
## The player's XR rig view, rebuilt on a retarget like the player view.
var _xr_view: XrView = null
## The desktop legs the Anon part changes, and the visibility they had before the act.
var _legs_bare := false
var _trousers_was_visible := true
var _legs_was_visible := false
## The world-side handle `bound()` hands out, re-pointed when the bound pair changes.
static var _bound: PlayerHandle = null


## Calls `super(body, "", BodyForm.default_form(body))` and keeps the rig.
func _init(rig: Node3D = null, body: Node3D = null) -> void:
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_xr_view = XrView.new(_rig)
	super(_visible, "", BodyForm.default_form(_visible))


## The player handle for the world's bound rig. It is re-pointed when the world binds another rig
## or shows another body, and answers the typed zeroes while unbound; the act does not ask for it.
static func bound() -> PlayerHandle:
	var rig := World.player_rig()
	if not is_instance_valid(rig):
		rig = null
	var shown := World.player_body()
	if not is_instance_valid(shown):
		shown = null
	if _bound == null or _bound.rig() != rig:
		_bound = PlayerHandle.new(rig, shown)
	elif _bound._visible != shown:
		_bound._bind_player(rig, shown)
	return _bound


## True when an opaque presented token is the player's own body. Zero is unbound, so a missing
## body never matches.
static func is_presented(token: int) -> bool:
	return token != 0 and token == bound().presented_id()


## Internal: retarget the player rig and visible body. Session/actions only.
func _bind_player(rig: Node3D, body: Node3D) -> void:
	var was_live := live()
	_rig = rig if is_instance_valid(rig) else null
	_visible = body if is_instance_valid(body) else _rig
	_avatar = null
	_form_driver = null
	_xr_view = XrView.new(_rig)
	_bind(_visible, BodyForm.default_form(_visible))
	if was_live:
		transformed.emit()


## True when this node is the avatar of the live player form. The form's rig and the pony's rig
## are both set before the pony enters the tree; the form's avatar field is assigned only after
## that, so the shared rig is the public relation that holds at the ready callback.
static func is_player_pony(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return false
	var form: Node = PonyForm.find(tree)
	if not is_instance_valid(form):
		return false
	var rig: Variant = pony.get("rig")
	return rig != null and rig == form.get("rig")


## The player rig the game moves, seats and controls.
func rig() -> Node3D:
	return _rig if is_instance_valid(_rig) else null


## Why the player cannot take a world action now, or "" when he can. The base desktop node
## answers its public refusal and busy gates; the mod adds the gaps the base surface does not
## cover, such as the rig's flight and swim modes, any held item or case, the menu panels and
## the headset/headless cursor exception. `allow_carry` lifts only the desktop carry/action hold
## for the cradle, whose own carry is the source.
func busy_reason(allow_carry: bool = false) -> String:
	var tree := _tree()
	if tree == null:
		return "unavailable"
	if tree.paused:
		return "paused"
	if not World.headset_view() and DisplayServer.get_name() != "headless" \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return "mouse"
	if not is_instance_valid(_rig) or not _rig.is_inside_tree():
		return "no_player"
	if _rig.get("controls_locked") == true:
		return "controls"
	if _rig.get("flying") == true:
		return "flying"
	var wing: Variant = _rig.get("wing_flight")
	if wing != null and is_instance_valid(wing) and bool(wing.get("active")):
		return "flying"
	if bool(_rig.get_meta("knocked_down", false)):
		return "knocked"
	if World.menu_panel_open():
		return "menu"
	var swimming: Variant = _rig.get("swimming")
	if swimming != null and is_instance_valid(swimming) and bool(swimming.get("active")):
		return "swimming"
	var desktop := World.desktop()
	if is_instance_valid(desktop):
		if not allow_carry and desktop.has_method("busy") \
				and bool(desktop.call("busy")):
			return "busy"
		var refused := false
		if desktop.has_method("can_accept_world_action"):
			refused = not bool(desktop.call("can_accept_world_action"))
		elif desktop.has_method("refusal"):
			refused = str(desktop.call("refusal")) != "none"
		if refused and desktop.has_method("refusal"):
			var reason := _desktop_refusal(str(desktop.call("refusal")))
			if not reason.is_empty():
				return reason
	var inventory := World.inventory()
	if inventory.held_count() > 0:
		return "held"
	if not inventory.holding_case().is_empty():
		return "case"
	return ""


## Map the base desktop node's public refusal words onto the mod's stable busy reasons. The
## base's human-form and mouse refusals do not apply to a pony-form or headset/headless action;
## those conditions are already handled here.
static func _desktop_refusal(why: String) -> String:
	match why:
		"none", "not in human form", "mouse not captured":
			return ""
		"paused":
			return "paused"
		"controls locked":
			return "controls"
		"knocked down":
			return "knocked"
		"flying":
			return "flying"
		"no camera/body/inventory":
			return "unavailable"
	if why.begins_with("hand holds"):
		return "held"
	if why.begins_with("holding the case"):
		return "case"
	if why.begins_with("typing in"):
		return "typing"
	if why.begins_with("desktop owned by"):
		return "busy"
	return "busy"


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


## The desktop avatar under the rig: the AnonBody mesh the pose parts and the presentation lease
## drive. It is not the handle's presented body, which `visible_body()` answers.
func avatar() -> Node3D:
	if not is_instance_valid(_rig):
		_avatar = null
		return null
	if is_instance_valid(_avatar) and _rig.is_ancestor_of(_avatar):
		return _avatar
	var found: Variant = _rig.find_child("AnonBody", true, false)
	_avatar = found if found is Node3D and is_instance_valid(found) else null
	return _avatar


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


## The visible avatar's skeleton; null when the player has no desktop body.
func avatar_skeleton() -> Skeleton3D:
	var shown := avatar()
	if not is_instance_valid(shown):
		return null
	return shown.find_child("Skeleton3D", true, false) as Skeleton3D


## The body the Anon part rides: the desktop avatar when one is shown, else the visible body.
## The part is anatomy, not the pose body, so it asks the handle rather than walking the rig.
func part_body() -> Node3D:
	var shown := avatar()
	return shown if is_instance_valid(shown) else visible_body()


## The skeleton the Anon part mounts on: the first one the part body carries.
func part_anchor() -> Skeleton3D:
	var body := part_body()
	if not is_instance_valid(body):
		return null
	var skeletons: Array = body.find_children("*", "Skeleton3D", true, false)
	return skeletons[0] as Skeleton3D if not skeletons.is_empty() else null


## integration: current garments create Trousers and BodyLegs at runtime. Save what the avatar
## showed and restore it instead of assuming either node exists. Idempotent; the state is ours.
func set_bare_legs(bare: bool) -> void:
	if bare == _legs_bare:
		return
	var skeleton := part_anchor()
	if skeleton == null:
		return
	var trousers := skeleton.get_node_or_null("Trousers") as Node3D
	var legs := skeleton.get_node_or_null("BodyLegs") as Node3D
	if bare:
		if trousers != null:
			_trousers_was_visible = trousers.visible
		if legs != null:
			_legs_was_visible = legs.visible
		if trousers != null:
			trousers.visible = false
		if legs != null:
			legs.visible = true
		_legs_bare = true
	elif _legs_bare:
		if trousers != null:
			trousers.visible = _trousers_was_visible
		if legs != null:
			legs.visible = _legs_was_visible
		_legs_bare = false


## The game's palm-to-wrist offset for one side, with the measured 7 cm default.
func avatar_hand_offset(side: String) -> Transform3D:
	var shown := avatar()
	if is_instance_valid(shown):
		var key := "left_hand_offset" if side == "left" else "right_hand_offset"
		var value: Variant = shown.get(key)
		if value is Transform3D and (value as Transform3D).is_finite():
			return value
	var side_sign := -1.0 if side == "left" else 1.0
	return Transform3D(
		Basis(Vector3(0, 0, side_sign), Vector3(side_sign, 0, 0), Vector3(0, 1, 0)),
		Vector3(0.0, 0.0, 0.07))


## The desktop eye relative to the avatar's head bone, from the body's own exports.
func avatar_eye_offset() -> Transform3D:
	var shown := avatar()
	var skeleton := avatar_skeleton()
	if not is_instance_valid(shown) or skeleton == null:
		return Transform3D.IDENTITY
	var offset: Variant = shown.get("head_offset")
	var head_offset: Vector3 = offset if offset is Vector3 else Vector3(0, -0.089, 0.083)
	var forward: Variant = shown.get("desktop_body_forward")
	if forward is float or forward is int:
		head_offset.z -= float(forward)
	var scale_value: Variant = shown.get("model_scale")
	var model_scale := float(scale_value) if scale_value is float or scale_value is int else 1.0
	var head := skeleton.find_bone("Head")
	var rest := skeleton.get_bone_global_rest(head).basis.orthonormalized() \
		if head >= 0 else Basis.IDENTITY
	var facing := rest.inverse() * Basis(Vector3.UP, PI)
	return Transform3D(facing, -(facing * head_offset * model_scale))


## Show or park the visible avatar; the caller owns the presentation.
func set_avatar_presenting(presenting: bool) -> void:
	var shown := avatar()
	if not is_instance_valid(shown):
		return
	shown.visible = presenting
	shown.process_mode = Node.PROCESS_MODE_INHERIT if presenting \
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
	var shown := avatar()
	if not is_instance_valid(shown):
		return null
	var lease := PresentationLease.new()
	lease.processing = shown.is_processing()
	lease.transform = shown.transform
	lease.top_level = shown.top_level
	lease.driver = pose_driver()
	set_pose_driver(null)
	var ik: Variant = shown.get("_body_ik")
	if not is_instance_valid(ik):
		ik = shown.find_child("BodyIK", true, false)
	if ik is SkeletonModifier3D:
		lease.ik = ik as SkeletonModifier3D
		lease.ik_active = lease.ik.active
		lease.ik.active = false
	var leg: Variant = shown.find_child("LegHide", true, false)
	if leg is SkeletonModifier3D:
		lease.leg_hide = leg as SkeletonModifier3D
		lease.leg_influence = lease.leg_hide.influence
		lease.leg_hide.influence = 0.0
	# His placement is the act's world placement. The presentation follows the rig, so the body must
	# not ride it: top-level for the act, with the global pose kept on the way in.
	if not shown.top_level:
		var placed := shown.global_transform
		shown.top_level = true
		shown.global_transform = placed
	shown.set_process(false)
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
	var shown := avatar()
	if is_instance_valid(shown):
		shown.top_level = lease.top_level
		shown.transform = lease.transform
		shown.set_process(lease.processing)


## The player camera the act uses.
func camera() -> Camera3D:
	return World.camera()


func is_pony() -> bool:
	return PlayerForm.is_pony(PlayerForm.active(_tree()))


func is_young() -> bool:
	return PlayerForm.is_young(PlayerForm.active(_tree()))


func controls_locked() -> bool:
	return is_instance_valid(_rig) and _rig.get("controls_locked") == true


func set_controls_locked(locked: bool) -> void:
	if is_instance_valid(_rig):
		_rig.set("controls_locked", locked)


## The form driver the live player rig shows; null for a plain body or another rig's form. This
## is the driver, not the `BodyForm` record `form()` answers.
func form_driver() -> Node:
	if not is_instance_valid(_rig):
		_form_driver = null
		return null
	if is_instance_valid(_form_driver) and _form_driver.is_inside_tree() \
			and _form_driver.is_in_group(PonyForm.GROUP) and _form_driver.get("rig") == _rig:
		return _form_driver
	_form_driver = PonyForm.find(_tree())
	if not is_instance_valid(_form_driver) or _form_driver.get("rig") != _rig:
		_form_driver = null
	return _form_driver


## Let the live form driver apply its own view limit; a plain body keeps the camera as it is.
func clamp_view() -> void:
	var driver := form_driver()
	if driver != null and driver.has_method("clamp_view"):
		driver.call("clamp_view")


func eye_height() -> float:
	if not is_instance_valid(_rig) or not _rig.has_method("eye_height"):
		return NAN
	return float(_rig.call("eye_height"))


## The rig's live eye placement field, the crouch-lerped value a placement restores; NAN when the
## rig keeps none. The standing line is `stand_eye()`'s, not this one.
func eye_placement() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var value: Variant = _rig.get("_eye_height")
	return float(value) if value is float or value is int else NAN


## The rig's standing eye line; NAN when the rig keeps none.
func stand_eye() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var value: Variant = _rig.get("_stand_eye")
	return float(value) if value is float or value is int else NAN


## The player's own look sensitivity; NAN when the rig exposes none.
func look_sensitivity() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var value: Variant = _rig.get("mouse_sensitivity")
	return float(value) if value is float or value is int else NAN


## The player's own inverted-look flag; false without the member.
func invert_y() -> bool:
	return is_instance_valid(_rig) and _rig.get("invert_y") == true


func set_stand_eye(y: float) -> void:
	if is_instance_valid(_rig) and _rig.get("_stand_eye") != null:
		_rig.set("_stand_eye", y)


func set_eye_height(y: float) -> void:
	if is_instance_valid(_rig) and _rig.get("_eye_height") != null:
		_rig.set("_eye_height", y)


func set_eye_y(y: float) -> void:
	if is_instance_valid(_rig) and _rig.has_method("_set_eye_y"):
		_rig.call("_set_eye_y", y)


func pitch() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var value: Variant = _rig.get("_pitch")
	if value == null:
		return NAN
	return float(value)


func set_pitch(value: float) -> void:
	if not is_instance_valid(_rig) or _rig.get("_pitch") == null:
		return
	_rig.set("_pitch", value)


func force_stand_up() -> void:
	if is_instance_valid(_rig) and _rig.has_method("force_stand_up"):
		_rig.call("force_stand_up")


func knockdown() -> Object:
	if not is_instance_valid(_rig):
		return null
	return _rig.get("knockdown") as Object


func start_knockdown(direction: Vector3) -> bool:
	var node := knockdown()
	if not is_instance_valid(node) or not node.has_method("start"):
		return false
	node.call("start", _rig, direction)
	return true


func apply_torso_pose(driver: Node, hip: Node3D, facing: Basis) -> void:
	if is_instance_valid(driver) and driver.has_method("apply_torso_pose"):
		driver.call("apply_torso_pose", hip, facing)


func set_rest_hand_targets(driver: Node, left: Node3D, right: Node3D) -> void:
	if is_instance_valid(driver) and driver.has_method("set_rest_hand_targets"):
		driver.call("set_rest_hand_targets", left, right)


func clear_rest_hand_targets(driver: Node, left: Node3D, right: Node3D) -> void:
	if is_instance_valid(driver) and driver.has_method("clear_rest_hand_targets"):
		driver.call("clear_rest_hand_targets", left, right)


func hand_frame(driver: Node, side: String) -> Transform3D:
	if not is_instance_valid(driver) or not driver.has_method("hand_frame"):
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var frame: Variant = driver.call("hand_frame", side)
	if frame is Transform3D:
		return frame
	return Transform3D(Basis.IDENTITY, Vector3.INF)


func set_hold_target(driver: Node, side: String, frame: Transform3D, kind: String = "hold") -> void:
	if not is_instance_valid(driver) or not driver.has_method("set_hold_target"):
		return
	driver.call("set_hold_target", side, frame, kind)


func clear_hold_target(driver: Node, side: String) -> void:
	if not is_instance_valid(driver) or not driver.has_method("clear_hold_target"):
		return
	driver.call("clear_hold_target", side)


## His body's desktop pose driver; null when the body has none.
func pose_driver() -> Node:
	var shown := avatar()
	if not is_instance_valid(shown):
		return null
	return shown.get("desktop_pose_driver") as Node


## Replace his body's desktop pose driver; a body without the member is left alone.
func set_pose_driver(driver: Node) -> void:
	var shown := avatar()
	if is_instance_valid(shown):
		shown.set("desktop_pose_driver", driver)


## How far into a couch rest the rig is; NAN when it has no couch rest. The base rig exposes no
## public read for this field.
func couch_rest_amount() -> float:
	if not is_instance_valid(_rig):
		return NAN
	var rest: Variant = _rig.get("_couch_rest")
	if rest == null or not is_instance_valid(rest):
		return NAN
	var value: Variant = rest.get("amount")
	if value is float or value is int:
		return float(value)
	return NAN


func seat() -> Node:
	if not is_instance_valid(_rig):
		return null
	var value: Variant = _rig.get("seat")
	return value if value is Node and is_instance_valid(value) else null


func sit_on(seat_node: Node3D) -> bool:
	if not is_instance_valid(_rig) or not _rig.has_method("sit_on"):
		return false
	return bool(_rig.call("sit_on", seat_node))


func toggle_couch_sleep() -> bool:
	if not is_instance_valid(_rig) or not _rig.has_method("toggle_couch_sleep"):
		return false
	return bool(_rig.call("toggle_couch_sleep"))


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
	return is_instance_valid(_rig) and _rig.get("_q_held") == true


func set_q_held(held: bool) -> void:
	if is_instance_valid(_rig):
		_rig.set("_q_held", held)


func set_space_hold(seconds: float) -> void:
	if is_instance_valid(_rig) and "_space_hold" in _rig:
		_rig.set("_space_hold", seconds)


func set_rest_held(held: bool) -> void:
	if is_instance_valid(_rig) and "_rest_held" in _rig:
		_rig.set("_rest_held", held)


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


## The live player form is scene state, so it reads whatever tree the process is running.
func _tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree
