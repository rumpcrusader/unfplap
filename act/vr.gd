extends RefCounted
## The act's optional VR module: tracked hip depth, the hand buttons, the oral gate and the
## real-hand caress. One per act, created only when the headset and the anatomy master allow it;
## the Act drives `update()` from its fixed step.

const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const TOUCH_BRIDGE := preload("res://mods/unfplap/shared/touch_bridge.gd")
const SELF := preload("res://mods/unfplap/act/vr.gd")

const HIP_RANGE_M := 0.16

## The act's callbacks. Missing callbacks are no-ops.
var forward := Callable()
var depth := Callable()
var toggle_hole := Callable()
var oral_ready := Callable()
var touch := Callable()
var pony_source := Callable()
var command := Callable()

var player: Node3D = null
var hip_target: Node3D = null
var camera: XRCamera3D = null
var origin: Node3D = null

## The touch callable's typed wrapper, rebuilt only when the anatomy host changes it.
var _touch_bridge: TOUCH_BRIDGE = null
var _touch_source := Callable()

var _left: XRController3D = null
var _right: XRController3D = null
var _hip_base := Vector3.INF
var _swap_held := false
var _oral_held := false
var y_held := false


func _init(player_in: Node3D) -> void:
	player = player_in


## Build the optional VR part for the live player rig; null on desktop or without an avatar,
## headset camera and rig origin. The Act owns the call and the release.
static func attach(rig: Node) -> SELF:
	if not is_instance_valid(rig):
		return null
	var avatar := rig.find_child("AnonBody", true, false) as Node3D
	if not is_instance_valid(avatar):
		return null
	var cameras: Array = rig.find_children("*", "XRCamera3D", true, false)
	var origins: Array = rig.find_children("*", "XROrigin3D", true, false)
	if cameras.is_empty() or origins.is_empty():
		return null
	var part: SELF = SELF.new(rig as Node3D)
	part.hip_target = avatar.get("_hip_target") as Node3D
	part.camera = cameras[0] as XRCamera3D
	part.origin = origins[0] as XROrigin3D
	part.bind_hands()
	return part


## The act's one VR binding call; every callback is optional.
func bind(forward_in: Callable, depth_in: Callable, toggle_hole_in: Callable,
		oral_ready_in: Callable, touch_in: Callable, pony_source_in: Callable,
		command_in: Callable) -> void:
	forward = forward_in
	depth = depth_in
	toggle_hole = toggle_hole_in
	oral_ready = oral_ready_in
	touch = touch_in
	pony_source = pony_source_in
	command = command_in


## Find the two tracked controllers under the player. Desktop has none.
func bind_hands() -> void:
	_left = null
	_right = null
	if not is_instance_valid(player):
		return
	for node: Node in player.find_children("*", "XRController3D", true, false):
		var hand := node as XRController3D
		if hand.tracker == &"left_hand":
			_left = hand
		elif hand.tracker == &"right_hand":
			_right = hand


## One fixed step: the y hold, the hip depth, the real hands and the two discrete buttons.
func update(_dt: float) -> void:
	y_held = is_instance_valid(_right) and _right.is_button_pressed("primary_click")
	_drive_depth()
	_read_hands()
	var swap := is_instance_valid(_right) and _right.is_button_pressed("ax_button")
	if swap and not _swap_held and toggle_hole.is_valid():
		toggle_hole.call()
	_swap_held = swap
	var oral := is_instance_valid(_left) and _left.is_button_pressed("by_button")
	if oral and not _oral_held and command.is_valid() and _oral_ready():
		command.call(ACT_COMMANDS.ORAL)
	_oral_held = oral


## The act ended: drop the scene handles and the touch wrapper.
func exit() -> void:
	player = null
	hip_target = null
	camera = null
	origin = null
	_left = null
	_right = null
	_touch_bridge = null
	_touch_source = Callable()
	_hip_base = Vector3.INF
	_swap_held = false
	_oral_held = false
	y_held = false


## The act side of the oral gate, the same one the desktop `N` key reads.
func _oral_ready() -> bool:
	return bool(oral_ready.call()) if oral_ready.is_valid() else false


## integration: her body tracker's hips, or a positional tracker named for the waist.
func _tracked_hips() -> Vector3:
	if not is_instance_valid(origin):
		return Vector3.INF
	var trackers: Dictionary = XRServer.get_trackers(XRServer.TRACKER_ANY)
	for key: Variant in trackers:
		var tracker: Variant = trackers[key]
		if tracker is XRBodyTracker:
			var body := tracker as XRBodyTracker
			if body.has_method("get_has_tracking_data") and body.get_has_tracking_data():
				return origin.global_transform * body.get_joint_transform(
					XRBodyTracker.JOINT_HIPS).origin
		if tracker is XRPositionalTracker:
			var label := str(key).to_lower()
			if label.contains("waist") or label.contains("hip"):
				var pose: XRPose = (tracker as XRPositionalTracker).get_pose(&"default")
				if pose != null and pose.has_tracking_data:
					return origin.global_transform * pose.get_adjusted_transform().origin
	return Vector3.INF


func _drive_depth() -> void:
	var hips := _tracked_hips()
	if hips == Vector3.INF:
		_hip_base = Vector3.INF
		return
	if _hip_base == Vector3.INF:
		_hip_base = hips
	if not forward.is_valid() or not depth.is_valid():
		return
	var axis: Vector3 = forward.call()
	depth.call(clampf((hips - _hip_base).dot(axis) / HIP_RANGE_M, 0.0, 1.0))


## integration: real hands caress when the game's touch body reports petting.
func _read_hands() -> void:
	var source: Variant = pony_source.call() if pony_source.is_valid() else null
	if source == null:
		return
	var physical: Variant = source.physical()
	var body: Variant = physical.touch_body() if physical != null else null
	if body != null and bool(body.get("petting")) and touch.is_valid():
		if touch != _touch_source:
			_touch_source = touch
			_touch_bridge = TOUCH_BRIDGE.new()
			_touch_bridge.run = touch
		WORLD.affection().caress(_touch_bridge)
