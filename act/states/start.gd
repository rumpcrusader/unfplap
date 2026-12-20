extends "../types.gd".State
## Start: the act's entry. Once the last gates pass it takes the stool and the scene lease, runs the
## frame's setup, asks the body session for the pose and enters its presentation, then hands the
## act to Progress when the entrance settles. A failed step raises the abort flag and the first
## update turns it into Finish(ABORTED); the Act never reads an offer record.

const T := preload("../types.gd")
const Types := preload("../../shared/types.gd")
const PoseSpecs := preload("res://mods/unfplap/poses/definitions.gd")
const Checks := preload("../checks.gd")
const Stool := preload("../stool.gd")
const ANCHORS := preload("../hands/paths/anchors.gd")
const Progress := preload("progress.gd")
const Finish := preload("finish.gd")
const World := preload("res://mods/unfplap/world/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/states/start")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The entrance span: the act stays in Start until the pose settles and this much time has passed,
## so a fast pose load cannot skip the entrance blend.
const POSE_IN_SECONDS := 0.1

var _abort := false
var _pose_in_left := POSE_IN_SECONDS
## True once the entrance settled and the act's presentation is live. The Act reads it to emit the
## one started signal; a failed step leaves it false and the act never announces itself.
var _committed := false


func name() -> String:
	return "Start"


func enter(act: T.Act, parts: T.Parts) -> void:
	_abort = false
	_pose_in_left = POSE_IN_SECONDS
	act.climax = false
	ANCHORS._warm_documents()
	parts.set_pose_presentation(false, false)
	parts.input.start_act()
	# One mare's proposal without her yes never starts; the player's press is its own agreement.
	if act.request.initiator == Types.Initiator.MARE and not act.request.agreed:
		_abort = true
		return
	if not Checks.can_start(act, parts):
		L.debug("abort: can_start")
		_abort = true
		return
	if not Checks.can_place(act):
		L.debug("abort: can_place")
		_abort = true
		return
	_read_profile(act)
	if not _take_stool(act, parts):
		L.debug("abort: stool")
		_abort = true
		return
	if not _borrow_scene(act, parts):
		L.debug("abort: scene lease")
		_abort = true
		return
	if not _run_setup(act, parts):
		L.debug("abort: scene setup")
		_abort = true
		return
	if not _build_pose(parts):
		L.debug("abort: pose build")
		_abort = true
		return
	_snapshot_scene(act, parts)
	_begin_presentation(act, parts)
	# The act is live: the Act announces the one successful start from here, after the pose and the
	# dialogue are in place, so the entry's world-integration hooks run their one-shot start work
	# (the worn-garment undress).
	_committed = true
	L.debug("pose=%s source=%s pony=%s private=%s", [
		act.request.pose, act.request.source, act.mare_id, str(act.request.is_private)])


## True once the entrance settled; the Act emits the one started signal from it.
func committed() -> bool:
	return _committed


func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
	pass


func update(dt: float, _act: T.Act, parts: T.Parts) -> T.State:
	if _abort:
		return Finish.new(Types.FinishReason.ABORTED)
	parts.pose.update(dt)
	if _take_cancel(parts):
		return Finish.new(Types.FinishReason.EARLY)
	_pose_in_left = maxf(0.0, _pose_in_left - dt)
	if _pose_in_left > 0.0 or not parts.pose.steady():
		return null
	return Progress.new()


func exit(_act: T.Act, _parts: T.Parts) -> void:
	pass


## Her stored profile and the act values the start reads once. The rest of the act reads config at
## use; these are the values the metrics record keeps.
func _read_profile(act: T.Act) -> void:
	var profile: Dictionary = C.char(act.mare_id).raw()
	act.metrics.aftercare_min = int(profile.get("aftercare_min", act.metrics.aftercare_min))
	act.metrics.cue_gap = C.char(act.mare_id).cue_gap
	act.metrics.player_pony = act.player.is_pony()


## The footstool the standing scene needs. An absent part reads as no stool: the anatomy master has
## its own gate for the reach.
func _take_stool(act: T.Act, parts: T.Parts) -> bool:
	var stool: Stool = parts.stool
	stool.reset()
	if not bool(PoseSpecs.scene(act.request.pose).get("stool", false)):
		return true
	var need := int(stool.needed_count())
	if need <= 0:
		return true
	if int(stool.case_count()) < need:
		return false
	return bool(stool.take_items(need))


## The scene the act found: the player, her, the bed and the camera. The lease captures it once the
## start's own setup has moved the pair and before the presentation takes the camera. A standing act
## has no bed scene to give back, so its restore is the pose exit alone.
func _snapshot_scene(act: T.Act, parts: T.Parts) -> void:
	if _family(act) == "standing":
		return
	parts.hold.capture_scene(act.request.bed as Node3D)


## The source's own hold ends before the act claims the scene, then the act takes the navigator.
func _borrow_scene(act: T.Act, parts: T.Parts) -> bool:
	var hold: RefCounted = parts.hold
	match str(act.request.source):
		"cradle":
			if not bool(hold.release_carry()):
				return false
		"already_lying":
			if not act.mare.release_rest():
				return false
		"bed_side":
			hold.end_cuddle()
			if not act.mare.release_rest():
				return false
	return bool(hold.claim_nav(act.mare_id))


## The scene's start setup: both families stand Anon up first, because an act can begin from the
## aftercare rejoin's bed or couch rest. A bed act also takes her out of the lying posture before
## the scene snapshot; a standing act keeps her where she is.
func _run_setup(act: T.Act, _parts: T.Parts) -> bool:
	match PoseSpecs.start_setup(act.request.pose):
		"bed_stand_up":
			var bed: Node3D = act.request.bed as Node3D
			if not is_instance_valid(bed):
				return false
			if not bool(act.metrics.player_pony):
				act.player.force_stand_up()
			if str(act.request.source) == "cradle":
				_place_cradled(act, bed)
			elif act.mare.live():
				act.mare.reset_physics_interpolation()
			if act.mare.live():
				act.mare.request_posture("stand")
		"standing_place":
			# The placement skips the eye-line write for a seated rig, so a standing act that kept
			# the rejoin's rest would put the camera at the seated line inside her.
			if not bool(act.metrics.player_pony):
				act.player.force_stand_up()
			if act.mare.live():
				act.mare.request_posture("stand")
	return true


## Lay a cradled mare on the mattress before the scene capture, so the restore remembers her on the
## bed. Her upright posture is the setup's own request at the end of the branch.
func _place_cradled(act: T.Act, bed: Node3D) -> void:
	if not act.mare.live():
		return
	act.mare.reset_motion(_cradle_anchor(act, bed))
	act.mare.reset_physics_interpolation()


## The place a cradled mare lands on: the stock bed rest's guest transform, installed on first use
## as the game itself does, or the mattress top at the side Anon stands on.
func _cradle_anchor(act: T.Act, bed: Node3D) -> Transform3D:
	var rest: Node3D = World.bed(bed).stock_rest()
	if is_instance_valid(rest):
		var seats := World.bed(rest).couch_seats()
		if seats.size() >= 2:
			var at := World.bed(rest).couch_pony_transform(seats[1])
			if at.origin.is_finite() and at.origin.length_squared() > 0.01 \
					and at.origin.distance_to(bed.global_position) <= 4.0:
				return at
	if not act.mare.live():
		return Transform3D.IDENTITY
	var along := -act.mare.basis().z
	along.y = 0.0
	along = along.normalized() if along.length_squared() > 0.0001 else Vector3.FORWARD
	var player_at: Vector3 = act.mare.position()
	if act.player.live():
		player_at = act.player.rig_transform().origin
	# The pose frames from the bed rather than from her root, so only her landing point and facing
	# are needed: the drawn top, the near half where Anon stands, and the bed's own axis.
	var top := float(bed.get_meta("mattress_top", 0.6))
	var center := bed.to_global(Vector3(0.0, top + 0.02, 0.0))
	var side := bed.global_basis.x
	side.y = 0.0
	side = side.normalized() if side.length_squared() > 0.0001 else Vector3.ZERO
	var bed_along := -bed.global_basis.z
	bed_along.y = 0.0
	if bed_along.length_squared() > 0.0001:
		along = bed_along.normalized()
	var at := center + side * signf((player_at - center).dot(side)) * 0.25
	return Transform3D(Basis.looking_at(along, Vector3.UP), at)


## The pose build: the body session builds the pose, arms her reaction surfaces for this act's
## family and span, and clears the camera's lean state so the previous act's action cannot leak in.
func _build_pose(parts: T.Parts) -> bool:
	return parts.body_session.prepare_act(Progress.CLIMAX_SECONDS)


## The act's body presentation follows the scene lease: the session enters the body part (face,
## anatomy, hands, camera, placement, wings, sound, provider bindings, body state), then the Act's
## own line channel and HUD. The standing placement follows the camera's entry because that entry
## clears the view's facing and the placement is what locks it.
func _begin_presentation(act: T.Act, parts: T.Parts) -> void:
	parts.hold.lock_player()
	parts.hold.pause_face_turn(false)
	parts.body_session.enter_act()
	_begin_dialogue(act, parts)
	_begin_hud(parts)


## The act's own line channel: her cue gap from the profile, then the opening turn is remembered so
## it is never scored as fresh input.
func _begin_dialogue(act: T.Act, parts: T.Parts) -> void:
	parts.dialogue.begin_act(parts.live, act.clock, act.metrics.cue_gap)
	parts.dialogue.prepare_vocal(act.mare_id)
	act.metrics.act_spoken_at = parts.dialogue.last_spoken_at()


func _begin_hud(parts: T.Parts) -> void:
	parts.hud.act_inventory(true)
	parts.hud.hide_prompt()
	parts.hud.card(parts.live)


## The pose family the request names, from its row: the family decides the shot, the reaction
## surfaces and the contact rules.
func _family(act: T.Act) -> String:
	return str(PoseSpecs.spec(act.request.pose).get("family", "bed"))


## The input part's cancel verb; a part that has not landed yet reads as no input.
func _take_cancel(parts: T.Parts) -> bool:
	return parts.input.cancel()
