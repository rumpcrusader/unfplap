extends "../../shared/body_binding.gd"
## The act's body part: the stable mare and player handles, the injected `BodyOps` implementation
## and the one claim lifecycle. States and the handover call this file and never a body-bound part;
## the per-frame presentation order stays in the states.
##
## The session is also a body-change binding: it registers for the act's duration so a same-node
## form revision arrives as a refresh instead of a full suspend/resume.

const Body := preload("../../body/handle.gd")
const PlayerBody := preload("../../body/player_body.gd")
const BodyOps := preload("ops.gd")
const BodyForm := preload("../../shared/body_form.gd")
const BodyImpact := preload("types.gd").BodyImpact
const FaceBeat := preload("../face_beat.gd")
const BodyChangeService := preload("../../body_change/api.gd")

## The presented form changed on a retarget or a same-body refresh; the Act notes the sequence and
## refreshes its published form id from it.
signal form_changed(form: BodyForm.BodyForm)

var _mare: Body = null
var _player: PlayerBody = null
var _ops: BodyOps = null
var _body_change: BodyChangeService = null
## True between a successful prepare and begin_exit.
var _live := false
## True while the handover holds the act released for a body change.
var _suspended := false


## `ops` is the injected BodyActions; `body_change` is optional in a suite. The session registers
## itself here and unregisters in begin_exit/exit_parts.
func _init(mare: Body, player: PlayerBody, ops: BodyOps,
		body_change: BodyChangeService = null) -> void:
	_mare = mare
	_player = player
	_ops = ops
	_body_change = body_change
	_register()


## The mare's stable presented body.
func mare() -> Body:
	return _mare


## The player's stable presented body.
func player() -> PlayerBody:
	return _player


## Internal: true after prepare succeeded and before begin_exit. Handover only.
func _is_live() -> bool:
	return _live


## Internal: bind a roster replacement before prepare. Handover only. The handle retargets once and
## the form sequence records the adopted form.
func _adopt_handle(body: Node3D, form: BodyForm.BodyForm) -> void:
	if _mare == null or not is_instance_valid(body):
		return
	var target := form if form != null else BodyForm.default_form(body)
	_mare._bind(body, target)
	form_changed.emit(target)


## Internal: unregister, call the actions' graph break, null the ops and handles, and break the
## session/actions/context cycle at the end of Finish.
func release_graph() -> void:
	_unregister()
	if _ops != null:
		_ops.release_graph()
	_ops = null
	_body_change = null
	_mare = null
	_player = null
	_live = false
	_suspended = false


## Build the pose and the pose-dependent presentation for a new act. The session is live only when
## the build succeeds; a null body form never overwrites the handle's.
func prepare_act(climax_seconds: float) -> bool:
	if _ops == null or _mare == null or _live:
		return false
	var node := _mare.node()
	if is_instance_valid(_body_change) and is_instance_valid(node):
		var form := _body_change.form_for(node)
		if form != null:
			_mare._set_form(form)
	if not _ops.prepare(climax_seconds):
		return false
	_live = true
	_suspended = false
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
	_unregister()
	if _ops != null:
		_ops.release_parts()


## Release the body-bound parts that follow the scene give-back. Idempotent.
func exit_end() -> void:
	if _ops != null:
		_ops.release_end()


## The act has begun its one restore: the session stops taking form refreshes and unregisters its
## body-change binding. The last-resort unregister when the node is freed without Finish.
func begin_exit() -> void:
	_live = false
	_suspended = false
	_unregister()


## Run the release plan. The old body may already be gone; this is cleanup, not a live-body
## operation. A failed plan is remembered so the handover can route the act to its one exit.
func suspend_for_swap() -> bool:
	if _ops == null:
		return false
	if not _ops.suspend():
		_suspended = false
		return false
	_suspended = true
	return true


## Retarget to the new body and attach every body-bound part. False when the body is invalid, the
## session is not suspended, or the pose rebuild is refused; the session then stays suspended for
## the one exit to release.
func resume_after_swap(body: Node3D, form: BodyForm.BodyForm) -> bool:
	if not _suspended or _ops == null or _mare == null or not is_instance_valid(body):
		return false
	var target := form if form != null else BodyForm.default_form(body)
	_mare._bind(body, target)
	if not _ops.resume(target):
		return false
	_suspended = false
	form_changed.emit(target)
	return true


## The same body carries a revised form; no full suspend/resume.
func refresh_form(form: BodyForm.BodyForm) -> void:
	if not _live or _suspended:
		return
	_apply_refresh(form)


## The body_change binding name, for the service log.
func binding_id() -> String:
	return "act_body"


## The body_change first-bind hook; adopts the form on the current body without retargeting.
func bind_body(body: Node3D, form: BodyForm.BodyForm) -> void:
	if _mare == null or form == null:
		return
	if not is_instance_valid(body) or body != _mare.node():
		return
	if not _live or _suspended or _ops == null:
		_mare._set_form(form)
		return
	_apply_refresh(form)


## The body_change same-body revision hook; forwards to the same refresh path when the body matches.
func refresh_body(body: Node3D, form: BodyForm.BodyForm) -> void:
	if _mare == null or form == null:
		return
	if not is_instance_valid(body) or body != _mare.node():
		return
	if not _live or _suspended or _ops == null:
		_mare._set_form(form)
		return
	_apply_refresh(form)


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


func smack(strength: float) -> void:
	if _ops != null:
		_ops.smack(strength)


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


func kiss_set_side(value: float) -> void:
	if _ops != null:
		_ops.kiss_set_side(value)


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
func _apply_refresh(form: BodyForm.BodyForm) -> void:
	if form == null or _mare == null or _ops == null:
		return
	var previous := _mare.form()
	var previous_scale := previous.body_scale if previous != null else 1.0
	_mare._set_form(form)
	_ops.refresh(form, previous_scale)
	form_changed.emit(form)


func _register() -> void:
	if _mare == null or not is_instance_valid(_body_change):
		return
	_body_change.register_binding(self)


## The service holds bindings strongly, so a freed service is the one case that must not be
## called; every unregister path stays safe to repeat.
func _unregister() -> void:
	if is_instance_valid(_body_change):
		_body_change.unregister_binding(self)
