extends "res://mods/unfplap/act/body/ops.gd"
## The no-op body implementation a suite builds a session with when it has no scene. It lives in
## the suite tree so the shipped contract stays abstract.

func prepare(_climax_seconds: float) -> bool:
	return true


func enter() -> void:
	pass


func suspend() -> bool:
	return true


func resume(_form: BodyForm.BodyForm) -> bool:
	return true


func refresh(_previous_scale: float) -> void:
	pass


func release_parts() -> void:
	pass


func release_end() -> void:
	pass


func release_graph() -> void:
	pass


func face_enter() -> void:
	pass


func face_update(_dt: float) -> void:
	pass


func face_form(_smile: float) -> void:
	pass


func face_climax() -> void:
	pass


func face_afterglow(_close_rewarded: bool) -> void:
	pass


func face_beat(_moment: String, _context: FaceBeat, _debug: bool) -> void:
	pass


func face_beat_context() -> FaceBeat:
	return FaceBeat.new()


func face_upset(_mood: String) -> void:
	pass


func face_post_act(_context: FaceBeat) -> void:
	pass


func impact(_event: BodyImpact) -> void:
	pass


func smack() -> void:
	pass


func reactions_climax() -> void:
	pass


func reactions_update(_dt: float) -> void:
	pass


func reactions_blush_tick(_dt: float) -> void:
	pass


func reactions_hearts_burst() -> void:
	pass


func kiss_begin(_side: float) -> bool:
	return false


func kiss_end() -> void:
	pass


func kiss_tick(_dt: float) -> void:
	pass


func kiss_shown() -> bool:
	return false


func kiss_set_shown(_shown: bool) -> void:
	pass


func kiss_active() -> bool:
	return false


func kiss_amount() -> float:
	return 0.0


func kiss_set_amount(_value: float) -> void:
	pass


func kiss_side() -> float:
	return 0.0


func kiss_reads(_live: bool, _camera: Camera3D, _lean_side: float, _height_scale: float,
		_lean_scale: float) -> void:
	pass


func wings_tick(_dt: float, _family: String, _satisfaction: float, _seconds: float,
		_lean_side: float) -> void:
	pass


func wings_afterglow_tick(_dt: float) -> void:
	pass


func wings_begin_afterglow() -> void:
	pass


func voice_tick(_dt: float, _state: String, _rate: float, _climax: bool) -> void:
	pass


func mouth_kiss() -> void:
	pass


func voice_climax() -> void:
	pass


func anatomy_react() -> void:
	pass


func debug_face_rows(_context: FaceBeat) -> Array[String]:
	return []


func debug_face_force(_face: String) -> bool:
	return false


func debug_face_sync_settings(_debug: bool) -> void:
	pass
