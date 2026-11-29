extends "../types.gd".State
## Start: the act's entry. The gates run first, then the ordered ledger: profile, stool, anatomy,
## face, bed, scene lease, start setup, pose build, scene snapshot, presentation and the standing
## placement inside it. Each step leaves a handle the following ones use, and a failed step only
## raises the abort flag — the first update turns it into Finish(ABORTED). The Act never reads an
## offer record.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const Checks := preload("../checks.gd")
const RestControl := preload("../rest/control.gd")
const Stool := preload("../stool.gd")
const Rest := preload("../rest.gd")
const Progress := preload("progress.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The entrance span: the act is POSING_IN until the pose settles and this much time has passed,
## so a fast pose load cannot skip the entrance blend.
const POSE_IN_SECONDS := 0.6

var _abort := false
var _pose_in_left := POSE_IN_SECONDS


func name() -> String:
	return "Start"


func enter(ctx: T.Context) -> void:
	_abort = false
	_pose_in_left = POSE_IN_SECONDS
	ctx.public_state = "POSING_IN"
	if ctx.input != null:
		ctx.input.start_act()
	# One mare's proposal without her yes never starts; the player's press is its own agreement.
	if ctx.request.initiator == Types.Initiator.MARE and not ctx.request.agreed:
		_abort = true
		return
	if not Checks.can_start(ctx) or not Checks.can_place(ctx):
		_abort = true
		return
	_read_profile(ctx)
	if not _take_stool(ctx):
		LOG.debug("start blocked stool pony=%s pose=%s", [ctx.mare_id, ctx.request.pose])
		_abort = true
		return
	_refresh_anatomy(ctx)
	ctx.face.enter()
	if not _resolve_bed(ctx):
		_abort = true
		return
	if not _borrow_scene(ctx):
		LOG.debug("start blocked scene pony=%s pose=%s", [ctx.mare_id, ctx.request.pose])
		_abort = true
		return
	if not _run_setup(ctx):
		_abort = true
		return
	if not _build_pose(ctx):
		LOG.debug("start blocked pose=%s pony=%s", [ctx.request.pose, ctx.mare_id])
		_abort = true
		return
	_snapshot_scene(ctx)
	_begin_presentation(ctx)
	LOG.debug("act start pose=%s source=%s pony=%s private=%s", [
		ctx.request.pose, ctx.request.source, ctx.mare_id, str(ctx.request.is_private)])


func present(dt: float, ctx: T.Context) -> void:
	if _abort:
		return
	ctx.pose.present(dt)
	ctx.camera.present(dt)


func update(dt: float, ctx: T.Context) -> T.State:
	if _abort:
		return Finish.new(Types.FinishReason.ABORTED)
	ctx.pose.update(dt)
	if _take_cancel(ctx):
		return Finish.new(Types.FinishReason.EARLY)
	_pose_in_left = maxf(0.0, _pose_in_left - dt)
	if _pose_in_left > 0.0 or not ctx.pose.steady():
		return null
	return Progress.new()


func exit(_ctx: T.Context) -> void:
	pass


## Her stored profile and the act values the start reads once. The rest of the act reads config at
## use; these are the values the metrics record keeps.
func _read_profile(ctx: T.Context) -> void:
	var profile: Dictionary = C.char(ctx.mare_id).raw()
	ctx.metrics.aftercare_min = int(profile.get("aftercare_min", ctx.metrics.aftercare_min))
	ctx.metrics.cue_gap = C.char(ctx.mare_id).cue_gap
	ctx.metrics.pose = ctx.request.pose
	ctx.metrics.source = ctx.request.source
	ctx.metrics.is_private = ctx.request.is_private
	ctx.metrics.player_pony = World.player_is_pony()


## The footstool the standing scene needs. An absent part reads as no stool: the anatomy master has
## its own gate for the reach.
func _take_stool(ctx: T.Context) -> bool:
	var stool: Stool = ctx.stool
	if stool == null:
		return true
	stool.reset()
	if not bool(PoseSpecs.scene(ctx.request.pose).get("stool", false)):
		return true
	var need := int(stool.needed_count())
	if need <= 0:
		return true
	if int(stool.case_count()) < need:
		return false
	return bool(stool.take_items(need))


## The roster's anatomy node re-presents the stored form, so a retry never resets a borrowed shape.
func _refresh_anatomy(ctx: T.Context) -> void:
	if ctx.anatomy != null:
		ctx.anatomy.present()


## The bed the request names. The initiator resolved it; the scene row decides whether one is
## mandatory, and the rest part is bound to the pair from here on.
func _resolve_bed(ctx: T.Context) -> bool:
	if not is_instance_valid(ctx.request.bed as Node3D):
		return not bool(PoseSpecs.scene(ctx.request.pose).get("requires_bed", false))
	var rest: RefCounted = ctx.rest
	if rest != null:
		rest.bind(ctx.mare, ctx.request.bed as Node3D)
	return true


## The scene the act found: the player, her, the bed and the camera. It is captured once the start's
## own setup has moved the pair and before the presentation takes the camera. A standing act has no
## bed scene to give back, so its restore is the pose exit alone.
func _snapshot_scene(ctx: T.Context) -> void:
	if _family(ctx) == "standing":
		return
	var rest := ctx.rest as Rest
	if rest != null:
		rest.snapshot_scene()


## The source's own hold ends before the act claims the scene, then the act takes the navigator.
func _borrow_scene(ctx: T.Context) -> bool:
	var hold: RefCounted = ctx.hold
	match str(ctx.request.source):
		"cradle":
			if hold != null and not bool(hold.release_carry()):
				return false
		"already_lying":
			if not RestControl.release_managed(ctx.mare):
				return false
		"bed_side":
			if hold != null:
				hold.end_cuddle()
			if not RestControl.release_managed(ctx.mare):
				return false
	if hold != null:
		if hold.holds_negotiation():
			return bool(hold.adopt_hold())
		return bool(hold.claim_nav(ctx.mare_id))
	return true


## The scene's start setup: a bed act stands Anon up and takes her out of the lying posture before
## the scene snapshot; a standing act keeps her where she is.
func _run_setup(ctx: T.Context) -> bool:
	match PoseSpecs.start_setup(ctx.request.pose):
		"bed_stand_up":
			var bed: Node3D = ctx.request.bed as Node3D
			if not is_instance_valid(bed):
				return false
			if not bool(ctx.metrics.player_pony):
				World.anon().force_stand_up()
			var rest: Variant = ctx.rest
			if str(ctx.request.source) == "cradle" and rest != null:
				rest.bind(ctx.mare, bed)
				rest.place_on_start()
			elif is_instance_valid(ctx.mare):
				ctx.mare.reset_physics_interpolation()
			if is_instance_valid(ctx.mare) and ctx.mare.get("posture") != null:
				ctx.mare.request_posture("stand")
		"standing_place":
			if is_instance_valid(ctx.mare):
				ctx.mare.request_posture("stand")
	return true


## The pose build: her reaction surfaces arm for this act's family and span, the pose part enters,
## and the camera's lean state is cleared so the previous act's action cannot leak in.
func _build_pose(ctx: T.Context) -> bool:
	ctx.reactions.enter(_family(ctx), Progress.CLIMAX_SECONDS)
	ctx.camera.reset_lean_state()
	var camera: Camera3D = World.camera()
	var look := Vector3.ZERO
	var camera_at := Vector3.INF
	if is_instance_valid(ctx.mare):
		look = ctx.mare.global_position
	if is_instance_valid(camera):
		look = camera.global_position
		camera_at = look
	ctx.pose.set_start(look, camera_at)
	ctx.pose.snapshot_bones()
	if not ctx.pose.request(ctx.request.pose):
		return false
	ctx.hands.pose_changed(ctx.pose.view())
	ctx.camera.pose_changed(ctx.pose.view())
	return true


## Every presentation part the act owns, in the order the scene expects them: the act body and the
## anatomy handle, the hands and the camera, her face, the sound, the provider bindings, then the
## HUD and the game's inventory card. The standing placement follows the camera's entry, because
## that entry clears the view's facing and the placement is what locks it.
func _begin_presentation(ctx: T.Context) -> void:
	var hold: RefCounted = ctx.hold
	if hold != null:
		hold.lock_player()
		hold.pause_face_turn(false)
	_begin_anatomy(ctx)
	ctx.hands.enter()
	ctx.camera.enter(ctx.request.pose)
	_place_player(ctx)
	_begin_audio(ctx)
	_begin_integrations(ctx)
	_begin_dialogue(ctx)
	_begin_hud(ctx)
	_set_body_state(ctx, true)


## The start's one player write, called from the presentation once the camera has entered. The part
## owns the family gate and its own solve, so a bed act and a spot it cannot solve both write
## nothing and neither one ends the act.
func _place_player(ctx: T.Context) -> void:
	var placement := ctx.placement
	if placement != null:
		placement.place()


func _begin_anatomy(ctx: T.Context) -> void:
	if ctx.anatomy != null:
		ctx.anatomy_act = ctx.anatomy.enter_act(ctx.mare,
			str(PoseSpecs.spec(ctx.request.pose).get("family", "bed")))
	if ctx.anon_anatomy != null:
		ctx.anon_anatomy.enter_act()
	# The handle is posed once here; the later pose changes pose it again through the fan-out.
	if ctx.anatomy_stage != null:
		ctx.anatomy_stage.pose(ctx.pose.view())


func _begin_audio(ctx: T.Context) -> void:
	var audio: RefCounted = ctx.audio
	if audio == null:
		return
	audio.begin_act(ctx.mare, ctx.mare_id, ctx.request.bed as Node3D)


func _begin_integrations(ctx: T.Context) -> void:
	var integrations: RefCounted = ctx.integrations
	if integrations != null:
		integrations.begin()


## The act's own line channel: her cue gap from the profile, then the opening turn is remembered so
## it is never scored as fresh input.
func _begin_dialogue(ctx: T.Context) -> void:
	ctx.dialogue.reset(ctx.clock, ctx.metrics.cue_gap)
	ctx.dialogue.prepare_vocal(ctx.mare_id)
	ctx.metrics.act_spoken_at = ctx.dialogue.last_spoken_at()


func _begin_hud(ctx: T.Context) -> void:
	ctx.hud.act_inventory(true)
	ctx.hud.hide_prompt()
	ctx.hud.card(ctx.facts)


## The act's own body state: awake and flagged, so the game's own systems know an act is on. The
## simulation tier the live start raised is the game's, and is left to the pose part.
func _set_body_state(ctx: T.Context, live: bool) -> void:
	if not is_instance_valid(ctx.mare):
		return
	if ctx.mare.get("sleeping") != null:
		ctx.mare.set("sleeping", false)
	if live:
		ctx.mare.set_meta("sex_active", true)


## The pose family the request names, from its row: the family decides the shot, the reaction
## surfaces and the contact rules.
func _family(ctx: T.Context) -> String:
	return str(PoseSpecs.spec(ctx.request.pose).get("family", "bed"))


## The input part's cancel verb; a part that has not landed yet reads as no input.
func _take_cancel(ctx: T.Context) -> bool:
	return ctx.input != null and ctx.input.cancel()
