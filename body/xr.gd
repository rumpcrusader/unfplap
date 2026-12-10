extends RefCounted
## The player's XR rig, read for the standing VR act. The act needs the rig's scene pieces to drive
## a room-scale step; the rig is the player handle's own node, so the body component resolves them
## here instead of letting the act search the scene.

var _rig: Node3D = null


func _init(rig: Node3D = null) -> void:
	_rig = rig if is_instance_valid(rig) else null


## The avatar the rig shows, the body the VR act drives; null without one.
func avatar() -> Node3D:
	if not is_instance_valid(_rig):
		return null
	return _rig.find_child("AnonBody", true, false) as Node3D


## The avatar's own hip tracker target; null when it carries none.
func hip_target() -> Node3D:
	var presented := avatar()
	if presented == null:
		return null
	return presented.get("_hip_target") as Node3D


## The headset camera under the rig; null without one.
func camera() -> XRCamera3D:
	if not is_instance_valid(_rig):
		return null
	for node: Node in _rig.find_children("*", "XRCamera3D", true, false):
		return node as XRCamera3D
	return null


## The rig origin the tracked poses are relative to; null without one.
func origin() -> XROrigin3D:
	if not is_instance_valid(_rig):
		return null
	for node: Node in _rig.find_children("*", "XROrigin3D", true, false):
		return node as XROrigin3D
	return null


## The left tracked controller; null when no left hand reports.
func left() -> XRController3D:
	if not is_instance_valid(_rig):
		return null
	for node: Node in _rig.find_children("*", "XRController3D", true, false):
		var hand := node as XRController3D
		if hand.tracker == &"left_hand":
			return hand
	return null


## The right tracked controller; null when no right hand reports.
func right() -> XRController3D:
	if not is_instance_valid(_rig):
		return null
	for node: Node in _rig.find_children("*", "XRController3D", true, false):
		var hand := node as XRController3D
		if hand.tracker == &"right_hand":
			return hand
	return null


## True when the rig carries the avatar, headset camera and origin the VR part gates on.
func live() -> bool:
	return avatar() != null and camera() != null and origin() != null
