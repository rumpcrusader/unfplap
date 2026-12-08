extends "../types.gd".State
## Afterglow: the held post-act. Nothing on her side closes it: the player's hold completes the act
## and his cancel leaves it early. The held presentation part owns the row and the close window;
## this state owns the phase and keeps the presentation alive while she is held.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/states/afterglow")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _rewarded := false


func name() -> String:
	return "Afterglow"


func enter(ctx: T.Context) -> void:
	ctx.climax = false
	ctx.set_pose_presentation(false, true)
	# The act reached its close: Finish grades this as a completed act even if the player leaves
	# the afterglow early.
	ctx.metrics.ending = Types.FinishReason.COMPLETED
	ctx.camera.afterglow()
	ctx.hands.afterglow()
	ctx.dialogue.end_act(ctx.request.event_id, true)
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		afterglow.begin()
		_apply_presentation(ctx, afterglow)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.afterglow()
	if ctx.body_session != null:
		ctx.body_session.face_afterglow(_close_rewarded(ctx))
		ctx.body_session.face_beat("afterglow", ctx.body_session.face_beat_context(), C.face_debug)
	L.debug("pose=%s pony=%s", [ctx.request.pose, ctx.mare_id])


func present(dt: float, ctx: T.Context) -> void:
	PERF.begin("present_pose")
	ctx.pose.present(dt)
	PERF.end("present_pose")
	PERF.begin("present_camera")
	ctx.camera.present(dt)
	PERF.end("present_camera")
	PERF.begin("present_hands")
	ctx.hands.present(dt)
	PERF.end("present_hands")
	PERF.begin("present_hud")
	ctx.hud.card(ctx.live)
	PERF.end("present_hud")


func update(dt: float, ctx: T.Context) -> T.State:
	var held := _take_hold(ctx)
	PERF.begin("afterglow_pose")
	ctx.pose.update(dt)
	PERF.end("afterglow_pose")
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	# No kiss starts in the held afterglow. The part only eases out the one Progress ended, and a
	# request queued on the way in is dropped here rather than left for the next act.
	if ctx.input != null:
		ctx.input.take_kiss()
	PERF.begin("afterglow_camera")
	ctx.camera.update(dt, World.paused())
	ctx.hands.set_actionable(ctx.camera.at_actions_allowed())
	ctx.hands.update(dt)
	PERF.end("afterglow_camera")
	if ctx.body_session != null:
		PERF.begin("afterglow_face")
		ctx.body_session.reactions_blush_tick(dt)
		ctx.body_session.face_update(dt)
		ctx.body_session.kiss_tick(dt)
		PERF.end("afterglow_face")
	PERF.begin("afterglow_line")
	ctx.dialogue.tick()
	PERF.end("afterglow_line")
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		PERF.begin("afterglow_close")
		afterglow.close_tick(dt)
		PERF.end("afterglow_close")
	if ctx.body_session != null:
		PERF.begin("afterglow_wings")
		ctx.body_session.wings_afterglow_tick(dt)
		PERF.end("afterglow_wings")
	# The close window rewards a caress while it runs; the face keeps the reward it earned.
	var rewarded := _close_rewarded(ctx)
	if rewarded != _rewarded:
		_rewarded = rewarded
		if ctx.body_session != null:
			ctx.body_session.face_afterglow(rewarded)
	if held:
		return Finish.new(Types.FinishReason.COMPLETED)
	return null


func exit(_ctx: T.Context) -> void:
	pass


## The body resumed inside the held afterglow: the session rebuilt the pose and the camera, and the
## state re-applies its own row, wing fold, provider presentation and close face.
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
		ctx.body_session.face_afterglow(_close_rewarded(ctx))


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
		ctx.body_session.wings_begin_afterglow()


## Whether the close window earned its reward; a bed afterglow has no window.
func _close_rewarded(ctx: T.Context) -> bool:
	var afterglow: RefCounted = ctx.afterglow
	return afterglow != null and bool(afterglow.close_rewarded)


func _take_hold(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.end_hold()


func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
