extends "../types.gd".State
## Afterglow: the held post-act. Nothing on her side closes it: the player's hold completes the act
## and his cancel leaves it early. The held presentation part owns the row and the close window;
## this state owns the phase and keeps the presentation alive while she is held, and its meter tick
## is the one that runs the ended meter down.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Finish := preload("finish.gd")
const Readiness := preload("../readiness/part.gd")
const PERF := preload("../../shared/perf.gd")

var _rewarded := false
var _readiness: Readiness


func name() -> String:
	return "Afterglow"


func enter(act: T.Act, parts: T.Parts) -> void:
	act.climax = false
	_readiness = parts.readiness
	parts.set_pose_presentation(false, true)
	# The act reached its close: Finish grades this as a completed act even if the player leaves
	# the afterglow early.
	act.metrics.ending = Types.FinishReason.COMPLETED
	parts.camera.afterglow()
	parts.dialogue.end_act(act.request.event_id, true)
	parts.afterglow.begin()
	_apply_presentation(parts)
	parts.integrations.afterglow()
	parts.body_session.presentation().face_afterglow(_close_rewarded(parts))


func present(_dt: float, _act: T.Act, parts: T.Parts) -> void:
	PERF.begin("act_render_hands")
	parts.hands.present()
	PERF.end("act_render_hands")
	PERF.begin("act_render_hud")
	parts.hud.card(parts.live)
	PERF.end("act_render_hud")


func update(dt: float, act: T.Act, parts: T.Parts) -> T.State:
	var held := _take_hold(parts)
	parts.pose.tick(dt)
	if _take_cancel(parts):
		return Finish.new(Types.FinishReason.EARLY)
	# No kiss starts in the held afterglow. The part only eases out the one Progress ended, and a
	# request queued on the way in is dropped here rather than left for the next act.
	parts.input.take_kiss()
	parts.camera.tick(dt)
	var events := parts.hands.tick(dt, false)
	if not events.touch_kind.is_empty():
		_readiness.touch(events.touch_kind)
	if events.impact:
		parts.body_session.presentation().smack()
	if events.smack_started:
		parts.body_session.presentation().anatomy_react()
	_readiness.tick(dt, act.shaft_length, _family(parts), act.heat)
	var body := parts.body_session.presentation()
	# The held close keeps its face-before-kiss order: the face answers the frame first, then the
	# reaction blush decays and the stock kiss finishes its release.
	body.present(dt, act.clock)
	body.tick(dt, act.clock, true, _family(parts), _readiness.satisfaction(),
		parts.camera.lean_view_side)
	parts.dialogue.tick()
	parts.afterglow.close_tick(dt)
	body.wings_afterglow_tick(dt)
	# The close window rewards a caress while it runs; the face keeps the reward it earned.
	var rewarded := _close_rewarded(parts)
	if rewarded != _rewarded:
		_rewarded = rewarded
		body.face_afterglow(rewarded)
	if held:
		return Finish.new(Types.FinishReason.COMPLETED)
	return null


func exit(_act: T.Act, _parts: T.Parts) -> void:
	pass


## The body resumed inside the held afterglow: the session rebuilt the pose and the camera, and the
## state re-applies its own row, wing fold, integration afterglow and close face.
func resume_body(_act: T.Act, parts: T.Parts) -> void:
	parts.camera.afterglow()
	_apply_presentation(parts)
	parts.integrations.afterglow()
	parts.body_session.presentation().face_afterglow(_close_rewarded(parts))


## The afterglow row the part builds, applied to the pose part: the mouth contact releases, the
## pose settles, then the tail target and its flicks. The wings are the game's own fold, started
## here and ticked in `update`.
func _apply_presentation(parts: T.Parts) -> void:
	var row: Variant = parts.afterglow.presentation()
	parts.pose.release_mouth_contact()
	parts.pose.settle()
	var tail := parts.pose.tail()
	tail.target(float(row.tail_target))
	if int(row.tail_flicks) > 0:
		tail.flick(int(row.tail_flicks))
	if bool(row.wings) and parts.body_session != null:
		parts.body_session.presentation().wings_begin_afterglow()


## Whether the close window earned its reward; a bed afterglow has no window.
func _close_rewarded(parts: T.Parts) -> bool:
	return bool(parts.afterglow.close_rewarded)


func _family(parts: T.Parts) -> String:
	var view := parts.pose.view()
	return str(view.family) if view != null else ""


func _take_hold(parts: T.Parts) -> bool:
	return parts.input.end_hold()


func _take_cancel(parts: T.Parts) -> bool:
	return parts.input.cancel()
