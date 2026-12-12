extends RefCounted
## The act's body part: the stable mare and player handles, the injected `BodyOps` implementation
## and the one claim lifecycle. States and the act node call this file and never a body-bound part;
## the per-frame presentation order stays in the states.
##
## The session watches the mare's opaque body events and keeps the act's release/rebuild verbs. It
## never sees a provider, a change record or the old body's node.

const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")
const BodyOps := preload("ops.gd")
const BodyForm := preload("../../body/form.gd")
const BodyImpact := preload("types.gd").BodyImpact
const FaceBeat := preload("../face_beat.gd")

## One form note for the Act's sequence.
signal form_changed(form: BodyForm.BodyForm)

var _mare: Body = null
var _player: PlayerBody = null
var _ops: BodyOps = null
## True between a successful prepare and begin_exit.
var _live := false
## True while the act holds itself released for a body change.
var _suspended := false
## The last body scale the act presented; the same-body refresh resets the camera from it.
var _last_scale := 1.0


## `ops` is the injected BodyActions. The act node observes the mare's opaque events; the session
## keeps only the release/rebuild verbs.
func _init(mare: Body, player: PlayerBody, ops: BodyOps) -> void:
	_mare = mare
	_player = player
	_ops = ops


## The mare's stable presented body.
func mare() -> Body:
	return _mare


## The player's stable presented body.
func player() -> PlayerBody:
	return _player


## Internal: true after prepare succeeded and before begin_exit. The act node only.
func _is_live() -> bool:
	return _live



## Internal: break the actions' graph and drop the handles at the end of Finish.
func release_graph() -> void:
	if _ops != null:
		_ops.release_graph()
	_ops = null
	_mare = null
	_player = null
	_live = false
	_suspended = false


## Build the pose and the pose-dependent presentation for a new act. The session is live only when
## the build succeeds; a null body form never overwrites the handle's.
func prepare_act(climax_seconds: float) -> bool:
	if _ops == null or _mare == null or _live:
		return false
	if not _ops.prepare(climax_seconds):
		return false
	_live = true
	_suspended = false
	_last_scale = _mare.form().body_scale if _mare.form() != null else 1.0
	return true


## Enter the act's body presentation (face, anatomy, hands, camera, placement, audio, integrations,
## body state). A session that never prepared stays inert.
func enter_act() -> void:
	if not _live or _ops == null:
		return
	_ops.enter()


## Release the body-bound parts that precede the scene give-back. Idempotent.
func exit_parts() -> void:
	_live = false
	_suspended = false
	if _ops != null:
		_ops.release_parts()


## Release the body-bound parts that follow the scene give-back. Idempotent.
func exit_end() -> void:
	if _ops != null:
		_ops.release_end()


## The act has begun its one restore: the session stops taking form refreshes.
func begin_exit() -> void:
	_live = false
	_suspended = false


## Run the release plan. The old body may already be gone; this is cleanup, not a live-body
## operation. A failed plan is remembered so the act node can route the act to its one exit.
func suspend_for_swap() -> bool:
	if _ops == null:
		return false
	if not _ops.suspend():
		_suspended = false
		return false
	_suspended = true
	return true


## Attach every body-bound part to the body the handle now presents. False when the session is not
## suspended or the pose rebuild is refused; the session then stays suspended for the one exit to
## release.
func resume_after_swap() -> bool:
	if not _suspended or _ops == null or _mare == null or not _mare.live():
		return false
	var form := _mare.form()
	if form == null:
		return false
	if not _ops.resume(form):
		return false
	_suspended = false
	_last_scale = form.body_scale
	form_changed.emit(form)
	return true


## One same-body form revision: refresh the non-pose parts and tell the Act once. A revision
## before the act prepared has no parts to refresh, but the act still notes the presented form.
func refresh_after_form() -> void:
	if _mare == null or _suspended:
		return
	var form := _mare.form()
	if form == null:
		return
	if not _live or _ops == null:
		_last_scale = form.body_scale
		form_changed.emit(form)
		return
	_ops.refresh(_last_scale)
	_last_scale = form.body_scale
	form_changed.emit(form)



# Face moments: the Act names the moment, the body owns the beat table and the view.
func face_enter() -> void:
	if _ops != null:
		_ops.face_enter()


func face_update(dt: float) -> void:
	if _ops != null:
		_ops.face_update(dt)


func face_form(smile: float) -> void:
	if _ops != null:
		_ops.face_form(smile)


func face_climax() -> void:
	if _ops != null:
		_ops.face_climax()


func face_afterglow(close_rewarded: bool) -> void:
	if _ops != null:
		_ops.face_afterglow(close_rewarded)


func face_beat(moment: String, context: FaceBeat, debug: bool) -> void:
	if _ops != null:
		_ops.face_beat(moment, context, debug)


func face_beat_context() -> FaceBeat:
	if _ops == null:
		return FaceBeat.new()
	return _ops.face_beat_context()


func face_upset(mood: String) -> void:
	if _ops != null:
		_ops.face_upset(mood)


func face_post_act(context: FaceBeat) -> void:
	if _ops != null:
		_ops.face_post_act(context)


# Body reactions: one impact preserves the current thrust/tail/blush/wing/voice order; the state
# keeps readiness, dialogue, HUD and grading.
func impact(event: BodyImpact) -> void:
	if _ops != null:
		_ops.impact(event)


func smack() -> void:
	if _ops != null:
		_ops.smack()


func reactions_climax() -> void:
	if _ops != null:
		_ops.reactions_climax()


func reactions_update(dt: float) -> void:
	if _ops != null:
		_ops.reactions_update(dt)


func reactions_blush_tick(dt: float) -> void:
	if _ops != null:
		_ops.reactions_blush_tick(dt)


func reactions_hearts_burst() -> void:
	if _ops != null:
		_ops.reactions_hearts_burst()


# Kiss: start/stop and the shown latch are one body action; the states still decide when.
func kiss_begin(side: float) -> bool:
	return _ops != null and _ops.kiss_begin(side)


func kiss_end() -> void:
	if _ops != null:
		_ops.kiss_end()


func kiss_tick(dt: float) -> void:
	if _ops != null:
		_ops.kiss_tick(dt)


func kiss_shown() -> bool:
	return _ops != null and _ops.kiss_shown()


func kiss_set_shown(shown: bool) -> void:
	if _ops != null:
		_ops.kiss_set_shown(shown)


func kiss_active() -> bool:
	return _ops != null and _ops.kiss_active()


func kiss_amount() -> float:
	return _ops.kiss_amount() if _ops != null else 0.0


func kiss_set_amount(value: float) -> void:
	if _ops != null:
		_ops.kiss_set_amount(value)


func kiss_side() -> float:
	return _ops.kiss_side() if _ops != null else 0.0


func kiss_reads(live: bool, camera: Camera3D, lean_side: float, height_scale: float,
		lean_scale: float) -> void:
	if _ops != null:
		_ops.kiss_reads(live, camera, lean_side, height_scale, lean_scale)


# Wings and voice: called at the states' current order points.
func wings_tick(dt: float, family: String, satisfaction: float, seconds: float,
		lean_side: float) -> void:
	if _ops != null:
		_ops.wings_tick(dt, family, satisfaction, seconds, lean_side)


func wings_afterglow_tick(dt: float) -> void:
	if _ops != null:
		_ops.wings_afterglow_tick(dt)


func wings_begin_afterglow() -> void:
	if _ops != null:
		_ops.wings_begin_afterglow()


func voice_tick(dt: float, state: String, rate: float, climax: bool) -> void:
	if _ops != null:
		_ops.voice_tick(dt, state, rate, climax)


func voice_climax() -> void:
	if _ops != null:
		_ops.voice_climax()


func mouth_kiss() -> void:
	if _ops != null:
		_ops.mouth_kiss()


## The readiness-touch anatomy react; the command/step policy stays in AnatomyStage.
func anatomy_react() -> void:
	if _ops != null:
		_ops.anatomy_react()


# Debug-only members; production states may not call them. Every debug-only public member starts
# with `debug_`.
func debug_face_rows(context: FaceBeat) -> Array[String]:
	return _ops.debug_face_rows(context) if _ops != null else []


func debug_face_force(face: String) -> bool:
	return _ops != null and _ops.debug_face_force(face)


func debug_face_sync_settings(debug: bool) -> void:
	if _ops != null:
		_ops.debug_face_sync_settings(debug)


## One same-body form revision: capture the previous scale, replace the form, refresh the
## non-pose parts, then tell the Act once.
