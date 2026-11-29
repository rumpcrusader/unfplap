extends RefCounted
## The act's readiness part: one act's measured stroke, her satisfaction, mood and cue, the climax
## count, the distress the tolerance tier reads, the touch/talk input and the metrics counters.
## Progress owns one; it has no scene, no node and no service.
##
## Progress owns the act's climax phase; this part only hears `begin_climax`/`end_climax` and
## pauses its score there. The scoring window opens with `activate`: before it warmth lands but no
## stroke scores, and no close or climax cue is raised.
##
## The stroke tracker is the one authority on depth. The mouse, the auto stroke and the anatomy
## bridge all feed `thrust`/`set_penetration` and receive the events those closed, so presentation
## never recomputes a stroke.

const Types := preload("../../shared/types.gd")
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const CUE := preload("res://mods/unfplap/shared/utterance_cue.gd")
const TOLERANCE := preload("res://mods/unfplap/act/readiness/tolerance.gd")
const THRUST_STATE := preload("res://mods/unfplap/act/readiness/thrust_state.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

const READINESS_MAX := 100.0
const PONY_CLIMAX_AT := READINESS_MAX
const THRUST_HEAT_BOTH := 1.4
const THRUST_HEAT_ONE := 0.7
const THRUST_HEAT_NONE := 0.0
const HEAT_READINESS := 1.6
const RECEPTIVE_BOOST := 1.25
const THRUST_SCORE_MIN_INTERVAL := 0.2
## A liked touch or talk stops helping once the meter is this warm: past it only the stroke moves
## her, so the act cannot be finished by hands and words alone.
const ASSIST_CAP := 60.0
const TOUCH_HEAT := 6.0
const TALK_HEAT := 6.0
## How long a stroke's depth and tempo stay on her cue after the last one.
const STROKE_MEMORY_S := 1.2
## The run-down after the act: the meter falls linearly while the afterglow reads it.
const DRAIN_SECONDS := 30.0

static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The counter record the Act's metrics hold. It starts as this part's own so a detached read
## before `start` is still typed; `start` adopts the Act's record when it has one.
var _meter := ACT_METER.new()
var _preferences: Dictionary = {}
var _want_intensity := "firm"
var _want_pattern := "steady"
## The three live reads the act hands this part: his visible shaft length, the pose family and
## whether she is in heat. With none of them the reach is the nominal shaft, the pose family is
## detached and she is not in heat.
var _in_heat := Callable()
var _started := false
var _active := false
var _in_climax := false
var _ended := false
## The part's own clock, advanced by `tick`: the stroke tracker, the cooldowns and the cue age
## read it, so no caller has to hand a time in.
var _clock := 0.0
var _satisfaction := 0.0
var _mood := "warming"
var _cue_text := ""
var _cue_override := false
var _overwhelmed := false
var _distress := 0.0
var _last_dislike := ""
var _seeks_touch := false
var _seeks_talk := false
var _last_intensity := ""
var _last_pattern := ""
var _last_touch := ""
var _last_talk := ""
var _depth := 0.0
var _penetration_m := 0.0
var _up_is_deep := false
var _travel := 0.0
var _reach_m := 0.0
var _shaft_m := 0.0
var _strength := 0.0
var _rate := 0.0
var _seconds_since_stroke := 0.0
var _drain_rate := 0.0
var _overwhelmed_left := 0.0
var _receptive_until := 0.0
var _cue_until := 0.0
var _last_stroke_at := -1000.0
var _last_thrust_score_at := -1000.0
var _last_touch_at := -1000.0
var _last_talk_at := -1000.0
var _close_notified := false
var _close_pending := false
var _climax_signalled := false
var _climax_pending := false
var _overwhelmed_pending := false
var _warning_stage := 0
var _stopped := false
## The cue the Act last heard; a direct cue writes the presentation ahead of it.
var _published_mood := ""
var _published_text := ""
var _published_override := false
var _cue_changed_pending := false
var _last_stroke: Dictionary = {}
var _stroke_window: Array[Dictionary] = []
var _impacts: Array[float] = []
var _tolerance: TOLERANCE = null
## Debug: one stroke row a second, so a bed act's missing depth is a number rather than a guess.
var _row_at := 0.0
## The act's stroke and penetration state. Its tracker is the only stroke authority.
var _thrust := THRUST_STATE.new()


## The act's live reads, wired once by Progress. An invalid read falls back to the nominal shaft,
## a detached reach and no heat boost, which is the detached state a suite builds.
func _init(shaft: Callable = Callable(), pose_family: Callable = Callable(),
		in_heat: Callable = Callable()) -> void:
	_thrust.shaft_length = shaft
	_thrust.pose_family = pose_family
	_in_heat = in_heat


## Start one act: her stored preferences, a clean meter and the tracker at rest. No scoring yet;
## the tolerance meter already runs from here. The Act's metrics record is adopted when it has one.
func start(id: String, metrics: Types.ActMetrics) -> void:
	if metrics != null:
		if metrics.meter == null:
			metrics.meter = _meter
		else:
			_meter = metrics.meter
	_preferences = PREFERENCES.resolve(C.char(id).preferences)
	_want_intensity = str(_preferences.get("intensity", "firm"))
	_want_pattern = str(_preferences.get("pattern", "steady"))
	_seeks_touch = PREFERENCES.seeks_touch(_preferences)
	_seeks_talk = PREFERENCES.seeks_talk(_preferences)
	_started = true
	_active = false
	_in_climax = false
	_ended = false
	_clock = 0.0
	_satisfaction = 0.0
	_mood = "warming"
	_cue_text = ""
	_cue_override = false
	_overwhelmed = false
	_distress = 0.0
	_last_dislike = ""
	_last_intensity = ""
	_last_pattern = ""
	_last_touch = ""
	_last_talk = ""
	_strength = 0.0
	_rate = 0.0
	_seconds_since_stroke = 0.0
	_drain_rate = 0.0
	_overwhelmed_left = 0.0
	_receptive_until = 0.0
	_cue_until = 0.0
	_last_stroke_at = -1000.0
	_last_thrust_score_at = -1000.0
	_last_touch_at = -1000.0
	_last_talk_at = -1000.0
	_close_notified = false
	_close_pending = false
	_climax_signalled = false
	_climax_pending = false
	_overwhelmed_pending = false
	_warning_stage = 0
	_stopped = false
	_published_mood = ""
	_published_text = ""
	_published_override = false
	_cue_changed_pending = false
	_last_stroke.clear()
	_stroke_window.clear()
	_impacts.clear()
	_row_at = 0.0
	_reset_meter()
	_tolerance_controller().reset(_want_tolerance())
	_thrust.reset()
	_sync_scale()


## The pose settled; the scoring window opens.
func activate() -> void:
	if _started and not _ended:
		_active = true


## His hand moved by this share of his reach. The strokes it bottomed or closed come back for the
## act's fan-out; the scoring, the impacts and the counters happen here.
func thrust(move: float) -> Array[THRUST_STATE.StrokeEvent]:
	var events: Array[THRUST_STATE.StrokeEvent] = []
	if not _live() or is_zero_approx(move):
		return events
	events = _thrust.move(move, _clock)
	_after_move(events)
	return events


## Put him at this physical penetration, from a hand or the anatomy bridge. Same events and same
## scoring as `thrust`, in metres.
func set_penetration(meters: float) -> Array[THRUST_STATE.StrokeEvent]:
	var events: Array[THRUST_STATE.StrokeEvent] = []
	if not _live():
		return events
	events = _thrust.set_penetration(meters, _clock)
	_after_move(events)
	return events


## One real touch, already applied by the hands part: `caress`, `kiss` or `smack`. A held caress
## calls this once per touch interval, never per frame, or every frame would erase all distress.
func touch(kind: String) -> void:
	if not _scoring():
		return
	if _prefers("dislikes", kind):
		_meter.touch_dislikes[kind] = int(_meter.touch_dislikes.get(kind, 0)) + 1
		_observe_dislike(kind)
	elif _prefers("touch", kind):
		_observe_like(kind)
	var now := _clock
	# One shared scoring cooldown: alternating caress/kiss/smack must not bypass the cap.
	if now - _last_touch_at < C.touch_cooldown_seconds:
		return
	_last_touch_at = now
	_last_touch = kind
	if _prefers("touch", kind):
		_meter.touches_liked += 1
		_meter.liked_touch += 1
		_write_cue("She likes that." if _satisfaction < ASSIST_CAP
			else "She needs more than your hands.", C.override_seconds)
		_receptive_until = now + C.receptive_seconds
		if _satisfaction < ASSIST_CAP:
			heat(minf(TOUCH_HEAT, ASSIST_CAP - _satisfaction))
		LOG.debug("touch like kind=%s readiness=%.0f", [kind, _satisfaction])
	elif _prefers("dislikes", kind):
		_meter.dislikes += 1
		heat(-TOUCH_HEAT)
		_overwhelmed_left = C.overwhelmed_seconds
		_overwhelmed = _overwhelmed_left > 0.0
		_write_cue("She doesn't like that.", C.override_seconds)
		_overwhelmed_pending = true
		LOG.debug("touch dislike kind=%s readiness=%.0f", [kind, _satisfaction])
	# A neutral touch sets no override; the live base cue stays on screen.


## The player's own words; her preference taxonomy stays in here.
func talk(text: String) -> void:
	if not _scoring():
		return
	var line := text.strip_edges()
	if not line.is_empty():
		_meter.player_talk = line
		_meter.player_lines += 1
	var category := PREFERENCES.classify_talk(text)
	if category.is_empty():
		return
	if _prefers("dislikes", category):
		_meter.talk_dislikes += 1
		_observe_dislike(category)
	elif _prefers("talk", category):
		_observe_like(category)
	var now := _clock
	if now - _last_talk_at < C.talk_cooldown_seconds:
		return
	_last_talk_at = now
	_last_talk = category
	if _prefers("talk", category):
		_meter.talk_liked += 1
		_meter.liked_talk += 1
		_write_cue("She likes that." if _satisfaction < ASSIST_CAP
			else "She needs you to move.", C.override_seconds)
		_receptive_until = now + C.receptive_seconds
		if _satisfaction < ASSIST_CAP:
			heat(minf(TALK_HEAT, ASSIST_CAP - _satisfaction))
		LOG.debug("talk like category=%s readiness=%.0f", [category, _satisfaction])
	elif _prefers("dislikes", category):
		_meter.dislikes += 1
		heat(-TALK_HEAT)
		_overwhelmed_left = C.overwhelmed_seconds
		_overwhelmed = _overwhelmed_left > 0.0
		_write_cue("She didn't like that.", C.override_seconds)
		_overwhelmed_pending = true
		LOG.debug("talk dislike category=%s readiness=%.0f", [category, _satisfaction])
	else:
		_write_cue("She listens.", C.override_seconds)


## Her cue for this many seconds: the act's own lines, a warning and a form's line come in here.
func cue(text: String, seconds: float) -> void:
	if not _started or _ended:
		return
	_write_cue(text, seconds)


## The body change's provider-supplied warmth, the one reward that is not a stroke.
func heat(amount: float) -> void:
	if is_zero_approx(amount) or not _started or _ended:
		return
	_write_satisfaction(_satisfaction + amount)
	_check_thresholds()


## The act's climax span opened. The span is the Act's; the count, her mood and her cue follow.
func begin_climax(span: float) -> void:
	if not _scoring():
		return
	_in_climax = true
	_meter.pony_climaxes += 1
	_mood = "climax"
	_write_cue("She is climaxing.", span)
	LOG.debug("pony climax=%d readiness=%.0f", [_meter.pony_climaxes, _satisfaction])


## The span ended; the meter goes back to zero and the next stretch starts a fresh window.
func end_climax() -> void:
	if not _in_climax:
		return
	_in_climax = false
	_satisfaction = 0.0
	_mood = "warming"
	_cue_text = ""
	_cue_override = false
	_overwhelmed = false
	_last_intensity = ""
	_last_pattern = ""
	_overwhelmed_left = 0.0
	_cue_until = 0.0
	_last_stroke_at = -1000.0
	_last_thrust_score_at = -1000.0
	_receptive_until = 0.0
	_climax_signalled = false
	_stroke_window.clear()
	LOG.debug("pony climax end=%d readiness=0", [_meter.pony_climaxes])


## The act is over: the meter, the input and the tracker stop, and her satisfaction drains on its
## own. A later `start` ends any drain still running.
func end_act() -> void:
	if not _started or _ended:
		return
	_ended = true
	_active = false
	_in_climax = false
	_drain_rate = maxf(0.0, _satisfaction) / DRAIN_SECONDS
	_cue_text = ""
	_cue_override = false
	_overwhelmed = false
	_strength = 0.0
	_overwhelmed_left = 0.0
	_cue_until = 0.0
	_thrust.reset()
	_sync_scale()
	LOG.debug("act end readiness=%.0f", [_satisfaction])


## The fixed step. Advances the part's clock, runs the tolerance decay and the drain, and returns
## the strokes an idle tick closed so the Act fans them out like an input stroke.
func tick(dt: float) -> Array[THRUST_STATE.StrokeEvent]:
	var events: Array[THRUST_STATE.StrokeEvent] = []
	if not _started:
		return events
	_clock += maxf(0.0, dt)
	if _ended:
		_drain(dt)
		return events
	_tolerance_controller().tick(dt)
	_sync_tolerance()
	if not _active:
		_sync_scale()
		return events
	if not _in_climax:
		_seconds_since_stroke = maxf(0.0, _clock - _last_stroke_at)
		if _seconds_since_stroke > STROKE_MEMORY_S:
			_last_intensity = ""
			_last_pattern = ""
			_stroke_window.clear()
		if _overwhelmed_left > 0.0:
			_overwhelmed_left = maxf(0.0, _overwhelmed_left - dt)
			_overwhelmed = _overwhelmed_left > 0.0
	_sync_scale()
	_stroke_row()
	if _in_climax:
		return events
	events = _flush_tracker()
	_publish_cue()
	if not _climax_signalled and _satisfaction >= PONY_CLIMAX_AT:
		_signal_climax()
	return events


## Her satisfaction from zero to full.
func satisfaction() -> float:
	return _satisfaction


## Her mood band; the Act presents it and the face table reads it.
func mood() -> String:
	return _mood


## The cue on screen right now, override or base.
func cue_text() -> String:
	return _cue_text


## True when the cue is a reaction line rather than the asking base cue.
func cue_override() -> bool:
	return _cue_override


## True once after the cue the Act should present changed; consumed.
func cue_changed() -> bool:
	var value := _cue_changed_pending
	_cue_changed_pending = false
	return value


## True once after the meter filled; consumed. The Act opens its climax span.
func climaxed() -> bool:
	var value := _climax_pending
	_climax_pending = false
	return value


## True once after the close threshold was crossed; consumed. It never repeats in one act.
func close_reached() -> bool:
	var value := _close_pending
	_close_pending = false
	return value


## True once after a disliked touch or talk landed; consumed. The face wants the beat once.
func overwhelmed() -> bool:
	var value := _overwhelmed_pending
	_overwhelmed_pending = false
	return value


## Her live overwhelmed state, which lasts as long as the configured cue.
func is_overwhelmed() -> bool:
	return _overwhelmed


## The climaxes she reached in this act.
func climaxes() -> int:
	return _meter.pony_climaxes


## The tolerance meter's distress level, 0 when nothing she dislikes has happened.
func distress() -> float:
	return _distress


## The last disliked touch or talk category, or "" before any.
func last_dislike() -> String:
	return _last_dislike


## The highest warning stage the tier issued, 0 before any. One-shot per act, so a rise is one
## warning to present; the stop itself is `stopped`.
func tolerance_warning() -> int:
	return _warning_stage


## True once the tier's stop threshold was crossed. The Act's only decision from the meter.
func stopped() -> bool:
	return _stopped


## True when she lists a touch she likes or dislikes, so touch matters to her.
func seeks_touch() -> bool:
	return _seeks_touch


## True when she lists a talk category, so silence costs her.
func seeks_talk() -> bool:
	return _seeks_talk


## The stroke's depth axis on the last scored stroke, or "" until one scored.
func last_intensity() -> String:
	return _last_intensity


## The stroke's tempo axis on the last scored stroke, or "" until the window has enough strokes.
func last_pattern() -> String:
	return _last_pattern


## The last scored touch kind, or "" before any.
func last_touch() -> String:
	return _last_touch


## The last scored talk category, or "" before any.
func last_talk() -> String:
	return _last_talk


## The tracker depth as a share of his reach.
func depth() -> float:
	return _depth


## The physical penetration in metres, derived from the share and the reach.
func penetration_m() -> float:
	return _penetration_m


## True when pushing up is the deep direction, from the player's setting.
func up_is_deep() -> bool:
	return _up_is_deep


## The configured stroke travel, a share of the reach.
func travel() -> float:
	return _travel


## The deepest the tip can reach in the live pose.
func reach_m() -> float:
	return _reach_m


## His visible shaft length in metres.
func shaft_m() -> float:
	return _shaft_m


## The physical strength at the last sample, for the impact and the foley.
func strength() -> float:
	return _strength


## Impacts in the live one-second window.
func rate() -> float:
	return _rate


## Seconds since the last real inward stroke; the kissing integration's activity gate reads it.
func seconds_since_stroke() -> float:
	return _seconds_since_stroke


## Her resolved preference rows, the same dictionary the cue's own reads use.
func preferences() -> Dictionary:
	return _preferences


## The act's one counter record, the same instance the Act's metrics hold.
func meter() -> ACT_METER:
	return _meter


func _live() -> bool:
	return _active and not _ended


## The scoring window: live and past the pose settling, and not inside her climax.
func _scoring() -> bool:
	return _active and not _ended and not _in_climax


## A held bottom or a timed-out stroke closes here; the Act fans the batch out.
func _flush_tracker() -> Array[THRUST_STATE.StrokeEvent]:
	_strength = _thrust.live_strength(_clock)
	_count_rate()
	var events: Array[THRUST_STATE.StrokeEvent] = _thrust.tick(_clock)
	if events.is_empty():
		return events
	_after_move(events)
	return events


## Mirror the act's live readout after a move: the depth scale, the impacts and the score.
func _after_move(events: Array[THRUST_STATE.StrokeEvent]) -> void:
	_thrust.sync_penetration()
	_sync_scale()
	for event: THRUST_STATE.StrokeEvent in events:
		if event.kind == "impact":
			_note_impact()
		elif event.direction > 0 and event.thrust:
			_score_stroke(event)


func _note_impact() -> void:
	while not _impacts.is_empty() and _clock - _impacts[0] > 1.0:
		_impacts.pop_front()
	_impacts.append(_clock)
	_rate = float(_impacts.size())


func _count_rate() -> void:
	var in_window := 0
	for at: float in _impacts:
		if _clock - at <= 1.0:
			in_window += 1
	_rate = float(in_window)


## Only real thrusts update the pattern window and score. Upward strokes, tiny jitter and
## pullbacks are presentation only. The count rises even through her climax; the score pauses.
func _score_stroke(event: THRUST_STATE.StrokeEvent) -> void:
	_meter.thrusts += 1
	if not _scoring():
		return
	_last_stroke = {
		"travel": event.travel,
		"duration": event.duration,
		"speed": event.speed,
		"peak_speed": event.peak_speed,
		"strength": event.strength,
	}
	_last_stroke_at = _clock
	_stroke_window.append(_last_stroke)
	while _stroke_window.size() > 4:
		_stroke_window.pop_front()
	# The preference axis is the stroke's depth; the physical strength stays the audio/foley
	# impact value. Keeping the two axes independent lets the player choose depth and tempo.
	_last_intensity = PREFERENCES.intensity_for_travel(event.travel)
	_last_pattern = PREFERENCES.pattern_for(_stroke_window)
	LOG.debug("thrust stroke travel=%.2f speed=%.2f peak=%.2f strength=%.2f intensity=%s pattern=%s readiness=%.0f", [
		event.travel, event.speed, event.peak_speed, event.strength,
		_last_intensity, _last_pattern, _satisfaction])
	_score_axes()


## Matching both axes is best, one axis still helps, and a mismatch makes no progress.
func _score_axes() -> void:
	var now := _clock
	if now - _last_thrust_score_at < THRUST_SCORE_MIN_INTERVAL:
		return
	_last_thrust_score_at = now
	var intensity_match := not _last_intensity.is_empty() \
		and _last_intensity == _want_intensity
	var pattern_match := not _last_pattern.is_empty() \
		and _last_pattern == _want_pattern
	_meter.intensity_total += 1
	if intensity_match:
		_meter.intensity_right += 1
	if not _last_pattern.is_empty():
		_meter.pattern_total += 1
		if pattern_match:
			_meter.pattern_right += 1
	if intensity_match and pattern_match:
		_meter.both_matches += 1
	var chunk := THRUST_HEAT_NONE
	if intensity_match and pattern_match:
		chunk = THRUST_HEAT_BOTH
	elif intensity_match or pattern_match:
		chunk = THRUST_HEAT_ONE
	if chunk > 0.0:
		chunk *= PREFERENCES.warmth_scale(_preferences)
		if now < _receptive_until:
			chunk *= RECEPTIVE_BOOST
		if _in_heat.is_valid() and bool(_in_heat.call()):
			chunk *= HEAT_READINESS
		heat(chunk)
	LOG.debug("thrust score intensity=%s pattern=%s both=%s heat=%.2f readiness=%.0f", [
		_last_intensity, _last_pattern, str(intensity_match and pattern_match), chunk,
		_satisfaction])


## The two thresholds a full or close meter crosses, in the order the act presents them.
func _check_thresholds() -> void:
	if not _scoring():
		return
	if _satisfaction >= PONY_CLIMAX_AT:
		if not _climax_signalled:
			_signal_climax()
		return
	if not _close_notified and _satisfaction >= CUE.CLOSE_AT:
		_close_notified = true
		_close_pending = true


func _signal_climax() -> void:
	_climax_signalled = true
	_climax_pending = true


func _write_satisfaction(value: float) -> void:
	var before := int(_satisfaction)
	_satisfaction = clampf(value, 0.0, READINESS_MAX)
	if _satisfaction > _meter.peak_satisfaction:
		_meter.peak_satisfaction = _satisfaction
	if int(_satisfaction) != before \
			and (int(_satisfaction) == 0 or int(_satisfaction) % 10 == 0):
		LOG.debug("readiness=%.0f mood=%s", [_satisfaction, _mood])


## Her mood and cue from the meter and the live axes; the Act hears it only when it changes.
func _publish_cue() -> void:
	var mood := CUE.mood_for(_satisfaction, _overwhelmed_left)
	var override := _cue_override and _clock < _cue_until
	var text := _cue_text
	if not override:
		text = CUE.base_cue(_preferences, _overwhelmed_left,
			_satisfaction, _last_intensity, _last_pattern)
	var changed := mood != _published_mood or override != _published_override \
		or text != _published_text
	_mood = mood
	_cue_text = text
	_cue_override = override
	if not changed:
		return
	_published_mood = mood
	_published_text = text
	_published_override = override
	_cue_changed_pending = true


func _write_cue(text: String, seconds: float) -> void:
	_cue_text = text
	_cue_override = not text.is_empty()
	_cue_until = _clock + maxf(0.0, seconds)
	_cue_changed_pending = true


func _observe_dislike(kind: String) -> void:
	_tolerance_controller().observe_dislike(kind)
	_sync_tolerance()


func _observe_like(kind: String) -> void:
	_tolerance_controller().observe_like(kind)
	_sync_tolerance()


## One meter decision per input reaches the getters through here; the consent part polls them
## after the input and presents each warning stage once.
func _sync_tolerance() -> void:
	_distress = float(_tolerance.distress)
	_last_dislike = _tolerance.last_dislike
	if _tolerance.stopped:
		_stopped = true
	if _tolerance.warning_stage > _warning_stage:
		_warning_stage = _tolerance.warning_stage


## Debug: one row a second with the whole stroke scale, so a stroke that never lands names its own
## broken link (a zero reach, a zero shaft, a depth that never moves) instead of a guess.
func _stroke_row() -> void:
	if _clock < _row_at:
		return
	_row_at = _clock + 1.0
	LOG.debug("stroke travel=%.2f depth=%.3f penetration_m=%.3f reach_m=%.3f shaft_m=%.3f stroke=%.2f", [
		_travel, _depth, _penetration_m, _reach_m, _shaft_m,
		float(_last_stroke.get("travel", 0.0))])


## The depth scale, read at use so a live settings edit lands on the next sample.
func _sync_scale() -> void:
	_shaft_m = _thrust.shaft_length_m()
	_reach_m = _thrust.reach()
	_travel = C.travel
	_up_is_deep = C.orientation == "up"
	_depth = _thrust.depth
	_penetration_m = _thrust.penetration_m


## The run-down after the act: a linear fall, the same shape the afterglow reads.
func _drain(delta: float) -> void:
	if _drain_rate <= 0.0 or _satisfaction <= 0.0:
		return
	_satisfaction = maxf(0.0, _satisfaction - _drain_rate * delta)


func _reset_meter() -> void:
	_meter.thrusts = 0
	_meter.pony_climaxes = 0
	_meter.talk_liked = 0
	_meter.talk_dislikes = 0
	_meter.touches_liked = 0
	_meter.touch_dislikes.clear()
	_meter.player_lines = 0
	_meter.intensity_total = 0
	_meter.intensity_right = 0
	_meter.pattern_total = 0
	_meter.pattern_right = 0
	_meter.peak_satisfaction = 0.0
	_meter.both_matches = 0
	_meter.dislikes = 0
	_meter.liked_touch = 0
	_meter.liked_talk = 0
	_meter.player_talk = ""


func _want_tolerance() -> String:
	return str(_preferences.get("tolerance", "normal"))


## One preference-list membership read; an absent key is an empty list, so a mare with no opinion
## never falls into a like or a dislike by accident.
func _prefers(key: String, value: String) -> bool:
	return (_preferences.get(key, []) as Array).has(value)


## The meter is created lazily so a detached part can be built without a profile.
func _tolerance_controller() -> TOLERANCE:
	if _tolerance == null:
		_tolerance = TOLERANCE.new()
	return _tolerance
