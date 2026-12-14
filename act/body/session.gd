extends RefCounted
## The act's body part: the stable mare and player handles, the ordered body lifecycle and the one
## claim hand-over. States, the act node and the Act-level collaborators call this file; the
## per-frame presentation sits behind `presentation()` and never sees the Act's context.
##
## The Act node watches the mare's opaque body events and calls the release/rebuild verbs here; the
## session never sees a provider, a change record or the old body's node. Every body-bound part
## arrives once as a typed handle in `Bindings`; the session keeps no other way back to the Act.

const BodyTypes := preload("types.gd")
const Types := preload("../../shared/types.gd")
const PoseSpecs := preload("../../shared/pose_specs.gd")
const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")
const BodyForm := preload("../../body/form.gd")
const BodyPresentation := preload("presentation.gd")
const PoseTypes := preload("../pose/types.gd")
const Camera := preload("../camera/camera.gd")
const Hands := preload("../hands/hands.gd")
const AnatomyStage := preload("../anatomy_stage.gd")
const Hold := preload("../hold.gd")
const Stool := preload("../stool.gd")
const Placement := preload("../pose/placement.gd")
const Integrations := preload("../integrations.gd")
const Anatomy := preload("../../anatomy/api.gd")
const AudioService := preload("../../audio/api.gd")
const World := preload("../../world/api.gd")
const PoseView := preload("../../shared/pose_view.gd")

## The body-bound units this session drives. The static gate compares this list with its own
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

## One form note for the Act's sequence.
signal form_changed(form: BodyForm.BodyForm)

## The pose part, held for the rebuild and the family word.
var _pose: PoseTypes.Pose = null
## The camera part, entered on the request's pose and restored after a retarget.
var _camera: Camera = null
var _hands: Hands = null
## The anatomy stage the Act's own step also drives; the session opens and closes its nodes.
var _stage: AnatomyStage = null
var _hold: Hold = null
var _stool: Stool = null
var _placement: Placement = null
var _integrations: Integrations = null
## The world anatomy locator the stool rebind reads through.
var _anatomy: Anatomy = null
## The per-act voice handle; null when audio is off.
var _audio: AudioService.ActAudio = null
## The face, reactions, kiss and wings behind one typed handle.
var _presentation: BodyPresentation = null
var _mare: Body = null
var _player: PlayerBody = null
## Her stable id, for the voice and the scene lease.
var _mare_id := ""
## The pose the Act asked for: the prepare requests it and the camera enters on it.
var _pose_id := ""
## The bed the voice opens on.
var _bed: Node3D = null
## True between a successful prepare and begin_exit.
var _live := false
## True while the act holds itself released for a body change.
var _suspended := false
## The last body scale the act presented; the same-body refresh resets the camera from it.
var _last_scale := 1.0


## The act node observes the mare's opaque events; the session owns the ordered plan that binds the
## parts to the body and the presentation the states drive. `host` is the node the held post-act
## face is parented under.
func _init(bindings: BodyTypes.BodyBindings, host: Node) -> void:
	_pose = bindings.pose
	_camera = bindings.camera
	_hands = bindings.hands
	_stage = bindings.anatomy_stage
	_hold = bindings.hold
	_stool = bindings.stool
	_placement = bindings.placement
	_integrations = bindings.integrations
	_anatomy = bindings.anatomy
	_audio = bindings.audio
	_mare = bindings.mare
	_player = bindings.player
	_mare_id = bindings.mare_id
	_pose_id = bindings.pose_id
	_bed = bindings.bed
	_presentation = BodyPresentation.new(_mare, _player, _pose, _hold, host, _audio, _stage,
		_mare_id, _family())


## The mare's stable presented body.
func mare() -> Body:
	return _mare


## The player's stable presented body.
func player() -> PlayerBody:
	return _player


## The act's face, reactions, kiss and wings; the states call this for every presentation moment.
func presentation() -> BodyPresentation:
	return _presentation


## The pose-boundary reset of the body-bound parts: the hands drop their holds and rebind to the
## target path, and the kiss latch ends, so no source-pose hand or mouth state survives a cut.
func reset_pose_scope(view: PoseView) -> void:
	if _hands != null:
		_hands.reset()
		_hands.pose_changed(view)
	if _presentation != null:
		_presentation.kiss_end()


## Internal: true after prepare succeeded and before begin_exit. The act node only.
func _is_live() -> bool:
	return _live


# ----------------------------------------------------------------------------- lifecycle

## Build the pose and the pose-dependent presentation for a new act. The session is live only when
## the build succeeds; a null body form never overwrites the handle's.
func prepare_act(climax_seconds: float) -> bool:
	if _presentation == null or _mare == null or _live:
		return false
	if _pose == null:
		return false
	# A pre-prepare roster adoption may have happened after the parts were constructed. Rebind
	# the body-bound caches before the pose build reads them.
	_pose.bind_body(_mare.node())
	_presentation.rebind_act()
	if _hold != null:
		_hold.rebind(_mare)
	if _stool != null and _player != null:
		_stool.rebind(_mare, _player, _anatomy)
	# Her reaction surfaces present their own form when the roster attaches it or the handle
	# revises; the tuning is the act start's, so it lands before the pose request.
	_presentation.begin_act(_family(), climax_seconds)
	if _camera != null:
		_camera.reset_lean_state()
	var look := Vector3.ZERO
	var camera_at := Vector3.INF
	if _mare.live():
		look = _mare.position()
	var camera := _player.camera() if _player != null else null
	if is_instance_valid(camera):
		look = camera.global_position
		camera_at = look
	if not camera_at.is_finite():
		camera_at = look
	_pose.set_start(look, camera_at)
	_pose.snapshot_bones()
	if not _pose.request(_pose_id):
		return false
	_live = true
	_suspended = false
	_last_scale = _mare.form().body_scale if _mare.form() != null else 1.0
	return true


## Enter the act's body presentation, in the order the scene expects it: the face, the anatomy
## stage, the hands and camera, the standing placement, the wings, the voice, the integrations
## bridge and the body's own act state. A session that never prepared stays inert.
func enter_act() -> void:
	if not _live or _presentation == null:
		return
	_presentation.face_enter()
	var family := _family()
	_enter_anatomy(family)
	if _stage != null and _pose != null:
		_stage.pose(_pose.view())
	if _hands != null:
		_hands.enter()
	if _camera != null:
		_camera.enter(_pose_id)
	if _placement != null:
		_placement.place()
	# The initial start and the swap resume both re-arm the wings here.
	_presentation.reset_wings()
	if _audio != null:
		_audio.begin_act(_mare.node(), _mare, _mare_id, _bed)
	if _integrations != null:
		_integrations.begin()
	if _mare != null:
		_mare.wake()
		_mare.set_flag("sex_active", true)


## Run the release plan. The old body may already be gone; this is cleanup, not a live-body
## operation. A failed plan is remembered so the act node can route the act to its one exit.
func suspend_for_swap() -> bool:
	if _presentation == null:
		return false
	if _hands != null:
		_hands.reset()
	# The reaction surfaces and the kiss belong to the old body: release them before the handle
	# moves. The wings fold down with the same release.
	_presentation.suspend_act()
	_exit_anatomy(false)
	if _hold != null:
		_hold.release_body()
		_hold.release_nav()
		_hold.restore_face_turn()
	if _pose != null:
		_pose.unmount_body()
	if _camera != null:
		_camera.suspend_act()
	if _audio != null:
		_audio.end_act()
	_suspended = true
	return true


## Attach every body-bound part to the body the handle now presents. False when the session is not
## suspended or the pose rebuild is refused; the session then stays suspended for the one exit to
## release.
func resume_after_swap() -> bool:
	if not _suspended or _presentation == null or _mare == null or not _mare.live():
		return false
	if _pose == null:
		return false
	var form := _mare.form()
	if form == null:
		return false
	var node := _mare.node()
	_pose.bind_body(node)
	_presentation.rebind_act()
	if _hold != null:
		_hold.rebind(_mare)
	if _stool != null and _player != null:
		_stool.rebind(_mare, _player, _anatomy)
	_mare.wake()
	_mare.set_flag("sex_active", true)
	var family := _family()
	_enter_anatomy(family)
	_pose.apply_live_settings()
	if _audio != null:
		_audio.begin_act(node, _mare, _mare_id, _bed)
	var look := Vector3.ZERO
	var camera_at := Vector3.INF
	if _mare.live():
		look = _mare.position()
	var camera := _player.camera() if _player != null else null
	if is_instance_valid(camera):
		look = camera.global_position
		camera_at = look
	if not camera_at.is_finite():
		camera_at = look
	# Snapshot before the rebuild: a refused rebuild must still leave the new body's bones safe.
	_pose.snapshot_bones()
	if not _pose.rebuild("", look, camera_at):
		return false
	var view := _pose.view()
	if _stage != null:
		_stage.pose(view)
	if view != null and str(view.contact_kind) in ["mouth", "face"]:
		_pose.rebind_contacts(view)
	_presentation.bind_tail()
	if _camera != null:
		_camera.begin_act(family, _player != null and _player.is_pony(), World.headset_view())
		_camera.restore_shot()
		_camera.restore_lean()
	# The retarget is already done. The view keeps the spot the start picked; only the eye, aim and
	# camera follow the new form, so a shape change cannot walk him forward.
	if _placement != null:
		_placement.refit()
	elif _camera != null:
		_camera.rebase_view()
	_presentation.reset_wings()
	if _hold != null:
		_hold.claim_nav(_mare_id)
		_hold.pause_face_turn(true)
	_presentation.reset_face()
	if _pose != null:
		_pose.pose_changed()
	if _camera != null:
		_camera.pose_changed(view)
	if _hands != null:
		_hands.pose_changed(view)
	if _stage != null:
		_stage.pose(view)
	if _integrations != null:
		_integrations.reset()
		_integrations.begin()
	_suspended = false
	_last_scale = form.body_scale
	form_changed.emit(form)
	return true


## One same-body form revision: the pose's live config, the hands' targets, the anatomy's live pose,
## the reaction surfaces, and the view-only placement for the presented form. No rebuild and no
## camera or audio reopen; the shot's smoothed state starts over only when the presented size
## changed.
func refresh_after_form() -> void:
	if _mare == null or _suspended:
		return
	var form := _mare.form()
	if form == null:
		return
	if not _live or _presentation == null:
		_last_scale = form.body_scale
		form_changed.emit(form)
		return
	var previous_scale := _last_scale
	var scale := form.body_scale
	if _pose != null:
		_pose.apply_live_settings()
	if _hands != null:
		# A revised form keeps no path cache: a same-scale mesh or skeleton swap would leave
		# every anchor and hold on the body before it.
		_hands.reset()
		_hands.pose_changed(_pose.view() if _pose != null else null)
	if _stage != null:
		_stage.refresh_body_form()
	_presentation.refresh_act()
	if _camera != null and not is_equal_approx(scale, previous_scale):
		_camera.reset_visual_for_form()
	if _placement != null:
		_placement.refit()
	_last_scale = scale
	form_changed.emit(form)


## The act has begun its one restore: the session stops taking form refreshes.
func begin_exit() -> void:
	_live = false
	_suspended = false


## Release the body-bound parts that precede the scene give-back. Idempotent.
func exit_parts() -> void:
	_live = false
	_suspended = false
	if _presentation == null:
		return
	if _placement != null:
		_placement.release()
	_presentation.release_modules()
	if _camera != null and _camera.camera_owned:
		_camera.exit()
	if _hands != null:
		_hands.exit()
	_exit_anatomy(true)
	if _stool != null:
		_stool.release()
	if _mare != null:
		_mare.set_flag("sex_active", false)


## Release the body-bound parts that follow the scene give-back: the voice and the integrations
## bridge. Idempotent.
func exit_end() -> void:
	if _audio != null:
		_audio.end_act()
	if _integrations != null:
		_integrations.reset()


## Break the Act -> BodySession -> BodyPresentation cycle. Every later call is inert.
func release_graph() -> void:
	_pose = null
	_camera = null
	_hands = null
	_stage = null
	_hold = null
	_stool = null
	_placement = null
	_integrations = null
	_anatomy = null
	_audio = null
	_presentation = null
	_mare = null
	_player = null
	_live = false
	_suspended = false


# ----------------------------------------------------------------------------- Act-level callers
# The collaborators below still hold this stable handle rather than the presentation: the consent
# policy, the afterglow close, Finish's post-act face and the debug panel. The running states read
# the presentation instead.

func face_warning(tolerance: String) -> void:
	if _presentation != null:
		_presentation.face_warning(tolerance)


func face_upset(mood: String) -> void:
	if _presentation != null:
		_presentation.face_upset(mood)


func face_afterglow(close_rewarded: bool) -> void:
	if _presentation != null:
		_presentation.face_afterglow(close_rewarded)


func reactions_hearts_burst() -> void:
	if _presentation != null:
		_presentation.reactions_hearts_burst()


## The Finish state presents the post-act face after the parts are released, so it reaches the
## stable handle, not the presentation the teardown has already left.
func face_post_act(summary: Types.ActSummary, tolerance: String, stopped: bool,
		satisfied: float, aftercare_min: float) -> void:
	if _presentation != null:
		_presentation.face_post_act(summary, tolerance, stopped, satisfied, aftercare_min)


# ----------------------------------------------------------------------------- kiss reads
# The camera, the standing pose and the input gate keep reading the kiss through this handle.

## The eased kiss lean, from zero (no kiss) to one.
func kiss_amount() -> float:
	return _presentation.kiss_amount() if _presentation != null else 0.0


## The latched side the player leaned.
func kiss_side() -> float:
	return _presentation.kiss_side() if _presentation != null else 0.0


## The player's kiss latch.
func kiss_shown() -> bool:
	return _presentation != null and _presentation.kiss_shown()


## The stock kiss is running or easing out.
func kiss_active() -> bool:
	return _presentation != null and _presentation.kiss_active()


## The camera owns the easing; it writes the one value every pose layer reads.
func kiss_set_amount(value: float) -> void:
	if _presentation != null:
		_presentation.kiss_set_amount(value)


# ----------------------------------------------------------------------------- debug
# Debug-only members; production states may not call them. Every debug-only public member starts
# with `debug_`.

## The debug panel's face preview rows.
func debug_face_rows() -> Array[String]:
	return _presentation.debug_face_rows() if _presentation != null else []


## The last stroke's plap classification, for Show data.
func debug_impact_rows() -> Array[String]:
	return _presentation.debug_impact_rows() if _presentation != null else []


## The debug panel's forced face; a speaking line still wins.
func debug_face_force(face: String) -> bool:
	return _presentation != null and _presentation.debug_face_force(face)


# ----------------------------------------------------------------------------- internals

## Hand the stage the pose family; it resolves both nodes and opens their act edges. A missing
## stage or anatomy is a quiet no-op, so the act still runs.
func _enter_anatomy(family: String) -> void:
	if _stage != null:
		_stage.enter(family)


## Close both anatomy edges. `parts` is the exit route, which also drops the Act's part; the
## suspend route keeps the stage's per-act climax flag and lets the resume enter new nodes.
func _exit_anatomy(parts: bool) -> void:
	if _stage != null:
		_stage.exit(parts)


## The pose family the act is in, from the live pose or the request's row.
func _family() -> String:
	if _pose != null:
		var value := _pose.family()
		if not value.is_empty():
			return value
	return str(PoseSpecs.spec(_pose_id).get("family", "bed"))
