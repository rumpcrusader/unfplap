extends "res://mods/unfplap/act/pose/missionary_recipe.gd"
## The bed face-sit recipe: the authored base, the contact residual and the neutral head, without
## the missionary gaze/nuzzle overlay. Her authored neck line owns the head direction; the pose
## never turns her back toward Anon.


## The face-sit keeps the head neutral and skips the missionary gaze and nuzzle. The base remains
## the same authored bed placement the contact driver corrects.
func apply_overlay(_rig, _sk: Skeleton3D, _weight: float, _state: Dictionary) -> void:
	pass
