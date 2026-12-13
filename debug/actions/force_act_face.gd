extends "res://mods/unfplap/debug/action.gd"
## Cycle the game's expression faces on the live act or the aimed mare; the act face owns the
## spoken-line refusal.
const HOST := preload("res://mods/unfplap/debug/host.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const FACE := preload("res://mods/unfplap/body/face.gd")

var _face_index := -1


func run(host: HOST) -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := host.aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var faces: Array = FACE.line_faces().keys()
	if faces.is_empty():
		return "No act face table."
	_face_index = (_face_index + 1) % faces.size()
	var face := str(faces[_face_index])
	var shown := false
	var ctx := host.context()
	if ctx != null and ctx.body_session != null \
			and host.context_id() == host.pony_id(aimed.pony):
		shown = ctx.body_session.debug_face_force(face)
	if not shown:
		shown = FACE.react(aimed.pony, face, 3.0)
	return "Act face %s: %s%s." % [str(aimed.pony.name), face,
		"" if shown else " (a spoken line owns the face)"]
