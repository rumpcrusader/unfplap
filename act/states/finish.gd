extends "../types.gd".State
## Finish: where an act ends, once. It grades and commits, walks the pose exit to idle, gives the
## standing placement's eye line back, frees each part with both anatomy nodes and the bed scene,
## then marks the Act done. An ABORTED run writes no history. The lock belongs to the Act node's
## destructor, so this state never releases it.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Summary := preload("../summary.gd")
const Aftercare := preload("../aftercare.gd")
const REJOIN := preload("../rejoin.gd")
const PoseSpecs := preload("res://mods/unfplap/poses/definitions.gd")
const World := preload("res://mods/unfplap/world/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/states/finish")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _reason: int
var _done := false


func _init(reason: int) -> void:
	_reason = reason


func name() -> String:
	return "Finish(%s)" % Types.FinishReason.find_key(_reason)


func enter(act: T.Act, parts: T.Parts) -> void:
	_done = false
	# The one restore's first signal: the body session stops taking form refreshes and unwatches
	# before any part is released, so a world refresh cannot land under the teardown.
	parts.body_session.begin_exit()
	act.suspended = false
	parts.input.set_suspended(false)
	act.climax = false
	parts.set_pose_presentation(false, false)
	# The shape conversation ends with the act; the body change itself belongs to the service.
	parts.shape_talk.end_act()
	parts.afterglow.cancel_close()
	parts.input.stop()
	if World.ready():
		parts.hud.act_inventory(false)
		parts.hud.hide_act()
	parts.dialogue.end_act(act.request.event_id, true)
	_grade_and_commit(act, parts)
	parts.pose.exit()
	L.debug("reason=%s pony=%s grade=%s", [
		name(), act.mare_id, act.verdict.grade if act.verdict != null else "-"])


func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
	pass


func update(dt: float, act: T.Act, parts: T.Parts) -> T.State:
	parts.pose.update(dt)
	if _done or not parts.pose.idle():
		return null
	_release(act, parts)
	_done = true
	act.done = true
	return null


func exit(_act: T.Act, _parts: T.Parts) -> void:
	pass


## The teardown now, without waiting for the pose exit to settle. The node's abort path uses it when
## there is no body left to pose (a lost body or a world close).
func flush(act: T.Act, parts: T.Parts) -> void:
	if _done:
		return
	parts.body_session.begin_exit()
	if not parts.pose.idle():
		parts.pose.leave_pose_start()
		parts.pose.leave_pose_body()
		parts.pose.release_pose()
		parts.pose.restore_bones()
	_release(act, parts)
	_done = true
	act.done = true


## The one grader. The readiness part owns the resolved preferences; the summary only scores.
static func grade(act: T.Act, parts: T.Parts) -> Types.ActSummary:
	var readiness: RefCounted = parts.readiness
	var preferences: Dictionary = readiness.preferences()
	var seeks_talk: bool = readiness.seeks_talk()
	var seeks_touch: bool = readiness.seeks_touch()
	var summary := Summary.new()
	return summary.grade(act.metrics, preferences, seeks_talk, seeks_touch)


## The verdict: graded once. The afterglow marks a completed act with `COMPLETED`; a direct route
## grades with its own reason. An aborted start writes nothing.
func _grade_and_commit(act: T.Act, parts: T.Parts) -> void:
	if _reason == Types.FinishReason.ABORTED:
		return
	if act.metrics.ending != Types.FinishReason.COMPLETED:
		act.metrics.ending = _reason
	act.metrics.seconds = act.clock
	if act.verdict == null:
		act.verdict = grade(act, parts)
	parts.afterglow.commit_close(act.verdict)
	if act.verdict.skipped:
		return
	parts.history.commit_summary(act.verdict)


## The one release, in the order the parts were taken. Every step is idempotent and reads only what
## it still owns, so a failed start restores exactly what it took. The body session owns the body
## claims; the Act keeps the scene give-back between its two halves.
func _release(act: T.Act, parts: T.Parts) -> void:
	parts.readiness.end_act()
	parts.hold.restore_face_turn()
	parts.hold.unlock_player()
	# Consent closes before the body parts go, so no stop can land on a body the act is releasing;
	# the part's own `end_act` below is the act's end, not the release seam.
	parts.consent.set_live(false)
	parts.body_session.exit_parts()
	_give_back_scene(act, parts)
	parts.body_session.exit_end()
	if World.ready():
		parts.hud.hide_all()
	_post_act(act, parts)
	parts.consent.end_act()
	_stop_presentation(act, parts)
	# The session breaks the Context/Actions cycle after the post-act face has been presented; the
	# shape talk's graph goes last because it holds the body handle.
	parts.body_session.release_graph()
	parts.body_session = null
	parts.shape_talk = null


## The bed and the navigator go back before the pose is freed, then the rejoin for a good bed end
## is handed to the helper, which outlives this node. His restored spot comes back before her stand,
## so the rejoin starts from the floor the act found.
func _give_back_scene(act: T.Act, parts: T.Parts) -> void:
	# No live world, no scene to give back; a detached transform read would error.
	if not World.ready():
		return
	parts.hold.release_nav()
	var frame := str(PoseSpecs.spec(act.request.pose).get("frame", ""))
	if frame == "bed":
		parts.hold.restore_scene()
	if act.mare.live():
		act.mare.request_posture("stand")
	if _rejoin_wanted(act, parts, frame):
		REJOIN.start(act.mare, act.player, act.request.bed as Node3D, parts.act_lock)


## A bed act that can return to the cuddle: desktop human Anon at the unforced end of an act that
## did not go badly. A skipped summary falls back to the aftercare readiness rule.
func _rejoin_wanted(act: T.Act, parts: T.Parts, frame: String) -> bool:
	if frame != "bed" or not is_instance_valid(act.request.bed as Node3D):
		return false
	var source := str(act.request.source)
	if source != "bed_side" and source != "already_lying" and source != "cradle":
		return false
	if bool(parts.consent.stopped_by_her):
		return false
	if act.verdict != null and act.verdict.grade == "bad":
		return false
	if act.metrics.player_pony or World.headset_view():
		return false
	if not World.ready() or not act.player.live():
		return false
	if act.verdict != null and not act.verdict.skipped:
		return act.verdict.grade != "bad"
	return parts.readiness.satisfaction() >= float(act.metrics.aftercare_min)


## The post-act: the tail tuck after a partner stop, or the aftercare beat with its face. The beat
## node is parented to her body, so it outlives this Act. A failed start starts no aftercare.
func _post_act(act: T.Act, parts: T.Parts) -> void:
	if _reason == Types.FinishReason.ABORTED or not act.mare.live():
		return
	var aftercare := Aftercare.new()
	var stopped := bool(parts.consent.stopped_by_her)
	var satisfied := parts.readiness.satisfaction()
	var known := act.verdict != null and not act.verdict.skipped
	var plan: Variant = aftercare.post_act(stopped, satisfied, act.metrics.aftercare_min,
		known, act.verdict != null and act.verdict.positive)
	if bool(plan.tail_tuck):
		aftercare.start_tuck(act.mare)
		return
	var tolerance := str(C.char(act.mare_id).preferences.get("tolerance", "normal"))
	if not bool(aftercare.start_aftercare(act.mare, plan)):
		return
	parts.body_session.face_post_act(act.verdict if plan.has_summary else null, tolerance,
		plan.stopped, plan.satisfied, plan.aftercare_min)


## The consent stop's presentation lands after the teardown, once, so her refusal is never cut by
## the exit's own lines.
func _stop_presentation(act: T.Act, parts: T.Parts) -> void:
	if _reason != Types.FinishReason.STOPPED:
		return
	var strict := str(parts.consent.tolerance) == "strict"
	parts.consent.finish_stop(strict, act.verdict != null and not act.verdict.skipped)
