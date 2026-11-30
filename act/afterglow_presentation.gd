extends RefCounted
## The held afterglow's presentation and close window. The Afterglow state applies the row; Finish
## commits the close history once it has the verdict. This part lives with the Act, not after it.

const Types := preload("../shared/types.gd")
const FACE := preload("face/face.gd")
const REACTIONS := preload("reactions/reactions.gd")
const HISTORY := preload("../history/api.gd")
const POSE_VIEW := preload("../shared/pose_view.gd")
const ACT_HISTORY := preload("../shared/act_history.gd")
const WORLD := preload("../world/api.gd")
static var L := preload("../shared/log.gd").L("act/afterglow_presentation")

## The close window only exists in the standing afterglow.
const STAY_CLOSE_SECONDS := 8.0
const STAY_CLOSE_CARESS_SECONDS := 2.5


## The afterglow row: the tail target and flick count and the wing fold. The HUD state comes from
## the live state name, not from this row.
class Presentation extends RefCounted:
	var tail_target: float
	var tail_flicks: int
	var wings: bool


	func _init(standing: bool) -> void:
		tail_target = 0.55 if standing else 0.35
		tail_flicks = 2
		wings = true


## The act the close reward records.
var pony_id := ""
var event_id := ""
## The live pose view: its afterglow profile owns the close-window decision and its family the
## presentation row.
var view: POSE_VIEW = null
## The close window's own collaborators. An unbound part (a pure suite) skips the presentation.
var face: FACE = null
var reactions: REACTIONS = null
var history: HISTORY = null
## Hands' caress signal; the close window counts its time.
var caress_active := Callable()

## Whether this pose's afterglow profile opens a close window.
var close_window := false
var close_left := 0.0
var close_caress_seconds := 0.0
var close_rewarded := false
## True only when the standing close window earned its caress reward.
var close_caress_earned := false
## The close history is written once, when Finish has the verdict.
var _close_committed := false


## The phase's act collaborators, handed over once by the Act node; an unwired part (a pure suite)
## skips the close presentation.
func wire(face_in: FACE, reactions_in: REACTIONS, history_in: HISTORY) -> void:
	face = face_in
	reactions = reactions_in
	history = history_in


## The act the close reward records.
func set_act(pony_id_in: String, event_id_in: String) -> void:
	pony_id = pony_id_in
	event_id = event_id_in


## Carry the pose view into the afterglow. The Act node binds it once per act.
func bind_view(view_in: POSE_VIEW) -> void:
	view = view_in


## Start a fresh afterglow for the live view. The row's `afterglow.close_window` opens the close
## window immediately. Only a standing profile opens one; the bed holds without.
func begin() -> void:
	close_window = bool(view.afterglow_row.get("close_window", false)) if view != null else false
	close_caress_seconds = 0.0
	close_rewarded = false
	close_caress_earned = false
	_close_committed = false
	close_left = STAY_CLOSE_SECONDS if close_window else 0.0


## The afterglow row the state applies: tail, flicks and wings. Tail targets follow the active view
## family, not the act's start pose.
func presentation() -> Presentation:
	return Presentation.new(view != null and str(view.family) == "standing")


## Count caress time and run the close window down. The window opens in `begin()`.
func close_tick(delta: float) -> void:
	if view == null or str(view.family) != "standing":
		return
	if not close_window or close_left <= 0.0:
		return
	if caress_active.is_valid() and bool(caress_active.call()):
		close_caress_seconds += delta
	close_left = maxf(0.0, close_left - delta)
	if close_left <= 0.0:
		_finish_close()


func _finish_close() -> void:
	if close_rewarded:
		return
	close_rewarded = true
	close_left = 0.0
	close_caress_earned = close_caress_seconds >= STAY_CLOSE_CARESS_SECONDS
	L.debug("stay close caressed=%s caress_seconds=%.1f", [
		str(close_caress_earned), close_caress_seconds])
	if is_instance_valid(face):
		face.set_face(0.9, FACE.AFTERGLOW_CLOSE_LIDS)
	if is_instance_valid(reactions):
		reactions.hearts_burst()


## The close window's history. Finish calls this once the verdict exists; the face and hearts
## already presented at the close itself.
func commit_close(summary: Types.ActSummary) -> void:
	if not close_rewarded or _close_committed:
		return
	_close_committed = true
	var reward := summary != null and summary.reward
	var caressed := close_caress_earned
	if is_instance_valid(WORLD.world_root()) and is_instance_valid(history):
		var impression := HISTORY.Impression.new()
		impression.id = pony_id
		impression.event_id = event_id
		impression.slot = HISTORY.ImpressionSlot.STAY_CLOSE
		impression.mood = "happy" if reward else ""
		impression.romance = 1 if reward and caressed else 0
		history.commit(impression)
	if not reward and caressed:
		var rows: Dictionary = WORLD.mods().state(ACT_HISTORY.MOD_ID).rows
		if ACT_HISTORY.repair(rows, pony_id, 1, ACT_HISTORY.day_now()):
			WORLD.mods().save()


## Leaving afterglow early closes the window without a reward.
func cancel_close() -> void:
	if close_rewarded:
		return
	close_left = 0.0
	close_caress_seconds = 0.0


func hint() -> String:
	if close_left > 0.0:
		return "Stay close · %ds · caress" % int(ceil(close_left))
	if close_rewarded:
		return "She seems content."
	return ""
