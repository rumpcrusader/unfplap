extends RefCounted
## The camera and input reads a hands suite needs, so a hands part can take a step without the
## whole Act. The stubs answer the typed reads `Hands.tick` makes and nothing else.

const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")


## The camera's public read model, at its neutral values.
class StubCamera extends RefCounted:
	var same_height_scale := 1.0
	var shot_lean := 0.0
	var size_scale := 1.0
	var lean_side := 0.0
	var lean_action_active := false
	var lean_action_side := 0.0
	var actions := true

	func at_actions_allowed() -> bool:
		return actions


## The input part's four raw reads.
class StubInput extends RefCounted:
	var lean_keys := Vector2.ZERO
	var captured := false
	var frozen_now := false
	var left := false
	var right := false

	func lean() -> Vector2:
		return lean_keys


	func mouse_captured() -> bool:
		return captured


	func frozen() -> bool:
		return frozen_now


	func caress_left() -> bool:
		return left


	func caress_right() -> bool:
		return right


## The hands' reach latch the camera reads.
class StubHands extends RefCounted:
	var reach := false

	func reach_active() -> bool:
		return reach


## The meter's depth the camera reads.
class StubReadiness extends RefCounted:
	var depth_now := 0.0

	func depth() -> float:
		return depth_now


## Bind the stubs once, as the Act's composition does.
static func bind(hands: HANDS) -> void:
	hands.bind_frame(StubCamera.new(), StubInput.new())
