extends Node3D
## Forwards the desktop Anon body's pose driver and adds the act's hip thrust and lean after the body
## has placed its IK targets. The original driver still owns all action poses and rest-hand targets.

const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")

var original: Node
## The player handle the act installed this wrapper for; null outside an act.
var player: PlayerBody = null
## The standing pose part that answers the hip and the lean; null outside a standing act.
var session: Variant = null


func apply_torso_pose(hip: Node3D, facing: Basis) -> void:
	if player == null:
		return
	player.apply_torso_pose(original, hip, facing)
	if session != null:
		session.apply_anon_thrust(hip, facing)
		session.apply_anon_lean(hip, facing)


## The game's animated-step path asks its desktop driver whether an action owns him, and so whether
## the act's stride helper may leave the arms to the clip. Keep both answers on the original.
func is_busy() -> bool:
	if original != null and original.has_method("is_busy"):
		return bool(original.call("is_busy"))
	return false


func free_stride_arms() -> bool:
	if original != null and original.has_method("free_stride_arms"):
		return bool(original.call("free_stride_arms"))
	return false


func set_rest_hand_targets(left: Node3D, right: Node3D) -> void:
	if player != null:
		player.set_rest_hand_targets(original, left, right)


func clear_rest_hand_targets(left: Node3D, right: Node3D) -> void:
	if player != null:
		player.clear_rest_hand_targets(original, left, right)


func set_hold_target(side: String, world: Transform3D, kind: String = "hold") -> void:
	if player != null:
		player.set_hold_target(original, side, world, kind)


func clear_hold_target(side: String) -> void:
	if player != null:
		player.clear_hold_target(original, side)


func hand_frame(side: String = "right") -> Transform3D:
	if player == null:
		return Transform3D.IDENTITY
	var frame := player.hand_frame(original, side)
	if not frame.origin.is_finite():
		return Transform3D.IDENTITY
	return frame
