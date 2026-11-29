extends RefCounted
## The post-act part's own records: the tail/aftercare decision and the afterglow presentation row.
## The aftercare beat node and its behaviour stay in `act/aftercare.gd`.

const Types := preload("../../shared/types.gd")
const BEAT := preload("../../shared/face_beat.gd")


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
