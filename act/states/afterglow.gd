extends "../types.gd".State
## Afterglow: the held post-act. Nothing on her side closes it: the player's hold completes the act
## and his cancel leaves it early. The held presentation part owns the row and the close window;
## this state owns the phase and keeps the presentation alive while she is held, and its meter tick
## is the one that runs the ended meter down.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Finish := preload("finish.gd")
const Readiness := preload("../readiness/part.gd")

var _rewarded := false
var _readiness: Readiness


func name() -> String:
	return "Afterglow"


func enter(ctx: T.Context) -> void:
	ctx.climax = false
	_readiness = ctx.readiness
	ctx.set_pose_presentation(false, true)
	# The act reached its close: Finish grades this as a completed act even if the player leaves
	# the afterglow early.
	ctx.metrics.ending = Types.FinishReason.COMPLETED
	ctx.camera.afterglow()
	ctx.dialogue.end_act(ctx.request.event_id, true)
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		afterglow.begin()
		_apply_presentation(ctx, afterglow)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.afterglow()
	if ctx.body_session != null:
		ctx.body_session.presentation().face_afterglow(_close_rewarded(ctx))


func present(_dt: float, ctx: T.Context, tick: T.Tick) -> void:
	ctx.pose.present(tick)
	ctx.camera.present(tick)
	ctx.hands.present(tick)
	ctx.hud.card(ctx.live)


func update(dt: float, ctx: T.Context, tick: T.Tick) -> T.State:
	var held := _take_hold(ctx)
	ctx.pose.tick(tick)
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	# No kiss starts in the held afterglow. The part only eases out the one Progress ended, and a
	# request queued on the way in is dropped here rather than left for the next act.
	if ctx.input != null:
		ctx.input.take_kiss()
	ctx.camera.tick(tick)
	tick.actionable = ctx.camera.at_actions_allowed()
	ctx.hands.tick(tick)
	_apply_hands(ctx, tick)
	if _readiness != null:
		_readiness.tick(tick)
	if ctx.body_session != null:
		var body := ctx.body_session.presentation()
		# The held close keeps its face-before-kiss order: the face answers the frame first,
		# then the reaction blush decays and the stock kiss finishes its release.
		body.present(tick)
		body.tick(tick)
	ctx.dialogue.tick()
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		afterglow.close_tick(dt)
	if ctx.body_session != null:
		ctx.body_session.presentation().wings_afterglow_tick(dt)
	# The close window rewards a caress while it runs; the face keeps the reward it earned.
	var rewarded := _close_rewarded(ctx)
	if rewarded != _rewarded:
		_rewarded = rewarded
		if ctx.body_session != null:
			ctx.body_session.presentation().face_afterglow(rewarded)
	if held:
		return Finish.new(Types.FinishReason.COMPLETED)
	return null


func exit(_ctx: T.Context) -> void:
	pass


## The body resumed inside the held afterglow: the session rebuilt the pose and the camera, and the
## state re-applies its own row, wing fold, integration afterglow and close face.
func resume_body(ctx: T.Context) -> void:
	if ctx.camera != null:
		ctx.camera.afterglow()
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		_apply_presentation(ctx, afterglow)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.afterglow()
	if ctx.body_session != null:
		ctx.body_session.presentation().face_afterglow(_close_rewarded(ctx))


## The afterglow row the part builds, applied to the pose part: the mouth contact releases, the
## pose settles, then the tail target and its flicks. The wings are the game's own fold, started
## here and ticked in `update`.
func _apply_presentation(ctx: T.Context, afterglow: RefCounted) -> void:
	var row: Variant = afterglow.presentation()
	ctx.pose.release_mouth_contact()
	ctx.pose.settle()
	var tail := ctx.pose.tail()
	tail.target(float(row.tail_target))
	if int(row.tail_flicks) > 0:
		tail.flick(int(row.tail_flicks))
	if bool(row.wings) and ctx.body_session != null:
		ctx.body_session.presentation().wings_begin_afterglow()


## The hands' one-shot outputs; a swing may still land in the held close, and a caress's credit is
## the same meter touch it is in the live act.
func _apply_hands(ctx: T.Context, tick: T.Tick) -> void:
	if not tick.hand_touch_kind.is_empty() and ctx.readiness != null:
		ctx.readiness.touch(tick.hand_touch_kind)
	if tick.hand_impact and ctx.body_session != null:
		ctx.body_session.presentation().smack()
	if tick.hand_smack_started and ctx.body_session != null:
		ctx.body_session.presentation().anatomy_react()
	tick.hand_touch_kind = ""
	tick.hand_impact = false
	tick.hand_smack_started = false


## Whether the close window earned its reward; a bed afterglow has no window.
func _close_rewarded(ctx: T.Context) -> bool:
	var afterglow: RefCounted = ctx.afterglow
	return afterglow != null and bool(afterglow.close_rewarded)


func _take_hold(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.end_hold()


func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
