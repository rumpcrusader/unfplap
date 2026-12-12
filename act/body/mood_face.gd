extends Node
## The held post-act face node: it yields to a spoken line and ends when the mood's freshness
## does. The body's face starts it and drives `tick` from the act's fixed step; the node has no
## engine frame of its own.

const Body := preload("../../body/body.gd")
const Face := preload("../../body/face.gd")
const World := preload("../../world/api.gd")
const ActFace := preload("../../shared/act_face.gd")

const DURATION := 300.0
const MOOD_CHECK_SECONDS := 0.5

signal finished(reason: String)

var body: Body = null
var mood := ""
var face := ""
var blush := 0.0

var _left := DURATION
var _check_left := 0.0
var _done := false
var _applied_face := false


func _ready() -> void:
	if body == null or not body.live() or face.is_empty() \
			or not ActFace.valid_face(face, Face.line_faces()):
		queue_free()
		return
	body.set_flag("unfplap_mood_face", true)
	_apply_face()
	_apply_blush()


## One act fixed step: age the hold, re-check the mood and re-apply the face. The face part calls
## this while it holds the node; a node outside the tree ticks nothing, as the engine did.
func tick(delta: float) -> void:
	if _done or not is_inside_tree():
		return
	if body == null or not body.live():
		_finish("invalid")
		return
	_left -= delta
	_check_left -= delta
	if _left <= 0.0:
		_finish("duration")
		return
	if _check_left <= 0.0:
		_check_left = MOOD_CHECK_SECONDS
		if not _mood_still_ours():
			_finish("mood")
			return
	_apply_face()
	_apply_blush()


func _apply_face() -> void:
	var face_view := body.face() if body != null else null
	if face_view != null:
		_applied_face = face_view.apply_face(face)


func _apply_blush() -> void:
	if blush <= 0.0:
		return
	var face_view := body.face() if body != null else null
	if face_view != null:
		face_view.sustain_blush(blush)


## Her AI can commit a newer mood in a later reply. The face must not outlive the note it shows.
func _mood_still_ours() -> bool:
	if mood.is_empty():
		return true
	var id := body.relationship_id() if body != null else ""
	if id.is_empty():
		return true
	var committed := World.director().impression_mood(id)
	if committed.is_empty():
		return true
	return committed == mood


func _clear_face() -> void:
	if not _applied_face or body == null:
		return
	var face_view := body.face()
	if face_view != null:
		face_view.clear_face(face)


func _finish(reason := "") -> void:
	if _done:
		return
	_done = true
	_clear_face()
	if body != null:
		body.set_flag("unfplap_mood_face", false)
	finished.emit(reason)
	queue_free()


func _exit_tree() -> void:
	if _done:
		return
	_done = true
	_clear_face()
	if body != null:
		body.set_flag("unfplap_mood_face", false)
	finished.emit("exit")
