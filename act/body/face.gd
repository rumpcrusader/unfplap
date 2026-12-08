extends RefCounted
## The body's face: the beat table, the line-face rule and the held post-act face. It is one of the
## body presentation modules `BodyActions` owns; the Act names a moment and never sees this file.
##
## Nothing here ticks on its own — the body actions call every entry. The game's face controller does
## its work in the fixed step, so the lids, the pose's resting face, the kiss layer and the held mood
## face all write there and this part needs no render-time write.

const ActFace := preload("../../shared/act_face.gd")
const Beat := preload("../face_beat.gd")
const MoodFace := preload("mood_face.gd")
const World := preload("../../world/api.gd")
const Body := preload("../../body/handle.gd")
const Kiss := preload("kiss.gd")
const PoseTypes := preload("../pose/types.gd")
const PoseSpecs := preload("../../shared/pose_specs.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/body/face")

## The face's phase. The Act names it; the lids follow it. A held afterglow reads the close
## variant when the close window was rewarded.
enum Phase { ACTIVE, CLIMAX, AFTERGLOW }

## The act's eyelid values, applied outside a kiss.
const ACT_LIDS := 0.45
const CLIMAX_LIDS := 0.0
const AFTERGLOW_LIDS := 0.9
const AFTERGLOW_CLOSE_LIDS := 0.95

## The game's affection line face: heart eyes, a warm smile and her blush. The missionary act holds
## it between beats and the standing glance wears it; the game's line-face table decides whether a
## build ships the name.
const AFFECTIONATE_FACE := "affectionate"
const MISSIONARY_FACE := AFFECTIONATE_FACE

## The stable body the face writes to. It is a handle, so a body swap re-points it and the cached
## node follows through `bind`.
var body: Body = null
## The node the mood face and its hold timer are parented under.
var host: Node = null
## The presented node at the last bind, so a retarget of the same handle still reads as a change.
var _bound_node: Node = null
## The body's kiss, read for the expression layer and the stare release.
var kiss: Kiss = null
## The pose, read for the family the kiss layer belongs to.
var pose: PoseTypes.Pose = null
## The act's processed-time clock; unbound outside an act reads as zero.
var clock := Callable()

## The face the act set. A spoken line face always wins until it ends.
var act_face := ""
## While this clock is in the future the act releases the stare (a warm climax or the kiss).
var stare_release_until := 0.0
## True while the act's own stare is released, so a reassert happens only once per release.
var act_eyes_released := false
## The held post-act face node, or null.
var mood_face: MoodFace = null
## The hold timer behind `set_face()`, parented to the host and freed by `shutdown()`.
var face_timer: Timer = null
## The warm prompt note that goes with a positive post-act face.
var warm_note := false
## Mirrors `features.face_debug` for the part's own logs.
var debug_enabled := false
## The live phase and the close window's reward, read by the lid tick.
var phase := Phase.ACTIVE
var _close_rewarded := false
## The look-back's live face weight. The pose view publishes it; it stays zero outside the glance
## and never takes the expression from a spoken line.
var glance := 0.0
## True while the glance's affectionate face is applied, so its release runs once.
var _glance_face_on := false
## The resting face this part put on the live pose, so a pose change drops only its own face.
var _pose_face := ""
## The per-frame lid context, filled in place so the tick allocates nothing.
var _eyes := Beat.new()
## Whether the kiss's expression layer is applied, so its release runs once at zero.
var _kiss_face_on := false


## One face per act, built by `BodyActions` once the parts it reads exist.
func _init(body_in: Body = null, host_in: Node = null, kiss_in: Kiss = null,
		pose_in: PoseTypes.Pose = null, clock_in := Callable()) -> void:
	kiss = kiss_in
	pose = pose_in
	clock = clock_in
	bind(body_in, host_in)


## Enter the act: drop the idle presentation's face and set the act's own smile and lids.
func enter() -> void:
	phase = Phase.ACTIVE
	_close_rewarded = false
	glance = 0.0
	_pose_face = ""
	end_mood_face()
	end_face()
	clear_face()
	set_face(0.45, ACT_LIDS)
	_hold_pose_face()


## The act's own smile, with the lids the act wears outside a kiss. The form beat names only how
## warm the line was; the lids stay the body's.
func set_smile(smile: float) -> void:
	set_face(smile, ACT_LIDS)


## Re-apply the act's own face on a retarget: the active smile and lids, without restarting the
## phase or the held mood face.
func reset_act_face() -> void:
	glance = 0.0
	clear_face()
	set_face(0.45, ACT_LIDS)
	_hold_pose_face()


## One fixed step: the lids answer the phase, the pose's resting face is held, the bed kiss writes
## its expression layer and the held mood face ages. All four must run here to beat the game's own
## face controller.
func update(dt: float) -> void:
	glance = _glance_weight()
	_glance_face_tick()
	eyes_for(phase, _close_rewarded, _kiss_active())
	_hold_pose_face()
	if _pose_family() == "bed":
		kiss_face(_kiss_amount())
	if is_instance_valid(mood_face):
		mood_face.tick(dt)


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


## Leave the act: drop the act's own face, the kiss layer and the held post-act face. The body and
## the host are kept on purpose, so the post-act face still lands after the parts are released; only
## the act's claims stop.
func exit() -> void:
	if _pony() != null:
		clear_face()
		end_face()
		kiss_face(0.0)
	shutdown()


## Bind the presented body and the node the held face is parented under. Idempotent when the node
## has not changed, so a swap restarts the held face and a refresh keeps it.
func bind(body_in: Body, host_in: Node) -> void:
	if body_in == null:
		return
	var node := body_in.node()
	if _bound_node != node:
		_end_glance_face()
		end_mood_face()
	body = body_in
	host = host_in
	_bound_node = node


## One context for the consent warning's beat; the caller fills the act values it owns.
func beat_context() -> Beat:
	return Beat.new()


## The act's smile and lids, with an optional hold that clears it again. The timer is created on
## the first call and parented to the host, so a facade built without a tree simply skips the hold.
func set_face(smile: float, lids: float, hold_seconds := 0.0) -> void:
	var pony := _pony()
	if pony == null:
		return
	var face_view := World.face(pony)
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
	_end_glance_face()
	var pony := _pony()
	if pony == null:
		return
	var face_view := World.face(pony)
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
## face phase (`Phase`), not the Act's state name.
func eyes_tick(context: Beat) -> void:
	var pony := _pony()
	if pony == null:
		return
	var face_view := World.face(pony)
	if face_view.controller() == null:
		return
	if context.eyes_active or _now() < stare_release_until or _glance_face_on:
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
	var pony := _pony()
	if pony == null:
		return
	var face_view := World.face(pony)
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
func act_beat(moment: String, context: Beat, debug: bool) -> void:
	debug_enabled = debug
	beat(moment, context)


## Drop the stare release without touching the act face. A climax return and the afterglow start
## re-assert the lids after it.
func release_stare() -> void:
	stare_release_until = 0.0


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
func beat(moment: String, context: Beat) -> void:
	var pony := _pony()
	if pony == null:
		return
	var face_view := World.face(pony)
	var plan := Beat.Plan.from_dict(
		ActFace.plan_for(moment, context.plan_data(moment), face_view.line_faces()))
	if plan.face.is_empty():
		if moment in ["climax", "afterglow"]:
			end_face()
		if moment == "climax" and debug_enabled:
			L.debug("moment=climax style=%s score=%.2f face=wide", [
				plan.style, plan.style_debug.score])
		return
	set_act_face(plan.face, plan.hold_s)
	if plan.fluster_s > 0.0:
		face_view.fluster(plan.fluster_s, true)
	if plan.release_stare:
		stare_release_until = _now() + plan.hold_s + 0.9
	if debug_enabled:
		if moment == "climax":
			L.debug("moment=climax style=%s score=%.2f motion=%.2f both=%.2f affection=%.2f engagement=%.2f penalty=%.2f face=%s", [
				plan.style, plan.style_debug.score, plan.style_debug.motion,
				plan.style_debug.both, plan.style_debug.affection,
				plan.style_debug.engagement, plan.style_debug.penalty, plan.face])
		else:
			L.debug("moment=%s face=%s hold=%.1f", [
				moment, plan.face, plan.hold_s])


## Set one face, or refuse when a line owns the expression; returns whether it applied.
func set_act_face(face: String, hold_s: float) -> bool:
	var pony := _pony()
	if pony == null:
		return false
	var face_view := World.face(pony)
	if not ActFace.valid_face(face, face_view.line_faces()):
		return false
	var controller := face_view.controller()
	if controller == null or not is_instance_valid(controller) \
			or not controller.has_method("set_dialogue"):
		return false
	var current := dialogue_face()
	if not current.is_empty() and current != act_face:
		if debug_enabled:
			L.debug("skip face=%s owner=line current=%s", [face, current])
		return false
	face_view.set_dialogue(face)
	if hold_s > 0.0:
		face_view.finish_dialogue(hold_s)
	act_face = face
	if debug_enabled:
		L.debug("set face=%s hold=%.1f", [face, hold_s])
	return true


## Drop the act's own face and leave any line face alone, so a director line survives teardown.
func end_face() -> void:
	stare_release_until = 0.0
	if act_face.is_empty():
		return
	var pony := _pony()
	if pony != null:
		var face_view := World.face(pony)
		var controller := face_view.controller()
		if controller != null and controller.has_method("clear_dialogue") \
				and dialogue_face() == act_face:
			face_view.clear_dialogue()
			if debug_enabled:
				L.debug("clear face=%s", [act_face])
	act_face = ""


## The face the director's line holds right now, or empty.
func dialogue_face() -> String:
	var pony := _pony()
	if pony == null:
		return ""
	return World.face(pony).dialogue_face()


## Apply the live debug flag; act faces play either way, and the post-act face is independent.
func sync_settings(debug: bool) -> void:
	debug_enabled = debug


## Debug preview: set one base-game face on the current act. A speaking line still wins.
func force_face(face: String) -> bool:
	return set_act_face(face, 3.0)


## Debug view for the "Show act face" action. Context: `state`, `hud_mood`, `base_mood`,
## `mode`, `blush_arc`.
func rows(context: Beat) -> Array[String]:
	var result: Array[String] = []
	var pony := _pony()
	result.append("pony=%s state=%d hud_mood=%s base_mood=%s" % [
		str(pony.name) if pony != null else "?", context.state,
		str(context.hud_mood), str(context.base_mood)])
	result.append("act_face=%s dialogue_face=%s glance=%.2f stare_release=%.2f" % [
		act_face, dialogue_face(), glance, maxf(0.0, stare_release_until - _now())])
	var fluster := World.face(pony).fluster_amount() if pony != null else 0.0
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
func start_post_act(context: Beat) -> void:
	warm_note = false
	var pony := _pony()
	if context.stopped or pony == null or not _host_ok():
		return
	var summary := context.summary
	var face := ""
	var mood := ""
	var blush := 0.0
	var warm := false
	if summary != null and summary.present:
		face = ActFace.face_for_summary_hold(summary.to_dict())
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


## Hold one face for the mood's freshness. The node lives in `mood_face.gd`; this facade owns its
## lifetime and the warm-note flag.
func start_mood_face(mood: String, face: String, blush: float, warm_note_value: bool) -> void:
	var pony := _pony()
	if not _host_ok() or pony == null or face.is_empty():
		return
	if not ActFace.valid_face(face, World.face(pony).line_faces()):
		return
	end_mood_face()
	mood_face = MoodFace.new()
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
	start_mood_face(mood, str(ActFace.MOOD_FACES.get(mood, "")), 0.0, false)


## Teardown: drop the held face and the act's own face.
func shutdown() -> void:
	end_face()
	_end_glance_face()
	_pose_face = ""
	glance = 0.0
	if is_instance_valid(mood_face):
		mood_face.queue_free()
	mood_face = null
	if is_instance_valid(face_timer):
		face_timer.queue_free()
	face_timer = null
	act_eyes_released = false
	warm_note = false


## The current body node, read at use so a retarget needs no cache.
func _pony() -> Node3D:
	return body.node() if body != null else null


func _host_ok() -> bool:
	return is_instance_valid(host) and host.is_inside_tree()


func _now() -> float:
	return float(clock.call()) if clock.is_valid() else 0.0


## The eased kiss lean, or zero when no kiss part is bound.
func _kiss_amount() -> float:
	return kiss.amount() if kiss != null else 0.0


## The pose family from the pose part; empty when the pose or its view is absent.
func _pose_family() -> String:
	var view: Variant = pose.view() if pose != null else null
	return str(view.family) if view != null else ""


## The pose id from the pose part; empty when it has no request.
func _pose_id() -> String:
	return pose.pose_id() if pose != null else ""


## The face this pose wears between beats: the missionary act keeps the game's affection face;
## every other pose keeps only the act's own smile.
func _pose_face_for() -> String:
	return MISSIONARY_FACE if _pose_id() == PoseSpecs.MISSIONARY else ""


## Hold the pose's resting face on the active act. A spoken line, a warning or an overwhelmed
## beat owns the expression for its hold, and the resting face returns after it. The climax and
## the afterglow name their own faces, so this writes nothing there.
func _hold_pose_face() -> void:
	if phase != Phase.ACTIVE:
		return
	var wanted := _pose_face_for()
	if wanted == _pose_face:
		if not wanted.is_empty() and dialogue_face().is_empty():
			set_act_face(wanted, 0.0)
		return
	if not _pose_face.is_empty() and act_face == _pose_face:
		end_face()
	_pose_face = wanted
	if not wanted.is_empty() and dialogue_face().is_empty():
		set_act_face(wanted, 0.0)


func _kiss_active() -> bool:
	return kiss != null and (kiss.shown() or kiss.active())


## The glance's face weight from the live pose view, or zero outside a pose.
func _glance_weight() -> float:
	if pose == null:
		return 0.0
	var view: Variant = pose.view()
	if view == null:
		return 0.0
	return clampf(float(view.glance_face), 0.0, 1.0)


## The glance wears the game's affectionate face. A kiss, a spoken line or a non-active phase
## keeps the glance from taking the expression; clearing the glance returns the act's own face.
func _glance_face_tick() -> void:
	var active := glance > 0.001 and phase == Phase.ACTIVE and not _kiss_active()
	if not active:
		_end_glance_face()
		return
	var current := dialogue_face()
	if not current.is_empty() and current != AFFECTIONATE_FACE:
		_glance_face_on = false
		if act_face == AFFECTIONATE_FACE:
			act_face = ""
		return
	if _glance_face_on and act_face == AFFECTIONATE_FACE:
		return
	if set_act_face(AFFECTIONATE_FACE, 0.0):
		_glance_face_on = true


func _end_glance_face() -> void:
	if not _glance_face_on:
		return
	if act_face == AFFECTIONATE_FACE:
		end_face()
	_glance_face_on = false
