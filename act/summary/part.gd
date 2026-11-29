extends RefCounted
## The act's summary: one metrics record in, one typed summary out. Finish is the only caller and
## history stores the result; this is the only place an act is graded.
##
## A skipped act keeps `skipped` and writes nothing: an aborted act, or an act too short to have
## happened. A stop is always a severe bad act. Everything else is scored from the readiness
## counters against her stored preferences, read here at use.

const Types := preload("../../shared/types.gd")
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")
const PREFERENCES := preload("res://mods/unfplap/shared/preferences.gd")
const PROMPTS_DATA := preload("res://mods/unfplap/shared/prompts_data.gd")
const PROMPT_TEXT := preload("res://mods/unfplap/shared/prompt_text.gd")
const RELATIONSHIP_CUE := preload("res://mods/unfplap/shared/relationship_cue.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

static var C := preload("res://mods/unfplap/config/api.gd").CFG


## Score one act. The Act fills the metrics; her preferences are the stored config document.
func grade(metrics: Types.ActMetrics) -> Types.ActSummary:
	var out := Types.ActSummary.new()
	if metrics == null:
		return out
	_fill(out, metrics)
	if metrics.meter == null:
		return out
	var meter := metrics.meter
	if metrics.ending == Types.FinishReason.ABORTED:
		return out
	var preferences := PREFERENCES.resolve(C.char(metrics.pony_id).preferences)
	if metrics.ending == Types.FinishReason.STOPPED:
		_stopped(out, preferences, meter)
		_log(out)
		return out
	if metrics.seconds < C.early_grace_s and meter.thrusts < C.min_thrusts:
		_skip(out, "short_act")
		LOG.debug("summary skip reasons=short_act seconds=%.1f thrusts=%d", [
			metrics.seconds, meter.thrusts])
		return out
	_score(metrics, preferences, out, meter)
	_log(out)
	return out


## One short private afterglow beat, or "" when the roll asks for silence. Never a review.
static func afterglow_beat(summary: Types.ActSummary, roll: float) -> String:
	if summary == null or summary.skipped or roll < 0.4:
		return ""
	var pools: Dictionary = PROMPTS_DATA.prompts_block("beats")
	var pool: Variant = pools.get(summary.grade, pools.get("neutral", []))
	if not pool is Array or (pool as Array).is_empty():
		return ""
	var beats: Array = pool
	var pick := int(((clampf(roll, 0.4, 0.9999) - 0.4) / 0.6) * float(beats.size()))
	return str(beats[clampi(pick, 0, beats.size() - 1)])


## The early-end reaction asks for a moment, not a summary or a next-time list.
static func early_end_prompt(summary: Types.ActSummary) -> String:
	if summary == null:
		return ""
	var rows: Dictionary = PROMPTS_DATA.prompts_block("act.end_early")
	var key := "severe" if summary.severe else "normal"
	return PROMPT_TEXT.render(str(rows.get(key, "")), {})


## The identity and the act's own values travel with the verdict: the act's route, its pose and
## source, the form she was wearing and the counters a stored row reads.
func _fill(out: Types.ActSummary, metrics: Types.ActMetrics) -> void:
	out.pony_id = metrics.pony_id
	out.event_id = metrics.event_id
	out.serial = metrics.serial
	out.ending = metrics.ending
	out.duration_s = metrics.seconds
	out.pose = metrics.pose
	out.source = metrics.source
	out.is_private = metrics.is_private
	out.form_id = metrics.form_id
	out.forms.assign(metrics.forms)
	out.player_pony = metrics.player_pony
	out.heat = metrics.heat
	out.aftercare_min = metrics.aftercare_min
	if metrics.meter != null:
		out.thrusts = metrics.meter.thrusts
		out.climaxes = metrics.meter.pony_climaxes


func _score(metrics: Types.ActMetrics, preferences: Dictionary, out: Types.ActSummary,
		meter: ACT_METER) -> void:
	out.skipped = false
	var has_touch_likes := not (preferences.get("touch", []) as Array).is_empty()
	var touch_dislikes_total := _touch_total(meter)
	var seeks_talk := PREFERENCES.seeks_talk(preferences)
	var seeks_touch := PREFERENCES.seeks_touch(preferences)
	var ended_early := metrics.ending == Types.FinishReason.EARLY
	var pony_climaxes := meter.pony_climaxes
	var talk_liked := meter.talk_liked
	var talk_dislikes := meter.talk_dislikes
	var touches_liked := meter.touches_liked
	var player_lines := meter.player_lines
	var intensity_total := meter.intensity_total
	var intensity_right := meter.intensity_right
	var pattern_total := meter.pattern_total
	var pattern_right := meter.pattern_right
	var motion_known := pattern_total > 0
	var intensity_ok := intensity_total > 0 and intensity_right * 2 >= intensity_total
	var pattern_ok := pattern_total > 0 and pattern_right * 2 >= pattern_total
	var climax_ok := pony_climaxes > 0
	var talk_ok := talk_liked > 0 and talk_dislikes == 0
	var touch_ok := touch_dislikes_total == 0 and (not has_touch_likes or touches_liked > 0)
	var motion_ok := intensity_ok and pattern_ok
	var early_ok := not ended_early

	var applicable := C.w_climax + C.w_not_early
	var passed := _check(out, "climax", climax_ok, C.w_climax) \
		+ _check(out, "not_early", early_ok, C.w_not_early)
	if seeks_talk:
		applicable += C.w_talk
		passed += _check(out, "talk", talk_ok, C.w_talk)
	if seeks_touch:
		applicable += C.w_touch
		passed += _check(out, "touch", touch_ok, C.w_touch)
	if motion_known:
		applicable += C.w_motion
		passed += _check(out, "motion", motion_ok, C.w_motion)

	var dislikes_total := touch_dislikes_total + talk_dislikes
	var severe := false
	for count: Variant in meter.touch_dislikes.values():
		if int(count) >= 2:
			severe = true
	if dislikes_total >= 3:
		severe = true
	var silent := seeks_talk and player_lines == 0
	var penalties := minf(dislikes_total * C.p_dislike, 0.20)
	if severe:
		penalties += C.p_severe
	if silent:
		penalties += C.p_silence
	# A touch preference that was never met, or motion that did not match, keeps the act out of
	# the good band without making it bad by itself.
	if seeks_touch and has_touch_likes and touches_liked <= 0 and touch_dislikes_total == 0 \
			and not ended_early:
		penalties += C.p_miss
	if motion_known and not motion_ok:
		penalties += C.p_miss
	out.quality = clampf((passed - penalties) / maxf(applicable, 0.01), 0.0, 1.0)

	out.grade = "neutral"
	if out.quality >= C.good_min:
		out.grade = "good"
	elif out.quality <= C.bad_max:
		out.grade = "bad"
	if out.grade == "good" and pony_climaxes >= 2 and dislikes_total == 0 and not silent \
			and not ended_early:
		out.grade = "great"
	out.positive = out.grade == "good" or out.grade == "great"
	out.reward = out.positive or (out.grade == "neutral" and not ended_early)
	out.romance = -1 if out.grade == "bad" else (2 if out.positive else (1 if not ended_early else 0))
	out.mood = _mood(out.grade, severe)
	out.severe = severe
	out.reasons = _reasons(ended_early, seeks_talk, talk_ok, player_lines, meter, motion_known,
		intensity_ok, pattern_ok, has_touch_likes, touches_liked)
	out.wants = _wants(out.reasons)
	out.text = _text(out.grade, ended_early, out.reasons)
	out.thought = _thought(out.grade, ended_early)
	out.hud = _hud(out.grade, severe)
	out.slot = "act_early" if ended_early else "act"
	_peak(metrics, out, meter)


## One weighted check into the summary; returns its weight when it passed.
func _check(out: Types.ActSummary, key: String, ok: bool, weight: float) -> float:
	if weight <= 0.0:
		return 0.0
	out.checks[key] = ok
	out.total += 1
	if not ok:
		return 0.0
	out.right += 1
	return weight


func _reasons(ended_early: bool, seeks_talk: bool, talk_ok: bool, player_lines: int,
		meter: ACT_METER, motion_known: bool, intensity_ok: bool, pattern_ok: bool,
		has_touch_likes: bool, touches_liked: int) -> Array[String]:
	var reasons: Array[String] = []
	if ended_early:
		reasons.append("ended_early")
	elif meter.pony_climaxes <= 0:
		reasons.append("no_climax")
	if seeks_talk and not talk_ok:
		reasons.append("silent_talk" if player_lines == 0 else "talk_miss")
	for kind: Variant in meter.touch_dislikes:
		var count := int(meter.touch_dislikes[kind])
		if count <= 0:
			continue
		reasons.append("disliked_" + str(kind))
		if count >= 2:
			reasons.append("severe_" + str(kind))
	if meter.talk_dislikes + _touch_total(meter) >= 3:
		reasons.append("too_many_dislikes")
	if has_touch_likes and touches_liked <= 0 and not ended_early:
		reasons.append("no_liked_touch")
	if motion_known and not intensity_ok:
		reasons.append("intensity_mismatch")
	if motion_known and not pattern_ok:
		reasons.append("pattern_mismatch")
	return reasons


func _mood(grade: String, severe: bool) -> String:
	if grade == "bad":
		return "annoyed" if severe else "sad"
	if grade == "good" or grade == "great":
		return "happy"
	return "relaxed"


func _touch_total(meter: ACT_METER) -> int:
	var total := 0
	for count: Variant in meter.touch_dislikes.values():
		total += int(count)
	return total


## The peak is the strongest clean act, kept with the exchange that carries why she liked it. A
## later cue can infer the feeling from the words without any name-specific instruction.
func _peak(metrics: Types.ActMetrics, out: Types.ActSummary, meter: ACT_METER) -> void:
	if not out.positive:
		return
	if not RELATIONSHIP_CUE.peak_eligible(meter.peak_satisfaction, meter.both_matches,
			meter.dislikes):
		return
	var player := meter.player_talk.strip_edges()
	var her := ""
	if not metrics.last_line.is_empty() and metrics.last_line_at > metrics.act_spoken_at:
		her = metrics.last_line.strip_edges()
	if player.length() > 160:
		player = player.left(160).strip_edges()
	if her.length() > 160:
		her = her.left(160).strip_edges()
	if not player.is_empty():
		out.peak_text = "Anon said: \"%s\"." % player
		if not her.is_empty():
			out.peak_text += " You answered: \"%s\"." % her
	else:
		out.peak_text = "Anon made you feel completely wanted."
	out.peak_score = RELATIONSHIP_CUE.peak_score(meter.peak_satisfaction, meter.both_matches,
		meter.liked_touch, meter.liked_talk, meter.dislikes)


func _skip(out: Types.ActSummary, reason: String) -> void:
	out.skipped = true
	out.reasons.clear()
	out.reasons.append(reason)


## A stop is always a severe bad act, even if the surrounding action checklist would be clean.
func _stopped(out: Types.ActSummary, preferences: Dictionary, meter: ACT_METER) -> void:
	out.skipped = false
	out.grade = "bad"
	out.quality = 0.0
	out.positive = false
	out.reward = false
	out.romance = -1
	out.severe = true
	var tolerance := str(preferences.get("tolerance", "normal"))
	out.mood = "angry" if tolerance == "strict" else "annoyed"
	out.reasons.clear()
	out.reasons.append("stopped_by_her")
	for kind: Variant in meter.touch_dislikes:
		var count := int(meter.touch_dislikes[kind])
		if count <= 0:
			continue
		out.reasons.append("disliked_" + str(kind))
		if count >= 2:
			out.reasons.append("severe_" + str(kind))
	if meter.talk_dislikes > 0:
		out.reasons.append("talk_miss")
	out.wants = _wants(out.reasons)
	out.text = "Anon kept doing something she does not like, so the act stopped."
	out.thought = "He kept doing something I do not like; I stopped him."
	out.hud = ""
	out.slot = "act_early"


static func _hud(grade: String, severe: bool) -> String:
	match grade:
		"great":
			return "Great · she felt adored"
		"good":
			return "Good · she felt wanted"
		"bad":
			return "Bad · she felt used and hurt" if severe else "Bad · she felt used"
		_:
			return "Neutral · she wanted more"


## Act text opens with the pair so the profile swaps in her name; after that prefix she is only
## ever "she", so the Recent activities line stays correct. The early-end line names neither.
static func _text(grade: String, ended_early: bool, reasons: Array[String]) -> String:
	var text := "You and Anon made love. It was nice, but something was missing."
	if ended_early:
		text = "Anon stopped before the act finished, and she was left wanting."
	elif grade == "bad":
		text = "You and Anon made love, but it did not give what was needed, and she felt used."
	elif grade == "great":
		text = "You and Anon made love more than once, and she was ecstatic about it."
	elif grade == "good":
		text = "You and Anon made love, and she loved every moment."
	if not reasons.is_empty():
		text += " Something about it stayed with her."
	return text


static func _thought(grade: String, ended_early: bool) -> String:
	var thought := "It was nice, but I wanted more."
	if ended_early:
		thought = "He stopped before I finished; I was left wanting."
	elif grade == "bad":
		thought = "He did not give me what I need; I felt used."
	elif grade == "great":
		thought = "He gave me everything I needed; I felt adored."
	elif grade == "good":
		thought = "He gave me what I needed; I felt wanted."
	return thought.left(240)


static func _wants(reasons: Array[String]) -> String:
	var wants: PackedStringArray = []
	for reason: String in reasons:
		var need := ""
		if reason in ["silent_talk", "talk_miss"]:
			need = "feel heard"
		elif reason.begins_with("severe_") or reason.begins_with("disliked_"):
			need = "feel safe"
		elif reason == "no_liked_touch":
			need = "feel wanted"
		elif reason in ["intensity_mismatch", "pattern_mismatch"]:
			need = "feel met"
		elif reason == "ended_early":
			need = "feel satisfied"
		if not need.is_empty() and not need in wants:
			wants.append(need)
	if wants.is_empty():
		wants.append("feel wanted")
	return " and ".join(wants.slice(0, 2))


func _log(out: Types.ActSummary) -> void:
	LOG.debug("summary grade=%s quality=%.2f checks=%d/%d reasons=%s", [
		out.grade, out.quality, out.right, out.total, ",".join(out.reasons)])
