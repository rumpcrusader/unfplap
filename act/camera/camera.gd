extends RefCounted
## The act's camera part: the lean and its smoothing, the thrust camera, the debug free look and
## the size/torso values the view and the hands read.
##
## Every entry here is a call the Act makes; nothing declares an engine callback. The Act owns the
## write order too, so `present` lands last and a stock aim cannot take the framing back.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const CameraView := preload("res://mods/unfplap/act/camera/view.gd")
const PoseSpecs := preload("res://mods/unfplap/poses/definitions.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const PoseTypes := preload("res://mods/unfplap/poses/types.gd")
const BodySession := preload("res://mods/unfplap/act/body/session.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")

## The shot the camera is in. `ACTIVE` is the stroke camera, `CLIMAX` its fixed wave and
## `AFTERGLOW` the held post-act shot; the Act names the phase it enters.
enum Shot { ACTIVE, CLIMAX, AFTERGLOW }

## The thrust camera: both channels are velocity-driven metres with one critically damped
## response, so the shot eases through the stroke instead of being kicked at its close.
const CAM_SURGE_M := 0.06
const CAM_BOB_M := 0.02
const CAM_SPEED_REF := 4.0
const CAM_RESPONSE_S := 0.12
const CAM_BACK_RATIO := 0.5
const CAM_CLIMAX_SURGE_M := 0.02
const CAM_CLIMAX_BOB_M := 0.008
const CAM_CLIMAX_BOBS := 2.0
const CAMERA_INERTIA_SMOOTH := 5.0
## The shot keeps a released position; the lean only rides the current target.
const AFTERGLOW_BACK_SPEED := 0.16
const RESTORE_BACK_SPEED := 0.6
## Idle breathing: one slow forward rock added on top of the displayed lean.
const HOLD_SWAY_HZ := 0.80
## The kiss amount's own ramp: the camera eases in with the kiss and out after it.
const KISS_FADE_IN := 0.35
const KISS_FADE_OUT := 0.45
## Anon's spine length used by the standing torso hinge.
const ANON_TORSO_LEN_M := 0.65

## The typed handles every entry reads. The Act builds them once; the mare, the pose and its view
## stay the same objects across a body change, so nothing here is re-pointed per frame.
var _player: PlayerBody = null
var _mare: Body = null
var _pose: PoseTypes.Pose = null
var _pose_view: POSE_VIEW = null
## The kiss reads' owner, held weakly: the body session holds this part, so a strong link back
## would keep the act's graph alive after the node is freed. The Act builds the body after the
## parts, so the handle lands later.
var _session_ref: WeakRef = null
## The live handles the camera reads at use. They are late-bound because the camera is built before
## the meter and the anatomy stage; the classes stay untyped so the act's part graph never preloads
## in a cycle. The three that hold the camera back are weak, so the camera never keeps the hands,
## the input or the anatomy alive in a reference cycle.
var _hands_ref: WeakRef = null
var _input_ref: WeakRef = null
var _readiness: Variant = null
var _anatomy_ref: WeakRef = null
## The frame's two scene answers, read by the view's own gates. They are taken once at the bind so
## the start's placement already sees the act it is entering, then follow the step's record.
var player_pony := false
var headset := false
## The meter depth the view's speed read differences, written from the step's record.
var _meter_depth := 0.0
## Her face-sit anus target with its axis, written from the step's record only while the contact
## is the face; zero without a live anatomy or face contact.
var anatomy_anus := Vector3.ZERO
var anatomy_axis := Vector3.ZERO

## The one act view. It owns the view node and every live offset; this facade owns the lean.
var view: CameraView = null
## The standing act's Anon body controller, which the view drives by phase.
var standing_anon: Variant = null

## The phase the shot is in and the climax span it was given. The Act names the phase and passes
## Progress's span; the part keeps no phase enum of the act's.
var shot := Shot.ACTIVE
var _climax_seconds := 0.0
var _climax_elapsed := 0.0
## The shot captured when a body swap released the old body; `restore_shot` puts it back after the
## resume reopened the camera, so a swap inside CLIMAX/Afterglow does not drop the phase.
var _suspended_shot := Shot.ACTIVE
var _suspended_climax_seconds := 0.0
var _suspended_climax_elapsed := 0.0
## The lean captured with the shot; a body change must not drop the position the player left.
var _suspended_lean_forward := 0.0
var _suspended_lean_side := 0.0
var _suspended_lean_view_forward := 0.0
var _suspended_lean_view_side := 0.0
var _suspended_lean_sway := 0.0
var _suspended_hold_rock_clock := 0.0

## Act-session ownership. Each flag marks external state this act took and must give back.
var camera_owned := false
var camera: Camera3D = null
var free_camera_active := false
## The look point the last render wrote, kept when no camera is valid to refresh it.
var _look_point := Vector3.ZERO

## The lean. `lean_forward`/`lean_side` are the input target; `lean_view_*` the smoothed view and
## `lean_sway` the idle-breathing offset the shot adds on top (never folded into the view).
var lean_forward := 0.0
var lean_side := 0.0
var lean_view_forward := 0.0
var lean_view_side := 0.0
var lean_sway := 0.0
var side_return_armed := false
var hold_rock_clock := 0.0
var lean_action_active := false
var lean_action_side := 0.0
var lean_action_kind := ""
## An action retired ahead of its lean stays down until the input drops back to rest.
var lean_action_spent := false

## The shot's smoothing state and the afterglow back-off.
var bob := 0.0
var bob_velocity := 0.0
var lean := 0.0
var lean_velocity := 0.0
var back := 0.0
var back_target := 0.0
## The last pose-change family and lean profile the hook saw, so a steady tick does nothing.
var _hook_family := ""
var _hook_lean := ""
var _hook_seen := false
var camera_surge: float
var camera_bob: float

## The player look the act captured and the live view it applies.
var look_yaw := 0.0
var look_pitch := 0.0
## The glance side the act last asked the game for; empty for none.
var forced_glance := ""
## The kiss lean's live drop and travel, eased with the kiss amount.
## The values the view, the hands and the pose read, refreshed at the fixed step, on entry and
## on exit. The part computes them once per step and every reader takes the same snapshot.
var size_name := ""
var size_scale := 1.0
var lean_size_scale := 1.0
var standing_lean_scale := 1.0
var anon_height_scale := 1.0
var same_height_scale := 1.0
var palm_scale_factor := 1.0
var shot_lean := 0.0
## The standing torso hinge's forward shift and drop, refreshed with the shot.
var torso_forward := 0.0
var torso_drop := 0.0
## The last torso angle and its sin/cos, so a steady tick skips the trigonometry.
var _torso_angle_cached := NAN
var _torso_sin := 0.0
var _torso_cos := 1.0
## The standing eye line the view places the player camera at: the placement writes it once at the
## start, then the part refreshes it from the live avatar each frame.
var eye_line := 0.0
var lean_drop_m := 0.0
var lean_distance_m := 0.0

## Debug free look: the player camera replaces the act shot and the mouse looks instead of
## thrusting. The rotation is held from the act's starting view.
var free_look_yaw := 0.0
var free_look_pitch := 0.0
var free_look_was := false
## The act camera's basis when free look switched on; the live turn is applied from it.
var _free_look_base := Basis.IDENTITY
var _free_look_saved := false


## The Act builds one camera with the typed handles every entry reads. An omitted view is the
## camera's own: it owns the view node and every live offset, and takes the same handles.
func _init(player: PlayerBody = null, mare: Body = null, pose: PoseTypes.Pose = null,
		pose_view: POSE_VIEW = null, view_ctl: CameraView = null) -> void:
	bind(player, mare, pose, pose_view)
	view = view_ctl if view_ctl != null else CameraView.new(self, pose_view, player, pose, mare)
	if view_ctl != null:
		view.bind(self, pose_view, player, pose, mare)


## Hand the part the typed handles it reads, and the view the same ones. The Act binds once at
## construction; a suite that re-points a scenario calls it again with that scenario's handles.
func bind(player: PlayerBody, mare: Body, pose: PoseTypes.Pose,
		pose_view: POSE_VIEW) -> void:
	_player = player
	_mare = mare
	_pose = pose
	_pose_view = pose_view
	player_pony = player != null and player.is_pony()
	headset = WORLD.headset_view()
	if view != null:
		view.bind(self, pose_view, player, pose, mare)


## The kiss reads go through the act's body session. The Act builds the body after the parts, so
## the handle lands here once the body exists; the view asks this part for the reads.
func bind_session(session: BodySession) -> void:
	_session_ref = weakref(session)


## The kiss reads' owner, or null once the body is gone.
func _session() -> BodySession:
	return _session_ref.get_ref() as BodySession if _session_ref != null else null


## Enter the act. `pose` is the requested pose id; its family decides the shot.
func enter(pose: String) -> void:
	# The shot's two amplitudes, read once at the act start.
	camera_surge = C.surge
	camera_bob = C.bob
	_hook_seen = false
	_hook_family = ""
	_hook_lean = ""
	shot = Shot.ACTIVE
	_climax_seconds = 0.0
	_climax_elapsed = 0.0
	var family := family_for(pose)
	if view != null:
		view.reset()
	reset_lean_state()
	if _player == null:
		return
	# The placement that follows the entry reads the size, eye and torso values; fill them now so
	# the opening stance is the configured one, not the part's defaults.
	_refresh()
	begin_act(family, player_pony, headset)


## The placement moved the rig after the view saved its standing base. Re-read the base and apply
## the act's framing now, so the first live frame is not the first frame the standing offsets land
## (the size preset's camera lift or drop would otherwise pop at the end of the entrance).
func rebase_view() -> void:
	if view == null or not camera_owned or _player == null:
		return
	view.prepare()
	view.tick()


## The requested pose id's family (`bed` or `standing`). The shot does not read the rest of the row.
static func family_for(pose: String) -> String:
	return str(PoseSpecs.spec(pose).get("family", ""))


## Enter the climax shot. `seconds` is Progress's phase length; the wave runs the whole span.
func climax(seconds: float) -> void:
	shot = Shot.CLIMAX
	_climax_seconds = maxf(seconds, 0.001)
	_climax_elapsed = 0.0


## Enter the held post-act shot: the back-off eases, and the lean and the caress stay live.
func afterglow() -> void:
	shot = Shot.AFTERGLOW
	_climax_elapsed = 0.0


## One fixed step for the Act: the camera mode, the lean, the facing, the glance and the standing
## view. The camera's tick, then the shot group this part owns. The Act's state owns the hands'
## verdict; this part only publishes the shot values they read.
## The weak handles, resolved at use.
func _hands_part() -> Variant:
	return _hands_ref.get_ref() if _hands_ref != null else null


func _input_part() -> Variant:
	return _input_ref.get_ref() if _input_ref != null else null


func _anatomy_part() -> Variant:
	return _anatomy_ref.get_ref() if _anatomy_ref != null else null


func tick(dt: float) -> void:
	_meter_depth = _readiness.depth() if _readiness != null else 0.0
	if _pose_view != null and _pose_view.contact_kind == "face":
		var anatomy: Variant = _anatomy_part()
		anatomy_anus = anatomy.anus_point() if anatomy != null else Vector3.ZERO
		anatomy_axis = anatomy.anus_axis() if anatomy != null else Vector3.ZERO
	else:
		anatomy_anus = Vector3.ZERO
		anatomy_axis = Vector3.ZERO
	update(dt)


## One fixed step: the free look and the lean, then her facing, the glance and the standing view.
func update(dt: float) -> void:
	if not camera_owned:
		return
	tick_free_look()
	tick_lean(dt)
	_refresh()
	if view == null:
		return
	view.lock_facing()
	view.drive_glance(dt)
	view.clamp_look()
	view.tick_depth(dt, _meter_depth)
	if standing_anon != null:
		standing_anon.tick_phase(dt)
	if motion_ready():
		apply_motion()


## One render frame: the values this part owns, the look clamp, her look at this frame's point and
## then the shot, in the live order and after the game's own camera writers. The render delta is
## the caller's, so the shot smoothing runs on the frame it is drawn.
func present(dt: float) -> void:
	if not camera_owned or view == null:
		return
	view.clamp_look()
	view.focus_act_eyes()
	write_look_target()
	if shot == Shot.CLIMAX:
		_climax_elapsed += dt
	tick_shot(dt, shot, view.speed(), _climax_progress())


## Leave the act: drop the facing, then give the view and the player camera back.
func exit() -> void:
	shot = Shot.ACTIVE
	_climax_elapsed = 0.0
	if view != null:
		view.reset_facing()
	finish_act()


func _climax_progress() -> float:
	if _climax_seconds <= 0.0:
		return 0.0
	return clampf(_climax_elapsed / _climax_seconds, 0.0, 1.0)


## One snapshot of the values this part computes, taken at the top of each frame it drives. The
## view, the hands, the anatomy and the pose read these; none of them recomputes them.
func _refresh() -> void:
	var preset := _size_name_now()
	var height := _anon_height_scale_now()
	size_name = preset
	size_scale = size_scale_for(preset, height)
	lean_size_scale = MOTION.lean_size_scale_for(size_scale)
	standing_lean_scale = lean_size_scale * (0.8 if preset == "canon" else 1.0)
	anon_height_scale = height
	same_height_scale = height if preset == "same height" else 1.0
	palm_scale_factor = _palm_scale_for(preset)
	eye_line = _eye_line_now()
	shot_lean = _shot_lean_now()
	var torso := anon_torso_angle()
	if torso == 0.0:
		torso_forward = 0.0
		torso_drop = 0.0
	else:
		if is_nan(_torso_angle_cached) or not is_equal_approx(_torso_angle_cached, torso):
			_torso_angle_cached = torso
			_torso_sin = sin(torso)
			_torso_cos = cos(torso)
		torso_forward = ANON_TORSO_LEN_M * _torso_sin
		torso_drop = ANON_TORSO_LEN_M * (1.0 - _torso_cos)


## Point the camera at the late-built parts it reads: the hands' reach latch, the step's input
## verbs, the meter's depth and the anatomy's live points. The Act binds once, after all four exist.
func bind_frame(hands: Variant, input: Variant, readiness: Variant, anatomy: Variant) -> void:
	_hands_ref = weakref(hands) if hands != null else null
	_input_ref = weakref(input) if input != null else null
	_readiness = readiness
	_anatomy_ref = weakref(anatomy) if anatomy != null else null


## The standing placement measured the eye line this frame; the view places the camera at it.
func note_player_eye_height(value: float) -> void:
	eye_line = value


## The look the game wrote back for the act: the view clamps it and the shot reads it.
func note_look(yaw: float, pitch: float) -> void:
	look_yaw = yaw
	look_pitch = pitch


## The over-the-shoulder glance the act last asked the game for, or "".
func note_forced_glance(side: String) -> void:
	forced_glance = side


## The pose family: `bed` for missionary, `standing` for standing, empty outside an act.
func pose_family() -> String:
	return _pose_view.family if _pose_view != null else ""


## True while the pose's contact is the mouth. The producer stays in the anatomy until A5.
func mouth_contact() -> bool:
	return _pose_view != null and _pose_view.contact_kind == "mouth"


## The presentation lean profile, the value the pure action math maps.
func lean_profile() -> String:
	return str(_pose_view.presentation.get("lean", "")) if _pose_view != null else ""


## Retarget seam: a new family ends the pose-local lean action so the next view tick starts afresh.
func pose_changed(pose_view: POSE_VIEW) -> void:
	if pose_view == null:
		return
	var family := pose_view.family
	var lean := str(pose_view.presentation.get("lean", ""))
	if _hook_seen and family == _hook_family and lean == _hook_lean:
		return
	var family_changed := _hook_seen and family != _hook_family
	_hook_seen = true
	_hook_family = family
	_hook_lean = lean
	if family_changed:
		end_lean_action()


## Aim the pose's look point for this rendered frame, after the pose write but before the shot, so
## the head solve follows this frame's lean.
func write_look_target() -> void:
	if _player == null or not _player.live():
		return
	var eye: Camera3D = _player.camera()
	var amount := clampf(kiss_amount(), 0.0, 1.0)
	var point := _look_point
	if is_instance_valid(eye):
		if pose_family() == "bed":
			var gaze := gaze_point()
			# Fade the mouth in with the kiss; without one there is no mouth or head work to do.
			if amount > 0.001:
				var mouth := _missionary_mouth()
				if mouth.is_finite() and gaze.is_finite():
					point = gaze.lerp(mouth, amount)
				else:
					point = gaze
				# A close kiss target can sit inside her head; keep the aim a finite direction so
				# the neck solve cannot flip around a near-zero vector.
				if view != null and view.has_method("head_look_point_at"):
					point = view.head_look_point_at(point)
			else:
				point = gaze
		else:
			point = eye.global_position
	_look_point = point
	if _pose != null:
		_pose.aim_look(point, shot == Shot.CLIMAX)


## The preset's gaze offset in millimetres, read directly so the steady render allocates nothing.
func _gaze_offset_mm() -> float:
	match C.pony_size:
		"mounting":
			return C.gaze_offset_mm_mounting
		"same height":
			return C.gaze_offset_mm_same_height
		"hoers":
			return C.gaze_offset_mm_hoers
	return C.gaze_offset_mm_canon


## The preset's palm scale, read directly so the steady refresh allocates nothing.
func _palm_scale_for(preset: String) -> float:
	match preset:
		"canon":
			return C.canon
		"mounting":
			return C.mounting
		"same height":
			return C.same_height
		"hoers":
			return C.hoers
	return 1.0


## Her missionary gaze target: the act body's eye, or ZERO.
func gaze_point() -> Vector3:
	if _pose == null:
		return Vector3.ZERO
	# The pose part owns the act body; the camera reads only its live eye transform, so it never
	# preloads the pose's types.
	var body := _pose.act_body()
	if body != null and body.live():
		var eye: Variant = body.eye_transform()
		if eye is Transform3D and (eye as Transform3D).origin.is_finite():
			var aim := (eye as Transform3D).origin
			aim.y += _gaze_offset_mm() / 1000.0
			if view != null and view.has_method("head_look_point_at"):
				return view.head_look_point_at(aim)
	return Vector3.INF


## His authored mouth on the bed, the kiss's own aim once it blends in.
func _missionary_mouth() -> Vector3:
	if _pose == null:
		return Vector3.INF
	var body := _pose.act_body()
	if body != null and body.live():
		return body.mouth_point()
	return Vector3.INF


## Begin the act's view. Returns true when the standing VR act must start: the act starts it on the
## anatomy bridge, because the camera never reaches that system. The mod view belongs to the desktop
## human alone: AnonPony and a headset keep the stock camera and are never leaned.
func begin_act(family: String, pony: bool, headset_view: bool) -> bool:
	camera_owned = true
	free_camera_active = false
	camera = null
	_look_point = Vector3.ZERO
	reset_lean_state()
	reset_shot()
	# The fixed step refreshes these every frame; the entry and the resume refresh here so the
	# placement and the render boundary read the current body and config before that step runs.
	_refresh()
	if standing_anon != null:
		standing_anon.reset_phase()
	if headset_view and not pony and family == "standing":
		return true
	if pony or headset_view:
		return false
	if not WORLD.ready() or _player == null or not _player.live():
		return false
	free_camera_active = true
	camera = main_camera()
	if view != null:
		view.capture_base()
	if family == "standing" and is_instance_valid(camera):
		view.prepare()
		if standing_anon != null:
			standing_anon.install()
	return false


## Give the act's view back: the live offsets and the act's own view node. The frame has already
## given the player back, and the pose service removes the act body.
func finish_act() -> void:
	if not camera_owned:
		return
	# The placement has already given the eye line back; re-read it here so the view restores
	# from the restored line instead of the last trimmed one.
	_refresh()
	camera_owned = false
	end_lean_action()
	if standing_anon != null:
		standing_anon.remove()
	if view != null:
		view.restore()
	camera = null
	free_camera_active = false
	_look_point = Vector3.ZERO
	reset_shot()


## Reset the smoothed shot and the afterglow back-off.
func reset_shot() -> void:
	anatomy_anus = Vector3.ZERO
	anatomy_axis = Vector3.ZERO
	bob = 0.0
	bob_velocity = 0.0
	lean = 0.0
	lean_velocity = 0.0
	back = 0.0
	back_target = 0.0


## Capture the live shot before a body change gives the old body's view back. `restore_shot` puts it
## on the reopened camera after the resume, so a swap inside the climax or the afterglow keeps the
## phase it was presented in.
func suspend_act() -> void:
	_suspended_shot = shot
	_suspended_climax_seconds = _climax_seconds
	_suspended_climax_elapsed = _climax_elapsed
	_suspended_lean_forward = lean_forward
	_suspended_lean_side = lean_side
	_suspended_lean_view_forward = lean_view_forward
	_suspended_lean_view_side = lean_view_side
	_suspended_lean_sway = lean_sway
	_suspended_hold_rock_clock = hold_rock_clock
	if view != null:
		view.reset_facing()
	if camera_owned:
		finish_act()


## Put the captured shot back after `begin_act` reopened the camera on the new body.
func restore_shot() -> void:
	shot = _suspended_shot
	_climax_seconds = _suspended_climax_seconds
	_climax_elapsed = _suspended_climax_elapsed


## Put the lean back after `begin_act` reopened the camera on the new body. `begin_act` resets the
## lean for a fresh act; a resume must keep the position the player left, not snap to rest.
func restore_lean() -> void:
	lean_forward = _suspended_lean_forward
	lean_side = _suspended_lean_side
	lean_view_forward = _suspended_lean_view_forward
	lean_view_side = _suspended_lean_view_side
	lean_sway = _suspended_lean_sway
	hold_rock_clock = _suspended_hold_rock_clock


## A revised form changed the presented size: the shot's smoothed state and the standing facing
## were derived from the old body, so both start over. The pose, the camera claim and the audio stay.
func reset_visual_for_form() -> void:
	reset_shot()
	if view != null:
		view.reset_facing()


## Lean/caress remain live through the afterglow in both poses. Missionary keeps its passive
## afterglow otherwise: no kiss, reach or close window. The Act owns the part only while it holds
## the shot, so ownership itself is the "act is live" answer.
func at_actions_allowed() -> bool:
	return camera_owned


## The lean input: the frame's (side, forward) pair, with Q/E also firing the pose reaction once the
## smoothed side lean crosses MOTION.LEAN_FIRE. The open auto layer freezes the shot in place.
func tick_lean(dt: float) -> void:
	_kiss_ramp(dt)
	if not at_actions_allowed():
		lean_idle()
		return
	if not free_camera_active or player_pony or headset or WORLD.paused():
		lean_idle()
		return
	var input: Variant = _input_part()
	if input == null or not bool(input.mouse_captured()):
		lean_idle()
		return
	if mouth_contact() or lean_profile() == "none":
		neutral_lean_tick(dt)
		return
	if bool(input.frozen()):
		# Hold-X auto settings: hold the shot exactly where it is. Do not write `lean_view_*`
		# here: the idle sway leaves it ahead of `lean_forward`, so copying the base value in
		# snapped the camera by about a sway step. Freezing both values leaves nothing to jump.
		side_return_armed = false
		end_lean_action()
		return
	var profile := lean_profile()
	var lean_input: Vector2 = input.lean()
	var targets := MOTION.lean_targets(
		0.0 if profile == "forward" else lean_input.x, lean_input.y)
	if profile == "forward":
		# The bed face-sit and cowgirl take the full W/S press but drop Q/E and the side fold; the
		# held side returns to rest instead of waiting for another lean.
		targets.y = 0.0
		side_return_armed = true
	if targets.y != 0.0:
		side_return_armed = false
	elif targets.x < 0.0:
		# Pulling back also recentres the shoulder roll instead of leaving it locked until a
		# lean to the other side.
		side_return_armed = true
	lean_forward = MOTION.lean_step(lean_forward, targets.x, dt)
	lean_side = MOTION.lean_step(lean_side, targets.y, dt, side_return_armed)
	if side_return_armed and is_zero_approx(targets.y) and absf(lean_side) <= 0.001:
		side_return_armed = false
	var alpha := 1.0 - exp(-CAMERA_INERTIA_SMOOTH * dt)
	lean_view_forward = lerpf(lean_view_forward, lean_forward, alpha)
	lean_view_side = lerpf(lean_view_side, lean_side, alpha)
	# Keep idle breathing as an offset: folded into the displayed lean, the smoother multiplied it
	# roughly twelvefold and the shot crept with nobody leaning.
	hold_rock_clock += dt
	lean_sway = sin(hold_rock_clock * HOLD_SWAY_HZ) * MOTION.HOLD_SWAY_FORWARD
	tick_lean_action()


## Oral and every pose whose presentation lean is `none` hold the shot neutral: no reach and no
## lean, while the caress still ticks, the standing look response still runs, and A/D and Z/C keep
## their own input. The cowgirl uses it so her ride is the only body motion on the pair.
func neutral_lean_tick(delta: float) -> void:
	end_lean_action()
	lean_forward = move_toward(lean_forward, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_side = move_toward(lean_side, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_view_forward = lean_forward
	lean_view_side = lean_side
	lean_sway = 0.0
	side_return_armed = false


## The eased kiss lean the view blends its yaw and travel against: zero with no body session.
func kiss_amount() -> float:
	var session := _session()
	return session.kiss_amount() if session != null else 0.0


## The latched side of the live kiss, or zero; the view's yaw and lateral travel read it.
func kiss_side() -> float:
	var session := _session()
	return session.kiss_side() if session != null else 0.0


## True while the act's kiss owns her head: the act latch, or the stock kiss still easing out.
func kiss_active() -> bool:
	var session := _session()
	return session != null and (session.kiss_shown() or session.kiss_active())


## The kiss's own lean: the camera eases the amount in with the kiss and out after it, and every
## other system reads the three values it writes.
func _kiss_ramp(delta: float) -> void:
	var session := _session()
	if session == null:
		return
	var active: bool = session.kiss_shown()
	var current := session.kiss_amount()
	if not active and current <= 0.0:
		# No kiss and nothing left to fade: a steady tick leaves the session, view and shot alone.
		if lean_drop_m != 0.0 or lean_distance_m != 0.0:
			lean_drop_m = 0.0
			lean_distance_m = 0.0
		if _pose_view != null and _pose_view.kiss_amount != 0.0:
			_pose_view.kiss_amount = 0.0
		return
	var amount := move_toward(current, 1.0 if active else 0.0,
		delta / maxf(KISS_FADE_IN if active else KISS_FADE_OUT, 0.001))
	if amount != current:
		session.kiss_set_amount(amount)
	if _pose_view != null and _pose_view.kiss_amount != amount:
		_pose_view.kiss_amount = amount
	var drop := MOTION.KISS_LEAN_DROP_M
	var forward := MOTION.KISS_LEAN_M
	if pose_family() == "standing":
		drop = C.lean_drop
		forward = C.lean_forward
	var height := _anon_height_scale_now()
	var next_drop := drop * height * amount
	var next_distance := forward * height * amount
	if next_drop != lean_drop_m:
		lean_drop_m = next_drop
	if next_distance != lean_distance_m:
		lean_distance_m = next_distance


## No input this frame: release the pose action, but keep the lean position. The player's release
## holds; only the act's own reset and exit return the lean to rest.
func lean_idle() -> void:
	end_lean_action()


## One step of the thrust camera. The targets come from the Act's phase (stroke speed or the
## climax wave); this smooths them and the afterglow back-off.
func tick_shot(delta: float, phase: int, speed: float, climax_progress: float) -> void:
	var surge_target := 0.0
	var bob_target := 0.0
	if phase == Shot.ACTIVE:
		var norm := clampf(speed / CAM_SPEED_REF, -1.0, 1.0)
		surge_target = norm * CAM_SURGE_M * camera_surge \
			* (CAM_BACK_RATIO if norm < 0.0 else 1.0)
		bob_target = -norm * CAM_BOB_M * camera_bob
	elif phase == Shot.CLIMAX:
		var wave := sin(climax_progress * PI * 2.0 * CAM_CLIMAX_BOBS)
		surge_target = wave * CAM_CLIMAX_SURGE_M * camera_surge
		bob_target = -wave * CAM_CLIMAX_BOB_M * camera_bob
	var omega := 1.0 / maxf(CAM_RESPONSE_S, 0.001)
	var surge_accel := omega * omega * (surge_target - lean) - 2.0 * omega * lean_velocity
	lean_velocity += surge_accel * delta
	lean += lean_velocity * delta
	var bob_accel := omega * omega * (bob_target - bob) - 2.0 * omega * bob_velocity
	bob_velocity += bob_accel * delta
	bob += bob_velocity * delta
	var back_speed := AFTERGLOW_BACK_SPEED if phase == Shot.AFTERGLOW else RESTORE_BACK_SPEED
	back = move_toward(back, back_target, back_speed * delta)


## The live meter depth as a 0..1 share. The face-sit camera follows it for its licking motion.
func depth_share() -> float:
	return clampf(_meter_depth, 0.0, 1.0)


## The shot's forward lean: the displayed lean plus the idle-breathing offset, applied once.
func _shot_lean_now() -> float:
	return clampf(lean_view_forward + lean_sway, -1.0, 1.0)


## The standing torso hinge angle. The head and camera follow the spine arc, and the hip counters it
## so the pelvis stays put.
func anon_torso_angle() -> float:
	if pose_family() != "standing":
		return 0.0
	return deg_to_rad(C.torso_angle_deg)


## The rump jiggle's size travel: the camera scale, floored and capped so a tiny or huge preset
## still reads as a wobble.
static func jiggle_size_scale_for(preset: String, anon_height: float) -> float:
	return clampf(size_scale_for(preset, anon_height), 0.5, 1.2)


## The pose reaction a full side lean fires. The hand reach and the over-the-shoulder glance are
## the presentation; this owns the latch, and the frame's previous reach latch is how a smack that
## took the hand ends it.
func tick_lean_action() -> void:
	if not at_actions_allowed():
		end_lean_action()
		return
	var side := lean_side
	if not lean_action_active:
		if absf(side) <= MOTION.LEAN_RELEASE:
			lean_action_spent = false
		if absf(side) >= MOTION.LEAN_FIRE and not lean_action_spent:
			start_lean_action(side)
		return
	if lean_action_kind == "reach" and not bool(_hands_part().reach_active()):
		# The hands dropped the shoulder hold (a smack took that hand): the glance goes with it.
		lean_action_spent = true
		end_lean_action()
		return
	if absf(side) <= MOTION.LEAN_RELEASE or signf(side) != signf(lean_action_side):
		end_lean_action()
		if absf(side) >= MOTION.LEAN_FIRE:
			start_lean_action(side)
		return


func start_lean_action(side: float) -> void:
	lean_action_active = true
	lean_action_spent = false
	lean_action_side = side
	lean_action_kind = MOTION.lean_action_kind(lean_profile())
	if lean_action_kind == "reach":
		note_forced_glance("L" if side < 0.0 else "R")
		if view != null:
			view.hold_glance()


func end_lean_action() -> void:
	if lean_action_kind == "reach":
		note_forced_glance("")
		if view != null:
			view.clear_glance()
	lean_action_active = false
	lean_action_side = 0.0
	lean_action_kind = ""


## Drop the lean for a fresh act or a restored look.
func reset_lean_state() -> void:
	end_lean_action()
	var session := _session()
	if session != null:
		session.kiss_set_amount(0.0)
	if _pose_view != null:
		_pose_view.kiss_amount = 0.0
	lean_drop_m = 0.0
	lean_distance_m = 0.0
	lean_action_spent = false
	lean_forward = 0.0
	lean_side = 0.0
	lean_view_forward = 0.0
	lean_view_side = 0.0
	lean_sway = 0.0
	side_return_armed = false
	hold_rock_clock = 0.0


## Dispatch the live view. Both families shape the game camera the rig carries; debug free look
## turns the stock player camera in place and leaves the shot off.
func apply_motion() -> void:
	if free_look_active():
		_apply_free_look()
		return
	if view != null:
		view.tick()


## True when the act view owns the player camera this frame: the Act has entered the shot, it is
## not AnonPony/VR, and the camera exists.
func motion_ready() -> bool:
	if not camera_owned or not free_camera_active:
		return false
	if headset:
		return false
	if not is_instance_valid(camera):
		camera = main_camera()
	return is_instance_valid(camera)


## Debug: the player camera replaces the act shot so the pose can be inspected. The mouse drives
## this look instead of thrust because the act holds `controls_locked`.
func free_look_active() -> bool:
	return camera_owned and C.free_look


## Accumulated free-look rotation as (pitch, yaw), radians, from the act's starting view.
func free_look_rotation() -> Vector3:
	return Vector3(free_look_pitch, free_look_yaw, 0.0)


## Apply the debug free-look mouse motion. The Act's input marks the event handled.
func look_input(relative: Vector2) -> void:
	var sensitivity := mouse_sensitivity()
	free_look_yaw = wrapf(free_look_yaw - relative.x * sensitivity, -PI, PI)
	var invert := -1.0 if invert_y() else 1.0
	free_look_pitch = clampf(free_look_pitch - relative.y * sensitivity * invert, -1.5, 1.5)


## Reset the free-look rotation whenever the debug view is switched on or off, and log the edges.
func tick_free_look() -> void:
	var active := free_look_active()
	if active == free_look_was:
		return
	free_look_was = active
	free_look_yaw = 0.0
	free_look_pitch = 0.0
	_free_look_saved = false


## Turn the player camera from the act's starting view. The base is captured on the first live
## frame, after the act has placed the rig.
func _apply_free_look() -> void:
	if not is_instance_valid(camera):
		camera = main_camera()
	if not is_instance_valid(camera):
		return
	if not _free_look_saved:
		_free_look_base = camera.global_basis
		_free_look_saved = true
	var rotation := free_look_rotation()
	var basis := _free_look_base
	basis = basis.rotated(basis.y.normalized(), rotation.y)
	basis = basis.rotated(basis.x.normalized(), rotation.x)
	camera.global_transform = Transform3D(basis, camera.global_position)


## The current body preset; the settings facade owns the game read, and a missing node is `canon`.
func _size_name_now() -> String:
	return C.pony_size


## The preset's camera scale. Static because the reactions part reads the same table for the
## jiggle, and neither part keeps a second copy of it.
static func size_scale_for(preset: String, anon_height: float) -> float:
	match preset:
		"mounting":
			return 0.80
		"hoers":
			return 1.10
		"canon":
			return 0.66
	# "Same height as Anon" sizes the pony from Anon's chosen height too.
	return clampf(anon_height, 0.6, 1.4) if preset == "same height" else 1.0


## Anon's chosen height over the 6 ft rig every offset was tuned on (1.0 at default).
func _anon_height_scale_now() -> float:
	return clampf(C.anon_height_scale, 0.6, 1.4)


## Absolute hand scale for the current body preset, from the per-size caress setting.
func _palm_scale_factor_now() -> float:
	return _palm_scale_for(C.pony_size)


func _eye_line_now() -> float:
	if _player == null or not _player.live():
		return 1.6
	var eye := _player.eye_height()
	if not is_nan(eye):
		return eye
	var stand := _player.stand_eye()
	return stand if not is_nan(stand) else 1.6


## Her live eye line in Anon's root frame, from the rest head bone: the OpenPony rest sits at eye
## height, a bow must not move the camera, and the root may stand on a raised floor.
func pony_eye_height() -> float:
	if _mare == null:
		return NAN
	var line := _mare.rest_eye_height()
	if not is_finite(line):
		return NAN
	var floor_y := _player.rig_transform().origin.y if _player != null and _player.live() else 0.0
	return line - floor_y


## How far her entrance sits from the mare's every standing offset was tuned on, in world metres at
## that body's scale: `(higher +, further back +)`. Zero for the shared mare body.
static func entrance_offset_for(handle: Body) -> Vector2:
	if handle == null or BODY_RIG.is_ordinary(handle.rig_id()):
		return Vector2.ZERO
	var rear := BODY_RIG.rear_of(handle.rig_id())
	var scale := maxf(handle.form().body_scale, 0.1)
	return Vector2(rear.y - BODY_RIG.MARE_REAR_Y, rear.z - BODY_RIG.MARE_REAR_Z) * scale


func mouse_sensitivity() -> float:
	if _player == null:
		return 0.0022
	var value := _player.look_sensitivity()
	return value if not is_nan(value) else 0.0022


func invert_y() -> bool:
	return _player.invert_y() if _player != null else false


## The player's eye camera, or null.
func main_camera() -> Camera3D:
	return _player.camera() if _player != null else null


## The one act view, for the kiss release and the anatomy gaze.
func view_controller() -> CameraView:
	return view
