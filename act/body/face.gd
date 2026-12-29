extends RefCounted
## The body's face: the line-face rule, the lids, the warning face and the held post-act face.
## It is one of the body presentation modules `BodyPresentation` owns; the Act names a moment and
## never sees this file.
##
## Nothing here ticks on its own — the body presentation calls every entry. The game's face
## controller does its work in the fixed step, so the lids, the pose's resting face, the kiss layer
## and the held mood face all write there and this part needs no render-time write.

const ActFace := preload("../../shared/act_face.gd")
const Types := preload("../../shared/types.gd")
const MoodFace := preload("mood_face.gd")
const Face := preload("../../body/face.gd")
const Body := preload("../../body/body.gd")
const Kiss := preload("kiss.gd")
const PoseTypes := preload("../../poses/types.gd")
const PoseSpecs := preload("../../poses/definitions.gd")

## The face's phase. The Act names it; the lids follow it. A held afterglow reads the close
## variant when the close window was rewarded.
enum Phase { ACTIVE, CLIMAX, AFTERGLOW }

## The act's eyelid values, applied outside a kiss.
const ACT_LIDS := 0.45
const CLIMAX_LIDS := 0.0
const AFTERGLOW_LIDS := 0.9
const AFTERGLOW_CLOSE_LIDS := 0.95
## How long the consent warning's displeasure face holds before the act's own face returns.
const WARNING_HOLD_S := 3.0

## The stock game line face the act wears over the body's mod-owned heart-eyed overlay. The
## missionary act holds it through the active strokes and the standing glance wears it.
const AFFECTIONATE_FACE := "affectionate"
const MISSIONARY_FACE := AFFECTIONATE_FACE

## The stable body the face writes to. It is a handle, so the bind seam re-points it without a
## token compare.
var body: Body = null
## The node the held mood face is parented under.
var host: Node = null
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
## The warm prompt note that goes with a positive post-act face.
var warm_note := false
## The live phase and the close window's reward, read by the lid tick.
var phase := Phase.ACTIVE
var _close_rewarded := false
## The look-back's live face weight. The pose view publishes it; it stays zero outside the glance
## and never takes the expression from a spoken line.
var glance := 0.0
## True while the glance's heart-eyed face is applied, so its release runs once.
var _glance_face_on := false
## The exact face the glance put, so its release never clears the pose's same-named resting face.
var _glance_face := ""
## The resting face this part put on the live pose, so a pose change drops only its own face.
var _pose_face := ""
## The lid tick's own values, written in place so the tick allocates nothing.
var _eyes_state := Phase.ACTIVE
var _eyes_close_rewarded := false
var _eyes_active := false
## Whether the kiss's expression layer is applied, so its release runs once at zero.
var _kiss_face_on := false
## The last kiss expression amount written, so a steady kiss does not rewrite the mouth every tick.
var _kiss_face_applied := -1.0
## Processed-clock end of a transient climax face; negative when none is forced.
var _forced_climax_until := -1.0
## The last stare state applied to the face controller: -1 unknown, 0 released, 1 lids on.
var _eyes_applied_on := -1
var _eyes_applied_lids := -1.0


## One face per act, built by `BodyPresentation` once the parts it reads exist.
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
	_forced_climax_until = -1.0
	glance = 0.0
	_pose_face = ""
	end_mood_face()
	end_face()
	clear_face()
	set_face(0.45, ACT_LIDS)
	_hold_pose_face()
	_hold_heart_face()


## The act's own smile, with the lids the act wears outside a kiss. The form call names only how
## warm the line was; the lids stay the body's.
func set_smile(smile: float) -> void:
	set_face(smile, ACT_LIDS)


## Re-apply the act's own face on a retarget: the active smile and lids, without restarting the
## phase or the held mood face.
func reset_act_face() -> void:
	_forced_climax_until = -1.0
	glance = 0.0
	clear_face()
	set_face(0.45, ACT_LIDS)
	_hold_pose_face()
	_hold_heart_face()


## One fixed step: the lids answer the phase, the pose's resting face is held, the bed kiss writes
## its expression layer and the held mood face ages. All four must run here to beat the game's own
## face controller.
func update(dt: float) -> void:
	if _forced_climax_until >= 0.0:
		if phase == Phase.CLIMAX or _now() >= _forced_climax_until:
			_forced_climax_until = -1.0
			_restore_phase_face()
		else:
			eyes_for(Phase.CLIMAX, false, _kiss_active())
			if is_instance_valid(mood_face):
				mood_face.tick(dt)
			return
	glance = _glance_weight()
	_glance_face_tick()
	eyes_for(phase, _close_rewarded, _kiss_active())
	_hold_pose_face()
	_hold_heart_face()
	if _pose_family() == "bed":
		kiss_face(_kiss_amount())
	if is_instance_valid(mood_face):
		mood_face.tick(dt)


## Enter the climax: the wide mouth, closed lids and the released stare.
func climax() -> void:
	phase = Phase.CLIMAX
	_forced_climax_until = -1.0
	release_stare()
	set_face(0.3, CLIMAX_LIDS)


## Play her climax face transiently for a span without entering the climax phase. A real climax
## owns the face and ignores the request.
func play_climax(hold_s: float) -> void:
	if not is_finite(hold_s) or hold_s <= 0.0 or phase == Phase.CLIMAX:
		return
	end_face()
	_end_glance_face()
	release_stare()
	_forced_climax_until = _now() + hold_s
	set_face(0.3, CLIMAX_LIDS)


## Enter the held post-act: the relaxed smile and the afterglow lids. A rewarded close keeps the
## brighter face and the tighter lids.
func afterglow(close_rewarded: bool = false) -> void:
	phase = Phase.AFTERGLOW
	_close_rewarded = close_rewarded
	_forced_climax_until = -1.0
	release_stare()
	set_face(0.9 if close_rewarded else 0.85,
		AFTERGLOW_CLOSE_LIDS if close_rewarded else AFTERGLOW_LIDS)


## Leave the act: drop the act's own face, the kiss layer and the held post-act face. The body and
## the host are kept on purpose, so the post-act face still lands after the parts are released; only
## the act's claims stop.
func exit() -> void:
	_forced_climax_until = -1.0
	var face_view := _face()
	if face_view != null:
		face_view.clear_viseme()
		clear_face()
		end_face()
		kiss_face(0.0)
	shutdown()


## Bind the presented body and the node the held face is parented under. The session calls this at
## the retarget seam, so the held glance and mood face end before the new body takes over.
func bind(body_in: Body, host_in: Node) -> void:
	if body_in == null:
		return
	_end_glance_face()
	end_mood_face()
	body = body_in
	host = host_in
	_eyes_applied_on = -1
	_eyes_applied_lids = -1.0
	_kiss_face_on = false
	_kiss_face_applied = -1.0


## The act's smile and lids.
func set_face(smile: float, lids: float) -> void:
	var face_view := _face()
	if face_view == null:
		return
	face_view.touch("unfplap_state", smile, 0.0)
	face_view.stare(true, lids)
	_eyes_applied_on = 1
	_eyes_applied_lids = lids
	act_eyes_released = false


## Clear the act's smile and lids.
func clear_face() -> void:
	_end_glance_face()
	var face_view := _face()
	if face_view == null:
		return
	face_view.stare(false)
	face_view.release_touch("unfplap_state")
	_eyes_applied_on = 0
	_eyes_applied_lids = -1.0


## The act's lids for the live phase; the Act sets the phase at every transition and the part's
## update calls this once per fixed step.
func eyes_for(phase_value: int, close_rewarded: bool, eyes_active: bool) -> void:
	_eyes_state = phase_value
	_eyes_close_rewarded = close_rewarded
	_eyes_active = eyes_active
	_eyes_tick()


## Outside a kiss the act owns the lids, reasserted on every tick.
func _eyes_tick() -> void:
	var face_view := _face()
	if face_view == null:
		return
	var release_timer := stare_release_until > 0.0 and _now() < stare_release_until
	if _eyes_active or release_timer or _glance_face_on:
		if not act_eyes_released or _eyes_applied_on != 0:
			face_view.stare(false)
			act_eyes_released = true
			_eyes_applied_on = 0
			_eyes_applied_lids = -1.0
		return
	act_eyes_released = false
	var lids := -1.0
	match _eyes_state:
		Phase.ACTIVE:
			lids = ACT_LIDS
		Phase.CLIMAX:
			lids = CLIMAX_LIDS
		Phase.AFTERGLOW:
			lids = AFTERGLOW_CLOSE_LIDS if _eyes_close_rewarded else AFTERGLOW_LIDS
	if lids < 0.0:
		return
	if _eyes_applied_on == 1 and is_equal_approx(_eyes_applied_lids, lids):
		return
	face_view.stare(true, lids)
	_eyes_applied_on = 1
	_eyes_applied_lids = lids


## The kiss's expression layer, applied and released by its own amount: the smile source the act
## already sums and the two mouth shapes. The camera owns the amount and the aim.
func kiss_face(amount: float) -> void:
	var face_view := _face()
	if face_view == null:
		return
	if amount <= 0.0001:
		if not _kiss_face_on:
			return
		face_view.release_touch("affection")
		face_view.set_expression("pout", 0.0)
		face_view.set_expression("open_soft", 0.0)
		_kiss_face_on = false
		_kiss_face_applied = -1.0
		return
	if _kiss_face_on and is_equal_approx(_kiss_face_applied, amount):
		return
	face_view.touch("affection", 0.25 * amount, 0.95 * amount)
	face_view.set_expression("pout", 0.18 * amount)
	face_view.set_expression("open_soft", 0.025 * amount)
	_kiss_face_on = true
	_kiss_face_applied = amount


## The consent warning's displeasure face, held for the warning's own span. A forgiving mare reads
## sad, everyone else annoyed; the build's table decides whether the name exists.
func warning_face(tolerance: String) -> void:
	set_act_face("sad" if tolerance == "forgiving" else "annoyed", WARNING_HOLD_S)


## Drop the stare release without touching the act face. A climax return and the afterglow start
## re-assert the lids after it.
func release_stare() -> void:
	stare_release_until = 0.0


## Set one face, or refuse when a line owns the expression; returns whether it applied.
func set_act_face(face: String, hold_s: float) -> bool:
	var face_view := _face()
	if face_view == null:
		return false
	if not ActFace.valid_face(face, face_view.line_faces()):
		return false
	if not face_view.apply_face(face, hold_s, act_face):
		return false
	act_face = face
	return true


## Drop the act's own face and leave any line face alone, so a director line survives teardown.
func end_face() -> void:
	stare_release_until = 0.0
	if act_face.is_empty():
		return
	var face_view := _face()
	if face_view != null:
		face_view.clear_face(act_face)
	act_face = ""


## The face the director's line holds right now, or empty.
func dialogue_face() -> String:
	var face_view := _face()
	return face_view.dialogue_face() if face_view != null else ""


## Debug preview: set one base-game face on the current act. A speaking line still wins.
func debug_force_face(face: String) -> bool:
	return set_act_face(face, 3.0)


## Debug view for the "Show act face" action.
func debug_rows() -> Array[String]:
	var result: Array[String] = []
	result.append("pony=%s phase=%d glance=%.2f" % [
		body.display_name() if body != null else "?", phase, glance])
	result.append("act_face=%s dialogue_face=%s stare_release=%.2f" % [
		act_face, dialogue_face(), maxf(0.0, stare_release_until - _now())])
	if is_instance_valid(mood_face):
		result.append("mood_face face=%s mood=%s left=%.1f warm=%s" % [
			mood_face.face, mood_face.mood, mood_face._left, str(warm_note)])
	else:
		result.append("mood_face none warm=%s" % str(warm_note))
	return result


## The post-act face and its warm note. A bad act shows the summary mood instead of a warm face.
## With no summary the only fallback is the relaxed face, and only at her aftercare minimum.
func start_post_act(summary: Types.ActSummary, tolerance: String, stopped: bool,
		satisfied: float, aftercare_min: float) -> void:
	warm_note = false
	var face_view := _face()
	if stopped or face_view == null or not _host_ok():
		return
	var row := _summary_row(summary, tolerance, stopped)
	var face := ""
	var mood := ""
	var blush := 0.0
	var warm := false
	if not row.is_empty():
		face = ActFace.face_for_summary_hold(row)
		mood = str(row.get("mood", ""))
		warm = bool(row.get("reward", false)) and satisfied >= aftercare_min
		if warm:
			blush = 0.35
	elif satisfied >= aftercare_min:
		face = "relaxed"
		blush = 0.35
		warm = true
	if face.is_empty():
		return
	start_mood_face(mood, face, blush, warm)


## The summary row the held-face policy reads; empty when the act graded nothing.
func _summary_row(summary: Types.ActSummary, tolerance: String, stopped: bool) -> Dictionary:
	if summary == null:
		return {}
	return {
		"stopped": stopped,
		"tolerance": tolerance,
		"severe": summary.severe,
		"early": summary.ending == Types.FinishReason.EARLY,
		"grade": summary.grade,
		"mood": summary.mood,
		"reward": summary.reward,
	}


## Hold one face for the mood's freshness. The node lives in `mood_face.gd`; this facade owns its
## lifetime and the warm-note flag.
func start_mood_face(mood: String, face: String, blush: float, warm_note_value: bool) -> void:
	var face_view := _face()
	if not _host_ok() or face_view == null or face.is_empty():
		return
	if not ActFace.valid_face(face, face_view.line_faces()):
		return
	end_mood_face()
	mood_face = MoodFace.new()
	mood_face.name = "UnfplapMoodFace"
	mood_face.body = body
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
	_forced_climax_until = -1.0
	end_face()
	_end_glance_face()
	_pose_face = ""
	glance = 0.0
	if is_instance_valid(mood_face):
		mood_face.queue_free()
	mood_face = null
	act_eyes_released = false
	warm_note = false


## The body's face view, read at use so the handle owns the current node.
func _face() -> Face:
	return body.face() if body != null else null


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


## The face this pose wears between beats: the lying and riding bed poses keep the heart-eyed
## face; every other pose keeps only the act's own smile.
func _pose_face_for() -> String:
	var id := _pose_id()
	return MISSIONARY_FACE if id == PoseSpecs.MISSIONARY or id == PoseSpecs.COWGIRL else ""


## Hold the pose's resting face on the active act. A spoken line or a warning owns the expression
## for its hold, and the resting face returns after it. The climax and the afterglow name their own
## faces, so this writes nothing there.
func _hold_pose_face() -> void:
	if phase != Phase.ACTIVE:
		return
	var wanted := _pose_face_for()
	if wanted == _pose_face:
		if wanted.is_empty():
			return
		var face_view := _face()
		if face_view == null:
			return
		var current := face_view.dialogue_face()
		# Already held or a spoken line owns the expression: no write this tick.
		if current == wanted or not current.is_empty():
			return
		set_act_face(wanted, 0.0)
		return
	if not _pose_face.is_empty() and act_face == _pose_face:
		end_face()
	_pose_face = wanted
	if not wanted.is_empty():
		var face_view := _face()
		if face_view != null and face_view.dialogue_face().is_empty():
			set_act_face(wanted, 0.0)


## The heart-eyed look layers the mod's eye and blush recipe over the stock affectionate face
## while this part owns that face in the active phase; a spoken line, warning or non-active phase
## lets the game's own face show.
func _hold_heart_face() -> void:
	if phase != Phase.ACTIVE or dialogue_face() != AFFECTIONATE_FACE:
		return
	var face_view := _face()
	if face_view != null:
		face_view.hold_heart_face()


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


## The glance wears the act's heart-eyed face. A kiss, a spoken line or a non-active phase
## keeps the glance from taking the expression; clearing the glance returns the act's own face.
func _glance_face_tick() -> void:
	var active := glance > 0.001 and phase == Phase.ACTIVE and not _kiss_active()
	if not active:
		_end_glance_face()
		return
	var current := dialogue_face()
	if not current.is_empty() and current != AFFECTIONATE_FACE:
		if _glance_face_on:
			end_face()
			_glance_face_on = false
		_glance_face = ""
		return
	if _glance_face_on and act_face == _glance_face:
		return
	if set_act_face(AFFECTIONATE_FACE, 0.0):
		_glance_face_on = true
		_glance_face = AFFECTIONATE_FACE


func _end_glance_face() -> void:
	if not _glance_face_on:
		_glance_face = ""
		return
	# The pose may wear the same face as its resting face. Only clear the claim the glance owns.
	if act_face == _glance_face and _pose_face != _glance_face:
		end_face()
	_glance_face_on = false
	_glance_face = ""


## Restore the phase's own face after a transient climax face expires. A real climax re-asserts
## itself through `climax()`, so it needs no restore here.
func _restore_phase_face() -> void:
	match phase:
		Phase.ACTIVE:
			set_face(0.45, ACT_LIDS)
			_hold_pose_face()
		Phase.AFTERGLOW:
			set_face(0.9 if _close_rewarded else 0.85,
				AFTERGLOW_CLOSE_LIDS if _close_rewarded else AFTERGLOW_LIDS)
		_:
			pass
