extends "../types.gd".State
## Finish: where an act ends, once. It grades and commits, walks the pose exit to idle, gives the
## standing placement's eye line back, frees each part with both anatomy handles and the bed scene,
## then marks the Act done. An ABORTED run writes no history. The lock belongs to the Act node's
## destructor, so this state never releases it.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const Summary := preload("../summary.gd")
const Aftercare := preload("../aftercare.gd")
const REJOIN := preload("../rejoin.gd")
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const World := preload("res://mods/unfplap/world/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/states/finish")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _reason: int
var _done := false


func _init(reason: int) -> void:
	_reason = reason


func name() -> String:
	return "Finish(%s)" % Types.FinishReason.find_key(_reason)


func enter(ctx: T.Context) -> void:
	_done = false
	ctx.climax = false
	ctx.set_pose_presentation(false, false)
	# A suspended body change never outlives the act; this is the same exit, not a second one.
	var handover: RefCounted = ctx.handover
	if handover != null:
		handover.abort()
		handover.end_act()
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		afterglow.cancel_close()
	if ctx.input != null:
		ctx.input.stop()
	if World.ready():
		ctx.hud.act_inventory(false)
		ctx.hud.hide_act()
	if ctx.dialogue != null:
		ctx.dialogue.end_act(ctx.request.event_id, true)
	_grade_and_commit(ctx)
	ctx.pose.exit()
	L.debug("reason=%s pony=%s grade=%s", [
		name(), ctx.mare_id, ctx.verdict.grade if ctx.verdict != null else "-"])


func present(dt: float, ctx: T.Context) -> void:
	ctx.pose.present(dt)
	ctx.camera.present(dt)


func update(dt: float, ctx: T.Context) -> T.State:
	ctx.pose.update(dt)
	if _done or not ctx.pose.idle():
		return null
	_release(ctx)
	_done = true
	ctx.done = true
	return null


func exit(_ctx: T.Context) -> void:
	pass


## The teardown now, without waiting for the pose exit to settle. The node's abort path uses it when
## there is no body left to pose (a lost body or a world close).
func flush(ctx: T.Context) -> void:
	if _done:
		return
	if ctx.pose != null and not ctx.pose.idle():
		ctx.pose.release_pose()
		ctx.pose.restore_bones()
	_release(ctx)
	_done = true
	ctx.done = true


## The one grader. The readiness part owns the resolved preferences; the summary only scores.
static func grade(ctx: T.Context) -> Types.ActSummary:
	var readiness: RefCounted = ctx.readiness
	var preferences: Dictionary = readiness.preferences() if readiness != null else {}
	var seeks_talk: bool = readiness.seeks_talk() if readiness != null else false
	var seeks_touch: bool = readiness.seeks_touch() if readiness != null else false
	var summary := Summary.new()
	return summary.grade(ctx.metrics, preferences, seeks_talk, seeks_touch)


## The verdict: graded once. The afterglow marks a completed act with `COMPLETED`; a direct route
## grades with its own reason. An aborted start writes nothing.
func _grade_and_commit(ctx: T.Context) -> void:
	if _reason == Types.FinishReason.ABORTED:
		return
	if ctx.metrics.ending != Types.FinishReason.COMPLETED:
		ctx.metrics.ending = _reason
	ctx.metrics.seconds = ctx.clock
	if ctx.verdict == null:
		ctx.verdict = grade(ctx)
	var afterglow: RefCounted = ctx.afterglow
	if afterglow != null:
		afterglow.commit_close(ctx.verdict)
	if ctx.verdict.skipped:
		return
	ctx.history.commit_summary(ctx.verdict)


## The one release, in the order the parts were taken. Every step is idempotent and reads only what
## it still owns, so a failed start restores exactly what it took.
func _release(ctx: T.Context) -> void:
	if ctx.readiness != null:
		ctx.readiness.end_act()
	var hold: RefCounted = ctx.hold
	if hold != null:
		hold.restore_face_turn()
		hold.unlock_player()
	# The eye line comes back before the camera's exit, which reads it once more as it restores.
	if ctx.placement != null:
		ctx.placement.release()
	_reset_face(ctx)
	ctx.camera.exit()
	ctx.reactions.exit()
	ctx.hands.exit()
	_release_anatomy(ctx)
	var stool: RefCounted = ctx.stool
	if stool != null:
		stool.release()
	if is_instance_valid(ctx.mare):
		ctx.mare.remove_meta("sex_active")
	_give_back_scene(ctx)
	var audio: RefCounted = ctx.audio
	if audio != null:
		audio.end_act()
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.reset()
	if World.ready():
		ctx.hud.hide_all()
	_post_act(ctx)
	if ctx.consent != null:
		ctx.consent.end_act()
	_stop_presentation(ctx)
	if ctx.handover != null:
		ctx.handover.release_graph()
		ctx.handover = null


func _reset_face(ctx: T.Context) -> void:
	ctx.face.exit()
	var kiss: RefCounted = ctx.kiss
	if kiss != null:
		kiss.reset()
	var wings: RefCounted = ctx.wings
	if wings != null:
		wings.release()


func _release_anatomy(ctx: T.Context) -> void:
	if is_instance_valid(ctx.anatomy):
		ctx.anatomy.exit_act()
	if is_instance_valid(ctx.anon_anatomy):
		ctx.anon_anatomy.exit_act()
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.release()


## The bed and the navigator go back before the pose is freed, then the rejoin for a good bed end
## is handed to the helper, which outlives this node. His restored spot comes back before her stand,
## so the rejoin starts from the floor the act found.
func _give_back_scene(ctx: T.Context) -> void:
	# No live world, no scene to give back; a detached transform read would error.
	if not World.ready():
		return
	var hold := ctx.hold
	if hold != null:
		hold.release_nav()
	var frame := str(PoseSpecs.spec(ctx.request.pose).get("frame", ""))
	if hold != null and frame == "bed":
		hold.restore_scene()
	if is_instance_valid(ctx.mare) and ctx.mare.get("posture") != null:
		ctx.mare.request_posture("stand")
	if _rejoin_wanted(ctx, frame):
		REJOIN.start(ctx.mare, ctx.request.bed as Node3D, ctx.act_lock)


## A bed act that can return to the cuddle: desktop human Anon at the unforced end of an act that
## did not go badly. A skipped summary falls back to the aftercare readiness rule.
func _rejoin_wanted(ctx: T.Context, frame: String) -> bool:
	if frame != "bed" or not is_instance_valid(ctx.request.bed as Node3D):
		return false
	var source := str(ctx.request.source)
	if source != "bed_side" and source != "already_lying" and source != "cradle":
		return false
	if ctx.consent != null and bool(ctx.consent.stopped_by_her):
		return false
	if ctx.verdict != null and ctx.verdict.grade == "bad":
		return false
	if ctx.metrics.player_pony or World.headset_view():
		return false
	if not World.ready() or not is_instance_valid(World.player_rig()):
		return false
	if ctx.verdict != null and not ctx.verdict.skipped:
		return ctx.verdict.grade != "bad"
	var satisfaction := ctx.readiness.satisfaction() if ctx.readiness != null else 0.0
	return satisfaction >= float(ctx.metrics.aftercare_min)


## The post-act: the tail tuck after a partner stop, or the aftercare beat with its face. The beat
## node is parented to her body, so it outlives this Act. A failed start starts no aftercare.
func _post_act(ctx: T.Context) -> void:
	if _reason == Types.FinishReason.ABORTED or not is_instance_valid(ctx.mare):
		return
	var aftercare := Aftercare.new()
	var stopped := ctx.consent != null and bool(ctx.consent.stopped_by_her)
	var satisfied := ctx.readiness.satisfaction() if ctx.readiness != null else 0.0
	var known := ctx.verdict != null and not ctx.verdict.skipped
	var plan: Variant = aftercare.post_act(stopped, satisfied, ctx.metrics.aftercare_min,
		known, ctx.verdict != null and ctx.verdict.positive)
	if bool(plan.tail_tuck):
		return
	var tolerance := str(C.char(ctx.mare_id).preferences.get("tolerance", "normal"))
	if not bool(aftercare.start_aftercare(ctx.mare, plan)):
		return
	ctx.face.start_post_act(plan.face_context(ctx.verdict, tolerance))


## The consent stop's presentation lands after the teardown, once, so her refusal is never cut by
## the exit's own lines.
func _stop_presentation(ctx: T.Context) -> void:
	if _reason != Types.FinishReason.STOPPED:
		return
	var consent: RefCounted = ctx.consent
	if consent == null:
		return
	var strict := str(consent.tolerance) == "strict"
	consent.finish_stop(strict, ctx.verdict != null and not ctx.verdict.skipped)
