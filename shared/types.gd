extends RefCounted
## Types shared by the redesign. Must be imported as `const Types = ...`.
## Nothing here reads a service; a service never imports another service's internals.

## Who brought the act. A value domain, not a state identity.
enum Initiator { PLAYER, MARE }

## Why Finish was entered. A value domain; the state itself is the class.
enum FinishReason { COMPLETED, STOPPED, EARLY, ABORTED }


## What an initiator hands to `act_lock`. The offer stage lives outside the Act.
class ActStartRequest extends RefCounted:
	var initiator := Initiator.PLAYER
	var mare: Node
	var mare_id := ""
	var event_id := ""
	var serial := 0
	var pose := ""
	var source := ""
	## The bed or couch the act is placed on, or null for a standing act.
	var bed: Variant = null
	var is_private := false
	## The mare's ask produced a yes. The player's press is its own agreement.
	var agreed := false


## One act-ready mare: her id, her live body and the per-mare node handles.
class ActReady extends RefCounted:
	var id := ""
	var body: Node3D
	var initiator: Node
	var anatomy: Node
	var heat: Node


## What one act's readiness counted, taken once when the act produces its verdict. Readiness is the
## only writer and the summary reads it afterwards; the dislike map is handed over as a copy, so a
## live act can never change a score.
class ActMeter extends RefCounted:
	## The scoring counters, one per thing the grade rewards or punishes.
	var thrusts: int
	var pony_climaxes: int
	var talk_liked: int
	var talk_dislikes: int
	var touches_liked: int
	var touch_dislikes: Dictionary
	var player_lines: int
	var intensity_total: int
	var intensity_right: int
	var pattern_total: int
	var pattern_right: int

	## The peak's inputs: how strongly the act landed, how much of it matched, and what he last said.
	var peak_satisfaction: float
	var both_matches: int
	var dislikes: int
	var liked_touch: int
	var liked_talk: int
	var player_talk: String


## The act facts the summary scores. The Act fills one record and the summary reads it once.
class ActMetrics extends RefCounted:
	var pony_id := ""
	var event_id := ""
	var serial := 0
	## The ended mark. Afterglow writes COMPLETED when the act reaches its close; Finish writes
	## its own reason for a route that never got there. ABORTED means no graded end yet.
	var ending := FinishReason.ABORTED
	var seconds := 0.0
	var act_spoken_at := 0.0
	var meter: ActMeter
	var last_line := ""
	var last_line_at := 0.0
	var form_id := ""
	var forms: Array[String] = []
	var player_pony := false
	var heat := false
	var aftercare_min := 0
	var cue_gap := 0.0


## The Act's verdict and wording. History stores it; nothing else copies out of it.
class ActSummary extends RefCounted:
	var pony_id := ""
	var event_id := ""
	var ending := FinishReason.COMPLETED
	var skipped := true
	var grade := "neutral"
	var quality := 0.0
	var positive := false
	var reward := false
	var romance := 0
	var mood := "neutral"
	var severe := false
	var reasons: Array[String] = []
	var right := 0
	var total := 0
	var text := ""
	var thought := ""
	var wants := ""
	var peak_text := ""
	var peak_score := 0.0
