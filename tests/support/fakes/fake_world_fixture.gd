extends RefCounted
## The shared doubles for the world facade suites: one scene shape every world owner is bound
## against, so each suite exercises its resolution rule against the same stand-ins.


class FakePlayer extends Node3D:
	var seat: Variant = null
	var camera: Variant = null
	var controls_locked := false
	var form_driver: Variant = null
	var eye_line := 1.5

	func eye_height() -> float:
		return eye_line


class FakeGame extends Node:
	var mares: Array = []
	var headset_view := false
	var inventory: Variant = null
	var save_menu: Variant = null
	var pause_menu: Variant = null
	var player: Variant = null
	var found_camera: Variant = null
	var find_calls := 0
	var kisser: Variant = null
	var world_context: Variant = null
	var relationship_runtime: Variant = null
	var desktop_presentation: Variant = null
	var population: Variant = null

	## The old private hook stays here so the camera suite can pin that the facade ignores it.
	func _find_camera(_body: Variant) -> Variant:
		find_calls += 1
		return found_camera


## The same world without the old scene camera hook: the player view camera is the fallback.
class BareGame extends Node:
	var mares: Array = []
	var headset_view := false


class FakeMare extends Node3D:
	var requested := "stand"

	func posture_status() -> Dictionary:
		return {"requested": requested}


class FakeIdentity extends Resource:
	var id := "fake_mare"


class FakeBody extends Node3D:
	var identity: Resource = FakeIdentity.new()
	var reference_face_enabled := false
	var shading_version := 3
	var head_width := 1.0
	var head_width_factor := 1.0
	var near_mesh_enabled := true
	var near_calls: Array = []
	var boop_node: Variant = null
	var body_scale: Variant = null
	var head: Variant = null
	var eye_y := 0.0
	var skeleton: Skeleton3D
	var hair_skeleton: Skeleton3D
	var hair: Node3D
	var _model: Node
	var hair_link: Node
	var _far_mesh_shown := false
	var eye_motion: Node

	func set_near_mesh(enabled: bool) -> void:
		near_calls.append(enabled)

	func _set_eye_y(value: float) -> void:
		eye_y = value
