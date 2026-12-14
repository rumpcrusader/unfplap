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
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const Afterglow := preload("afterglow.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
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
## The stroke event record, filled in place so the impact fan-out allocates nothing.
var _hit := BodyImpact.new()


func name() -> String:
	return "Progress"


func enter(ctx: T.Context) -> void:
	_phase = Phase.ACTIVE
	_span = 0.0
	_check_left = CHECK_SECONDS
	_kiss_on = false
	_kiss_sound_left = 0.0
	ctx.climax = false
	ctx.set_pose_presentation(true, false)
	_readiness = ctx.readiness if ctx.readiness != null else Readiness.new()
	ctx.readiness = _readiness
	_readiness.start(ctx.mare_id, ctx.metrics)
	# The pose settled in Start, so the meter's scoring window is open from the first frame.
	_readiness.activate()
	_begin_consent(ctx)
	ctx.hud.card(ctx.live)


func present(dt: float, ctx: T.Context, tick: T.Tick) -> void:
	ctx.pose.present(tick)
	ctx.camera.present(tick)
	ctx.hands.present(tick)
	ctx.hud.card(ctx.live)
	if ctx.body_session != null:
		ctx.body_session.presentation().voice_tick(dt, name(), _readiness.rate(),
			_phase == Phase.CLIMAX)


func update(dt: float, ctx: T.Context, tick: T.Tick) -> T.State:
	# Read the hold every frame, in every phase: a hold that fires during the climax is spent, so
	# the afterglow still needs a fresh press.
	var held := _take_hold(ctx)
	ctx.pose.tick(tick)
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	_take_input(ctx, tick)
	_take_kiss(ctx)
	var events := _readiness.tick(tick)
	_dispatch(ctx, events)
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	_hold_frame(ctx)
	var consent_stop := _consent_stop(ctx)
	if consent_stop:
		return Finish.new(Types.FinishReason.STOPPED)
	_camera_frame(ctx, tick)
	_presentation(ctx, dt, tick)
	_line_frame(ctx, dt)
	if _phase == Phase.ACTIVE:
		if _readiness.climaxed():
			_begin_climax(ctx)
		elif held and _readiness.climaxes() > 0:
			return Afterglow.new()
	elif _advance_climax(ctx, dt):
		return Afterglow.new()
	var scene_ok := _scene_step(ctx, dt)
	if not scene_ok:
		return Finish.new(Types.FinishReason.EARLY)
	# Her lids answer the phase last, so the camera's own writers cannot beat the face.
	if ctx.body_session != null:
		ctx.body_session.presentation().present(tick)
	return null


func exit(ctx: T.Context) -> void:
	ctx.climax = false
	# The kiss belongs to the live act; the held afterglow starts without one.
	_end_kiss(ctx)
	# Progress owns the meter's scoring window; the afterglow drains from here.
	_readiness.end_act()


## The body resumed inside this state: the session rebuilt the pose, the camera and the sound, and
## the phase's own shot is re-asserted here. A climax keeps its remaining span and its one
## presentation; the active shot starts clean.
func resume_body(ctx: T.Context) -> void:
	if ctx.camera == null:
		return
	if _phase == Phase.CLIMAX:
		ctx.camera.climax(maxf(_span, 0.0))
		if ctx.body_session != null:
			var body := ctx.body_session.presentation()
			body.reactions_climax()
			body.face_climax()
		return
	ctx.camera.reset_shot()


## Her stored tolerance and the act's first-time note; the consent part owns the rest.
func _begin_consent(ctx: T.Context) -> void:
	if ctx.consent == null:
		return
	ctx.consent.bind_readiness(_readiness)
	var tolerance := str(C.char(ctx.mare_id).preferences.get("tolerance", "normal"))
	ctx.consent.start(tolerance)
	ctx.consent.set_live(true)


## One input frame: her stroke is meter work and the auto stroke is the input part's own, so a
## generated move arrives through the same `take_stroke` verb. The smack request only becomes the
## frame's verb; the hands answer it on their own tick.
func _take_input(ctx: T.Context, tick: T.Tick) -> void:
	if ctx.input == null:
		return
	var stroke := ctx.input.take_stroke()
	if not is_zero_approx(stroke):
		_dispatch(ctx, _readiness.thrust(stroke))
	if ctx.input.take_smack():
		tick.input_smack = true


## One kiss frame. The input part decided whether the player asked; the state owns the kiss latch and
## the state every reader follows, so a refused stock kiss is no kiss and no score. The stock
## affection can end itself underneath the act (a hug release); the act's kiss goes with it.
func _take_kiss(ctx: T.Context) -> void:
	if ctx.body_session == null:
		return
	var body := ctx.body_session.presentation()
	if _kiss_on and _family(ctx) == "standing" and not body.kiss_active():
		_end_kiss(ctx)
	if ctx.input != null:
		var intent := ctx.input.take_kiss()
		if intent != null:
			if intent.stop:
				_end_kiss(ctx)
			elif intent.start:
				_begin_kiss(ctx, intent.side)
	body.kiss_set_shown(_kiss_on)


## A kiss the act asked for. The standing pose takes the game's own kiss, which can refuse; the bed
## kiss is the face's expression layer and has nothing to start. The side is the player's raw lean;
## the body's kiss keeps it for the camera's own use.
func _begin_kiss(ctx: T.Context, side: float) -> void:
	if _kiss_on or ctx.body_session == null:
		return
	var body := ctx.body_session.presentation()
	if not body.kiss_begin(side):
		return
	_kiss_on = true
	if _readiness != null:
		_readiness.touch("kiss")
	# A kiss is one meter touch and one anatomy reaction, the fan-out a landed smack also gets.
	body.anatomy_react()


## The kiss ended: the stock affection eases out and every reader falls with the body's kiss. The
## shoulder glance a full lean fired is dropped here, so its own timer starts again instead of
## returning mid-kiss.
func _end_kiss(ctx: T.Context) -> void:
	if not _kiss_on:
		return
	_kiss_on = false
	if ctx.body_session != null:
		ctx.body_session.presentation().kiss_end()
	if ctx.camera != null:
		ctx.camera.note_forced_glance("")
	var view := ctx.camera.view_controller()
	if view != null:
		view.clear_glance()


## The kiss's soft repeat. It is keyed on the act's own kiss rather than on the stock release, so
## the fade-out is silent and the next kiss sounds on its first frame.
func _kiss_sound_tick(ctx: T.Context, dt: float) -> void:
	if not _kiss_on:
		_kiss_sound_left = 0.0
		return
	_kiss_sound_left -= dt
	if _kiss_sound_left > 0.0:
		return
	if ctx.body_session != null:
		ctx.body_session.presentation().mouth_kiss()
	_kiss_sound_left = randf_range(KISS_SOUND_MIN, KISS_SOUND_MAX)


## The stroke fan-out: a closed stroke's bottom is the plap, the jiggle, the ears and the blush.
## The meter owns the math and the events; this only presents them, through the one body impact.
func _dispatch(ctx: T.Context, events: Array) -> void:
	for event: Variant in events:
		if str(event.kind) != "impact":
			continue
		_impact(ctx, event)


func _impact(ctx: T.Context, event: Variant) -> void:
	if ctx.body_session == null:
		return
	var view: Variant = ctx.pose.view()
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
	ctx.body_session.presentation().impact(_hit)


## The scene lease, kept every frame: the navigator, her attention and the face turn.
func _hold_frame(ctx: T.Context) -> void:
	var hold: RefCounted = ctx.hold
	if hold == null:
		return
	hold.set_pose_family(_family(ctx))
	hold.keep_nav()
	hold.keep_attention()
	hold.pause_face_turn(false)


## The consent poll. A stop is the part's verb: it opens the stop, and Finish presents it after the
## teardown so the line and the withdrawal land once.
func _consent_stop(ctx: T.Context) -> bool:
	var consent: RefCounted = ctx.consent
	if consent == null:
		return false
	if int(consent.tick()) != CONSENT_STOP:
		return false
	consent.begin_stop(str(consent.stop_kind))
	return true


## The fixed-step camera and hands: the state owns the hands' verdict from the shot it just
## stepped, and the hands act on it in the same fixed step. Their one-shot effects are applied
## here, after the tick, in the order the body expects.
func _camera_frame(ctx: T.Context, tick: T.Tick) -> void:
	ctx.camera.tick(tick)
	tick.actionable = ctx.camera.at_actions_allowed()
	ctx.hands.tick(tick)
	_apply_hands(ctx, tick)


## The hands' one-shot outputs: the caress's five-second credit is a meter touch, a landed smack
## is the body's reaction, and a started swing makes the anatomy mesh react.
func _apply_hands(ctx: T.Context, tick: T.Tick) -> void:
	if not tick.hand_touch_kind.is_empty() and _readiness != null:
		_readiness.touch(tick.hand_touch_kind)
	if tick.hand_impact and ctx.body_session != null:
		ctx.body_session.presentation().smack()
	if tick.hand_smack_started and ctx.body_session != null:
		ctx.body_session.presentation().anatomy_react()
	tick.hand_touch_kind = ""
	tick.hand_impact = false
	tick.hand_smack_started = false


## The act's own presentation: her reaction surfaces, the kiss and the wings through one typed
## handle. The cue edge is the frame's, read once when the meter stepped.
func _presentation(ctx: T.Context, dt: float, tick: T.Tick) -> void:
	if ctx.body_session != null:
		ctx.body_session.presentation().tick(tick)
	_kiss_sound_tick(ctx, dt)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.tick(dt, _phase == Phase.CLIMAX)
	if tick.meter_cue_changed:
		ctx.dialogue.admit_cue(ctx.clock)


## The line channel: her cues and the bystanders' own turns.
func _line_frame(ctx: T.Context, dt: float) -> void:
	ctx.dialogue.tick()
	ctx.dialogue.bystander_tick(dt)


## The auto stroke, generated by the input part and fed through the same tracker as the mouse.
## The meter filled: the climax phase opens. The score pauses, the presentation continues, and her
## satisfaction is spent by the part when the span ends.
func _begin_climax(ctx: T.Context) -> void:
	_phase = Phase.CLIMAX
	_span = CLIMAX_SECONDS
	ctx.climax = true
	_readiness.begin_climax(CLIMAX_SECONDS)
	ctx.camera.climax(CLIMAX_SECONDS)
	if ctx.body_session != null:
		var body := ctx.body_session.presentation()
		body.reactions_climax()
		body.face_climax()
	ctx.dialogue.end_act(ctx.request.event_id, true)
	ctx.hud.set_state(name())
	if ctx.body_session != null:
		ctx.body_session.presentation().voice_climax()


## The span ran out: either the next stretch or the afterglow once she reached the act's limit.
func _advance_climax(ctx: T.Context, dt: float) -> bool:
	_span -= dt
	if _span > 0.0:
		return false
	_readiness.end_climax()
	ctx.camera.reset_shot()
	# Back to the act's own face: the body's face entry is the one route that both resets the phase
	# and re-applies the active face.
	if ctx.body_session != null:
		ctx.body_session.presentation().face_enter()
	if _readiness.climaxes() >= int(C.max_pony_climaxes):
		return true
	_phase = Phase.ACTIVE
	ctx.climax = false
	return false


## The scene's running check: the world is still there, she is still there and free, the bed the
## act was placed on is still a bed, and nothing started underneath the act that would interrupt it.
func _scene_step(ctx: T.Context, dt: float) -> bool:
	_check_left -= dt
	if _check_left > 0.0:
		return true
	_check_left = CHECK_SECONDS
	if not World.ready():
		return false
	if ctx.mare == null or not ctx.mare.live():
		return false
	if _interrupted(ctx):
		return false
	var bed: Node3D = ctx.request.bed as Node3D
	if is_instance_valid(bed):
		return World.real_bed(bed) != null
	return not bool(PoseSpecs.scene(ctx.request.pose).get("requires_bed", false))


## The interruptions the act will not survive: she was picked up, or a stock affection that is not
## the act's own kiss started on her. The act's kiss is part of the act, not an interruption.
func _interrupted(ctx: T.Context) -> bool:
	if ctx.mare == null or ctx.mare.is_held():
		return true
	var kind := ctx.mare.affection_kind()
	if kind.is_empty():
		return false
	if kind != "kiss":
		return true
	return ctx.body_session == null or not ctx.body_session.presentation().kiss_active()


func _family(ctx: T.Context) -> String:
	var view: Variant = ctx.pose.view()
	return str(view.family) if view != null else ""


func _take_hold(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.end_hold()


func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
