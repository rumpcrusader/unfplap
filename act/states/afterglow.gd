extends "../types.gd".State
## Afterglow: the held post-act. Nothing on her side closes it: the player's hold completes the act
## and his cancel leaves it early. The aftercare part owns the beat and the close window; this state
## owns the phase and keeps the presentation alive while she is held.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Summary := preload("../summary/part.gd")
const Aftercare := preload("../aftercare.gd")
const ACT_FACTS := preload("../../shared/act_facts.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _rewarded := false


func name() -> String:
	return "Afterglow"


func enter(ctx: T.Context) -> void:
	ctx.public_state = "AFTERGLOW"
	# The verdict is graded once, here, because the afterglow row and its reward read it; Finish
	# reuses `ctx.verdict` and only grades the routes that never reached the afterglow.
	var summary := _verdict(ctx)
	ctx.camera.afterglow()
	ctx.hands.afterglow()
	ctx.dialogue.end_act(ctx.request.event_id, true)
	var aftercare := ctx.aftercare as Aftercare
	if aftercare != null:
		aftercare.set_act(ctx.mare_id, ctx.request.event_id)
		aftercare.bind_view(ctx.pose.view())
		aftercare.begin(summary)
		_apply_presentation(ctx, aftercare)
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.afterglow()
	ctx.face.afterglow(_close_rewarded(ctx))
	ctx.face.act_beat("afterglow", ctx.face.beat_context(), C.face_debug)
	LOG.debug("act afterglow pose=%s pony=%s grade=%s", [
		ctx.request.pose, ctx.mare_id, summary.grade if summary != null else "-"])


func present(dt: float, ctx: T.Context) -> void:
	_sync_close(ctx)
	ctx.pose.present(dt)
	ctx.camera.present(dt)
	ctx.hands.present(dt)
	ctx.hud.card(ctx.facts)


func update(dt: float, ctx: T.Context) -> T.State:
	var held := _take_hold(ctx)
	ctx.pose.update(dt)
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	# No kiss starts in the held afterglow. The part only eases out the one Progress ended, and a
	# request queued on the way in is dropped here rather than left for the next act.
	if ctx.input != null:
		ctx.input.take_kiss()
	ctx.camera.update(dt, World.paused())
	ctx.hands.set_actionable(ctx.camera.at_actions_allowed())
	ctx.hands.update(dt)
	ctx.reactions.blush_tick(dt)
	ctx.face.update(dt)
	var kiss: RefCounted = ctx.kiss
	if kiss != null:
		kiss.tick(dt)
	ctx.dialogue.tick()
	var aftercare: RefCounted = ctx.aftercare
	if aftercare != null:
		aftercare.phase_tick(dt, _family(ctx) == "standing")
	# The close window rewards a caress while it runs; the face keeps the reward it earned.
	var rewarded := _close_rewarded(ctx)
	if rewarded != _rewarded:
		_rewarded = rewarded
		ctx.face.afterglow(rewarded)
	if held:
		return Finish.new(Types.FinishReason.COMPLETED)
	return null


func exit(_ctx: T.Context) -> void:
	pass


## The afterglow row the part builds, applied to the pose part and the HUD: the pose settles, then
## the tail target and its flicks, then the HUD state. The wings are the game's own fold, started
## after the act's hold is gone.
func _apply_presentation(ctx: T.Context, aftercare: Aftercare) -> void:
	var row := aftercare.presentation()
	ctx.pose.settle()
	var tail := ctx.pose.tail()
	tail.target(row.tail_target)
	if row.tail_flicks > 0:
		tail.flick(row.tail_flicks)
	aftercare.apply_hud()
	if row.wings:
		var wings: RefCounted = ctx.wings
		if wings != null:
			wings.begin_afterglow()


## The close window's own line and tint, written where the card reads them: the hint counts the
## window down and an earned caress tints the end. The part owns the window; this only presents it.
func _sync_close(ctx: T.Context) -> void:
	var facts := ctx.facts as ACT_FACTS
	if facts == null:
		return
	var aftercare := ctx.aftercare as Aftercare
	facts.close_hint = aftercare.hint() if aftercare != null else ""
	facts.close_earned = aftercare != null and aftercare.close_caress_earned


## Whether the close window earned its reward; a bed afterglow has no window.
func _close_rewarded(ctx: T.Context) -> bool:
	var aftercare: RefCounted = ctx.aftercare
	return aftercare != null and bool(aftercare.close_rewarded)


## The act's one verdict: graded here when the afterglow is reached, so the close reward and the
## aftercare row see it. Finish stores it; nothing else grades a completed act.
func _verdict(ctx: T.Context) -> Types.ActSummary:
	if ctx.verdict != null:
		return ctx.verdict
	ctx.metrics.ending = Types.FinishReason.COMPLETED
	ctx.metrics.seconds = ctx.clock
	if ctx.summary == null:
		ctx.summary = Summary.new()
	ctx.verdict = ctx.summary.grade(ctx.metrics)
	return ctx.verdict


func _family(ctx: T.Context) -> String:
	var view: Variant = ctx.pose.view()
	return str(view.family) if view != null else ""


func _take_hold(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.end_hold()


func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
