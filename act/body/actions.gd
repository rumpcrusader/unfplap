extends "ops.gd"
## The one ordered implementation behind `BodySession`: it owns the body-bound parts' lifecycle
## calls and the presentation modules the states cannot see. `BodySession` holds it as `BodyOps`;
## nothing else preloads it.
##
## Every optional handle (the anatomy nodes, the audio voice, the stool) is guarded at its step.

const T := preload("../types.gd")
const PoseSpecs := preload("../../shared/pose_specs.gd")
const BodyFace := preload("face.gd")
const BodyReactions := preload("reactions.gd")
const BodyKiss := preload("kiss.gd")
const BodyWings := preload("wings.gd")
const Anatomy := preload("../../anatomy/mare/node.gd")
const AnonAnatomy := preload("../../anatomy/anon/node.gd")
const AnatomyCore := preload("../../anatomy/core.gd")
const AudioService := preload("../../audio/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/body/actions")

## The body-bound units this implementation drives. The static gate compares this list with its own
## manifest; a new unit adds its path here and the exact call in the plan method below.
const BODY_PARTS: Array[String] = [
	"act/pose/session.gd",
	"act/camera/camera.gd",
	"act/hands/hands.gd",
	"act/body/face.gd",
	"act/body/reactions.gd",
	"act/body/kiss.gd",
	"act/body/wings.gd",
	"act/anatomy_stage.gd",
	"act/hold.gd",
	"act/stool.gd",
	"act/integrations.gd",
	"act/pose/placement.gd",
	"audio/api.gd",
]

## The act's typed context. The context owns the parts, so the session is the only owner that clears
## this reference, in `release_graph`.
var _ctx: T.Context = null
## The Act node the presentation writes are bound to.
var _host: Node = null
## The per-act voice handle; null when audio is off.
var _audio: AudioService.ActAudio = null
## The world anatomy API the stool rebind and the anatomy handles are read through.
var _anatomy_core: AnatomyCore = null
## The body presentation modules this implementation owns; only this file calls their lifecycle.
var _face: BodyFace = null
var _reactions: BodyReactions = null
var _kiss: BodyKiss = null
var _wings: BodyWings = null


func _init(ctx: T.Context, host: Node, audio: AudioService.ActAudio,
		anatomy_core: AnatomyCore) -> void:
	_ctx = ctx
	_host = host
	_audio = audio
	_anatomy_core = anatomy_core
	# The kiss first: the face reads its amount and its shown latch.
	_kiss = BodyKiss.new(ctx.mare, ctx.mare_id, ctx.pose, ctx.hold, ctx.player)
	_face = BodyFace.new(ctx.mare, host, _kiss, ctx.pose, ctx.host.now)
	_reactions = BodyReactions.new(ctx.mare, _mare_anatomy())
	_wings = BodyWings.new(ctx.mare, ctx.host.now, _kiss)


# ----------------------------------------------------------------------------- lifecycle

## The pose and the pose-dependent presentation for a new act. A refused pose request fails the
## whole build, so the session never marks itself live on a start that cannot pose.
func prepare(climax_seconds: float) -> bool:
	var ctx := _ctx
	if ctx == null or ctx.pose == null:
		return false
	# A pre-prepare roster adoption may have happened after the parts were constructed. Rebind
	# the body-bound caches before the pose build reads them.
	var node := ctx.mare.node() if ctx.mare != null else null
	if ctx.pose != null:
		ctx.pose.bind_body(node)
	if _face != null:
		_face.bind(ctx.mare, _host)
	if _kiss != null and ctx.mare != null:
		_kiss.bind_body(ctx.mare)
	if _reactions != null and ctx.mare != null:
		_reactions.bind_body(ctx.mare, _mare_anatomy())
	if ctx.hold != null:
		ctx.hold.rebind(ctx.mare)
	if ctx.stool != null and ctx.player != null:
		ctx.stool.rebind(ctx.mare, ctx.player, _anatomy_core)
	# Her anatomy re-presents its stored form before the pose reads it; the roster node owns the
	# mesh and this part only asks for it.
	_present_anatomy()
	if _reactions != null:
		_reactions.enter(_family(ctx), climax_seconds)
	if ctx.camera != null:
		ctx.camera.reset_lean_state()
	var look := Vector3.ZERO
	var camera_at := Vector3.INF
	if ctx.mare != null and ctx.mare.live():
		look = ctx.mare.position()
	var camera := ctx.player.camera() if ctx.player != null else null
	if is_instance_valid(camera):
		look = camera.global_position
		camera_at = look
	if not camera_at.is_finite():
		camera_at = look
	ctx.pose.set_start(look, camera_at)
	ctx.pose.snapshot_bones()
	if not ctx.pose.request(ctx.request.pose):
		return false
	var view := ctx.pose.view()
	if ctx.hands != null:
		ctx.hands.pose_changed(view)
	if ctx.camera != null:
		ctx.camera.pose_changed(view)
	return true


## The act's body presentation, in the order the scene expects it: the face, the anatomy handle,
## the hands and camera, the standing placement, the wings, the voice, the provider bindings and the
## body's own act state.
func enter() -> void:
	var ctx := _ctx
	if ctx == null:
		return
	if _face != null:
		_face.enter()
	var family := _family(ctx)
	_enter_anatomy(family)
	if ctx.anatomy_stage != null and ctx.pose != null:
		ctx.anatomy_stage.pose(ctx.pose.view())
	if ctx.hands != null:
		ctx.hands.enter()
	if ctx.camera != null:
		ctx.camera.enter(ctx.request.pose)
	if ctx.placement != null:
		ctx.placement.place()
	# The initial start and the swap resume both arm the wings here.
	if _wings != null:
		_wings.reset()
	if _audio != null:
		_audio.begin_act(ctx.mare.node(), ctx.mare_id, ctx.request.bed as Node3D)
	if ctx.integrations != null:
		ctx.integrations.begin()
	if ctx.mare != null:
		ctx.mare.wake()
		ctx.mare.set_flag("sex_active", true)


## The release plan for a body change. The old body may already be gone, so every step guards its
## handle and the plan still runs to the end.
func suspend() -> bool:
	var ctx := _ctx
	if ctx == null:
		return false
	if ctx.consent != null:
		ctx.consent.set_live(false)
	if _kiss != null:
		_kiss.reset()
	if ctx.hands != null:
		ctx.hands.reset()
	if _wings != null:
		_wings.release()
	_exit_anatomy(false)
	if ctx.hold != null:
		ctx.hold.release_body()
		ctx.hold.release_nav()
		ctx.hold.restore_face_turn()
	if ctx.pose != null:
		ctx.pose.unmount_body()
	if ctx.camera != null:
		ctx.camera.suspend_act()
	if _audio != null:
		_audio.end_act()
	return true


## Re-attach every body-bound part to the retargeted handle. The new body is snapshotted before the
## rebuild so a refused pose still leaves the act with a clean restore; a refusal returns false and
## the one exit takes over.
func resume(_form: BodyForm.BodyForm) -> bool:
	var ctx := _ctx
	if ctx == null or ctx.pose == null or ctx.mare == null or not ctx.mare.live():
		return false
	var node := ctx.mare.node()
	if ctx.pose != null:
		ctx.pose.bind_body(node)
	if _face != null:
		_face.bind(ctx.mare, _host)
	if _kiss != null:
		_kiss.bind_body(ctx.mare)
	if _reactions != null:
		_reactions.bind_body(ctx.mare, _mare_anatomy())
	if ctx.hold != null:
		ctx.hold.rebind(ctx.mare)
	if ctx.stool != null and ctx.player != null:
		ctx.stool.rebind(ctx.mare, ctx.player, _anatomy_core)
	ctx.mare.wake()
	ctx.mare.set_flag("sex_active", true)
	var family := _family(ctx)
	_enter_anatomy(family)
	if ctx.pose != null:
		ctx.pose.apply_live_settings()
	if _audio != null:
		_audio.begin_act(node, ctx.mare_id, ctx.request.bed as Node3D)
	var look := Vector3.ZERO
	var camera_at := Vector3.INF
	if ctx.mare.live():
		look = ctx.mare.position()
	var camera := ctx.player.camera() if ctx.player != null else null
	if is_instance_valid(camera):
		look = camera.global_position
		camera_at = look
	if not camera_at.is_finite():
		camera_at = look
	# Snapshot before the rebuild: a refused rebuild must still leave the new body's bones safe.
	ctx.pose.snapshot_bones()
	if not ctx.pose.rebuild("", look, camera_at):
		L.debug("body swap: the new body refused the pose pony=%s", [ctx.mare_id])
		return false
	var view := ctx.pose.view()
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.pose(view)
	if view != null and str(view.contact_kind) in ["mouth", "face"]:
		ctx.pose.rebind_contacts(view)
	if _reactions != null:
		_reactions.bind_tail(ctx.pose.tail())
	if ctx.camera != null:
		ctx.camera.begin_act(family, bool(ctx.metrics.player_pony), bool(ctx.headset_view))
		ctx.camera.restore_shot()
		ctx.camera.restore_lean()
	# The handle and the pose are already retargeted here; re-solving from the live form is what
	# keeps the new body's gap and eye from being left on the old body's spot. A handover inside
	# Start has nothing placed yet, so `refit` leaves that to the start.
	if ctx.placement != null:
		ctx.placement.refit(_form)
	elif ctx.camera != null:
		ctx.camera.rebase_view()
	if _wings != null:
		_wings.reset()
	if ctx.hold != null:
		ctx.hold.claim_nav(ctx.mare_id)
		ctx.hold.pause_face_turn(true)
	if _face != null:
		_face.reset_act_face()
	if ctx.pose != null:
		ctx.pose.pose_changed()
	if ctx.camera != null:
		ctx.camera.pose_changed(view)
	if ctx.hands != null:
		ctx.hands.pose_changed(view)
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.pose(view)
	if ctx.integrations != null:
		ctx.integrations.reset()
		ctx.integrations.begin()
	if ctx.consent != null:
		ctx.consent.set_live(true)
	return true


## A same-body form revision: the pose's live config, the hands' targets, the anatomy's live pose,
## the reaction surfaces, and the placement for the presented form. No rebuild and no camera or
## audio reopen; the shot's smoothed state starts over only when the presented size changed.
func refresh(form: BodyForm.BodyForm, previous_scale: float) -> void:
	var ctx := _ctx
	if ctx == null:
		return
	var scale := form.body_scale if form != null else previous_scale
	if ctx.pose != null:
		ctx.pose.apply_live_settings()
	if ctx.hands != null:
		# A revised form keeps no path cache: a same-scale mesh or skeleton swap would leave
		# every anchor and hold on the body before it.
		ctx.hands.reset()
		ctx.hands.pose_changed(ctx.pose.view() if ctx.pose != null else null)
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.refresh_body_form()
	if _reactions != null and ctx.mare != null:
		_reactions.bind_body(ctx.mare, _mare_anatomy())
	if ctx.camera != null and not is_equal_approx(scale, previous_scale):
		ctx.camera.reset_visual_for_form()
	if ctx.placement != null:
		ctx.placement.refit(form)


## The body-bound parts that precede the scene give-back: the placement, consent, the presentation
## leaves, the camera, the reaction surfaces, the hands, the anatomy handles, the stool and the
## body's own act marker.
func release_parts() -> void:
	var ctx := _ctx
	if ctx == null:
		return
	if ctx.placement != null:
		ctx.placement.release()
	if ctx.consent != null:
		ctx.consent.set_live(false)
	if _face != null:
		_face.exit()
	if _kiss != null:
		_kiss.reset()
	if _wings != null:
		_wings.release()
	if ctx.camera != null and ctx.camera.camera_owned:
		ctx.camera.exit()
	if _reactions != null:
		_reactions.exit()
	if ctx.hands != null:
		ctx.hands.exit()
	_exit_anatomy(true)
	if ctx.stool != null:
		ctx.stool.release()
	if ctx.mare != null:
		ctx.mare.set_flag("sex_active", false)


## The body-bound parts that follow the scene give-back: the voice and the provider bindings.
func release_end() -> void:
	var ctx := _ctx
	if ctx == null:
		return
	if _audio != null:
		_audio.end_act()
	if ctx.integrations != null:
		ctx.integrations.reset()


## Break the Context -> BodySession -> BodyActions -> Context cycle. Every later call is inert.
func release_graph() -> void:
	_ctx = null
	_host = null
	_audio = null
	_anatomy_core = null
	_face = null
	_reactions = null
	_kiss = null
	_wings = null


# ----------------------------------------------------------------------------- face

func face_enter() -> void:
	if _face != null:
		_face.enter()


func face_update(dt: float) -> void:
	if _face != null:
		_face.update(dt)


func face_form(smile: float) -> void:
	if _face != null:
		_face.set_smile(smile)


func face_climax() -> void:
	if _face != null:
		_face.climax()


func face_afterglow(close_rewarded: bool) -> void:
	if _face != null:
		_face.afterglow(close_rewarded)


func face_beat(moment: String, context: FaceBeat, debug: bool) -> void:
	if _face != null:
		_face.act_beat(moment, context, debug)


func face_beat_context() -> FaceBeat:
	return _face.beat_context() if _face != null else FaceBeat.new()


func face_upset(mood: String) -> void:
	if _face != null:
		_face.start_upset(mood)


func face_post_act(context: FaceBeat) -> void:
	if _face != null:
		_face.start_post_act(context)


# ----------------------------------------------------------------------------- reactions

## One stroke event's presentation: the current thrust/tail, blush, wing and voice order. The state
## keeps readiness, dialogue, HUD and grading.
func impact(event: BodyImpact) -> void:
	var ctx := _ctx
	if ctx == null or event == null:
		return
	var quiet := event.quiet
	if not quiet and _reactions != null:
		_reactions.thrust(event.jiggle)
		_reactions.tail_thrust(event.jiggle)
	if _family(ctx) == "standing" and _reactions != null:
		_reactions.add_blush(event.visual)
	if _wings != null:
		_wings.on_thrust(event.visual)
	if _audio != null:
		var rump := _reactions.rump_point() if _reactions != null else Vector3.ZERO
		_audio.impact(event.tier, event.strength, rump, event.gap, not quiet)
		_audio.vocal()


func smack(strength: float) -> void:
	if _reactions != null:
		_reactions.smack(strength)


func reactions_climax() -> void:
	if _reactions == null:
		return
	_reactions.schedule_hearts()
	_reactions.hearts_burst_at(_reactions.dock_point())


func reactions_update(dt: float) -> void:
	if _reactions != null:
		_reactions.update(dt)


func reactions_blush_tick(dt: float) -> void:
	if _reactions != null:
		_reactions.blush_tick(dt)


func reactions_hearts_burst() -> void:
	if _reactions != null:
		_reactions.hearts_burst()


# ----------------------------------------------------------------------------- kiss

## The act's kiss request. `side` is the raw lean side; the kiss converts it for the stock kiss. The
## standing pose takes the game's own kiss, which can refuse; the bed kiss is the face's expression
## layer and starts nothing. The shown latch is the act's own.
func kiss_begin(side: float) -> bool:
	var ctx := _ctx
	if ctx == null or _kiss == null:
		return false
	if _family(ctx) == "standing":
		if not _kiss.start(side):
			return false
	_kiss.set_side(side)
	_kiss.set_shown(true)
	return true


func kiss_end() -> void:
	if _kiss == null:
		return
	_kiss.stop()
	_kiss.set_shown(false)


func kiss_tick(dt: float) -> void:
	if _kiss != null:
		_kiss.tick(dt)


func kiss_shown() -> bool:
	return _kiss != null and _kiss.shown()


func kiss_set_shown(shown: bool) -> void:
	if _kiss != null:
		_kiss.set_shown(shown)


func kiss_active() -> bool:
	return _kiss != null and _kiss.active()


func kiss_amount() -> float:
	return _kiss.amount() if _kiss != null else 0.0


func kiss_set_amount(value: float) -> void:
	if _kiss != null:
		_kiss.set_amount(value)


func kiss_side() -> float:
	return _kiss.side() if _kiss != null else 0.0


func kiss_set_side(value: float) -> void:
	if _kiss != null:
		_kiss.set_side(value)


func kiss_reads(live: bool, camera: Camera3D, lean_side: float, height_scale: float,
		lean_scale: float) -> void:
	if _kiss != null:
		_kiss.apply_reads(live, camera, lean_side, height_scale, lean_scale)


# ----------------------------------------------------------------------------- wings and voice

func wings_tick(dt: float, family: String, satisfaction: float, seconds: float,
		lean_side: float) -> void:
	if _wings != null:
		_wings.tick(dt, family, satisfaction, seconds, lean_side)


func wings_afterglow_tick(dt: float) -> void:
	if _wings != null:
		_wings.afterglow_tick(dt)


func wings_begin_afterglow() -> void:
	if _wings != null:
		_wings.begin_afterglow()


func voice_tick(dt: float, state: String, rate: float, climax: bool) -> void:
	if _audio != null:
		_audio.tick(dt, state, rate, climax)


func voice_climax() -> void:
	if _audio != null:
		_audio.climax()


func mouth_kiss() -> void:
	if _audio != null:
		_audio.mouth_kiss()


## The readiness-touch anatomy react reads the current handle: a body swap closes and reopens it.
func anatomy_react() -> void:
	var ctx := _ctx
	if ctx != null and ctx.anatomy_act != null:
		ctx.anatomy_act.react()


# ----------------------------------------------------------------------------- debug

func debug_face_rows(context: FaceBeat) -> Array[String]:
	return _face.rows(context) if _face != null else []


func debug_face_force(face: String) -> bool:
	return _face != null and _face.force_face(face)


func debug_face_sync_settings(debug: bool) -> void:
	if _face != null:
		_face.sync_settings(debug)


# ----------------------------------------------------------------------------- internals

## The roster's anatomy node re-presents the stored form, so a retry never resets a borrowed shape.
func _present_anatomy() -> void:
	var anatomy := _mare_anatomy()
	if anatomy != null:
		anatomy.present()


func _enter_anatomy(family: String) -> void:
	var ctx := _ctx
	if ctx == null or ctx.mare == null:
		return
	var anatomy := _mare_anatomy()
	if anatomy != null:
		ctx.anatomy_act = anatomy.enter_act(ctx.mare.node(), family)
	var anon := _anon_anatomy()
	if anon != null:
		anon.enter_act()
	# The pose parts read his live handle through the anatomy part, which holds only the node.
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.wire_anon(anon)


## Close both anatomy act handles. `parts` is the exit route, which also drops the Act's part; the
## suspend route keeps the stage's per-act climax flag and lets the resume enter a new handle.
func _exit_anatomy(parts: bool) -> void:
	var ctx := _ctx
	if ctx == null:
		return
	var anatomy := _mare_anatomy()
	if anatomy != null:
		anatomy.exit_act()
	var anon := _anon_anatomy()
	if anon != null:
		anon.exit_act()
	# The node's own handle may not be the one the Act holds; ending it is idempotent.
	if ctx.anatomy_act != null:
		ctx.anatomy_act.end()
	ctx.anatomy_act = null
	if parts and ctx.anatomy_stage != null:
		ctx.anatomy_stage.release()
	elif ctx.anatomy_stage != null:
		ctx.anatomy_stage.clear_handle()


## Her anatomy node, resolved from the presented body; null when the anatomy is off.
func _mare_anatomy() -> Anatomy:
	var ctx := _ctx
	if ctx == null or ctx.mare == null:
		return null
	var node := ctx.mare.node()
	if not is_instance_valid(node):
		return null
	return node.get_node_or_null(Anatomy.NODE_NAME) as Anatomy


## His anatomy node, resolved from the rig; null when the anatomy is off.
func _anon_anatomy() -> AnonAnatomy:
	var ctx := _ctx
	if ctx == null or ctx.player == null:
		return null
	var rig := ctx.player.rig()
	if not is_instance_valid(rig):
		return null
	return rig.get_node_or_null(AnonAnatomy.NODE_NAME) as AnonAnatomy


## The pose family the act is in, from the live pose or the request's row.
func _family(ctx: T.Context) -> String:
	if ctx.pose != null:
		var value := ctx.pose.family()
		if not value.is_empty():
			return value
	return str(PoseSpecs.spec(ctx.request.pose).get("family", "bed"))
