extends RefCounted
## Types shared by the redesign. Must be imported as `const Types = ...`.
## Nothing here reads a service; a service never imports another service's internals.

## The readiness record the Act fills and the summary reads.
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")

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
	var meter: ACT_METER
	var last_line := ""
	var last_line_at := 0.0
	var pose := ""
	var source := ""
	var is_private := false
	var form_id := ""
	var forms: Array[String] = []
	var player_pony := false
	var heat := false
	var aftercare_min := 0
	var cue_gap := 0.0
	var peak_score := 0.0
	var peak_text := ""


## The Act's verdict and wording. History stores it; nothing else copies out of it.
class ActSummary extends RefCounted:
	var pony_id := ""
	var event_id := ""
	var serial := 0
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
	var checks: Dictionary[String, bool] = {}
	var right := 0
	var total := 0
	var text := ""
	var thought := ""
	var wants := ""
	var hud := ""
	var slot := ""
	var peak_text := ""
	var peak_score := 0.0
	var pose := ""
	var source := ""
	var is_private := false
	var form_id := ""
	var forms: Array[String] = []
	var duration_s := 0.0
	var thrusts := 0
	var climaxes := 0
	var player_pony := false
	var heat := false
	var aftercare_min := 0
