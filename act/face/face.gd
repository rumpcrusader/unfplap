extends RefCounted
## The act's single face part: the beat table, the line-face rule and the held post-act face.
##
## Nothing here ticks on its own — the Act calls every entry. The game's face controller does its
## work in the fixed step, so the lids, the kiss layer and the held mood face all write there and
## this part needs no render-time write.

const T := preload("res://mods/unfplap/act/types.gd")
const ACT_FACE := preload("res://mods/unfplap/shared/act_face.gd")
const BEAT := preload("res://mods/unfplap/shared/face_beat.gd")
const ACT_METER := preload("res://mods/unfplap/shared/act_meter.gd")
const MOOD_FACE := preload("res://mods/unfplap/act/face/mood_face.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

## The face's phase. The Act names it; the lids follow it. A held afterglow reads the close
## variant when the close window was rewarded.
enum Phase { ACTIVE, CLIMAX, AFTERGLOW }

## The act's eyelid values, applied outside a kiss.
const ACT_LIDS := 0.45
const CLIMAX_LIDS := 0.0
const AFTERGLOW_LIDS := 0.9
const AFTERGLOW_CLOSE_LIDS := 0.95

## The act's context; the part reads the presented body and the kiss amount from it.
var _ctx_ref: WeakRef = null


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null
## The act's cue mood for Show data, when the Act has one: `(pony_id, event_id) -> String`.
var cue_mood := Callable()
## The face the act set. A spoken line face always wins until it ends.
var act_face := ""
## While this clock is in the future the act releases the stare (a warm climax or the kiss).
var stare_release_until := 0.0
## True while the act's own stare is released, so a reassert happens only once per release.
var act_eyes_released := false
## The held post-act face node, or null.
var mood_face: MOOD_FACE = null
## The hold timer behind `set_face()`, parented to the host and freed by `shutdown()`.
var face_timer: Timer = null
## The warm prompt note that goes with a positive post-act face.
var warm_note := false
## Mirrors `features.face_debug` for the part's own logs.
var debug_enabled := false
var pony: Node3D = null
## The node the mood face and its hold timer are parented under.
var host: Node = null
## The live phase and the close window's reward, read by the lid tick.
var phase := Phase.ACTIVE
var _close_rewarded := false
## The per-frame lid context, filled in place so the tick allocates nothing.
var _eyes := BEAT.new()
## Whether the kiss's expression layer is applied, so its release runs once at zero.
var _kiss_face_on := false

var clock := Callable()


## The Act builds one face with the act's context. The body and the host still arrive through
## `bind` when the Act's node and the mare's body are known.
func _init(ctx: T.Context = null) -> void:
	_ctx_ref = weakref(ctx)


## Enter the act: drop the idle presentation's face and set the act's own smile and lids.
func enter() -> void:
	phase = Phase.ACTIVE
	_close_rewarded = false
	end_mood_face()
	end_face()
	clear_face()
	set_face(0.45, ACT_LIDS)


## One fixed step: the lids answer the phase, the bed kiss writes its expression layer and the
## held mood face ages. All three must run here to beat the game's own face controller.
func update(dt: float) -> void:
	eyes_for(phase, _close_rewarded, _kiss_active())
	if _pose_family() == "bed":
		kiss_face(_kiss_amount())
	if is_instance_valid(mood_face):
		mood_face.tick(dt)


## The face has no render-time write.
func present(_dt: float) -> void:
	pass


## Enter the climax: the wide mouth, closed lids and the released stare.
func climax() -> void:
	phase = Phase.CLIMAX
	release_stare()
	set_face(0.3, CLIMAX_LIDS)


## Enter the held post-act: the relaxed smile and the afterglow lids. A rewarded close keeps the
## brighter face and the tighter lids.
func afterglow(close_rewarded: bool = false) -> void:
	phase = Phase.AFTERGLOW
	_close_rewarded = close_rewarded
	release_stare()
	set_face(0.9 if close_rewarded else 0.85,
		AFTERGLOW_CLOSE_LIDS if close_rewarded else AFTERGLOW_LIDS)


## Leave the act: drop the act's own face, the kiss layer and the held post-act face.
func exit() -> void:
	if is_instance_valid(pony):
		clear_face()
		end_face()
		kiss_face(0.0)
	shutdown()


## Hand the part the act's cue mood source, if the Act has one.
func wire(mood_source: Callable) -> void:
	cue_mood = mood_source

## The act values one face moment reads. The Act fills one instance per moment; this part owns the
## beat table and the shape it is given.
class ActValues extends RefCounted:
	var state := 0
	var pony_id := ""
	var event_id := ""
	var first_time := false
	var tolerance := "normal"
	var climax_mode := ""
	var summary: BEAT.Summary = null
	var blush_arc := false
	## The live climax shape, built by `quality_for` from the act's meter and readiness readout.
	var quality: BEAT.ClimaxQuality = null
	## The HUD mood the debug row shows, read from the act's readiness part.
	var hud_mood := ""

## The readiness values the climax style reads. The Act fills one from its readiness part; the
## face keeps no reference to that part.
class QualityInput extends RefCounted:
	var distress := 0.0
	var seeks_touch := 0.0
	var seeks_talk := 0.0
	var overwhelmed := false


## Bind the pony and the node the held face is parented under.
func bind(pony_in: Node3D, host_in: Node) -> void:
	pony = pony_in
	host = host_in


## Bind the act's presented body once; every call site can ask instead of holding the rule. A suite
## that builds a face without entering the tree binds it on its first call this way.
func ensure_bound(pony_in: Node, host_in: Node) -> void:
	var body := pony_in as Node3D
	if pony != body or host != host_in:
		bind(body, host_in)


## One context for the consent warning's beat; the caller fills the act values it owns.
func beat_context() -> BEAT:
	return BEAT.new()


## The act's smile and lids, with an optional hold that clears it again. The timer is created on
## the first call and parented to the host, so a facade built without a tree simply skips the hold.
func set_face(smile: float, lids: float, hold_seconds := 0.0) -> void:
	if not is_instance_valid(pony):
		return
	var face_view := WORLD.face(pony)
	if face_view.controller() == null:
		return
	face_view.touch("unfplap_state", smile, 0.0)
	face_view.stare(true, lids)
	if hold_seconds > 0.0:
		var timer := _timer()
		if is_instance_valid(timer):
			timer.start(hold_seconds)


## Clear the act's smile and lids. A held timer is stopped first.
func clear_face() -> void:
	if is_instance_valid(face_timer):
		face_timer.stop()
	if not is_instance_valid(pony):
		return
	var face_view := WORLD.face(pony)
	if face_view.controller() == null:
		return
	face_view.stare(false)
	face_view.release_touch("unfplap_state")


## The act's lids for the live phase; the Act sets the phase at every transition and the part's
## update calls this once per fixed step.
func eyes_for(phase_value: int, close_rewarded: bool, eyes_active: bool) -> void:
	_eyes.state = phase_value
	_eyes.close_rewarded = close_rewarded
	_eyes.eyes_active = eyes_active
	eyes_tick(_eyes)


## Outside a kiss the act owns the lids, reasserted on every tick. `context.state` carries the
## face phase (`Phase`), not the act's old state enum.
func eyes_tick(context: BEAT) -> void:
	if not is_instance_valid(pony):
		return
	var face_view := WORLD.face(pony)
	if face_view.controller() == null:
		return
	if context.eyes_active or _now() < stare_release_until:
		if not act_eyes_released:
			face_view.stare(false)
			act_eyes_released = true
		return
	act_eyes_released = false
	var lids := -1.0
	match context.state:
		Phase.ACTIVE:
			lids = ACT_LIDS
		Phase.CLIMAX:
			lids = CLIMAX_LIDS
		Phase.AFTERGLOW:
			lids = AFTERGLOW_CLOSE_LIDS if context.close_rewarded else AFTERGLOW_LIDS
	if lids < 0.0:
		return
	face_view.stare(true, lids)


## The kiss's expression layer, applied and released by its own amount: the smile source the act
## already sums and the two mouth shapes. The camera owns the amount and the aim.
func kiss_face(amount: float) -> void:
	if not is_instance_valid(pony):
		return
	var face_view := WORLD.face(pony)
	if face_view.controller() == null:
		return
	if amount <= 0.0001:
		if not _kiss_face_on:
			return
		face_view.release_touch("affection")
		face_view.set_expression("pout", 0.0)
		face_view.set_expression("open_soft", 0.0)
		_kiss_face_on = false
		return
	face_view.touch("affection", 0.25 * amount, 0.95 * amount)
	face_view.set_expression("pout", 0.18 * amount)
	face_view.set_expression("open_soft", 0.025 * amount)
	_kiss_face_on = true


## One act moment, with the debug flag applied before the beat table runs. The Act gathers the
## act values in `context`; the part owns the beat table.
func act_beat(moment: String, context: BEAT, debug: bool) -> void:
	debug_enabled = debug
	beat(moment, context)


## One act moment from the act's typed values. The part owns the beat table; the Act fills the
## shape, including the climax quality it built with `quality_for`.
func act_beat_for(moment: String, values: ActValues, debug: bool) -> void:
	var context := BEAT.new()
	context.first_time = values.first_time
	context.tolerance = values.tolerance
	if moment == "climax":
		context.mode = values.climax_mode
		context.quality = values.quality if values.quality != null \
			else BEAT.ClimaxQuality.new()
	elif moment == "afterglow":
		context.summary = values.summary
	act_beat(moment, context, debug)


## The live climax shape's inputs: the act's one meter record and the readiness readout the Act
## hands over. The part owns which counters the style reads; the Act owns the readiness state.
static func quality_for(meter: ACT_METER, readout: QualityInput) -> BEAT.ClimaxQuality:
	var values := BEAT.ClimaxQuality.new()
	var touch_dislikes := 0
	for count: Variant in meter.touch_dislikes.values():
		touch_dislikes += int(count)
	values.intensity_total = float(meter.intensity_total)
	values.intensity_right = float(meter.intensity_right)
	values.pattern_total = float(meter.pattern_total)
	values.pattern_right = float(meter.pattern_right)
	values.both_matches = float(meter.both_matches)
	values.liked_touch = float(meter.liked_touch)
	values.liked_talk = float(meter.liked_talk)
	values.dislikes_total = touch_dislikes + meter.talk_dislikes
	values.distress = readout.distress
	values.seeks_touch = readout.seeks_touch
	values.seeks_talk = readout.seeks_talk
	values.overwhelmed = readout.overwhelmed
	return values


## The act-face rows for Show data's ACT section. The game's cue mood is asked of the Act; the
## phase, the HUD mood and the flags come from the values.
func act_rows(values: ActValues) -> Array[String]:
	var base_mood := ""
	if is_instance_valid(WORLD.world_root()) and not values.pony_id.is_empty() \
			and cue_mood.is_valid():
		base_mood = str(cue_mood.call(values.pony_id, values.event_id))
	var context := BEAT.new()
	context.state = values.state
	context.hud_mood = values.hud_mood
	context.base_mood = base_mood
	context.mode = values.climax_mode
	context.blush_arc = values.blush_arc
	return rows(context)


## Drop the stare release without touching the act face. A climax return and the afterglow start
## re-assert the lids after it.
func release_stare() -> void:
	stare_release_until = 0.0


## Live presentation score for the auto climax face. The Act gathers its counters; the part owns
## the shape `shared/act_face.gd` reads. Never writes the summary or the history.
func climax_quality(context: BEAT) -> BEAT.ClimaxQuality:
	return context.quality if context.quality != null else BEAT.ClimaxQuality.new()


## The hold timer, created on first use under the host.
func _timer() -> Timer:
	if is_instance_valid(face_timer):
		return face_timer
	if not _host_ok():
		return null
	face_timer = Timer.new()
	face_timer.name = "UnfplapFaceTimer"
	face_timer.one_shot = true
	face_timer.timeout.connect(clear_face)
	host.add_child(face_timer)
	return face_timer


## One act moment; the Act gathers its context.
func beat(moment: String, context: BEAT) -> void:
	if not is_instance_valid(pony):
		return
	var face_view := WORLD.face(pony)
	var plan := BEAT.Plan.from_dict(
		ACT_FACE.plan_for(moment, context.plan_data(moment), face_view.line_faces()))
	if plan.face.is_empty():
		if moment in ["climax", "afterglow"]:
			end_face()
		if moment == "climax" and debug_enabled:
			LOG.debug("act face moment=climax style=%s score=%.2f face=wide", [
				plan.style, plan.style_debug.score])
		return
	set_act_face(plan.face, plan.hold_s)
	if plan.fluster_s > 0.0:
		face_view.fluster(plan.fluster_s, true)
	if plan.release_stare:
		stare_release_until = _now() + plan.hold_s + 0.9
	if debug_enabled:
		if moment == "climax":
			LOG.debug("act face moment=climax style=%s score=%.2f motion=%.2f both=%.2f affection=%.2f engagement=%.2f penalty=%.2f face=%s", [
				plan.style, plan.style_debug.score, plan.style_debug.motion,
				plan.style_debug.both, plan.style_debug.affection,
				plan.style_debug.engagement, plan.style_debug.penalty, plan.face])
		else:
			LOG.debug("act face moment=%s face=%s hold=%.1f", [
				moment, plan.face, plan.hold_s])


## Set one face, or refuse when a line owns the expression; returns whether it applied.
func set_act_face(face: String, hold_s: float) -> bool:
	if not is_instance_valid(pony):
		return false
	var face_view := WORLD.face(pony)
	if not ACT_FACE.valid_face(face, face_view.line_faces()):
		return false
	var controller := face_view.controller()
	if controller == null or not is_instance_valid(controller) \
			or not controller.has_method("set_dialogue"):
		return false
	var current := dialogue_face()
	if not current.is_empty() and current != act_face:
		if debug_enabled:
			LOG.debug("act face skip face=%s owner=line current=%s", [face, current])
		return false
	face_view.set_dialogue(face)
	if hold_s > 0.0:
		face_view.finish_dialogue(hold_s)
	act_face = face
	if debug_enabled:
		LOG.debug("act face set face=%s hold=%.1f", [face, hold_s])
	return true


## Drop the act's own face and leave any line face alone, so a director line survives teardown.
func end_face() -> void:
	stare_release_until = 0.0
	if act_face.is_empty():
		return
	if is_instance_valid(pony):
		var face_view := WORLD.face(pony)
		var controller := face_view.controller()
		if controller != null and controller.has_method("clear_dialogue") \
				and dialogue_face() == act_face:
			face_view.clear_dialogue()
			if debug_enabled:
				LOG.debug("act face clear face=%s", [act_face])
	act_face = ""


## The face the director's line holds right now, or empty.
func dialogue_face() -> String:
	return WORLD.face(pony).dialogue_face()


## Apply the live debug flag; act faces play either way, and the post-act face is independent.
func sync_settings(debug: bool) -> void:
	debug_enabled = debug


## Debug preview: set one base-game face on the current act. A speaking line still wins.
func force_face(face: String) -> bool:
	return set_act_face(face, 3.0)


## One-shot face for a caller without a bound instance, such as a debug preview or a witness
## reaction. False when a spoken line owns the face.
static func react(pony: Node, face: String, seconds: float = 3.0) -> bool:
	if not is_instance_valid(pony):
		return false
	var face_view := WORLD.face(pony)
	var hold := ACT_FACE.react_hold(pony, face, seconds, face_view.line_faces())
	if hold < 0.0:
		return false
	face_view.set_dialogue(face)
	if hold > 0.0:
		face_view.finish_dialogue(hold)
	return true


## Debug view for the "Show act face" action. Context: `state`, `hud_mood`, `base_mood`,
## `mode`, `blush_arc`.
func rows(context: BEAT) -> Array[String]:
	var result: Array[String] = []
	result.append("pony=%s state=%d hud_mood=%s base_mood=%s" % [
		str(pony.name) if is_instance_valid(pony) else "?", context.state,
		str(context.hud_mood), str(context.base_mood)])
	result.append("act_face=%s dialogue_face=%s stare_release=%.2f" % [
		act_face, dialogue_face(), maxf(0.0, stare_release_until - _now())])
	var fluster := WORLD.face(pony).fluster_amount()
	result.append("climax_mode=%s blush_arc=%s fluster=%.2f" % [
		str(context.mode), str(context.blush_arc), fluster])
	if is_instance_valid(mood_face):
		result.append("mood_face face=%s mood=%s left=%.1f warm=%s" % [
			mood_face.face, mood_face.mood, mood_face._left, str(warm_note)])
	else:
		result.append("mood_face none warm=%s" % str(warm_note))
	return result


## The post-act face and its warm note. A bad act shows the summary mood instead of a warm face.
## With no summary the only fallback is the relaxed face, and only at her aftercare minimum.
func start_post_act(context: BEAT) -> void:
	warm_note = false
	if context.stopped or not is_instance_valid(pony) or not _host_ok():
		return
	var summary := context.summary
	var face := ""
	var mood := ""
	var blush := 0.0
	var warm := false
	if summary != null and summary.present:
		face = ACT_FACE.face_for_summary_hold(summary.to_dict())
		mood = summary.mood
		warm = summary.reward and context.satisfied >= context.aftercare_min
		if warm:
			blush = 0.35
	elif context.satisfied >= context.aftercare_min:
		face = "relaxed"
		blush = 0.35
		warm = true
	if face.is_empty():
		return
	start_mood_face(mood, face, blush, warm)


## Hold one face for the mood's freshness. The node lives in `face/mood_face.gd`; this facade owns its
## lifetime and the warm-note flag.
func start_mood_face(mood: String, face: String, blush: float, warm_note_value: bool) -> void:
	if not _host_ok() or not is_instance_valid(pony) or face.is_empty():
		return
	if not ACT_FACE.valid_face(face, WORLD.face(pony).line_faces()):
		return
	end_mood_face()
	mood_face = MOOD_FACE.new()
	mood_face.name = "UnfplapMoodFace"
	mood_face.pony = pony
	mood_face.mood = mood
	mood_face.face = face
	mood_face.blush = blush
	mood_face.connect("finished", _on_mood_face_finished)
	warm_note = warm_note_value
	host.add_child(mood_face)


func _on_mood_face_finished(_reason: String) -> void:
	mood_face = null
	warm_note = false


func end_mood_face() -> void:
	if is_instance_valid(mood_face):
		if mood_face.is_connected("finished", _on_mood_face_finished):
			mood_face.disconnect("finished", _on_mood_face_finished)
		mood_face._finish("replaced")
	mood_face = null
	warm_note = false


## A partner stop holds the refusal face instead of the post-act face.
func start_upset(mood: String) -> void:
	start_mood_face(mood, str(ACT_FACE.MOOD_FACES.get(mood, "")), 0.0, false)


## Compatibility names used by the lab and the old call sites.
func end_upset() -> void:
	end_mood_face()


func end_satisfied() -> void:
	end_mood_face()


## Teardown: drop the held face and the act's own face.
func shutdown() -> void:
	end_face()
	if is_instance_valid(mood_face):
		mood_face.queue_free()
	mood_face = null
	if is_instance_valid(face_timer):
		face_timer.queue_free()
	face_timer = null
	act_eyes_released = false
	warm_note = false


func _host_ok() -> bool:
	return is_instance_valid(host) and host.is_inside_tree()


func _now() -> float:
	return float(clock.call()) if clock.is_valid() else 0.0


## The pose family from the act's context; empty when the context or the pose view are absent.
## The eased kiss lean, or zero when no kiss part is bound.
func _kiss_amount() -> float:
	return _ctx().kiss.amount() if _ctx() != null and _ctx().kiss != null else 0.0


func _pose_family() -> String:
	if _ctx() == null:
		return ""
	var view: Variant = _ctx().pose_view
	return str(view.family) if view != null else ""


func _kiss_active() -> bool:
	return _ctx() != null and _ctx().kiss != null and _ctx().kiss.shown()
