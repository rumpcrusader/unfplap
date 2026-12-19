extends RefCounted
## The act's external-control part: another mod's live depth hold and transient climax-face
## request, read from the extension registry once per fixed step so the states and the input part
## stay unaware of who asked.

const EXTENSIONS := preload("res://mods/unfplap/extensions/api.gd")

## The held physical depth in metres, or NAN while no owner holds this act.
var hold_target := NAN
## Pending transient climax-face seconds not yet consumed by the progress state.
var _face_hold := 0.0

var _extensions: EXTENSIONS = null
var _act_id := 0


func _init(extensions: EXTENSIONS = null, act_id: int = 0) -> void:
	_extensions = extensions
	_act_id = act_id


## Read this step's depth hold and queue any climax-face request for the act.
func poll() -> void:
	if _extensions == null:
		hold_target = NAN
		return
	hold_target = _extensions.held_depth(_act_id)
	var pending := _extensions.take_climax_face(_act_id)
	if pending > 0.0:
		_face_hold = pending


## True while an owner holds this act's depth.
func has_hold() -> bool:
	return not is_nan(hold_target)


## Consume the pending climax-face hold in seconds, or zero when none is queued.
func take_face_hold() -> float:
	var hold := _face_hold
	_face_hold = 0.0
	return hold
