extends "../types.gd".State
## Progress: the live act's default frame. The climax is a phase of this state, not a state. The
## readiness part is this act's meter; only Progress scores an act. The order is the live frame's:
## the hold, the pose edge, the input and the kiss, the tracker's fan-out, the scene lease, consent,
## the camera and hands, the presentation, the line channel, the auto stroke, then the phase and the
## checks.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Readiness := preload("../readiness/part.gd")
const BodyImpact := preload("../body/types.gd").BodyImpact
const PoseSpecs := preload("res://mods/unfplap/poses/definitions.gd")
const Afterglow := preload("afterglow.gd")
const PoseView := preload("res://mods/unfplap/shared/pose_view.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const ACT_CONTROL := preload("res://mods/unfplap/shared/act_control.gd")
const PERF := preload("../../shared/perf.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The inner phase. The climax changes little: scoring pauses, presentation continues.
enum Phase { ACTIVE, CLIMAX }

## The fixed climax span. It is the act's phase length, not a config field.
const CLIMAX_SECONDS := 5.0
## The scene's own running check cadence.
const CHECK_SECONDS := 0.25
## The consent part's one verb; `WARN` presented itself.
const CONSENT_STOP := 2
## The kiss's soft repeat: a fresh kiss sounds on its first frame, then the gap holds the rest.
const KISS_SOUND_MIN := 2.0
const KISS_SOUND_MAX := 3.4

var _readiness: Readiness
var _phase := Phase.ACTIVE
var _span := 0.0
var _check_left := 0.0
## The act's own kiss is on. The body's kiss follows this, not the stock kiss's release, so the
## camera, the face and the gaze fall with the player's request.
var _kiss_on := false
var _kiss_sound_left := 0.0
## This step's smack request, handed from the input verb to the hands' own tick.
var _smack_requested := false
## The stroke event record, filled in place so the impact fan-out allocates nothing.
var _hit := BodyImpact.new()


func name() -> String:
	return "Progress"


func enter(act: T.Act, parts: T.Parts) -> void:
	_phase = Phase.ACTIVE
	_span = 0.0
	_check_left = CHECK_SECONDS
	_kiss_on = false
	_kiss_sound_left = 0.0
	_smack_requested = false
	act.climax = false
	parts.set_pose_presentation(true, false)
	_readiness = parts.readiness
	_readiness.start(act.mare_id, act.metrics)
	# The pose settled in Start, so the meter's scoring window is open from the first frame.
	_readiness.activate()
	_begin_consent(act, parts)
	parts.hud.card(parts.live)


func present(dt: float, _act: T.Act, parts: T.Parts) -> void:
	parts.hands.present()
	parts.hud.card(parts.live)
	parts.body_session.presentation().voice_tick(dt, name(), _readiness.rate(),
		_phase == Phase.CLIMAX)


func update(dt: float, act: T.Act, parts: T.Parts) -> T.State:
	# Read the hold every frame, in every phase: a hold that fires during the climax is spent, so
	# the afterglow still needs a fresh press.
	PERF.begin("act_progress_hold")
	var held := _take_hold(parts)
	PERF.end("act_progress_hold")
	PERF.begin("act_progress_pose")
	parts.pose.tick(dt)
	PERF.end("act_progress_pose")
	if _take_cancel(parts):
		return Finish.new(Types.FinishReason.EARLY)
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	var family := _family(parts)
	PERF.begin("act_progress_input")
	_smack_requested = _take_input(parts, dt)
	if _smack_requested:
		parts.hands.set_profile(C.char(act.mare_id).raw())
	PERF.end("act_progress_input")
	PERF.begin("act_progress_kiss")
	_take_kiss(parts, family)
	PERF.end("act_progress_kiss")
	PERF.begin("act_progress_readiness")
	var events := _readiness.tick(dt, act.shaft_length, family, act.heat)
	PERF.end("act_progress_readiness")
	PERF.begin("act_progress_dispatch")
	_dispatch(parts, events)
	PERF.end("act_progress_dispatch")
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	PERF.begin("act_progress_hold_frame")
	_hold_frame(parts, family)
	PERF.end("act_progress_hold_frame")
	PERF.begin("act_progress_consent")
	var consent_stop := _consent_stop(parts)
	PERF.end("act_progress_consent")
	if consent_stop:
		return Finish.new(Types.FinishReason.STOPPED)
	_camera_frame(parts, dt)
	PERF.begin("act_progress_presentation")
	_presentation(act, parts, dt, family)
	PERF.end("act_progress_presentation")
	PERF.begin("act_progress_line")
	_line_frame(parts, dt)
	PERF.end("act_progress_line")
	PERF.begin("act_progress_phase")
	var next_state: T.State = null
	if _phase == Phase.ACTIVE:
		if _readiness.climaxed():
			_begin_climax(act, parts)
		elif held and _readiness.climaxes() > 0:
			next_state = Afterglow.new()
	elif _advance_climax(act, parts, dt):
		next_state = Afterglow.new()
	PERF.end("act_progress_phase")
	if next_state != null:
		return next_state
	PERF.begin("act_progress_scene")
	var scene_ok := _scene_step(act, parts, dt)
	PERF.end("act_progress_scene")
	if not scene_ok:
		return Finish.new(Types.FinishReason.EARLY)
	PERF.begin("act_progress_present")
	# Her lids answer the phase last, so the camera's own writers cannot beat the face.
	if parts.external != null:
		var face_hold := parts.external.take_face_hold()
		if face_hold > 0.0:
			parts.body_session.presentation().face_climax_hold(face_hold)
	parts.body_session.presentation().present(dt, act.clock)
	PERF.end("act_progress_present")
	return null


func exit(act: T.Act, parts: T.Parts) -> void:
	act.climax = false
	# The kiss belongs to the live act; the held afterglow starts without one.
	_end_kiss(parts)
	# Progress owns the meter's scoring window; the afterglow drains from here.
	_readiness.end_act()


## The body resumed inside this state: the session rebuilt the pose, the camera and the sound, and
## the phase's own shot is re-asserted here. A climax keeps its remaining span and its one
## presentation; the active shot starts clean.
func resume_body(_act: T.Act, parts: T.Parts) -> void:
	if _phase == Phase.CLIMAX:
		parts.camera.climax(maxf(_span, 0.0))
		var body := parts.body_session.presentation()
		body.reactions_climax()
		body.face_climax()
		return
	parts.camera.reset_shot()


## Her stored tolerance and the act's first-time note; the consent part owns the rest.
func _begin_consent(act: T.Act, parts: T.Parts) -> void:
	parts.consent.bind_readiness(_readiness)
	var tolerance := str(C.char(act.mare_id).preferences.get("tolerance", "normal"))
	parts.consent.start(tolerance)
	parts.consent.set_live(true)


## One input frame: her stroke is meter work and the auto stroke is the input part's own, so a
## generated move arrives through the same `take_stroke` verb; an external hold parks that input
## and drives the depth itself. The smack request is returned to the caller, which hands it to the
## hands' own tick.
func _take_input(parts: T.Parts, dt: float = 0.0) -> bool:
	var readiness := _readiness
	if readiness == null:
		readiness = parts.readiness
	var external := parts.external
	if external != null and external.has_hold():
		# The hold owns the depth: drop any stale stroke and walk toward the held target at the
		# shared rate, clamped to the signed standoff and the live reach.
		parts.input.take_stroke()
		var reach := readiness.reach_m()
		var target := clampf(external.hold_target,
			-minf(ACT_CONTROL.STANDOFF_M, reach), reach)
		var next := move_toward(readiness.penetration_m(), target,
			ACT_CONTROL.HOLD_RATE_MPS * dt)
		var events := readiness.set_hold_penetration(next)
		_dispatch(parts, events)
	else:
		var stroke := parts.input.take_stroke()
		if not is_zero_approx(stroke):
			var events := readiness.thrust(stroke)
			_dispatch(parts, events)
	return parts.input.take_smack()


## One kiss frame. The input part decided whether the player asked; the state owns the kiss latch and
## the state every reader follows, so a refused stock kiss is no kiss and no score. The stock
## affection can end itself underneath the act (a hug release); the act's kiss goes with it.
func _take_kiss(parts: T.Parts, family := "") -> void:
	var body := parts.body_session.presentation()
	if _kiss_on and (family if not family.is_empty() else _family(parts)) == "standing" \
			and not body.kiss_active():
		_end_kiss(parts)
	var intent := parts.input.take_kiss()
	if intent != null:
		if intent.stop:
			_end_kiss(parts)
		elif intent.start:
			_begin_kiss(parts, intent.side)
	if body.kiss_shown() != _kiss_on:
		body.kiss_set_shown(_kiss_on)


## A kiss the act asked for. The standing pose takes the game's own kiss, which can refuse; the bed
## kiss is the face's expression layer and has nothing to start. The side is the player's raw lean;
## the body's kiss keeps it for the camera's own use.
func _begin_kiss(parts: T.Parts, side: float) -> void:
	if _kiss_on:
		return
	var body := parts.body_session.presentation()
	if not body.kiss_begin(side):
		return
	_kiss_on = true
	_readiness.touch("kiss")
	# A kiss is one meter touch and one anatomy reaction, the fan-out a landed smack also gets.
	body.anatomy_react()


## The kiss ended: the stock affection eases out and every reader falls with the body's kiss. The
## shoulder glance a full lean fired is dropped here, so its own timer starts again instead of
## returning mid-kiss.
func _end_kiss(parts: T.Parts) -> void:
	if not _kiss_on:
		return
	_kiss_on = false
	parts.body_session.presentation().kiss_end()
	parts.camera.note_forced_glance("")
	var view := parts.camera.view_controller()
	if view != null:
		view.clear_glance()


## The kiss's soft repeat. It is keyed on the act's own kiss rather than on the stock release, so
## the fade-out is silent and the next kiss sounds on its first frame.
func _kiss_sound_tick(parts: T.Parts, dt: float) -> void:
	if not _kiss_on:
		_kiss_sound_left = 0.0
		return
	_kiss_sound_left -= dt
	if _kiss_sound_left > 0.0:
		return
	parts.body_session.presentation().mouth_kiss()
	_kiss_sound_left = randf_range(KISS_SOUND_MIN, KISS_SOUND_MAX)


## The stroke fan-out: a closed stroke's bottom is the plap, the jiggle, the ears and the blush.
## The meter owns the math and the events; this only presents them, through the one body impact.
func _dispatch(parts: T.Parts, events: Array) -> void:
	for event: Variant in events:
		if str(event.kind) != "impact":
			continue
		PERF.begin("act_progress_impact")
		_impact(parts, event)
		PERF.end("act_progress_impact")


func _impact(parts: T.Parts, event: Variant) -> void:
	var view: PoseView = parts.pose.view()
	var contact := str(view.contact_kind) if view != null else "none"
	_hit.jiggle = float(event.jiggle)
	_hit.visual = float(event.visual)
	_hit.tier = str(event.tier)
	_hit.strength = float(event.strength)
	_hit.gap = float(event.gap)
	_hit.end_depth = float(event.end_depth)
	_hit.impact_speed = float(event.impact_speed)
	_hit.plap = bool(event.plap)
	_hit.contact = contact
	_hit.quiet = contact == "mouth" or contact == "face"
	PERF.begin("act_progress_impact_present")
	parts.body_session.presentation().impact(_hit)
	PERF.end("act_progress_impact_present")
	if not _hit.quiet and parts.integrations != null:
		PERF.begin("act_progress_integrations_thrust")
		parts.integrations.thrust(_hit.jiggle)
		PERF.end("act_progress_integrations_thrust")


## The scene lease, kept every frame: the navigator, her attention and the face turn.
func _hold_frame(parts: T.Parts, family := "") -> void:
	parts.hold.set_pose_family(family if not family.is_empty() else _family(parts))
	parts.hold.keep_nav()
	parts.hold.keep_attention()
	parts.hold.pause_face_turn(false)


## The consent poll. A stop is the part's verb: it opens the stop, and Finish presents it after the
## teardown so the line and the withdrawal land once.
func _consent_stop(parts: T.Parts) -> bool:
	if int(parts.consent.tick()) != CONSENT_STOP:
		return false
	parts.consent.begin_stop(str(parts.consent.stop_kind))
	return true


## The fixed-step camera and hands: the camera's shot, then the hands' own verdict from it. The
## hands return their one-shot effects, applied here in the order the body expects.
func _camera_frame(parts: T.Parts, dt: float) -> void:
	PERF.begin("act_progress_camera")
	parts.camera.tick(dt)
	PERF.end("act_progress_camera")
	PERF.begin("act_progress_hands")
	var events := parts.hands.tick(dt, _smack_requested)
	if not events.touch_kind.is_empty():
		_readiness.touch(events.touch_kind)
	if events.impact:
		parts.body_session.presentation().smack()
	if events.smack_started:
		parts.body_session.presentation().anatomy_react()
	PERF.end("act_progress_hands")


## The act's own presentation: her reaction surfaces, the kiss and the wings through one typed
## handle. The cue edge is the meter's, read once after it stepped.
func _presentation(act: T.Act, parts: T.Parts, dt: float, family := "") -> void:
	parts.body_session.presentation().tick(dt, act.clock, false,
		family if not family.is_empty() else _family(parts),
		_readiness.satisfaction(), parts.camera.lean_view_side)
	_kiss_sound_tick(parts, dt)
	parts.integrations.tick(dt, _phase == Phase.CLIMAX)
	if _readiness.cue_changed():
		parts.dialogue.admit_cue(act.clock)


## The line channel: her cues and the bystanders' own turns.
func _line_frame(parts: T.Parts, dt: float) -> void:
	parts.dialogue.tick()
	parts.dialogue.bystander_tick(dt)


## The auto stroke, generated by the input part and fed through the same tracker as the mouse.
## The meter filled: the climax phase opens. The score pauses, the presentation continues, and her
## satisfaction is spent by the part when the span ends.
func _begin_climax(act: T.Act, parts: T.Parts) -> void:
	_phase = Phase.CLIMAX
	_span = CLIMAX_SECONDS
	act.climax = true
	_readiness.begin_climax(CLIMAX_SECONDS)
	parts.camera.climax(CLIMAX_SECONDS)
	var body := parts.body_session.presentation()
	body.reactions_climax()
	body.face_climax()
	parts.dialogue.end_act(act.request.event_id, true)
	parts.hud.set_state(name())
	parts.body_session.presentation().voice_climax()


## The span ran out: either the next stretch or the afterglow once she reached the act's limit.
func _advance_climax(act: T.Act, parts: T.Parts, dt: float) -> bool:
	_span -= dt
	if _span > 0.0:
		return false
	_readiness.end_climax()
	parts.camera.reset_shot()
	# Back to the act's own face: the body's face entry is the one route that both resets the phase
	# and re-applies the active face.
	parts.body_session.presentation().face_enter()
	if _readiness.climaxes() >= int(C.max_pony_climaxes):
		return true
	_phase = Phase.ACTIVE
	act.climax = false
	return false


## The scene's running check: the world is still there, she is still there and free, the bed the
## act was placed on is still a bed, and nothing started underneath the act that would interrupt it.
func _scene_step(act: T.Act, parts: T.Parts, dt: float) -> bool:
	_check_left -= dt
	if _check_left > 0.0:
		return true
	_check_left = CHECK_SECONDS
	if not World.ready():
		return false
	if not act.mare.live():
		return false
	if _interrupted(act, parts):
		return false
	var bed: Node3D = act.request.bed as Node3D
	if is_instance_valid(bed):
		return World.real_bed(bed) != null
	return not bool(PoseSpecs.scene(act.request.pose).get("requires_bed", false))


## The interruptions the act will not survive: she was picked up, or a stock affection that is not
## the act's own kiss started on her. The act's kiss is part of the act, not an interruption.
func _interrupted(act: T.Act, parts: T.Parts) -> bool:
	if act.mare.is_held():
		return true
	var kind := act.mare.affection_kind()
	if kind.is_empty():
		return false
	if kind != "kiss":
		return true
	return parts.body_session == null or not parts.body_session.presentation().kiss_active()


func _family(parts: T.Parts) -> String:
	var view: Variant = parts.pose.view()
	return str(view.family) if view != null else ""


func _take_hold(parts: T.Parts) -> bool:
	return parts.input.end_hold()


func _take_cancel(parts: T.Parts) -> bool:
	return parts.input.cancel()
