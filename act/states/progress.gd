extends "../types.gd".State
## Progress: the live act's default frame. The climax is a phase of this state, not a state. The
## readiness part is this act's meter; only Progress scores an act. The order is the live frame's:
## the hold, the pose edge, the input and the kiss, the tracker's fan-out, the scene lease, consent,
## the camera and hands, the presentation, the line channel, the auto stroke, then the phase and the
## checks.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Readiness := preload("../readiness/part.gd")
const Rest := preload("../rest.gd")
const Kiss := preload("../kiss.gd")
const ACT_FACTS := preload("../../shared/act_facts.gd")
const MOTION := preload("../../shared/act_motion.gd")
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const Afterglow := preload("afterglow.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The inner phase. The climax changes little: scoring pauses, presentation continues.
enum Phase { ACTIVE, CLIMAX }

## The fixed climax span. It is the act's phase length, not a config field.
const CLIMAX_SECONDS := 5.0
## The scene's own running check cadence.
const CHECK_SECONDS := 0.25
## The consent part's one verb; `WARN` presented itself.
const CONSENT_STOP := 2
## The audio part still takes the pre-rewrite act state; its conversion will take the phase.
const AUDIO_ACTIVE := 2
const AUDIO_CLIMAX := 3
## The kiss's soft repeat: a fresh kiss sounds on its first frame, then the gap holds the rest.
const KISS_SOUND_MIN := 2.0
const KISS_SOUND_MAX := 3.4

var _readiness: Readiness
var _phase := Phase.ACTIVE
var _span := 0.0
var _check_left := 0.0
## The act's own kiss is on. The facts follow this, not the stock kiss's release, so the camera,
## the face and the gaze fall with the player's request.
var _kiss_on := false
var _kiss_sound_left := 0.0


func name() -> String:
	return "Progress"


func enter(ctx: T.Context) -> void:
	_phase = Phase.ACTIVE
	_span = 0.0
	_check_left = CHECK_SECONDS
	_kiss_on = false
	_kiss_sound_left = 0.0
	ctx.public_state = "ACTIVE"
	# The start snapshot caught Anon mid stand-up from the bed, so his eye line was the reclined
	# one; the entrance is settled now, and restoring to this is what puts the camera back right.
	_resnapshot_scene(ctx)
	_readiness = ctx.readiness if ctx.readiness != null else Readiness.new()
	ctx.readiness = _readiness
	_readiness.start(ctx.mare_id, ctx.metrics)
	# The pose settled in Start, so the meter's scoring window is open from the first frame.
	_readiness.activate()
	_begin_consent(ctx)
	ctx.hud.card(ctx.facts)
	LOG.debug("act progress pose=%s pony=%s heat=%s", [
		ctx.request.pose, ctx.mare_id, str(ctx.metrics.heat)])


func present(dt: float, ctx: T.Context) -> void:
	ctx.pose.present(dt)
	ctx.camera.present(dt)
	ctx.hands.present(dt)
	ctx.hud.card(ctx.facts)
	var audio: RefCounted = ctx.audio
	if audio != null:
		audio.tick(dt, AUDIO_CLIMAX if _phase == Phase.CLIMAX else AUDIO_ACTIVE,
			_readiness.rate())


func update(dt: float, ctx: T.Context) -> T.State:
	# Read the hold every frame, in every phase: a hold that fires during the climax is spent, so
	# the afterglow still needs a fresh press.
	var held := _take_hold(ctx)
	ctx.pose.update(dt)
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	_take_input(ctx)
	_take_kiss(ctx)
	_dispatch(ctx, _readiness.tick(dt))
	if _readiness.stopped():
		return Finish.new(Types.FinishReason.STOPPED)
	_hold_frame(ctx)
	if _consent_stop(ctx, dt):
		return Finish.new(Types.FinishReason.STOPPED)
	_camera_frame(ctx, dt)
	_presentation(ctx, dt)
	_line_frame(ctx, dt)
	if _phase == Phase.ACTIVE:
		if _readiness.climaxed():
			_begin_climax(ctx)
		elif held and _readiness.climaxes() > 0:
			return Afterglow.new()
	elif _advance_climax(ctx, dt):
		return Afterglow.new()
	if not _scene_step(ctx, dt):
		return Finish.new(Types.FinishReason.EARLY)
	# Her lids answer the phase last, so the camera's own writers cannot beat the face.
	ctx.face.update(dt)
	return null


func exit(ctx: T.Context) -> void:
	# The kiss belongs to the live act; the held afterglow starts without one.
	_end_kiss(ctx)
	# Progress owns the meter's scoring window; the afterglow drains from here.
	_readiness.end_act()


## The scene snapshot the restore uses, refreshed once the entrance has settled. Only a bed act
## has a bed scene to give back. The start captured it while Anon was still standing up from the
## bed, so his camera height was the reclined one.
func _resnapshot_scene(ctx: T.Context) -> void:
	if _family(ctx) != "bed":
		return
	var rest := ctx.rest as Rest
	if rest != null:
		rest.resnapshot()


## Her stored tolerance and the act's first-time note; the consent part owns the rest.
func _begin_consent(ctx: T.Context) -> void:
	if ctx.consent == null:
		return
	ctx.consent.bind_readiness(_readiness)
	var tolerance := str(C.char(ctx.mare_id).preferences.get("tolerance", "normal"))
	ctx.consent.start(tolerance, ctx.history.first_time(ctx.mare_id, ctx.request.event_id))
	ctx.consent.set_live(true)


## One input frame: her stroke and smack verbs become meter work and presentation. The auto stroke
## is the input part's own, so a generated move arrives through the same `take_stroke` verb.
func _take_input(ctx: T.Context) -> void:
	if ctx.input == null:
		return
	var stroke := ctx.input.take_stroke()
	if not is_zero_approx(stroke):
		_dispatch(ctx, _readiness.thrust(stroke))
	if ctx.input.take_smack():
		_readiness.touch("smack")
		ctx.reactions.smack(1.0)
		ctx.hands.smack()


## One kiss frame. The input part decided whether the player asked; the state owns the kiss part and
## the two facts every reader follows, so a refused stock kiss is no kiss and no score. The stock
## affection can end itself underneath the act (a hug release); the act's kiss goes with it.
func _take_kiss(ctx: T.Context) -> void:
	var kiss := ctx.kiss as Kiss
	if _kiss_on and _family(ctx) == "standing" and (kiss == null or not kiss.active()):
		_end_kiss(ctx)
	if ctx.input != null:
		var intent := ctx.input.take_kiss()
		if intent != null:
			if intent.stop:
				_end_kiss(ctx)
			elif intent.start:
				_begin_kiss(ctx, intent.side)
	var facts := ctx.facts as ACT_FACTS
	if facts != null:
		facts.kiss_active = _kiss_on


## A kiss the act asked for. The standing pose takes the game's own kiss, which can refuse; the bed
## kiss is the face's expression layer and has nothing to start. The latched side is the player's
## lean, kept in the facts for the camera's own use.
func _begin_kiss(ctx: T.Context, side: float) -> void:
	if _kiss_on:
		return
	var kiss := ctx.kiss as Kiss
	var started := true
	if _family(ctx) == "standing":
		started = kiss != null and kiss.start(MOTION.kiss_pony_side(side))
	if not started:
		return
	_kiss_on = true
	var facts := ctx.facts as ACT_FACTS
	if facts != null:
		facts.kiss_side = side
		facts.touch("kiss")
	LOG.debug("kiss start pose=%s pony=%s side=%.2f", [_family(ctx), ctx.mare_id, side])


## The kiss ended: the stock affection eases out and every reader falls with the facts. The shoulder
## glance a full lean fired is dropped here, so its own timer starts again instead of returning
## mid-kiss.
func _end_kiss(ctx: T.Context) -> void:
	if not _kiss_on:
		return
	_kiss_on = false
	var kiss := ctx.kiss as Kiss
	if kiss != null:
		kiss.stop()
	var facts := ctx.facts as ACT_FACTS
	if facts != null:
		facts.kiss_active = false
		facts.write_forced_glance("")
	var view := ctx.camera.view_controller()
	if view != null:
		view.clear_glance()
	LOG.debug("kiss stop pony=%s", [ctx.mare_id])


## The kiss's soft repeat. It is keyed on the act's own kiss rather than on the stock release, so
## the fade-out is silent and the next kiss sounds on its first frame.
func _kiss_sound_tick(ctx: T.Context, dt: float) -> void:
	if not _kiss_on:
		_kiss_sound_left = 0.0
		return
	_kiss_sound_left -= dt
	if _kiss_sound_left > 0.0:
		return
	var facts := ctx.facts as ACT_FACTS
	if facts != null and facts.play_mouth_kiss.is_valid():
		facts.play_mouth_kiss.call()
	_kiss_sound_left = randf_range(KISS_SOUND_MIN, KISS_SOUND_MAX)


## The stroke fan-out: a closed stroke's bottom is the plap, the jiggle, the ears and the blush.
## The meter owns the math and the events; this only presents them.
func _dispatch(ctx: T.Context, events: Array) -> void:
	for event: Variant in events:
		if str(event.kind) != "impact":
			continue
		_impact(ctx, event)


func _impact(ctx: T.Context, event: Variant) -> void:
	var view: Variant = ctx.pose.view()
	var contact := str(view.contact_kind) if view != null else "none"
	var quiet := contact == "mouth" or contact == "face"
	if not quiet:
		ctx.reactions.thrust(float(event.jiggle))
		ctx.reactions.tail_thrust(float(event.jiggle))
	if _family(ctx) == "standing":
		ctx.reactions.add_blush(float(event.visual))
	ctx.wings.on_thrust(float(event.visual))
	var audio: RefCounted = ctx.audio
	if audio != null:
		audio.impact(str(event.tier), float(event.strength), ctx.reactions.rump_point(),
			float(event.gap), not quiet)
		audio.vocal()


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
func _consent_stop(ctx: T.Context, dt: float) -> bool:
	var consent: RefCounted = ctx.consent
	if consent == null:
		return false
	if int(consent.tick(dt)) != CONSENT_STOP:
		return false
	consent.begin_stop(str(consent.stop_kind))
	return true


## The fixed-step camera and hands: the camera publishes whether the lean is live, the hands
## consume it in the same step.
func _camera_frame(ctx: T.Context, dt: float) -> void:
	ctx.camera.update(dt, World.paused())
	ctx.hands.set_actionable(ctx.camera.at_actions_allowed())
	ctx.hands.update(dt)


## The act's own presentation: her reaction surfaces, the kiss, the wings and the provider
## bindings.
func _presentation(ctx: T.Context, dt: float) -> void:
	ctx.reactions.update(dt)
	var kiss: RefCounted = ctx.kiss
	if kiss != null:
		kiss.tick(dt)
	_kiss_sound_tick(ctx, dt)
	var wings: RefCounted = ctx.wings
	if wings != null:
		wings.tick(dt, _family(ctx), _readiness.satisfaction(), ctx.clock)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.tick(dt)
	if _readiness.cue_changed():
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
	ctx.public_state = "CLIMAX"
	_readiness.begin_climax(CLIMAX_SECONDS)
	ctx.camera.climax(CLIMAX_SECONDS)
	ctx.reactions.schedule_hearts()
	ctx.reactions.hearts_burst_at(ctx.reactions.dock_point())
	ctx.face.climax()
	ctx.face.act_beat("climax", ctx.face.beat_context(), C.face_debug)
	ctx.dialogue.end_act(ctx.request.event_id, true)
	ctx.hud.set_state("CLIMAX")
	var audio: RefCounted = ctx.audio
	if audio != null:
		audio.climax()
	LOG.debug("act climax pony=%s count=%d", [ctx.mare_id, _readiness.climaxes()])


## The span ran out: either the next stretch or the afterglow once she reached the act's limit.
func _advance_climax(ctx: T.Context, dt: float) -> bool:
	_span -= dt
	if _span > 0.0:
		return false
	_readiness.end_climax()
	ctx.camera.reset_shot()
	# Back to the act's own face. The part has no phase setter, so its act entry is the one route
	# that both resets the phase and re-applies the active face.
	ctx.face.enter()
	if _readiness.climaxes() >= int(C.max_pony_climaxes):
		return true
	_phase = Phase.ACTIVE
	ctx.public_state = "ACTIVE"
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
	if not is_instance_valid(ctx.mare) or not ctx.mare.is_inside_tree():
		return false
	if _interrupted(ctx):
		LOG.debug("act scene interrupted pony=%s state=%s", [ctx.mare_id, ctx.public_state])
		return false
	var bed: Node3D = ctx.request.bed as Node3D
	if is_instance_valid(bed):
		return World.real_bed(bed) != null
	return not bool(PoseSpecs.scene(ctx.request.pose).get("requires_bed", false))


## The interruptions the act will not survive: she was picked up, or a stock affection that is not
## the act's own kiss started on her. The act's kiss is part of the act, not an interruption.
func _interrupted(ctx: T.Context) -> bool:
	if World.pony(ctx.mare).is_held():
		return true
	var affection := ctx.mare.get_node_or_null("Affection")
	if affection == null:
		return false
	var kind: Variant = affection.get("kind")
	if not kind is String or (kind as String).is_empty():
		return false
	var kiss := ctx.kiss as Kiss
	return not (kind == "kiss" and kiss != null and kiss.active())


func _family(ctx: T.Context) -> String:
	var view: Variant = ctx.pose.view()
	return str(view.family) if view != null else ""


func _take_hold(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.end_hold()


func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
