extends RefCounted
## The act's post-act part: the aftercare beat, the tail tuck decision, the afterglow row and the
## held close window. The Afterglow state owns the phase; this part owns what keeps running after
## the pair, and hands the aftercare beat a child node that outlives the Act.

const Types := preload("../shared/types.gd")
const SUMMARY := preload("summary/part.gd")
const BEAT := preload("../shared/face_beat.gd")
const FACE := preload("face/face.gd")
const REACTIONS := preload("reactions/reactions.gd")
const HUD := preload("../hud/api.gd")
const HISTORY := preload("../history/api.gd")
const POSE_VIEW := preload("../shared/pose_view.gd")
const TAIL := preload("pose/tail_pose.gd")
const WORLD := preload("../world/api.gd")
const ACT_HISTORY := preload("../shared/act_history.gd")
const LOG := preload("../shared/log.gd")

## The close window only exists in the standing afterglow.
const STAY_CLOSE_SECONDS := 8.0
const STAY_CLOSE_CARESS_SECONDS := 2.5
## The aftercare node's name, so a second start does not stack a second beat on the body.
const BEAT_NAME := "UnfplapAftercare"


## The post-act decision: the tail tuck after a partner stop, or the earned aftercare beat.
## The post-act face reads the same values.
class PostAct extends RefCounted:
	## After a partner stop she keeps her tail tucked and gets no aftercare beat.
	var tail_tuck := false
	## The aftercare body language: a healthy summary, or a satisfied meter over her threshold.
	var body_language := false
	var stopped := false
	var satisfied := 0.0
	var aftercare_min := 0.0
	var has_summary := false

	## The face facade's context for the post-act face. The summary is carried only when the act
	## had one.
	func face_context(summary: Types.ActSummary, tolerance: String) -> BEAT:
		var context := BEAT.new()
		context.stopped = stopped
		context.satisfied = satisfied
		context.aftercare_min = aftercare_min
		if has_summary and summary != null:
			var value := BEAT.Summary.new()
			value.present = true
			value.stopped = stopped
			value.tolerance = tolerance
			value.severe = summary.severe
			value.early = summary.ending == Types.FinishReason.EARLY
			value.grade = summary.grade
			value.mood = summary.mood
			value.reward = summary.reward
			value.positive = summary.positive
			context.summary = value
		return context


## The afterglow presentation row: the tail target and flick count, the HUD state and the wings.
class Presentation extends RefCounted:
	var tail_target := 0.35
	var tail_flicks := 0
	var hud_state := "Afterglow"
	var wings := false


## The ten-second aftercare beat. It is parented to the mare's body and driven by a tween, so it
## outlives the Act without an engine frame callback in this module.
class Beat extends Node:
	const DURATION := 10.0
	const FADE := 0.6
	const OWNER := "unfplap:aftercare"
	## Aftercare keeps the tail raised straight (no aside), with smaller periodic flicks.
	const TAIL_LIFT := 0.34
	const TAIL_FLICK_AMPLITUDE := 0.55
	const FLICK_MIN := 1.4
	const FLICK_MAX := 2.4

	var pony: Node3D = null
	var body_language := true

	var _done := false
	var _fading := false
	var _elapsed := 0.0
	var _nav: Node = null
	var _nav_owner := ""
	var _nav_wander := true
	var _tail: TAIL = null
	var _flick_clock := 0.0


	## Start the beat: the mark, the tail, the navigator hold and the one tween.
	func run() -> void:
		if _done:
			return
		if not is_instance_valid(pony) or not pony.is_inside_tree():
			_finish()
			return
		pony.set_meta("sex_aftercare", true)
		if body_language:
			var hair := WORLD.pony(pony).hair_skeleton()
			if hair != null:
				_tail = TAIL.new()
				_tail.name = "UnfplapAftercareTail"
				_tail.mare = pony
				_tail.aside_angle = 0.0
				_tail.lift_angle = TAIL_LIFT
				_tail.flick_amplitude = TAIL_FLICK_AMPLITUDE
				_tail.amount = 0.0
				_tail.target_amount = 1.0
				hair.add_child(_tail)
				_flick_clock = randf_range(FLICK_MIN, FLICK_MAX)
		var lease := WORLD.navigator(pony)
		_nav = lease.node()
		if _nav != null:
			_nav_owner = lease.owner()
			_nav_wander = lease.wander()
			lease.stay()
			lease.set_owner(OWNER)
			lease.set_wander(false)
		var tween := create_tween()
		tween.tween_method(_step, 0.0, DURATION + FADE, DURATION + FADE)
		tween.tween_callback(_finish)


	## A new act, or a teardown, ends the beat early and gives the navigator back.
	func stop() -> void:
		_finish()


	func _step(elapsed: float) -> void:
		if _done:
			return
		var dt := clampf(elapsed - _elapsed, 0.0, 0.1)
		_elapsed = elapsed
		if not is_instance_valid(pony) or not pony.is_inside_tree():
			_finish()
			return
		if elapsed >= DURATION:
			if not _fading:
				_fading = true
				if is_instance_valid(_tail):
					_tail.target_amount = 0.0
			return
		_hold_nav()
		_flick_clock -= dt
		if _flick_clock <= 0.0 and is_instance_valid(_tail):
			_tail.flick(1)
			_flick_clock = randf_range(FLICK_MIN, FLICK_MAX)


	func _hold_nav() -> void:
		if _nav == null or not is_instance_valid(_nav):
			return
		var lease := WORLD.navigator(pony)
		if lease.owner() != OWNER:
			lease.stay()
			lease.set_owner(OWNER)
			lease.set_wander(false)


	func _finish() -> void:
		if _done:
			return
		_done = true
		if is_instance_valid(pony):
			pony.remove_meta("sex_aftercare")
			if _nav != null and is_instance_valid(_nav):
				var lease := WORLD.navigator(pony)
				if lease.owner() == OWNER:
					lease.set_owner(_nav_owner)
					lease.set_wander(_nav_wander)
		_nav = null
		if is_instance_valid(_tail):
			_tail.queue_free()
			_tail = null
		queue_free()


## The act the close reward records.
var pony_id := ""
var event_id := ""
## The live pose view: its afterglow profile owns the close-window decision and its family the
## presentation row.
var view: POSE_VIEW = null
## The phase's act collaborators, wired once by the Afterglow state. The close reward writes
## through them; an unbound part (a pure suite) skips the presentation.
var face: FACE = null
var reactions: REACTIONS = null
var hud: HUD = null
var history: HISTORY = null
## Hands' caress signal; the close window counts its time.
var caress_active := Callable()

## Whether this pose's afterglow profile opens a close window.
var close_window := false
## One short private afterglow beat, rolled once when the afterglow begins. Empty means silence.
var beat := ""
var close_left := 0.0
var close_caress_seconds := 0.0
var close_rewarded := false
## True only when the standing close window earned its caress reward.
var close_caress_earned := false
## True when the summary of the act being held is a positive one.
var positive := false
## The live aftercare node the body parents, or null. It frees itself after its beat.
var _aftercare: Beat = null


## The phase's act collaborators, handed over once by the Afterglow state; an unwired part
## (a pure suite) skips the presentation.
func wire(face_in: FACE, reactions_in: REACTIONS, hud_in: HUD, history_in: HISTORY) -> void:
	face = face_in
	reactions = reactions_in
	hud = hud_in
	history = history_in


## The act the close reward records.
func set_act(pony_id_in: String, event_id_in: String) -> void:
	pony_id = pony_id_in
	event_id = event_id_in


## Carry the pose view into the afterglow. The Afterglow state binds it once per act.
func bind_view(view_in: POSE_VIEW) -> void:
	view = view_in


## Start a fresh afterglow for the live view. The row's `afterglow.close_window` opens the close
## window immediately. Only a standing profile opens one; the bed holds without.
func begin(summary: Types.ActSummary) -> void:
	close_window = bool(view.afterglow_row.get("close_window", false)) if view != null else false
	beat = SUMMARY.afterglow_beat(summary, randf())
	close_caress_seconds = 0.0
	close_rewarded = false
	close_caress_earned = false
	positive = summary.reward
	close_left = STAY_CLOSE_SECONDS if close_window else 0.0


## The afterglow row the state applies: tail, flicks, HUD state, wings.
## Tail targets follow the active view family, not the act's start pose.
func presentation() -> Presentation:
	var standing := view != null and str(view.family) == "standing"
	var row := Presentation.new()
	row.tail_target = 0.55 if standing else 0.35
	row.tail_flicks = 2
	row.wings = true
	return row


## Write the row's HUD state. The pose settle, the tail and the wings belong to the Afterglow
## state, which owns the pose part and the wing owner.
func apply_hud() -> void:
	if is_instance_valid(hud):
		hud.set_state(presentation().hud_state)


## Clear every value for the next act. The collaborators stay.
func reset() -> void:
	close_window = false
	beat = ""
	close_left = 0.0
	close_caress_seconds = 0.0
	close_rewarded = false
	close_caress_earned = false
	positive = false


## The after-act decision. A partner stop keeps the tail tucked; otherwise the healthy summary,
## or a satisfied meter over her aftercare threshold, gives the aftercare beat its body language.
func post_act(stopped: bool, satisfied: float, aftercare_min: int,
		summary_present: bool, summary_positive: bool) -> PostAct:
	var plan := PostAct.new()
	plan.stopped = stopped
	plan.satisfied = satisfied
	plan.aftercare_min = float(aftercare_min)
	plan.tail_tuck = stopped
	plan.has_summary = summary_present
	var healthy := summary_positive if summary_present else satisfied >= plan.aftercare_min
	plan.body_language = not stopped and healthy and satisfied >= plan.aftercare_min
	return plan


## Parent the aftercare node to the body, so it survives the Act. Returns false when there is
## nothing to host: the body is gone or a node is already running.
func start_aftercare(pony: Node3D, plan: PostAct) -> bool:
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		return false
	if is_instance_valid(_aftercare):
		return false
	if pony.get_node_or_null(BEAT_NAME) != null:
		return false
	var node := Beat.new()
	node.name = BEAT_NAME
	node.pony = pony
	node.body_language = plan.body_language
	pony.add_child(node)
	_aftercare = node
	node.run()
	return true


## Drop the running aftercare node and the pony's aftercare mark. The node restores its own
## navigator lease; the mark is cleared here because a start may replace the node before it runs.
func clear_post_act(pony: Node3D = null) -> void:
	if is_instance_valid(_aftercare):
		_aftercare.stop()
	_aftercare = null
	if is_instance_valid(pony) and pony.has_meta("sex_aftercare"):
		pony.remove_meta("sex_aftercare")


## Count caress time and run the close window down. The window opens in `begin()`.
func close_tick(delta: float) -> void:
	if not close_window or close_left <= 0.0:
		return
	if caress_active.is_valid() and bool(caress_active.call()):
		close_caress_seconds += delta
	close_left = maxf(0.0, close_left - delta)
	if close_left <= 0.0:
		_finish_close()


## One Afterglow frame: the close window counts.
func phase_tick(delta: float, standing: bool) -> void:
	if standing:
		close_tick(delta)


func _finish_close() -> void:
	if close_rewarded:
		return
	close_rewarded = true
	close_left = 0.0
	var caressed := close_caress_seconds >= STAY_CLOSE_CARESS_SECONDS
	close_caress_earned = caressed
	LOG.debug("stay close reward caressed=%s positive=%s caress_seconds=%.1f", [
		str(caressed), str(positive), close_caress_seconds])
	_reward(caressed, positive)


## The close window's reward. The window decided it; the bound face, reactions and the history
## handle present it, and the history writes one impression and one repair.
func _reward(caressed: bool, reward: bool) -> void:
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
	if is_instance_valid(face):
		face.set_face(0.9, FACE.AFTERGLOW_CLOSE_LIDS)
	if is_instance_valid(reactions):
		reactions.hearts_burst()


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
