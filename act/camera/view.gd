extends RefCounted
## The act's camera view: the pre-act base and its one give-back, the standing offsets, the authored
## bed look path, the lean look, the facing lock, the glance and the look clamp, on the game camera
## the rig carries. The Act's camera part owns the player write; this module owns the view's live
## offsets and the camera's only restore.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const CameraPart := preload("res://mods/unfplap/act/camera/camera.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const PoseTypes := preload("res://mods/unfplap/poses/types.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")

const LOOK_YAW_LIMIT := 0.785398
const CAM_SPEED_SMOOTH_S := 0.06
## The authored bed look path's five ends, in the order the blend weights index them.
const SHOT_IDS := ["start", "back", "front", "left", "right"]
## The face-sit thrust is a small licking motion from the authored shot: the view pitches up and
## nudges forward and up at full inward stroke.
const FACE_LICK_PITCH_DEG := 8.0
const FACE_LICK_FORWARD_M := 0.011
const FACE_LICK_UP_M := 0.007
## The face-sit kiss aims past the anus, two centimetres deeper into her and two higher.
const FACE_KISS_DEPTH_M := 0.02
const FACE_KISS_UP_M := 0.02

## The camera part that owns this view, held weakly: the owner keeps this module alive, so a
## strong link back would make the pair an uncollectable cycle. The other handles are the Act's own
## and outlive the frame: the pose read model, the player's stable rig handle, the pose part's act
## body and her presented body.
var _camera_ref: WeakRef = null
var _pose_view: POSE_VIEW = null
var _player: PlayerBody = null
var _pose: PoseTypes.Pose = null
var _mare: Body = null

var camera: Camera3D
var _pose_cfg: Dictionary = {}
## Re-read the pose config only on a settings-group or pose-id change, so the standing debug pair
## keeps the live values instead of snapping to the target every tick.
var _pose_cfg_group := ""
var _pose_cfg_key := ""

var _applied_bob := 0.0
var _applied_lean := 0.0
var _applied_side := 0.0
## The player camera's local transform before the act's first write; `restore()` is its one
## give-back for both families.
var _base_local := Vector3.ZERO
var _base_saved := false
var _base_rotation := Vector3.ZERO
var _base_rotation_saved := false
var _depth_prev := 0.0
var _depth_speed := 0.0
var _facing_basis := Basis.IDENTITY
var _has_facing := false
## integration: the anatomy oral turn owns the facing while it is active.
var _facing_override := Basis.IDENTITY
var _facing_override_on := false
var _glance_wait := 0.0
var _glance_left := 0.0
var _glance_back := false
var _glance_sign := 1.0
var _glance_sign_set := false
var _glance_head_back := 0.0
## The torso share of the glance, signed and eased with the head-back. The pose overlay owns the
## spine write; this value is the only thing it reads.
var _glance_turn := 0.0
## The look-back face weight, eased with the same fade and read by the body's face.
var _glance_face := 0.0

## The authored bed look path's live blend: the reusable weights and the travel from the start shot
## in bed space, plus whether the live asset supplied a usable path this tick. The asset is read
## live, so a reload, a size variant or a moving bed owns the next tick.
var _shot_weights := PackedFloat32Array()
## The authored blend's absolute point and its travel from the start shot. The face-sit uses the
## absolute point; the other bed poses start on Anon's live eye and add the travel.
var _shot_origin_bed := Vector3.ZERO
var _shot_offset_bed := Vector3.ZERO
var _shot_valid := false


## The Act's camera part builds one view and hands it the same handles it keeps; every entry then
## reads them directly instead of a shared graph.
func _init(owner: CameraPart = null, pose_view: POSE_VIEW = null,
		player: PlayerBody = null, pose: PoseTypes.Pose = null,
		mare: Body = null) -> void:
	bind(owner, pose_view, player, pose, mare)


## Take the owning camera and the handles this view reads. The camera binds again whenever a suite
## re-points a scenario; the live act binds once.
func bind(owner: CameraPart, pose_view: POSE_VIEW, player: PlayerBody,
		pose: PoseTypes.Pose, mare: Body) -> void:
	_camera_ref = weakref(owner)
	_pose_view = pose_view
	_player = player
	_pose = pose
	_mare = mare
	_sync()


## The owning camera part, or null once the Act released it.
func _cam() -> CameraPart:
	return _camera_ref.get_ref() as CameraPart if _camera_ref != null else null


## One physics frame of the live view: the standing offsets and the lean on the game camera, or the
## bed's authored look path, which turns and moves the same camera along the shot the lean and the
## thrust ask for.
func tick() -> void:
	_sync()
	var owner := _cam()
	if owner == null or not is_instance_valid(camera):
		return
	if _pose_family() == "bed":
		_bed_look(owner)
		return
	var lean_scale := owner.standing_lean_scale
	_set_camera_offsets(owner,
		owner.bob - owner.lean_drop_m - owner.torso_drop,
		owner.lean - owner.back + MOTION.lean_distance(
			owner.lean_view_forward, lean_scale)
		+ owner.lean_distance_m + owner.torso_forward
		+ C.camera_forward_m, _lateral_offset(owner, lean_scale))
	# The offsets are final here, so one look write serves the rig and the camera from the eye the
	# player actually has this step. A second pitch computed before the offsets would alternate
	# with this one on the render clamp.
	_apply_lean_look(owner)


## A bed lean drives the authored shot: the blended row's origin places the camera, its basis
## carries the aim. The basis is global because the rig's yaw is his facing rather than the shot's;
## the thrust bob is the additive dip on the shot.
func _bed_look(owner: CameraPart = null) -> void:
	var cam := owner if owner != null else _cam()
	if cam == null or not cam.free_camera_active:
		return
	var at := camera.global_position
	var basis := _shot_basis(at, camera.global_basis, cam)
	if _base_saved:
		var asset: Variant = _pose_view.authored if _pose_view != null else null
		var frame_value: Variant = _pose_view.bed_frame if _pose_view != null else null
		var face := _face_contact()
		var body_scale := _missionary_body_scale()
		if face and _shot_valid and asset != null and frame_value is Transform3D:
			var frame: Transform3D = frame_value
			var placed: Variant = asset.place_origin(frame * _shot_origin_bed, frame,
				body_scale)
			at = placed if placed is Vector3 else _bed_eye(cam)
		else:
			at = _bed_eye(cam)
			if _shot_valid and frame_value is Transform3D:
				var frame: Transform3D = frame_value
				at += frame.basis * (_shot_offset_bed * body_scale)
		if face:
			var thrust := cam.depth_share()
			if thrust > 0.0001:
				var pitch := deg_to_rad(FACE_LICK_PITCH_DEG) * thrust
				basis = Basis(basis.x.normalized(), pitch) * basis
				at += -basis.z.normalized() * (FACE_LICK_FORWARD_M * thrust)
				at += basis.y.normalized() * (FACE_LICK_UP_M * thrust)
			_applied_bob = 0.0
		else:
			var bob := cam.bob
			at += basis.y.normalized() * bob
			_applied_bob = bob
		# A bed kiss turns his eye onto her lips; the authored shot only frames the lean.
		var kiss := clampf(_kiss_amount(cam), 0.0, 1.0)
		if kiss > 0.001:
			var target := _kiss_target(cam)
			if target.is_finite():
				var frame_basis := camera.global_basis
				if _pose_view != null and _pose_view.bed_frame is Transform3D:
					frame_basis = (_pose_view.bed_frame as Transform3D).basis
				var kiss_basis := _aimed_basis(at, target, frame_basis, basis)
				basis = basis.slerp(kiss_basis, kiss)
	camera.global_transform = Transform3D(basis, at)


## The face contact the camera may frame: the live contact kind and, while an edge runs, the target
## contact too. A face-sit easing out to a non-face pose must use the live eye instead of the
## authored face point.
func _face_contact() -> bool:
	if _pose_view == null:
		return false
	# An edge keeps the source contact's camera path until the cut. Adopting the target contact
	# at request made a face-sit edge leave its authored shot before the pose changed.
	var transitioning := int(_pose_view.pose_state) == POSE_VIEW.TRANSITIONING
	var kind := str(_pose_view.from_contact_kind) if transitioning \
		else str(_pose_view.contact_kind)
	if kind != "face":
		return false
	if transitioning:
		return true
	var contact: Variant = _pose_view.contact
	if contact is Dictionary and not (contact as Dictionary).is_empty():
		return str((contact as Dictionary).get("kind", "face")) == "face"
	return true


## The kiss look's target on the bed: the face-sit kisses her vulva; the other bed poses aim at
## her mouth, or her face when the stock mouth cannot answer. INF when the target is unavailable.
func _kiss_target(owner: CameraPart = null) -> Vector3:
	if _face_contact():
		var cam := owner if owner != null else _cam()
		var anus: Vector3 = cam.anatomy_anus if cam != null else Vector3.ZERO
		var axis: Vector3 = cam.anatomy_axis if cam != null else Vector3.ZERO
		if not anus.is_finite() or anus.length_squared() < 0.000001:
			return Vector3.INF
		var into := Vector3.ZERO
		if axis.is_finite() and axis.length_squared() > 0.000001:
			into = -axis.normalized() * FACE_KISS_DEPTH_M
		return anus + into + Vector3.UP * FACE_KISS_UP_M
	if _mare == null:
		return Vector3.INF
	var mouth := _mare.mouth_point()
	if mouth.is_finite():
		return mouth
	return _mare.face_point(MOTION.FACE_FORWARD_SHARE)


## The eye the bed write starts from, chosen by the pose row's `camera.eye`. `act_body` reads the
## live act body's cached eye once the pose settles, so an act-body pose starts on his face; an
## edge keeps the rig base until the target cut. Other rows keep the rig the placement shaped.
func _bed_eye(owner: CameraPart = null) -> Vector3:
	var mode := ""
	if _pose_view != null:
		mode = str(_pose_view.camera.get("eye", ""))
	if mode == "act_body":
		if _pose != null:
			var body := _pose.act_body()
			if body != null and body.live():
				var value: Variant = body.eye_transform()
				if value is Transform3D and (value as Transform3D).origin.is_finite():
					return (value as Transform3D).origin
	if _player == null or not _player.live():
		return camera.global_position
	var cam := owner if owner != null else _cam()
	var eye_line := cam.eye_line if cam != null else 0.0
	return _player.rig_transform() * Vector3(_base_local.x, eye_line, _base_local.z)


## Blend the authored look path for this lean: the bases and the absolute shot point in bed
## space. A missing asset or frame keeps the current aim and reports no path. Shots are read live
## through `active_shots()`, so the live variant and a reload land on the next tick.
func _shot_basis(at: Vector3, fallback: Basis, owner: CameraPart = null) -> Basis:
	_shot_valid = false
	_shot_origin_bed = Vector3.ZERO
	_shot_offset_bed = Vector3.ZERO
	var pose_view: Variant = _pose_view
	var asset: Variant = pose_view.authored if pose_view != null else null
	var frame: Variant = pose_view.bed_frame if pose_view != null else null
	if asset == null or not frame is Transform3D:
		return fallback
	var shots: Variant = asset.active_shots()
	if not shots is Dictionary or (shots as Dictionary).is_empty():
		return fallback
	var rows: Dictionary = shots
	var start: Variant = rows.get("start")
	var start_origin := Vector3.ZERO
	if start is Transform3D:
		start_origin = (start as Transform3D).origin
	if _shot_weights.size() != SHOT_IDS.size():
		_shot_weights.resize(SHOT_IDS.size())
	var cam := owner if owner != null else _cam()
	var forward := clampf(cam.shot_lean if cam != null else 0.0, -1.0, 1.0)
	var side := clampf(cam.lean_view_side if cam != null else 0.0, -1.0, 1.0)
	var tf := absf(forward)
	var ts := absf(side)
	var total := maxf(1.0, tf + ts)
	for i in _shot_weights.size():
		_shot_weights[i] = 0.0
	_shot_weights[0] = maxf(0.0, 1.0 - tf - ts) / total
	if tf > 0.0001:
		_shot_weights[2 if forward > 0.0 else 1] = tf / total
	if ts > 0.0001:
		_shot_weights[4 if side < 0.0 else 3] = ts / total
	var frame_basis: Basis = (frame as Transform3D).basis
	# One-hot shots (no lean, or a pure forward/back/side lean) need one authored basis and point;
	# rows are still read live so a moved authored row lands on the next tick.
	var only_index := -1
	for i in SHOT_IDS.size():
		var weight := _shot_weights[i]
		if weight <= 0.0001:
			continue
		if only_index >= 0:
			only_index = -2
			break
		only_index = i
	if only_index >= 0 and _shot_weights[only_index] >= 0.9999:
		var only_shot: Variant = rows.get(SHOT_IDS[only_index])
		if only_shot is Transform3D:
			var shot_transform := only_shot as Transform3D
			_shot_origin_bed = shot_transform.origin
			_shot_offset_bed = shot_transform.origin - start_origin
			_shot_valid = true
			return (frame_basis * shot_transform.basis).orthonormalized()
	var aim := Vector3.INF
	var aim_ready := false
	var reference := Quaternion.IDENTITY
	var have_reference := false
	var qsum := Quaternion(0.0, 0.0, 0.0, 0.0)
	var origin_sum := Vector3.ZERO
	var offset_sum := Vector3.ZERO
	var weight_sum := 0.0
	for i in SHOT_IDS.size():
		var weight := _shot_weights[i]
		if weight <= 0.0001:
			continue
		var shot: Variant = rows.get(SHOT_IDS[i])
		var basis: Basis
		if shot is Transform3D:
			basis = (frame_basis * (shot as Transform3D).basis).orthonormalized()
			origin_sum += (shot as Transform3D).origin * weight
			offset_sum += ((shot as Transform3D).origin - start_origin) * weight
		else:
			# Only a row with no authored shot needs her face point; the authored path stays off
			# the skeleton.
			if not aim_ready:
				aim_ready = true
				if _mare != null:
					aim = _mare.face_point(MOTION.FACE_FORWARD_SHARE)
			basis = _aimed_basis(at, aim, frame_basis, fallback)
		var q := basis.get_rotation_quaternion()
		if not have_reference:
			reference = q
			have_reference = true
		if q.dot(reference) < 0.0:
			q = Quaternion(-q.x, -q.y, -q.z, -q.w)
		qsum = Quaternion(qsum.x + q.x * weight, qsum.y + q.y * weight,
			qsum.z + q.z * weight, qsum.w + q.w * weight)
		weight_sum += weight
	if weight_sum <= 0.0001 or qsum.length_squared() < 0.000001:
		return fallback
	_shot_origin_bed = origin_sum
	_shot_offset_bed = offset_sum
	_shot_valid = true
	return Basis(qsum.normalized())


## A missing shot's basis: look at her face from the eye, with the bed's head line as the pole when
## the view steepens. A non-finite aim keeps the eye's own basis.
static func _aimed_basis(at: Vector3, aim: Vector3, frame_basis: Basis, fallback: Basis) -> Basis:
	if not aim.is_finite():
		return fallback
	var direction := aim - at
	if not direction.is_finite() or direction.length_squared() < 0.000001:
		return fallback
	var dir := direction.normalized()
	var steep := smoothstep(0.55, 0.95, absf(dir.dot(Vector3.UP)))
	var head := frame_basis.z
	head.y = 0.0
	var pole := Vector3.UP
	if head.length_squared() > 0.0001:
		pole = Vector3.UP.lerp(head.normalized(), steep)
	if pole.length_squared() < 0.0001:
		pole = Vector3.UP
	return Basis.looking_at(dir, pole.normalized())


## The camera's side travel: the lean's own offset crossfading into the kiss's as it blends in.
func _lateral_offset(owner: CameraPart, lean_scale: float) -> float:
	return MOTION.kiss_lateral_offset(owner.lean_view_side, _kiss_side(owner),
		_kiss_amount(owner), lean_scale, _kiss_side_m(owner))


## The kiss's lateral distance at Anon's height.
func _kiss_side_m(owner: CameraPart = null) -> float:
	var cam := owner if owner != null else _cam()
	return C.lean_side * (cam.anon_height_scale if cam != null else 1.0)


## The standing look's pitch: his held look and the lean, as in the pose without a kiss. The kiss
## moves him with its own travel and yaw, but never tilts his view to chase her mouth.
func _standing_pitch(owner: CameraPart, lean_scale: float) -> float:
	return clampf(
		owner.look_pitch - deg_to_rad(MOTION.LEAN_PITCH_DEG) \
			* absf(owner.lean_view_forward) * lean_scale
		+ deg_to_rad(C.camera_pitch_deg),
		-1.5, 1.5)


## The camera's over-the-shoulder yaw at a full kiss lean.
func _kiss_camera_yaw_deg() -> float:
	return C.camera_yaw_deg


## Put the player camera back at the local transform the act found. This is the act's only camera
## give-back: both families use it, and the scene token never writes the camera. A camera the act
## never took keeps its transform.
func restore() -> void:
	_sync()
	_restore_attention()
	if _cam() != null and is_instance_valid(camera):
		if _base_saved and not camera.top_level:
			camera.position = Vector3(_base_local.x, _cam().eye_line,
				_base_local.z)
		elif camera.top_level:
			if absf(_applied_bob) > 0.00001:
				camera.global_position -= Vector3.UP * _applied_bob
			if absf(_applied_lean) > 0.00001:
				camera.global_position += camera.global_basis.z * _applied_lean
			if absf(_applied_side) > 0.00001:
				camera.global_position -= camera.global_basis.x * _applied_side
		else:
			camera.position.y = _cam().eye_line
			camera.position.z += _applied_lean
			camera.position.x -= _applied_side
		if _base_rotation_saved:
			camera.rotation = _base_rotation
	_applied_bob = 0.0
	_applied_lean = 0.0
	_applied_side = 0.0
	_base_saved = false
	_base_rotation_saved = false
	_base_local = Vector3.ZERO
	_base_rotation = Vector3.ZERO
	_depth_prev = 0.0
	_depth_speed = 0.0


## Record the player camera's local transform before the act's first write. `begin_act()` calls it
## as soon as the camera is taken; a standing placement re-reads the position later, but the
## rotation stays the one the act found. A body change re-enters the act with the same camera, so
## the base is saved once and never recaptured from an already-offset camera.
func capture_base() -> void:
	_sync()
	if not is_instance_valid(camera):
		return
	if not _base_saved:
		_base_local = camera.position
		_base_saved = true
	if not _base_rotation_saved:
		_base_rotation = camera.rotation
		_base_rotation_saved = true


## Forget the act-start camera offset at a bed pose cut. The bed eye is rig-relative, so the old
## local x/z would shift the camera off the rig the target pose just placed.
func reset_bed_base() -> void:
	_base_local.x = 0.0
	_base_local.z = 0.0
	_applied_bob = 0.0
	_applied_lean = 0.0
	_applied_side = 0.0


## The standing camera's own base state for a fresh act. The frame writes the base aim. A resume
## re-enters without the camera having left the act, so the first base survives every body change.
func prepare() -> void:
	_sync()
	if _cam() == null or not is_instance_valid(camera):
		return
	if not _base_saved:
		_base_local = camera.position
		_base_saved = true
	# The placement rebases the view more than once; only the first save is the pre-act rotation.
	if not _base_rotation_saved:
		_base_rotation = camera.rotation
		_base_rotation_saved = true
	if _pose_family() == "standing" and _has_facing and not _facing_override_on:
		_facing_basis = Basis(Vector3.UP, _cam().look_yaw)
	apply_lean_look()


## The act's base facing, from the frame's placement.
func begin_facing(transform: Transform3D) -> void:
	_sync()
	_facing_basis = transform.basis
	_has_facing = true
	_facing_override_on = false
	_glance_left = 0.0
	_glance_back = false
	_glance_sign_set = false
	_glance_head_back = 0.0
	_glance_turn = 0.0
	_glance_face = 0.0
	_publish_glance()
	# The standing placement starts before the pose session builds; arm the first wait when the
	# config is available on the first drive tick instead of reading an empty config here.
	_glance_wait = -1.0


## integration: the pose view owns the oral facing while its turn runs. Amount 0 clears it.
func set_facing_override(basis: Basis, amount: float) -> void:
	if amount <= 0.001:
		_facing_override_on = false
		_facing_override = Basis.IDENTITY
		return
	_facing_override_on = true
	_facing_override = basis.orthonormalized()


## Read the pose view's live facing each physics tick. The oral turn writes it every tick; a
## cleared view or amount 0 returns the normal facing lock.
func sync_view_facing() -> void:
	if _pose_view == null:
		set_facing_override(Basis.IDENTITY, 0.0)
		return
	set_facing_override(_pose_view.facing, _pose_view.facing_amount)


## The pose-scope reset at a pose boundary: the authored shot path, the facing lock and the glance
## start clean, while the act's saved camera base and the live config stay. The applied offsets are
## kept so the next standing tick can undo them; the bed write is absolute from the base.
func reset_pose_scope() -> void:
	_has_facing = false
	_facing_override_on = false
	_facing_override = Basis.IDENTITY
	_glance_wait = 0.0
	_glance_left = 0.0
	_glance_back = false
	_glance_sign_set = false
	_glance_head_back = 0.0
	_glance_turn = 0.0
	_glance_face = 0.0
	_publish_glance()
	_shot_weights.clear()
	_shot_origin_bed = Vector3.ZERO
	_shot_offset_bed = Vector3.ZERO
	_shot_valid = false
	_depth_prev = 0.0
	_depth_speed = 0.0


func reset() -> void:
	_restore_attention()
	_applied_bob = 0.0
	_applied_lean = 0.0
	_applied_side = 0.0
	_base_saved = false
	_base_local = Vector3.ZERO
	_base_rotation = Vector3.ZERO
	_base_rotation_saved = false
	_depth_prev = 0.0
	_depth_speed = 0.0
	_has_facing = false
	_facing_override_on = false
	_facing_override = Basis.IDENTITY
	_glance_wait = 0.0
	_glance_left = 0.0
	_glance_back = false
	_glance_sign_set = false
	_glance_head_back = 0.0
	_glance_turn = 0.0
	_glance_face = 0.0
	_publish_glance()
	_shot_weights.clear()
	_shot_origin_bed = Vector3.ZERO
	_shot_offset_bed = Vector3.ZERO
	_shot_valid = false


func speed() -> float:
	return _depth_speed


func reset_facing() -> void:
	_has_facing = false
	_facing_override_on = false
	_facing_override = Basis.IDENTITY
	_glance_left = 0.0
	_glance_back = false
	_glance_turn = 0.0
	_glance_face = 0.0
	_publish_glance()


## One step of the shot's speed read: the meter depth the frame carries, differenced and smoothed.
func tick_depth(delta: float, depth: float) -> void:
	var raw_speed := (depth - _depth_prev) / maxf(delta, 0.0001)
	_depth_prev = depth
	var alpha := 1.0 - exp(-delta / maxf(CAM_SPEED_SMOOTH_S, 0.001))
	_depth_speed = lerpf(_depth_speed, raw_speed, alpha)


## The standing look: yaw and pitch from the live lean and the kiss, written to the rig and the
## camera together. `tick` calls it once after the camera offsets, so both read the same eye; the
## render clamp must never write this pitch again.
func apply_lean_look() -> void:
	_apply_lean_look(_cam())


func _apply_lean_look(owner: CameraPart = null) -> void:
	var cam := owner if owner != null else _cam()
	if _player == null or cam == null:
		return
	if not cam.free_camera_active or _pose_family() != "standing" \
			or cam.player_pony or cam.headset:
		return
	if not WORLD.ready() or not _player.live():
		return
	var lean_scale := cam.standing_lean_scale
	var yaw := cam.look_yaw + deg_to_rad(MOTION.LEAN_SIDE_YAW_DEG) \
		* cam.lean_view_side * lean_scale
	# Turn a little further toward her while kissing, over the shoulder.
	yaw += deg_to_rad(_kiss_camera_yaw_deg()) * _kiss_amount(cam) \
		* _kiss_side(cam)
	var pitch := _standing_pitch(cam, lean_scale)
	# Write only what changed: a steady look keeps the rig and camera untouched.
	if not is_equal_approx(_player.rig_yaw(), yaw):
		_player.set_rig_yaw(yaw)
	var current_pitch := _player.pitch()
	if is_nan(current_pitch) or not is_equal_approx(current_pitch, pitch):
		_player.set_pitch(pitch)
	# A form driver applies its own view limit and pitch to its camera; a plain human camera is
	# the one the act writes.
	if _player.form_driver() == null:
		var view: Camera3D = _player.camera()
		if is_instance_valid(view):
			var roll := (-deg_to_rad(MOTION.LEAN_SIDE_ROLL_DEG) * cam.lean_view_side \
				+ deg_to_rad(MOTION.LEAN_ROLL_DEG) * cam.lean_view_forward) * lean_scale
			var rotation := view.rotation
			if not is_equal_approx(rotation.z, roll):
				rotation.z = roll
			if not is_equal_approx(rotation.x, pitch):
				rotation.x = pitch
			view.rotation = rotation


func lock_facing() -> void:
	sync_view_facing()
	if not _has_facing or _pose_family() != "standing":
		return
	# The facing lock holds only while a pose is live; the Act's exit resets the facing.
	if not _pose_live():
		return
	var body := _mare
	if body == null or not body.live():
		return
	var nav := body.navigator()
	if nav == null:
		return
	# The basis write keeps her placed origin and her live scale, and never resets her motion.
	var wanted := (_facing_override if _facing_override_on else _facing_basis) \
		.scaled(body.basis().get_scale())
	if not body.basis().is_equal_approx(wanted):
		body.set_basis(wanted)
	# stay() clears the route, but conversation facing still writes face_point and can make
	# her take a turn step. Clear both late in the tick so the act owns the body facing, skipping
	# the game's child loop when both are already clear.
	var nav_node := nav.node()
	if nav_node == null:
		return
	var face: Variant = nav_node.get("face_point")
	var dirty := face is Vector3 and (face as Vector3).is_finite()
	if not dirty and nav_node.get("_conversation_target") != null:
		dirty = true
	if dirty:
		nav.clear_facing()


func hold_glance() -> void:
	_glance_wait = 0.0


func clear_glance() -> void:
	_glance_left = 0.0
	_glance_back = false
	if not _pose_cfg.has("glance_min") or not _pose_cfg.has("glance_max"):
		_glance_wait = -1.0
		return
	_glance_wait = randf_range(
		float(_pose_cfg["glance_min"]),
		float(_pose_cfg["glance_max"]))


func _set_camera_offsets(owner: CameraPart, vertical: float, forward: float, side: float = 0.0) -> void:
	if not is_instance_valid(camera):
		return
	var seated := _player != null and _player.seat() != null
	var eye_height := owner.eye_line
	if _base_saved and not camera.top_level and not seated:
		camera.position = Vector3(
			_base_local.x + side,
			eye_height + vertical,
			_base_local.z - forward)
		_applied_bob = vertical
		_applied_lean = forward
		_applied_side = side
		return
	var df := forward - _applied_lean
	var ds := side - _applied_side
	if camera.top_level or seated:
		var dy := vertical - _applied_bob
		if absf(dy) > 0.00001:
			camera.global_position += Vector3.UP * dy
		if absf(df) > 0.00001:
			camera.global_position -= camera.global_basis.z * df
		if absf(ds) > 0.00001:
			camera.global_position += camera.global_basis.x * ds
	else:
		camera.position.y = eye_height + vertical
		if absf(df) > 0.00001:
			camera.position.z -= df
		if absf(ds) > 0.00001:
			camera.position.x += ds
	_applied_bob = vertical
	_applied_lean = forward
	_applied_side = side


## Every few seconds she turns her head back toward Anon. The game's secondary gaze owns the turn;
## standing adds the optional `head_back` throw-back and a small torso turn, both eased so they do
## not snap. The mouth contact and the kiss hold the torso still.
func drive_glance(delta: float) -> void:
	var cam := _cam()
	if not _has_facing or _pose_family() != "standing" or cam == null:
		return
	var body := _mare
	if body == null or not body.live():
		return
	# The base kiss owns the head and gaze while it runs or releases. Clear the shoulder reach's
	# forced over-the-shoulder look so the two head poses do not fight and clip.
	if _kiss_active(cam):
		if _pose_live() and _pose != null:
			var next_back := move_toward(_glance_head_back, 0.0, delta / MOTION.GLANCE_BACK_FADE)
			if not is_equal_approx(next_back, _glance_head_back):
				_glance_head_back = next_back
				_pose.set_head_back(_glance_head_back)
		_ease_glance_turn(delta, 0.0)
		_ease_glance_face(delta, 0.0)
		cam.note_forced_glance("")
		_glance_left = 0.0
		_glance_back = false
		return
	# A full forward W lean (no side lean, no kiss) makes her throw her head fully back and
	# look up at Anon instead of waiting for a random glance.
	var lean_up: bool = cam.lean_forward >= 0.95 \
		and absf(cam.lean_side) <= 0.2 and not _kiss_active(cam)
	var forced := cam.forced_glance
	var glancing := not forced.is_empty() or lean_up or _glance_left > 0.0
	var look_back := not forced.is_empty() or lean_up or (_glance_left > 0.0 and _glance_back)
	# Every glance throws the head back; a side glance takes most of the throw, a look-back all of
	# it. The affectionate face is a glance cue on every glance.
	var throw_target := 0.0
	if glancing:
		throw_target = 1.0 if look_back else 0.75
	if _pose_live() and _pose != null:
		var next_back := move_toward(_glance_head_back, throw_target,
			delta / MOTION.GLANCE_BACK_FADE)
		if not is_equal_approx(next_back, _glance_head_back):
			_glance_head_back = next_back
			_pose.set_head_back(_glance_head_back)
	var turn_locked := _mouth_contact()
	_ease_glance_face(delta, 0.0 if turn_locked or not glancing else 1.0)
	# The forced, lean-up and random glances all read the pose config. The standing placement can
	# begin before the pose session builds, so wait for the config instead of indexing an empty one.
	if _pose_cfg.is_empty():
		_ease_glance_turn(delta, 0.0)
		return
	var secondary: Object = body.physical().secondary()
	if not forced.is_empty():
		_glance_sign_set = true
		_glance_sign = 1.0 if forced == "L" else -1.0
		_glance_back = true
		body.look_toward(secondary, _glance_angles(), 0.4)
		_aim_eyes_at_player()
		_ease_glance_turn(delta, 0.0 if turn_locked else _glance_sign)
		return
	if lean_up:
		if not _glance_sign_set:
			_glance_sign = 1.0
			_glance_sign_set = true
		_glance_back = true
		body.look_toward(secondary, _glance_angles(), 0.3)
		_aim_eyes_at_player()
		_ease_glance_turn(delta, 0.0)
		return
	if not is_instance_valid(secondary) or not secondary.has_method("look_toward"):
		_ease_glance_turn(delta, 0.0)
		return
	if _glance_wait < 0.0:
		_glance_wait = randf_range(float(_pose_cfg["glance_min"]), float(_pose_cfg["glance_max"]))
	if _glance_left > 0.0:
		_glance_left -= delta
		body.look_toward(secondary, _glance_angles(), 0.4)
		_aim_eyes_at_player()
		# The gaze call latches the shoulder sign, so the torso target is read after it. A side
		# glance still carries most of the shoulder turn; a look-back takes the full share.
		var turn := _glance_sign * (1.0 if _glance_back else MOTION.GLANCE_SIDE_TURN)
		if _glance_left <= 0.0:
			_glance_wait = randf_range(float(_pose_cfg["glance_min"]), float(_pose_cfg["glance_max"]))
		_ease_glance_turn(delta, 0.0 if turn_locked else turn)
		return
	_glance_wait -= delta
	if _glance_wait <= 0.0:
		_glance_left = float(_pose_cfg["glance_hold"])
		_glance_back = randf() < float(_pose_cfg["glance_back_chance"])
		_glance_sign_set = false
	body.look_toward(secondary, Vector3.ZERO, 0.4)
	_ease_glance_turn(delta, 0.0)


## The torso share of a glance, eased with the same fade as the head-back. The pose overlay owns
## the spine write; this only publishes the signed value it reads.
func _ease_glance_turn(delta: float, target: float) -> void:
	var next := move_toward(_glance_turn, clampf(target, -1.0, 1.0),
		delta / MOTION.GLANCE_BACK_FADE)
	if is_equal_approx(next, _glance_turn):
		return
	_glance_turn = next
	_publish_glance()


## The look-back face weight, eased with the same fade as the head-back. The face reads it; the
## camera never writes an expression.
func _ease_glance_face(delta: float, target: float) -> void:
	var next := move_toward(_glance_face, clampf(target, 0.0, 1.0),
		delta / MOTION.GLANCE_BACK_FADE)
	if is_equal_approx(next, _glance_face):
		return
	_glance_face = next
	_publish_glance()


func _publish_glance() -> void:
	if _pose_view == null:
		return
	if _pose_view.glance_turn != _glance_turn:
		_pose_view.glance_turn = _glance_turn
	if _pose_view.glance_face != _glance_face:
		_pose_view.glance_face = _glance_face


## True while the pose owns the mouth contact. The oral anchor holds still, so the torso turn is
## suppressed there instead of dragging her head assembly.
func _mouth_contact() -> bool:
	return _pose_view != null and str(_pose_view.contact_kind) == "mouth"


## Pupils/eyes follow Anon during a glance. The native eye modifier exposes `target_world` and
## `target_weight`; runtime physics priority runs after the pony, so this wins for the frame.
func _aim_eyes_at_player() -> void:
	var body := _mare
	if body == null or not body.live():
		return
	var view: Camera3D = _player.camera() if _player != null else null
	var target: Vector3 = view.global_position if is_instance_valid(view) else body.position()
	body.focus_eyes(target)
	# The game's own attention advances after the act's fixed step and drives the same neck. Pin
	# its listener to Anon while the act owns her head; the pose gaze and the game then aim at the
	# same point instead of fighting over the next idle look.
	if is_instance_valid(view):
		body.pin_attention(view)


## Put her pre-act attention target back once. A body with no game attention is untouched.
func _restore_attention() -> void:
	if _mare != null:
		_mare.restore_attention()


## The render-time eye write for the act's live gaze: a bed pose holds Anon, and a glance holds
## him too. The pony's own eye update can replace the modifier's target after the act's fixed step,
## so re-aim once after every game writer for the frame.
func focus_act_eyes() -> void:
	if (_pose_family() == "bed" and _pose_live()) \
			or _glance_head_back > 0.001 or absf(_glance_turn) > 0.001 or _glance_face > 0.001:
		_aim_eyes_at_player()


func _glance_angles() -> Vector3:
	var body := _mare
	if body == null or not body.live():
		return Vector3.ZERO
	var head := body.listen_point()
	var target: Vector3 = head
	if _player != null and _player.live():
		var view: Camera3D = _player.camera()
		if is_instance_valid(view):
			target = view.global_position
	var local: Vector3 = body.basis().inverse() * (target - head)
	var raw := atan2(-local.x, -local.z)
	if not _glance_sign_set:
		# Pick one shoulder for this glance so a small movement behind her cannot flip it.
		_glance_sign = signf(raw) if absf(raw) > 0.3 else (1.0 if randf() < 0.5 else -1.0)
		_glance_sign_set = true
	var yaw: float = _glance_sign * absf(raw)
	var pitch := atan2(local.y, Vector2(local.x, local.z).length())
	if _glance_back:
		var back_pitch := float(_pose_cfg["glance_back_pitch"]) * 1.2
		return Vector3(clampf(pitch + back_pitch, -0.25, 1.44),
			clampf(yaw, -MOTION.GLANCE_BACK_YAW, MOTION.GLANCE_BACK_YAW), 0.0)
	var yaw_limit := float(_pose_cfg["glance_yaw"])
	return Vector3(clampf(pitch, -0.35, 0.55), clampf(yaw, -yaw_limit, yaw_limit), 0.0)


## The look clamp: his yaw inside a 45-degree cone of the act's aim. The standing look owns the
## pitch, so the clamp never rewrites it: a second pitch on the render frame is what made the kiss
## flicker between the view's aim and the cone's edge.
func clamp_look() -> void:
	if _pose_family() == "bed":
		# The authored look path owns the bed camera's orientation; clamping the player camera here
		# would overwrite the path's pitch on the render frame.
		return
	var cam := _cam()
	if not WORLD.ready() or _player == null or not _player.live() or cam == null:
		return
	# AnonPony lying/sitting has her own body-yaw limit; never widen it.
	_player.clamp_view()
	var yaw_delta := angle_difference(cam.look_yaw, _player.rig_yaw())
	if absf(yaw_delta) > LOOK_YAW_LIMIT:
		_player.set_rig_yaw(cam.look_yaw
			+ clampf(yaw_delta, -LOOK_YAW_LIMIT, LOOK_YAW_LIMIT))


func _sync() -> void:
	var cam := _cam()
	camera = cam.camera if cam != null else null
	var view: Variant = _pose_view
	var group := str(view.settings_group) if view != null else ""
	var key := str(view.id) if view != null else ""
	if group != _pose_cfg_group or key != _pose_cfg_key:
		var pose_cfg: Variant = view.from_config if view != null else null
		if not pose_cfg is Dictionary or (pose_cfg as Dictionary).is_empty():
			pose_cfg = view.pose_config if view != null else null
		_pose_cfg = pose_cfg if pose_cfg is Dictionary else {}
		_pose_cfg_group = group
		_pose_cfg_key = key


## The kiss's eased amount: the camera ramps it and this view blends its yaw and travel against it.
func _kiss_amount(owner: CameraPart = null) -> float:
	var cam := owner if owner != null else _cam()
	return cam.kiss_amount() if cam != null else 0.0


func _kiss_side(owner: CameraPart = null) -> float:
	var cam := owner if owner != null else _cam()
	return cam.kiss_side() if cam != null else 0.0


## True while the act's kiss owns her head: the act latch, or the stock kiss still easing out.
func _kiss_active(owner: CameraPart = null) -> bool:
	var cam := owner if owner != null else _cam()
	return cam != null and cam.kiss_active()


## The pose family the view drives: `bed` and `standing` are the two views.
func _pose_family() -> String:
	return _pose_view.family if _pose_view != null else ""


## True while a pose is live; the glance's head write only lands on one.
func _pose_live() -> bool:
	return _pose_view != null and int(_pose_view.pose_state) != POSE_VIEW.IDLE


func _missionary_body_scale() -> float:
	# The real body size, the same number the pose placement and the anatomy use. The body scales
	# with the rig, so the eye, the head clearance and the kiss distance must too; a floor keeps
	# a degenerate rig from dividing by zero.
	var body := _mare
	if body != null and body.live():
		return maxf(body.scale(), 0.1)
	return 1.0


## Her head, for the aim and the act's gaze target.
func _missionary_head_transform() -> Transform3D:
	var body := _mare
	if body == null or not body.live():
		return Transform3D.IDENTITY
	var skeleton := body.skeleton()
	if skeleton == null:
		return Transform3D.IDENTITY
	var head := skeleton.find_bone("pony_head")
	if head < 0:
		return Transform3D.IDENTITY
	return skeleton.global_transform * skeleton.get_bone_global_pose(head)


## Where her gaze goes: a world point. Keep a minimum distance so Anon's face cannot sit inside her
## head and produce near-zero direction flips.
func head_look_point_at(point: Vector3) -> Vector3:
	if not point.is_finite():
		return Vector3.INF
	var head := _missionary_head_transform()
	if not head.origin.is_finite():
		return point
	var offset := point - head.origin
	var minimum := 0.45 * _missionary_body_scale()
	if offset.length() >= minimum:
		return point
	var body := _mare
	var facing := body.basis() if body != null else Basis.IDENTITY
	var direction: Vector3 = offset.normalized() if offset.length_squared() > 0.000001 \
		else -facing.z.normalized()
	return head.origin + direction * minimum
