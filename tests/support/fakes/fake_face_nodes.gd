extends RefCounted
## The head and blush nodes a face suite hangs around the shared mouth fake: the mouth rig a face
## writes and the nose the body face's mouth point reads.

const GAME_BOOP := preload("res://world/characters/hybrid_mare/hybrid_boop.gd")


## The head a pony's mouth hangs under, with the show-eye scalars the face overlay writes.
class FakeHead extends Node:
	var mouth: Variant = null
	var iris_drop := 0.0
	var eye_details: Array = []
	var sculpts: Array = []

	func set_eye_details(pupil: float, hearts: float, shine_offset: float) -> void:
		eye_details.append([pupil, hearts, shine_offset])

	func set_face_sculpt(weights: Dictionary, shape := Vector2.ONE) -> void:
		sculpts.append([weights.duplicate(), shape])


## The blush sustainer: the sustained amount, its own heart burst and the nose the mouth point reads.
class FakeBoop extends GAME_BOOP:
	var amount := -1.0
	var bursts := 0
	var nose := Vector3.INF
	var heart_origin := Vector3(0.0, 1.0, 0.0)
	var heart_sprite: Node3D = null
	var spawn_hearts := true

	func sustain_blush(value: float = 1.0) -> void:
		amount = value

	func celebrate() -> void:
		bursts += 1
		if spawn_hearts:
			_hearts.append({"origin": heart_origin, "sprite": heart_sprite})

	func nose_world() -> Vector3:
		return nose
