extends RefCounted
## The act's camera part: the lean and its smoothing, the thrust camera, the debug free look and
## the size/torso values the view and the hands read.
##
## Every entry here is a call the Act makes; nothing declares an engine callback. The Act owns the
## write order too, so `present` lands last and a stock aim cannot take the framing back.

const T := preload("res://mods/unfplap/act/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const Hands := preload("res://mods/unfplap/act/hands/hands.gd")
const Kiss := preload("res://mods/unfplap/act/kiss.gd")
const CameraView := preload("res://mods/unfplap/act/camera/view.gd")
const CameraConfig := preload("res://mods/unfplap/act/camera/config.gd")
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const MOTION := preload("res://mods/unfplap/shared/act_motion.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const BODY_PROFILE := preload("res://mods/unfplap/shared/body_profile.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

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
## The act's fixed climax span. Progress owns it; this is the span the camera wave was tuned for
## until the Act passes its own.
const CLIMAX_SECONDS := 5.0

## The typed act view. Presentation modules read it; the Act refreshes it once per phase through
## `refresh_view()`.
var _ctx_ref: WeakRef = null


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null
## The controllers the camera drives and asks, wired once with the view.
var hands: Hands = null
## The one act view. It owns the view node and every live offset; this facade owns the lean.
var view: CameraView = null
## The standing act's Anon body controller, which the view drives by phase.
var standing_anon: Variant = null

## The phase the shot is in and the climax span it was given. The Act names the phase and passes
## Progress's span; the part keeps no phase enum of the act's.
var shot := Shot.ACTIVE
var _climax_seconds := 0.0
var _climax_elapsed := 0.0
## True when `enter` decided the standing VR act must start; the Act starts it on the anatomy.
var _vr_start := false

## Act-session ownership. Each flag marks external state this act took and must give back.
var camera_owned := false
var camera: Camera3D = null
var free_camera_active := false
var camera_basis_ready := false
## The look point the last render wrote, so `aim_eyes()` reads this frame's aim without the pose.
var _look_point := Vector3.ZERO

## The lean. `lean_forward`/`lean_side` are the input target; `lean_view_*` the smoothed view and
## `lean_sway` the idle-breathing offset the shot adds on top (never folded into the view).
var lean_forward := 0.0
var lean_side := 0.0
var lean_view_forward := 0.0
var lean_view_side := 0.0
var lean_sway := 0.0
## One-shot per act: the lean input was blocked, and why.
var lean_block_logged := false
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
## True once the act captured the player look for the act's own write-back.
var look_captured := false
## The glance side the act last asked the game for; empty for none.
var forced_glance := ""
## The kiss lean's live drop and travel, eased with the kiss amount.
## The values the view, the hands and the pose read, refreshed with the frame the shot is drawn
## in. The part computes them once per frame and every reader takes the same snapshot.
var size_name := ""
var size_scale := 1.0
var lean_size_scale := 1.0
var standing_lean_scale := 1.0
var anon_height_scale := 1.0
var same_height_scale := 1.0
var palm_scale_factor := 1.0
var shot_lean := 0.0
var head_clearance := 0.0
## The standing torso hinge's forward shift and drop, refreshed with the shot.
var torso_forward := 0.0
var torso_drop := 0.0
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


## The Act builds one camera with the act's context and the hands it shares. The view is the
## camera's own: it owns the view node and every live offset, and the Act never builds one.
func _init(ctx: T.Context = null, hands_ctl: Hands = null,
		view_ctl: CameraView = null) -> void:
	_ctx_ref = weakref(ctx)
	hands = hands_ctl
	view = view_ctl if view_ctl != null else CameraView.new(ctx)


## Hand the part its collaborators after construction. The Act builds the hands before the camera;
## an omitted view is the camera's own.
func wire(ctx: T.Context, hands_ctl: Hands, view_ctl: CameraView = null) -> void:
	_ctx_ref = weakref(ctx)
	hands = hands_ctl
	if view_ctl != null:
		view = view_ctl


## Enter the act. `pose` is the requested pose id; its family decides the shot. The Act reads
## `vr_start()` after this: the standing VR act is started on the anatomy bridge, not here.
func enter(pose: String) -> void:
	configure(CameraConfig.Config.from_dict({"surge": C.surge, "bob": C.bob}))
	_hook_seen = false
	_hook_family = ""
	_hook_lean = ""
	shot = Shot.ACTIVE
	_climax_seconds = 0.0
	_climax_elapsed = 0.0
	_vr_start = false
	var family := family_for(pose)
	if view != null:
		view.reset()
	reset_lean_state()
	# The bed act's own view is mounted before the shot takes the player camera.
	if view != null and family == "bed":
		view.mount()
	if _ctx() == null:
		return
	_vr_start = begin_act(family, bool(_ctx().metrics.player_pony), bool(_ctx().headset_view))


## True when the act must start the standing VR bridge on the anatomy.
func vr_start() -> bool:
	return _vr_start


## The placement moved the rig after the view saved its standing base. Re-read the base and apply
## the act's framing now, so the first live frame is not the first frame the standing offsets land
## (the size preset's camera lift or drop would otherwise pop at the end of the entrance).
func rebase_view() -> void:
	if view == null or not camera_owned or _ctx() == null:
		return
	view.prepare()
	view.tick()


## The requested pose id's family (`bed` or `standing`). The shot does not read the rest of the row.
static func family_for(pose: String) -> String:
	return str(PoseSpecs.spec(pose).get("family", ""))


## Enter the climax shot. `seconds` is Progress's phase length; the wave runs the whole span.
func climax(seconds: float = CLIMAX_SECONDS) -> void:
	shot = Shot.CLIMAX
	_climax_seconds = maxf(seconds, 0.001)
	_climax_elapsed = 0.0


## Enter the held post-act shot: the back-off eases, and the lean and the caress stay live.
func afterglow() -> void:
	shot = Shot.AFTERGLOW
	_climax_elapsed = 0.0


## One fixed step: the free look, the lean and the caress, then her facing, the glance and the
## standing view. The lean publishes whether the hands may act; the hands' own update follows.
func update(dt: float, paused: bool = false) -> void:
	if _ctx() == null or not camera_owned:
		return
	tick_free_look()
	var auto_open := bool(_ctx().host.call_value(_ctx().host.auto_panel_open, false))
	tick_lean(dt, paused, auto_open)
	_refresh()
	# The view and the anatomy read the context, not this part; the live view refreshed them again
	# right before the camera motion, which is where this lands.
	if view == null:
		return
	view.lock_facing()
	view.drive_glance(dt)
	view.clamp_look()
	view.tick_depth(dt)
	if standing_anon != null:
		standing_anon.tick_phase(dt)
	if motion_ready():
		apply_motion()


## One render frame: the values this part owns, the act view's eye write, the look clamp, her look
## at this frame's point and then the shot, in the live order and after the game's own camera
## writers.
func present(dt: float) -> void:
	if _ctx() == null or not camera_owned or view == null:
		return
	_refresh()
	view.write_eye()
	view.clamp_look()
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
	size_name = _size_name_now()
	size_scale = _size_scale_now()
	lean_size_scale = _lean_size_scale_now()
	standing_lean_scale = _standing_lean_scale_now()
	anon_height_scale = _anon_height_scale_now()
	same_height_scale = _same_height_scale_now()
	palm_scale_factor = _palm_scale_factor_now()
	eye_line = _eye_line_now()
	shot_lean = _shot_lean_now()
	head_clearance = _head_clearance_now()
	torso_forward = _torso_forward_now()
	torso_drop = _torso_drop_now()


## The standing placement measured the eye line this frame; the view places the camera at it.
func note_player_eye_height(value: float) -> void:
	eye_line = value


## The look the game wrote back for the act: the view clamps it and the shot reads it.
func note_look(yaw: float, pitch: float) -> void:
	look_yaw = yaw
	look_pitch = pitch
	look_captured = true


## The over-the-shoulder glance the act last asked the game for, or "".
func note_forced_glance(side: String) -> void:
	forced_glance = side


## The pose read model. A missing view reads as no family outside an act.
func _pose_view() -> POSE_VIEW:
	if _ctx() == null:
		return null
	var handle: Variant = _ctx().pose_view
	return handle as POSE_VIEW


## The pose family: `bed` for missionary, `standing` for standing, empty outside an act.
func pose_family() -> String:
	var pose_view := _pose_view()
	return pose_view.family if pose_view != null else ""


## True while the pose's contact is the mouth. The producer stays in the anatomy until A5.
func mouth_contact() -> bool:
	var pose_view := _pose_view()
	return pose_view != null and pose_view.contact_kind == "mouth"


## The presentation lean profile, the value the pure action math maps.
func lean_profile() -> String:
	var pose_view := _pose_view()
	return str(pose_view.presentation.get("lean", "")) if pose_view != null else ""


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
		camera_basis_ready = false


## Aim the pose's look point for this rendered frame, after the pose write but before the shot, so
## the head solve follows this frame's lean.
func write_look_target() -> void:
	if _ctx() == null or not is_instance_valid(WORLD.player_rig()):
		return
	var eye: Camera3D = WORLD.camera()
	if pose_family() == "bed" and view != null and is_instance_valid(view.view()):
		eye = view.view()
	var amount := clampf(_ctx().kiss.amount() if _ctx().kiss != null else 0.0, 0.0, 1.0)
	var point := _look_point
	if is_instance_valid(eye):
		if pose_family() == "bed":
			var gaze := gaze_point()
			# Fade the mouth in with the kiss; the raw point would snap on the first frame.
			var mouth := _missionary_mouth()
			if mouth.is_finite() and gaze.is_finite():
				point = gaze.lerp(mouth, amount)
			else:
				point = gaze
		else:
			point = eye.global_position
	_look_point = point
	if _ctx().host.aim_look.is_valid():
		_ctx().host.aim_look.call(point, shot == Shot.CLIMAX)


## Her missionary gaze target: the act body's eye, or ZERO.
func gaze_point() -> Vector3:
	if _ctx() == null:
		return Vector3.ZERO
	# The pose part owns the act body; the camera reads only its live eye, so it never preloads
	# the pose's types.
	var body: Variant = _ctx().host.missionary_body()
	if body != null and body.live():
		var point: Vector3 = body.eye_point()
		if point.is_finite():
			var aim := point
			aim.y += C.missionary_size().gaze_offset_mm / 1000.0
			if view != null and view.has_method("head_look_point_at"):
				return view.head_look_point_at(aim)
	return Vector3.INF


## His authored mouth on the bed, the kiss's own aim once it blends in.
func _missionary_mouth() -> Vector3:
	var body: Variant = _ctx().host.missionary_body() if _ctx() != null else null
	if body != null and body.live():
		return body.mouth_point()
	return Vector3.INF


## Her pupils follow the same gaze target the head solve uses; the pose's look point wins.
func aim_eyes() -> void:
	var pony := _pony_node()
	if not is_instance_valid(pony) or _ctx() == null:
		return
	var target := gaze_point()
	var value := _look_point
	if value.is_finite() and value.length_squared() > 0.0001:
		target = value
	if not target.is_finite():
		return
	WORLD.pony(pony).aim_eyes(target)


## Take the act's camera tuning.
func configure(camera_block: CameraConfig.Config) -> void:
	camera_surge = camera_block.surge
	camera_bob = camera_block.bob


## Begin the act's view. Returns true when the standing VR act must start: the act starts it on the
## anatomy bridge, because the camera never reaches that system. The mod view belongs to the desktop
## human alone: AnonPony and a headset keep the stock camera and are never leaned.
func begin_act(family: String, player_pony: bool, headset: bool) -> bool:
	camera_owned = true
	camera_basis_ready = false
	free_camera_active = false
	camera = null
	_look_point = Vector3.ZERO
	reset_lean_state()
	reset_shot()
	if standing_anon != null:
		standing_anon.reset_phase()
	if headset and not player_pony and family == "standing":
		return true
	if player_pony or headset:
		return false
	if not WORLD.ready() or not is_instance_valid(WORLD.player_rig()):
		return false
	free_camera_active = true
	camera = main_camera()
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
	camera_owned = false
	end_lean_action()
	if hands != null:
		hands.reset()
	if standing_anon != null:
		standing_anon.remove()
	if view != null:
		view.unmount()
		view.restore()
	camera_basis_ready = false
	camera = null
	free_camera_active = false
	_look_point = Vector3.ZERO
	reset_shot()


## Reset the smoothed shot and the afterglow back-off.
func reset_shot() -> void:
	bob = 0.0
	bob_velocity = 0.0
	lean = 0.0
	lean_velocity = 0.0
	back = 0.0
	back_target = 0.0


## The restore released the back-off; the shot eases the last offset out instead of snapping.
func release_back() -> void:
	back_target = 0.0


## Lean/caress remain live through the afterglow in both poses. Missionary keeps its passive
## afterglow otherwise: no kiss, reach or close window. The Act owns the part only while it holds
## the shot, so ownership itself is the "act is live" answer.
func at_actions_allowed() -> bool:
	return camera_owned


## The lean input: Q/E side, W/S forward/back, with Q/E also firing the pose reaction once the
## smoothed side lean crosses MOTION.LEAN_FIRE. `auto_open` freezes the shot in place.
func tick_lean(delta: float, paused: bool, auto_open: bool) -> void:
	_kiss_ramp(delta)
	if not at_actions_allowed():
		lean_idle(delta)
		return
	if not free_camera_active or bool(_ctx().metrics.player_pony) or bool(_ctx().headset_view) \
			or paused or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if not lean_block_logged and shot != Shot.AFTERGLOW:
			lean_block_logged = true
			LOG.debug("lean blocked: free=%s pony=%s headset=%s paused=%s mouse=%d", [
				str(free_camera_active), str(_ctx().metrics.player_pony), str(_ctx().headset_view),
				str(paused), Input.mouse_mode])
		lean_idle(delta)
		return
	if mouth_contact():
		oral_lean_tick(delta)
		return
	if auto_open:
		# Hold-X auto settings: hold the shot exactly where it is. Do not write `lean_view_*`
		# here: the idle sway leaves it ahead of `lean_forward`, so copying the base value in
		# snapped the camera by about a sway step. Freezing both values leaves nothing to jump.
		side_return_armed = false
		end_lean_action()
		if hands != null:
			hands.set_actionable(true)
		apply_standing_lean_look()
		return
	var side := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		side -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		side += 1.0
	var forward := 0.0
	if Input.is_action_pressed("move_forward"):
		forward -= 1.0
	if Input.is_action_pressed("move_back"):
		forward += 1.0
	var targets := MOTION.lean_targets(side, forward)
	if targets.y != 0.0:
		side_return_armed = false
	elif targets.x < 0.0:
		# Pulling back also recentres the shoulder roll instead of leaving it locked until a
		# lean to the other side.
		side_return_armed = true
	lean_forward = MOTION.lean_step(lean_forward, targets.x, delta)
	lean_side = MOTION.lean_step(lean_side, targets.y, delta, side_return_armed)
	if side_return_armed and is_zero_approx(targets.y) and absf(lean_side) <= 0.001:
		side_return_armed = false
	var alpha := 1.0 - exp(-CAMERA_INERTIA_SMOOTH * delta)
	lean_view_forward = lerpf(lean_view_forward, lean_forward, alpha)
	lean_view_side = lerpf(lean_view_side, lean_side, alpha)
	# Keep idle breathing as an offset: folded into the displayed lean, the smoother multiplied it
	# roughly twelvefold and the shot crept with nobody leaning.
	lean_sway = 0.0
	lean_block_logged = false
	if C.idle_camera_sway:
		hold_rock_clock += delta
		lean_sway = sin(hold_rock_clock * HOLD_SWAY_HZ) * MOTION.HOLD_SWAY_FORWARD
	tick_lean_action()
	if hands != null:
		hands.set_actionable(true)
	apply_standing_lean_look()


## Oral keeps the shot neutral: no reach and no lean, while the caress still ticks, the standing
## look response still runs, and A/D and Z/C keep their own input.
func oral_lean_tick(delta: float) -> void:
	end_lean_action()
	lean_forward = move_toward(lean_forward, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_side = move_toward(lean_side, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_view_forward = lean_forward
	lean_view_side = lean_side
	lean_sway = 0.0
	side_return_armed = false
	lean_block_logged = false
	if hands != null:
		hands.set_actionable(true)
	apply_standing_lean_look()


## The kiss's own lean: the camera eases the amount in with the kiss and out after it, and every
## other system reads the three values it writes.
func _kiss_ramp(delta: float) -> void:
	var kiss: Kiss = _ctx().kiss
	if kiss == null:
		return
	var active := kiss.shown()
	var amount := move_toward(kiss.amount(), 1.0 if active else 0.0,
		delta / maxf(KISS_FADE_IN if active else KISS_FADE_OUT, 0.001))
	kiss.set_amount(amount)
	var drop := MOTION.KISS_LEAN_DROP_M
	var forward := MOTION.KISS_LEAN_M
	if pose_family() == "standing":
		drop = C.lean_drop
		forward = C.lean_forward
	var height := _anon_height_scale_now()
	lean_drop_m = drop * height * amount
	lean_distance_m = forward * height * amount


## No input this frame: drop the hands, release the pose action and return the lean to rest.
func lean_idle(delta: float) -> void:
	if hands != null:
		hands.set_actionable(false)
	end_lean_action()
	lean_forward = move_toward(lean_forward, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_side = move_toward(lean_side, 0.0, delta / MOTION.LEAN_RETURN_SECONDS)
	lean_view_forward = lean_forward
	lean_view_side = lean_side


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


## The shot's forward lean: the displayed lean plus the idle-breathing offset, applied once.
func _shot_lean_now() -> float:
	return clampf(lean_view_forward + lean_sway, -1.0, 1.0)


func _lean_size_scale_now() -> float:
	return MOTION.lean_size_scale_for(_size_scale_now())


## Canon needs a little less travel in the standing pose than the other presets.
func _standing_lean_scale_now() -> float:
	var scale := _lean_size_scale_now()
	if _size_name_now() == "canon":
		scale *= 0.8
	return scale


## The standing torso hinge angle. The head and camera follow the spine arc, and the hip counters it
## so the pelvis stays put.
func anon_torso_angle() -> float:
	if _ctx() == null or pose_family() != "standing":
		return 0.0
	return deg_to_rad(C.torso_angle_deg)


func _torso_forward_now() -> float:
	return ANON_TORSO_LEN_M * sin(anon_torso_angle())


func _torso_drop_now() -> float:
	return ANON_TORSO_LEN_M * (1.0 - cos(anon_torso_angle()))


func jiggle_size_scale() -> float:
	return jiggle_size_scale_for(_size_name_now(), C.anon_height_scale)


## The rump jiggle's size travel: the camera scale, floored and capped so a tiny or huge preset
## still reads as a wobble.
static func jiggle_size_scale_for(preset: String, anon_height: float) -> float:
	return clampf(size_scale_for(preset, anon_height), 0.5, 1.2)


## The pose reaction a full side lean fires. The hand reach and the over-the-shoulder glance are
## the presentation; this owns the latch.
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
	if lean_action_kind == "reach" and hands != null and not hands.reach_active():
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
	lean_action_kind = MOTION.lean_action_kind(lean_profile(), side)
	var shoulder := ""
	if lean_action_kind == "reach":
		shoulder = "L" if side < 0.0 else "R"
		if _ctx() != null:
			note_forced_glance(shoulder)
		if view != null:
			view.hold_glance()
		if hands != null:
			hands.set_reach(Hands.Side.LEFT if shoulder == "L" else Hands.Side.RIGHT)
	LOG.debug("action fire lean=%s side=%.2f kind=%s shoulder=%s", [
		lean_profile(), side, lean_action_kind, shoulder])


func end_lean_action() -> void:
	if lean_action_kind == "reach":
		if hands != null:
			hands.set_reach(Hands.Side.NONE)
		if _ctx() != null:
			note_forced_glance("")
		if view != null:
			view.clear_glance()
	lean_action_active = false
	lean_action_side = 0.0
	lean_action_kind = ""


## Drop the lean and the hands for a fresh act or a restored look.
func reset_lean_state() -> void:
	end_lean_action()
	if hands != null:
		hands.reset()
	if _ctx() != null:
		if _ctx().kiss != null:
			_ctx().kiss.set_amount(0.0)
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


## Middle of the neck chain: midpoint of pony_neck1 and pony_neck2 world origins.
func neck_midpoint() -> Vector3:
	var pony := _pony_node()
	if not is_instance_valid(pony):
		return Vector3.INF
	var skeleton := WORLD.pony(pony).skeleton()
	if skeleton == null:
		return Vector3.INF
	var first := skeleton.find_bone("pony_neck1")
	var second := skeleton.find_bone("pony_neck2")
	if first >= 0 and second >= 0:
		var a := skeleton.global_transform * skeleton.get_bone_global_pose(first).origin
		var b := skeleton.global_transform * skeleton.get_bone_global_pose(second).origin
		return (a + b) * 0.5
	if second >= 0:
		return skeleton.global_transform * skeleton.get_bone_global_pose(second).origin
	return Vector3.INF


## Her missionary face point: the head carried forward from the neck, for the kiss lean.
func missionary_face_point() -> Vector3:
	var pony := _pony_node()
	if not is_instance_valid(pony):
		return Vector3.INF
	var skeleton := WORLD.pony(pony).skeleton()
	if skeleton == null:
		return Vector3.INF
	var head := skeleton.find_bone("pony_head")
	if head < 0:
		return neck_midpoint()
	var at := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	var neck := skeleton.find_bone("pony_neck2")
	if neck < 0:
		return at
	var base := skeleton.global_transform * skeleton.get_bone_global_pose(neck).origin
	var direction := at - base
	if direction.length_squared() < 0.000001:
		return at
	return at + direction.normalized() * 0.12 * WORLD.pony(pony).body_scale()


## The pulled-back shot's target: the vulva when the anatomy is showing, otherwise a point between
## her hind femurs lifted toward her belly.
func missionary_vulva_point() -> Vector3:
	var point := Vector3.ZERO
	if _ctx() != null:
		point = _ctx().anatomy_stage.opening() if _ctx().anatomy_stage != null else Vector3.ZERO
	if point != Vector3.ZERO:
		return point
	var pony := _pony_node()
	if not is_instance_valid(pony):
		return Vector3.INF
	var skeleton := WORLD.pony(pony).skeleton()
	if skeleton == null:
		return Vector3.INF
	var left := skeleton.find_bone("pony_femur_L")
	var right := skeleton.find_bone("pony_femur_R")
	if left < 0 or right < 0:
		return neck_midpoint()
	var a := skeleton.global_transform * skeleton.get_bone_global_pose(left).origin
	var b := skeleton.global_transform * skeleton.get_bone_global_pose(right).origin
	return (a + b) * 0.5 + Vector3.UP * 0.10 * WORLD.pony(pony).body_scale()


## The presented body, or null outside an act.
func _pony_node() -> Node3D:
	return _ctx().mare if _ctx() != null else null


## Dispatch the live view. The bed view is written at render time from his posed head; standing
## applies the player-camera offsets. Debug free look leaves the stock player camera alone.
func apply_motion() -> void:
	if pose_family() == "bed":
		return
	if free_look_active():
		return
	if view != null:
		view.tick()


## True when the act view owns the player camera this frame: the Act has entered the shot, it is
## not AnonPony/VR, and the camera exists.
func motion_ready() -> bool:
	if not camera_owned or not free_camera_active:
		return false
	if bool(_ctx().headset_view):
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
	LOG.debug("free look %s", [("on" if active else "off")])


## The current body preset; the settings facade owns the game read, and a missing node is `canon`.
func _size_name_now() -> String:
	return C.pony_size


func _size_scale_now() -> float:
	return size_scale_for(_size_name_now(), C.anon_height_scale)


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


## "Same height as Anon" now sizes the pony from Anon's chosen height too. Other presets keep
## their authored sizes, so only this preset's camera/gap offsets follow the setting.
func _same_height_scale_now() -> float:
	return _anon_height_scale_now() if _size_name_now() == "same height" else 1.0


## Absolute hand scale for the current body preset, from the per-size caress setting.
func _palm_scale_factor_now() -> float:
	return C.missionary_size().palm_scale


func _eye_line_now() -> float:
	var body := player_body()
	if is_instance_valid(body):
		var eye := WORLD.anon().eye_height()
		if not is_nan(eye):
			return eye
		if body.get("_stand_eye") != null:
			return float(body.get("_stand_eye"))
	return 1.6


## Her live eye line in Anon's root frame, from the rest head bone: the OpenPony rest sits at eye
## height, a bow must not move the camera, and the root may stand on a raised floor.
func pony_eye_height() -> float:
	var pony := _pony_node()
	if not is_instance_valid(pony):
		return NAN
	var skeleton := WORLD.pony(pony).skeleton()
	if skeleton == null:
		return NAN
	var head := skeleton.find_bone("pony_head")
	if head < 0:
		return NAN
	var eye: Vector3 = skeleton.global_transform * skeleton.get_bone_global_rest(head).origin
	var body := player_body()
	var floor_y := body.global_position.y if is_instance_valid(body) else 0.0
	return eye.y - floor_y


## The player-head clearance for the bed view: the pad over her skull and muzzle radii at the
## current size preset.
func _head_clearance_now() -> float:
	return C.missionary_size().head_clearance_mm / 1000.0


## How far the presented form's entrance sits from the mare's every standing offset was tuned on,
## in world metres at that body's scale: `(higher +, further back +)`. Zero for an ordinary rig.
static func entrance_offset_for(form: BODY_FORM.BodyForm) -> Vector2:
	if form == null:
		return Vector2.ZERO
	return BODY_PROFILE.entrance_offset_for(form.rig, form.body_scale)


func mouse_sensitivity() -> float:
	var body := player_body()
	var value: Variant = body.get("mouse_sensitivity") if is_instance_valid(body) else null
	return float(value) if value != null else 0.0022


func invert_y() -> bool:
	var body := player_body()
	var value: Variant = body.get("invert_y") if is_instance_valid(body) else null
	return bool(value) if value != null else false


## The live player rig, or null outside a scene.
func player_body() -> Node3D:
	if _ctx() == null:
		return null
	return WORLD.player_rig()


## The player's eye camera, or null.
func main_camera() -> Camera3D:
	if _ctx() == null:
		return null
	return WORLD.camera()


func apply_standing_lean_look() -> void:
	if pose_family() == "standing" and view != null:
		view.apply_lean_look()


## The one act view, for the host callbacks and the anatomy gaze.
func view_controller() -> CameraView:
	return view
