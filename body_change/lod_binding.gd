extends "res://mods/unfplap/shared/body_binding.gd"
## The LOD body binding: re-arms a presented body's near mesh when its form is applied. The body
## handle owns the cache drop; this file never reads the game.


func binding_id() -> String:
	return "lod"


func bind_body(_body: Node3D, handle: BODY_HANDLE, _previous: BODY_FORM.BodyForm) -> void:
	if handle != null:
		handle.refresh_lod()


func refresh_body(_body: Node3D, handle: BODY_HANDLE, _previous: BODY_FORM.BodyForm) -> void:
	if handle != null:
		handle.refresh_lod()
