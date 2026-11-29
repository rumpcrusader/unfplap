extends RefCounted
## The act's standing placement: the one solve of Anon's spot in front of her, his yaw, aim and eye
## line written on the rig, the footstool raised under him and the camera's facing lock. `place()`
## runs once from Start; `release()` gives the eye line and the aim back in the teardown. A bed act
## writes nothing, and an AnonPony or a headset rig has her placed in front of it instead.

const T := preload("res://mods/unfplap/act/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const BODY_PROFILE := preload("res://mods/unfplap/shared/body_profile.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Her neck line in the authored stance, for a start whose live pose cannot report one yet.
const STANDING_NECK_HEIGHT_M := 1.0
## The shortest horizontal reach the aim can divide by; a neck closer than this reads as directly
## above him.
const AIM_MIN_FLAT_M := 0.001
## A floor more than this below his feet is another storey, not the ground under the stool rule.
const FLOOR_TOLERANCE_M := 1.0


## One solve's player-only result. It carries no camera transform: the game camera follows the rig
## and the view owns its own offsets.
class Plan extends RefCounted:
	var gap := 0.0
	var eye := 0.0
	var yaw := 0.0
	var aim_pitch := 0.0
	var target := Vector3.ZERO
	var neck := Vector3.INF
	var root_transform := Transform3D.IDENTITY
	var valid := false


var _ctx: T.Context = null
## The rig this part wrote and the eye state to give back. Unset until a placement lands.
var _captured := false
var _owns_eye := false
var _body: Node3D = null
var _saved_pitch := 0.0
var _saved_stand_eye := 0.0
var _saved_eye_height := 0.0


func bind(ctx: T.Context) -> void:
	_ctx = ctx


## The start's one placement: the solved spot, his stance, the stool and the facing lock. False
## leaves every value alone, which is the answer for a bed act, for a rig she is placed in front
## of, and for a spot that did not solve finite.
func place() -> bool:
	if _ctx == null or _family() != "standing" or not WORLD.ready():
		return false
	if bool(_ctx.metrics.player_pony) or WORLD.headset_view():
		return _place_pony_front()
	var body := WORLD.player_rig()
	if not is_instance_valid(body) or not is_instance_valid(_ctx.mare):
		return false
	var plan := _solve(body)
	if not plan.valid:
		return false
	_apply(body, plan)
	return true


## Give back what the placement took. A standing act leaves him facing where it ended, so the yaw
## stays; a bed act never wrote this token and restores its own scene instead. The part keeps no
## context after this, so the act's teardown leaves nothing of the pair behind.
func release() -> void:
	if _captured:
		_captured = false
		if is_instance_valid(_body):
			var anon := WORLD.anon()
			if _owns_eye:
				anon.set_stand_eye(_saved_stand_eye)
				anon.set_eye_height(_saved_eye_height)
				anon.set_eye_y(_saved_stand_eye)
			anon.set_pitch(_saved_pitch)
			LOG.debug("frame restores Anon eye=%.3f pitch=%.4f", [_saved_stand_eye, _saved_pitch])
	_owns_eye = false
	_body = null
	_ctx = null


## Her flat forward, with the rig's own facing as the fallback, exactly as the placement reads it.
static func forward_for(pony: Node3D, player: Node3D) -> Vector3:
	var forward := -pony.global_basis.z if is_instance_valid(pony) else Vector3.FORWARD
	forward.y = 0.0
	if forward.length_squared() < 0.0001 and is_instance_valid(player):
		forward = -player.global_basis.z
		forward.y = 0.0
	return forward.normalized()


## The spot he stands on: her gap behind her centreline, on his own floor height.
static func base_target(pony_at: Vector3, forward: Vector3, gap: float, floor_y: float) -> Vector3:
	var target := pony_at - forward * gap
	target.y = floor_y
	return target


## The yaw whose forward axis is `forward`.
static func yaw_for(forward: Vector3) -> float:
	return atan2(-forward.x, -forward.z)


## The base aim from her authored neck line, never her idle neck.
static func aim_pitch_for(neck: Vector3, target: Vector3, eye: float) -> float:
	if not neck.is_finite():
		return 0.0
	var flat := Vector2(neck.x - target.x, neck.z - target.z).length()
	if flat < AIM_MIN_FLAT_M:
		return 0.0
	return clampf(atan2(neck.y - (target.y + eye), flat), -1.0, 1.0)


## One solve: the scene reads, the gap, the eye line and the aim. It touches nothing.
func _solve(body: Node3D) -> Plan:
	var plan := Plan.new()
	var forward := forward_for(_ctx.mare, body)
	if not forward.is_finite() or forward.length_squared() < 0.0001:
		return plan
	var her_at := _ctx.mare.global_position
	plan.gap = _gap()
	plan.eye = _stance_eye(body)
	plan.yaw = yaw_for(forward)
	plan.target = base_target(her_at, forward, plan.gap, body.global_position.y)
	plan.neck = _neck_point(her_at, body)
	var at_eye := plan.eye if plan.eye > 0.0 else _base_eye()
	plan.aim_pitch = aim_pitch_for(plan.neck, plan.target, at_eye)
	plan.root_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), plan.target)
	plan.valid = is_finite(plan.gap) and is_finite(plan.eye) and is_finite(plan.aim_pitch) \
		and plan.target.is_finite() and plan.root_transform.is_finite()
	return plan


## The start placement: his stance, then the floor and the footstool, then the spot itself, the
## look the camera reads and the facing lock.
func _apply(body: Node3D, plan: Plan) -> void:
	_capture(body)
	body.rotation.y = plan.yaw
	var anon := WORLD.anon()
	anon.set_pitch(plan.aim_pitch)
	if plan.eye > 0.0 and anon.seat() == null:
		anon.set_stand_eye(plan.eye)
		anon.set_eye_height(plan.eye)
		anon.set_eye_y(plan.eye)
	var target := plan.target
	var floor_y := _floor_y(body, Vector3(target.x, body.global_position.y + 0.4, target.z))
	if not is_finite(floor_y) or absf(floor_y - body.global_position.y) > FLOOR_TOLERANCE_M:
		floor_y = body.global_position.y
	target.y = body.global_position.y
	if _stool_active():
		target = _ctx.stool.place(target, plan.yaw, floor_y)
	body.global_position = target
	if body.get("velocity") != null:
		WORLD.set_velocity(body, Vector3.ZERO)
	body.reset_physics_interpolation()
	_reset_pelvis()
	_write_look(plan)
	plan.root_transform.origin = target
	var view := _ctx.camera.view_controller()
	if view != null:
		view.begin_facing(plan.root_transform)
	# The rig has moved and his look is written: let the view re-read its standing base here,
	# because the camera's entry ran before this spot existed.
	if _ctx.camera != null:
		_ctx.camera.rebase_view()
	LOG.debug("frame places Anon at=(%.4f, %.4f, %.4f) yaw=%.4f pitch=%.4f gap=%.3f eye=%.3f pony=(%.4f, %.4f, %.4f) neck=(%.4f, %.4f, %.4f)", [
		target.x, target.y, target.z, plan.yaw, plan.aim_pitch, plan.gap, plan.eye,
		_ctx.mare.global_position.x, _ctx.mare.global_position.y, _ctx.mare.global_position.z,
		plan.neck.x, plan.neck.y, plan.neck.z])


## An AnonPony rig or a headset has no desktop stance to write: she goes in front of it along its
## own view, and the rig keeps the camera it already had.
func _place_pony_front() -> bool:
	var pony := _ctx.mare
	var player := WORLD.player_rig()
	if not is_instance_valid(pony) or not is_instance_valid(player):
		return false
	var forward := Vector3.FORWARD
	var view := WORLD.camera()
	if is_instance_valid(view):
		forward = -view.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = -player.global_basis.z
		forward.y = 0.0
	forward = forward.normalized()
	if not forward.is_finite() or forward.length_squared() < 0.5:
		return false
	var at := player.global_position + forward * _gap()
	at.y = player.global_position.y
	if not at.is_finite():
		return false
	pony.reset_motion(Transform3D(Basis.looking_at(forward, Vector3.UP), at))
	pony.reset_physics_interpolation()
	return true


## Her standing gaps, from the pose the act is running; a start before its first pose falls back to
## the shipped row.
func _gaps() -> Dictionary:
	var view := _ctx.pose.view() if _ctx.pose != null else null
	if view != null:
		var live: Variant = view.pose_config.get("gaps", {})
		if live is Dictionary and not (live as Dictionary).is_empty():
			return live as Dictionary
	var row: Dictionary = C.char(_ctx.mare_id).poses.get(CATALOG.STANDING, {})
	var shipped: Variant = row.get("gaps", {})
	if shipped is Dictionary:
		return shipped
	return {}


## Her centre to Anon: the tuned gap, his height scale, the presented form's entrance offset and
## the configured placement offset. The standing gap is a placement view, not the contact
## distance.
func _gap() -> float:
	var gaps := _gaps()
	var size := _ctx.camera.size_name
	if not gaps.has(size):
		size = "same height"
	var entrance := Vector2.ZERO
	if _ctx.handover != null:
		entrance = _ctx.camera.entrance_offset_for(_ctx.handover.form())
	return float(gaps.get(size, 0.0)) * _ctx.camera.same_height_scale + entrance.y \
		+ C.gap_offset_m


## The standing eye line from his own base and the presented form, never from a previous override.
## Zero is the part's "leave his eye alone", which is what a seated rig and a pony rig ask for.
func _stance_eye(body: Node3D) -> float:
	if body.get("_stand_eye") == null or WORLD.anon().seat() != null:
		return 0.0
	var entrance := Vector2.ZERO
	if _ctx.handover != null:
		entrance = _ctx.camera.entrance_offset_for(_ctx.handover.form())
	return BODY_PROFILE.standing_eye(_base_eye(), _ctx.camera.size_scale,
		_ctx.camera.pony_eye_height(), entrance)


## His eye line before the act wrote one; the rig's own report wins over the private field.
func _base_eye() -> float:
	var reported := WORLD.anon().eye_height()
	if not is_nan(reported):
		return reported
	var body := WORLD.player_rig()
	if is_instance_valid(body) and body.get("_stand_eye") != null:
		return float(body.get("_stand_eye"))
	return 1.6


## Her authored neck midpoint when the live pose can report it; her live eye line, else the
## authored stance height, when it cannot.
func _neck_point(her_at: Vector3, body: Node3D) -> Vector3:
	var point := Vector3.INF
	if _ctx.pose != null:
		point = _ctx.pose.stance_neck_point()
	if point.is_finite():
		return point
	var her_eye := _ctx.camera.pony_eye_height()
	if is_finite(her_eye):
		return Vector3(her_at.x, body.global_position.y + her_eye, her_at.z)
	var scale := clampf(WORLD.pony(_ctx.mare).body_scale(), 0.5, 2.5)
	return Vector3(her_at.x, her_at.y + STANDING_NECK_HEIGHT_M * scale, her_at.z)


## The floor under the standing spot, with the player excluded so his own capsule cannot answer.
func _floor_y(body: Node3D, at: Vector3) -> float:
	if not _stool_active():
		return NAN
	return _ctx.stool.floor_y_at(at, body)


func _stool_active() -> bool:
	return _ctx.stool != null and _ctx.stool.active


## The player state the act found, once. A second placement keeps the first token.
func _capture(body: Node3D) -> void:
	if _captured or not is_instance_valid(body):
		return
	_captured = true
	_body = body
	var pitch: Variant = body.get("_pitch")
	if pitch != null:
		_saved_pitch = float(pitch)
	var stand: Variant = body.get("_stand_eye")
	var height: Variant = body.get("_eye_height")
	if stand != null:
		_saved_stand_eye = float(stand)
		_saved_eye_height = float(height) if height != null else _saved_stand_eye
		_owns_eye = true


## The look the camera part reads back as his aim.
func _write_look(plan: Plan) -> void:
	if _ctx == null:
		return
	_ctx.host.write_look(plan.yaw, plan.aim_pitch)
	_ctx.host.mark_camera_basis_ready()
	if plan.eye > 0.0 and _ctx.camera != null:
		_ctx.camera.note_player_eye_height(plan.eye)


## The old body's Hips handshake must not survive the teleport; the player's anatomy owns it.
func _reset_pelvis() -> void:
	var anon := _ctx.anon_anatomy
	if not is_instance_valid(anon):
		return
	var handle := anon.handle()
	if handle != null:
		handle.reset_pelvis()


## The pose family the request names; the placement belongs to the standing one alone.
func _family() -> String:
	if _ctx == null:
		return ""
	return str(POSE_SPECS.spec(_ctx.request.pose).get("family", ""))
