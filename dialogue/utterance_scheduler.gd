extends RefCounted
## One instance per act: which cue may become a line, and which line owns the slot.
## Reaction lines take the same slot but skip the pacing gates.
## No scene or director access; the dialogue facade does the talking. The bands and the cue words
## are the shared cue table, so the act's readiness part and the dialogue read one set of values.

const UTTERANCE := preload("res://mods/unfplap/dialogue/utterance.gd")
const CUE := preload("res://mods/unfplap/shared/utterance_cue.gd")

var cue_gap: float
## Pacing fields the debug settings override; the runtime pushes them when an act opens and on
## a live edit.
var base_stable_s: float
var override_stable_s: float
var utterance_gap_s: float
var demand_gap_s: float
var demand_repeat_s: float
var max_age_s: float
var release_hold_s: float
## Why the last `admit_cue()` call returned false, for the runtime's debug log.
var last_reason := ""

var _last_cue_seen := ""
var _cue_changed_at := -1000.0
var _last_cue_text := ""
var _last_cue_line_at := -1000.0
var _last_utterance_at := -1000.0
var _last_demand_text := ""
var _last_demand_at := -1000.0
var _pending_key := ""
var _pending_kind := ""
var _pending_cue := ""
var _pending_until := 0.0
var _pending_at := 0.0
var _pending_override := false
var _done_key := ""
var _done_at := 0.0


func reset(now: float, gap: float) -> void:
	cue_gap = clampf(gap, CUE.CUE_GAP_MIN_S, CUE.CUE_GAP_MAX_S)
	_last_cue_seen = ""
	_cue_changed_at = now
	_last_cue_text = ""
	_last_cue_line_at = -1000.0
	_last_utterance_at = -1000.0
	_last_demand_text = ""
	_last_demand_at = -1000.0
	last_reason = ""
	_clear_slot()


## Her readiness band, from the shared cue table.
static func mood_for(readiness: float, overwhelmed: float) -> String:
	return CUE.mood_for(readiness, overwhelmed)


## The base cue text from the shared cue table.
static func base_cue(preferences: Dictionary, overwhelmed: float, readiness: float,
		intensity: String, pattern: String) -> String:
	return CUE.base_cue(preferences, overwhelmed, readiness, intensity, pattern)


static func is_demand(text: String) -> bool:
	return UTTERANCE.is_demand(text)


## True when no line owns the slot and none is waiting out its release hold.
func channel_free() -> bool:
	return _pending_key.is_empty() and _done_key.is_empty()


## Track when the visible cue last changed. Call every ACTIVE tick before `admit_cue`.
func observe_cue(now: float, cue: String) -> void:
	if cue == _last_cue_seen:
		return
	_last_cue_seen = cue
	_cue_changed_at = now


## Demand lines get the longer budget and a same-text repeat lock. Non-demands only use the
## shared utterance gap.
func demand_blocked(cue: String, now: float) -> bool:
	if not is_demand(cue):
		return false
	if now - _last_demand_at < demand_gap_s:
		return true
	return cue == _last_demand_text and now - _last_demand_at < demand_repeat_s


## Whether a cue may become a line. Pure: call `note_cue_queued` only after the director accepts.
## `last_reason` holds the blocking gate for the runtime's debug log.
func admit_cue(now: float, cue: String, is_override: bool) -> bool:
	last_reason = ""
	if not channel_free():
		last_reason = "channel"
		return false
	if cue == _last_cue_text:
		last_reason = "repeat"
		return false
	var stable := override_stable_s if is_override else base_stable_s
	if now - _cue_changed_at < stable:
		last_reason = "stable"
		return false
	if now - _last_cue_line_at < cue_gap:
		last_reason = "cue_gap"
		return false
	if now - _last_utterance_at < utterance_gap_s:
		last_reason = "utterance_gap"
		return false
	if demand_blocked(cue, now):
		last_reason = "demand"
		return false
	return true


func note_cue_queued(now: float, key: String, cue: String, demand: bool, is_override := false) -> void:
	_last_cue_text = cue
	_last_cue_line_at = now
	_last_utterance_at = now
	if demand:
		_last_demand_text = cue
		_last_demand_at = now
	_begin_slot(key, "cue", cue, now + max_age_s)
	_pending_override = is_override
	_pending_at = now


## Reactions always take the slot; they are not paced like cues, but they reset the shared gap so
## a cue does not follow immediately.
func note_reaction_queued(now: float, key: String, cue: String, until: float) -> void:
	_last_utterance_at = now
	_begin_slot(key, "reaction", cue, until)
	_pending_override = false
	_pending_at = now


func pending_key() -> String:
	return _pending_key


func pending_kind() -> String:
	return _pending_kind


func pending_until() -> float:
	return _pending_until


func pending_since() -> float:
	return _pending_at


func pending_cue() -> String:
	return _pending_cue


func pending_override() -> bool:
	return _pending_override


## The delivered row is observed every frame, so only the first report sets the finish clock; a
## later repeat must not restart the release hold.
func note_finished(now: float, key: String) -> void:
	if key.is_empty() or key != _pending_key:
		return
	if _done_key == key:
		return
	_done_key = key
	_done_at = now


func release_ready(now: float) -> bool:
	return not _done_key.is_empty() and now - _done_at >= release_hold_s


func release() -> void:
	_clear_slot()


## The key whose age has run out, or "" while it is still fresh. The runtime decides whether the
## row is safe to drop (queued or generating) or must be left alone (already speaking).
func expired_key(now: float) -> String:
	if _pending_key.is_empty() or now <= _pending_until:
		return ""
	return _pending_key


func drop_pending() -> void:
	_clear_slot()


func _begin_slot(key: String, kind: String, cue: String, until: float) -> void:
	_pending_key = key
	_pending_kind = kind
	_pending_cue = cue
	_pending_until = until
	_done_key = ""
	_done_at = 0.0


func _clear_slot() -> void:
	_pending_key = ""
	_pending_kind = ""
	_pending_cue = ""
	_pending_until = 0.0
	_pending_at = 0.0
	_pending_override = false
	_done_key = ""
	_done_at = 0.0
