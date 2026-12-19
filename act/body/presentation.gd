extends RefCounted
## The act's body presentation: her face, reaction surfaces, kiss and wings, plus the voice edge of
## the per-act audio handle. The states name the moment through this file; the session owns the
## ordered lifecycle calls that put the modules on the body and take them off again.
##
## One per act, built from the typed handles the body seam already holds. Nothing here reads the
## Act's data: the step arrives as plain values, and the session-only entry points below are the
## only way the modules learn about a prepare, a retarget or an exit.

const Types := preload("../../shared/types.gd")
const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")
const PoseTypes := preload("../../poses/types.gd")
const Hold := preload("../hold.gd")
const AnatomyStage := preload("../anatomy_stage.gd")
const FacePart := preload("face.gd")
const BodyReactions := preload("reactions.gd")
const BodyKiss := preload("kiss.gd")
const BodyWings := preload("wings.gd")
const BodyImpact := preload("types.gd").BodyImpact
const AudioService := preload("../../audio/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/body/presentation")
const PERF := preload("../../shared/perf.gd")

## The stable mare body the modules write to.
var _mare: Body = null
## The pose part, read for the family and the standing tail.
var _pose: PoseTypes.Pose = null
## The node the held post-act face is parented under.
var _host: Node = null
## The per-act voice handle; null when audio is off.
var _audio: AudioService.ActAudio = null
## The anatomy stage, reached for the readiness-touch react only.
var _stage: AnatomyStage = null
## The act's requested pose family, the fallback before the live view names one.
var _default_family := "bed"
## The frame clock the face and the wings read. It holds the Tick's processed time and nothing else,
## so the callable they take carries a value rather than a way back to the Act.
var _clock := FrameClock.new()
var _face: FacePart = null
var _reactions: BodyReactions = null
var _kiss: BodyKiss = null
var _wings: BodyWings = null
## The last stroke's classification for Show data; rebuilt only while debug is on.
var _impact_rows: Array[String] = []


## One frame's clock value, written by the presentation and read through the callable the face and
## the wings keep. It is a value, not a service: nothing here reaches the Act.
class FrameClock extends RefCounted:
	var seconds := 0.0

	func now() -> float:
		return seconds


## The kiss first: the face reads its amount, and the wings read its latch.
func _init(mare: Body, player: PlayerBody, pose: PoseTypes.Pose, hold: Hold, host: Node,
		audio: AudioService.ActAudio, stage: AnatomyStage, pony_id: String,
		default_family: String) -> void:
	_mare = mare
	_pose = pose
	_host = host
	_audio = audio
	_stage = stage
	_default_family = default_family
	_kiss = BodyKiss.new(mare, pony_id, pose, hold, player)
	_face = FacePart.new(mare, host, _kiss, pose, Callable(_clock, "now"))
	_reactions = BodyReactions.new(mare)
	_wings = BodyWings.new(mare, Callable(_clock, "now"), _kiss)


# ----------------------------------------------------------------------------- per-frame

## One fixed step of the live or held body: the reaction surfaces, the kiss state and the wings.
## The held close only decays its blush; its wing fold has its own verb below.
func tick(dt: float, clock: float, afterglow: bool, family: String, satisfaction: float,
		lean_view_side: float) -> void:
	_clock.seconds = clock
	if _mare == null:
		return
	if _reactions != null:
		PERF.begin("act_body_reactions")
		if afterglow:
			_reactions.blush_tick(dt)
		else:
			_reactions.update(dt)
		PERF.end("act_body_reactions")
	if _kiss != null:
		_kiss.tick(dt)
	if _wings != null and not afterglow:
		var pose_family := family
		if pose_family.is_empty():
			pose_family = _family()
		PERF.begin("act_body_wings")
		_wings.tick(dt, pose_family, satisfaction, clock, lean_view_side)
		PERF.end("act_body_wings")


## The frame's face write. It runs after the camera's own writers, so the act's lids, the resting
## face and the kiss layer keep the expression.
func present(dt: float, clock: float) -> void:
	_clock.seconds = clock
	if _face != null:
		_face.update(dt)


# ----------------------------------------------------------------------------- session plan

## Point the modules at the body the handle now presents. The prepare and the resume seam both call
## it before any pose-dependent read.
func rebind_act() -> void:
	if _mare == null:
		return
	if _face != null:
		_face.bind(_mare, _host)
	if _kiss != null:
		_kiss.bind_body(_mare)
	if _reactions != null:
		_reactions.bind_body(_mare)


## The per-act reaction tuning: the settings block, the splash size and the fixed climax span.
func begin_act(family: String, climax_seconds: float) -> void:
	if _reactions != null:
		_reactions.enter(family, climax_seconds)


## Re-arm the wings on a fresh act or a rebuilt body.
func reset_wings() -> void:
	if _wings != null:
		_wings.reset()


## The standing tail is rebuilt with the pose, so the reactions take it after the rebuild.
func bind_tail() -> void:
	if _reactions != null and _pose != null:
		_reactions.bind_tail(_pose.tail())


## Re-apply the act's own face on the new body without restarting its phase.
func reset_face() -> void:
	if _face != null:
		_face.reset_act_face()


## One same-body form revision: the reaction surfaces belong to the presented form.
func refresh_act() -> void:
	if _reactions != null and _mare != null:
		_reactions.bind_body(_mare)


## The body is released for a change: stop the kiss, fold the wings down and drop the old body's
## reaction surfaces before the handle moves.
func suspend_act() -> void:
	if _kiss != null:
		_kiss.reset()
	if _wings != null:
		_wings.release()
	if _reactions != null:
		_reactions.end_act()


## The scene gives the body back: drop the act's face, the kiss and the wings, then the reaction
## surfaces. The face keeps its body and host on purpose, so the post-act face still lands after
## the parts are released.
func release_modules() -> void:
	if _face != null:
		_face.exit()
	if _kiss != null:
		_kiss.reset()
	if _wings != null:
		_wings.release()
	if _reactions != null:
		_reactions.exit()


# ----------------------------------------------------------------------------- face moments
# The Act names the moment; the body owns the face and the view.

## The act's own smile, with the lids the act wears outside a kiss.
func face_form(smile: float) -> void:
	if _face != null:
		_face.set_smile(smile)


## The face entry the start and the climax return share: a fresh phase and the active face.
func face_enter() -> void:
	if _face != null:
		_face.enter()


## Enter the climax: the wide mouth, the closed lids and the released stare.
func face_climax() -> void:
	if _face != null:
		_face.climax()


## Enter the held post-act: the relaxed smile and the afterglow lids, brighter on a rewarded close.
func face_afterglow(close_rewarded: bool) -> void:
	if _face != null:
		_face.afterglow(close_rewarded)


## The consent warning's displeasure face, held for the warning's own span.
func face_warning(tolerance: String) -> void:
	if _face != null:
		_face.warning_face(tolerance)


## A partner stop holds the refusal face instead of the post-act face.
func face_upset(mood: String) -> void:
	if _face != null:
		_face.start_upset(mood)


## The post-act face and its warm note, from the act's one verdict.
func face_post_act(summary: Types.ActSummary, tolerance: String, stopped: bool,
		satisfied: float, aftercare_min: float) -> void:
	if _face != null:
		_face.start_post_act(summary, tolerance, stopped, satisfied, aftercare_min)


# ----------------------------------------------------------------------------- reactions
# One stroke event's presentation keeps the thrust/tail, blush, wing and voice order; the state
# keeps readiness, dialogue, HUD and grading.

## One stroke event's presentation. `quiet` is a mouth or face contact, which keeps the plap and
## the voice but skips the rump and tail reaction. The standing blush gate lives in the module.
func impact(event: BodyImpact) -> void:
	if event == null or _mare == null:
		return
	var quiet := event.quiet
	if not quiet and _reactions != null:
		PERF.begin("act_impact_reactions")
		_reactions.thrust(event.jiggle)
		_reactions.tail_thrust(event.jiggle)
		PERF.end("act_impact_reactions")
	if _reactions != null:
		_reactions.add_blush(event.visual)
	if _wings != null:
		_wings.on_thrust(event.visual)
	if _audio != null:
		PERF.begin("act_impact_audio")
		_audio.impact(event.tier, event.strength, _mare.rump_point(), event.gap, not quiet)
		PERF.end("act_impact_audio")
		PERF.begin("act_impact_vocal")
		_audio.vocal()
		PERF.end("act_impact_vocal")
	if C.debug_mode:
		_impact_rows = ["contact=%s depth=%.3f gap=%.4f speed=%.2f tier=%s plap=%s quiet=%s slap=%s strength=%.2f" % [
			event.contact, event.end_depth, event.gap, event.impact_speed, event.tier,
			str(event.plap), str(quiet), str(not quiet), event.strength]]
		L.debug("impact %s" % _impact_rows[0])


## A landed smack carries the native cheek jiggle into the reaction surfaces.
func smack() -> void:
	if _reactions != null:
		_reactions.smack()


## Enter the climax: schedule the heart pulses and burst at her dock now.
func reactions_climax() -> void:
	if _reactions == null or _mare == null:
		return
	_reactions.schedule_hearts()
	_reactions.hearts_burst_at(_mare.tail().dock_point())


## The close window's earned hearts, without a new schedule.
func reactions_hearts_burst() -> void:
	if _reactions != null:
		_reactions.hearts_burst()


# ----------------------------------------------------------------------------- kiss
# The kiss request is the player's; the standing pose takes the game's own kiss, which can refuse.
# The bed kiss is the face's expression layer and starts nothing. The shown latch is the act's own.

## The act's kiss request; `side` is the raw lean side. False when the stock kiss refused.
func kiss_begin(side: float) -> bool:
	if _kiss == null:
		return false
	if _family() == "standing":
		if not _kiss.start(side):
			return false
	_kiss.set_side(side)
	_kiss.set_shown(true)
	return true


## The act ended the kiss: the stock affection eases out and the shown latch drops.
func kiss_end() -> void:
	if _kiss == null:
		return
	_kiss.stop()
	_kiss.set_shown(false)


## The Act's latch only; the stock kiss's own release is `kiss_active`.
func kiss_set_shown(shown: bool) -> void:
	if _kiss != null:
		_kiss.set_shown(shown)


## The stock kiss is running or easing out.
func kiss_active() -> bool:
	return _kiss != null and _kiss.active()


## The player's kiss latch, followed by the face and the camera.
func kiss_shown() -> bool:
	return _kiss != null and _kiss.shown()


## The eased kiss lean, from zero (no kiss) to one.
func kiss_amount() -> float:
	return _kiss.amount() if _kiss != null else 0.0


## The latched side the player leaned.
func kiss_side() -> float:
	return _kiss.side() if _kiss != null else 0.0


## The camera owns the easing; it writes the one value every pose layer reads.
func kiss_set_amount(value: float) -> void:
	if _kiss != null:
		_kiss.set_amount(value)


## The act's per-frame read feed, written once per step by the Act's frame sync.
func kiss_reads(live: bool, camera: Camera3D, lean_side: float, height_scale: float,
		lean_scale: float) -> void:
	if _kiss != null:
		_kiss.apply_reads(live, camera, lean_side, height_scale, lean_scale)


# ----------------------------------------------------------------------------- wings and voice

## The held close's wing return, stepped by the Afterglow state after its dialogue and close tick.
func wings_afterglow_tick(dt: float) -> void:
	if _wings != null:
		_wings.afterglow_tick(dt)


## Clear the act's wing hold and drive the same tuck blend to a full fold over the close.
func wings_begin_afterglow() -> void:
	if _wings != null:
		_wings.begin_afterglow()


## The voice's render-side tick; `dt` is the render span, not the fixed step.
func voice_tick(dt: float, state: String, rate: float, climax: bool) -> void:
	if _audio != null:
		_audio.tick(dt, state, rate, climax)


## The climax voice, at the same moment the face and the camera enter the phase.
func voice_climax() -> void:
	if _audio != null:
		_audio.climax()


## The kiss's soft repeat, called by the live state on its own clock.
func mouth_kiss() -> void:
	if _audio != null:
		_audio.mouth_kiss()


## The oral turn's idle soft kiss, through the game's own director.
func oral_kiss() -> void:
	if _audio != null:
		_audio.oral_kiss()


## The readiness-touch anatomy react; the command and step policy stays in the stage.
func anatomy_react() -> void:
	if _stage != null:
		_stage.react()


# ----------------------------------------------------------------------------- debug

## The debug panel's face preview rows.
func debug_face_rows() -> Array[String]:
	return _face.debug_rows() if _face != null else []


## The last stroke's contact, depth, gap, speed tier and plap verdict, for Show data.
func debug_impact_rows() -> Array[String]:
	return _impact_rows


## The debug panel's forced face; a speaking line still wins.
func debug_face_force(face: String) -> bool:
	return _face != null and _face.debug_force_face(face)


# ----------------------------------------------------------------------------- internals

## The pose family the act is in; the request's family before the live view names one.
func _family() -> String:
	if _pose != null:
		var value := _pose.family()
		if not value.is_empty():
			return value
	return _default_family
