extends RefCounted
## The act's one player placement: the standing solve of Anon's spot in front of her, or the bed
## solve that shapes his rig to the body the bed pose just placed. Both write the same values on
## the rig — his yaw, the eye line, the aim and the facing lock — and `release()` gives them back.
## A body change or a revised form re-solves the standing path for the new body; the pose service
## freezes a bed act's rig, and the scene snapshot, not this part, returns the spot.

const T := preload("res://mods/unfplap/act/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const MOTION := preload("res://mods/unfplap/act/motion.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/pose/placement")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Her neck line in the authored stance, for a start whose live pose cannot report one yet.
const STANDING_NECK_HEIGHT_M := 1.0
## The shortest horizontal reach the aim can divide by; a neck closer than this reads as directly
## above him.
const AIM_MIN_FLAT_M := 0.001
## A floor more than this below his feet is another storey, not the ground under the stool rule.
const FLOOR_TOLERANCE_M := 1.0
## The stance trim's policy: how far and how fast the act's eye line may follow a downward
## alignment, never a setting. The stance is the only carrier of that drop, because the game's own
## IK lowers the whole body and the camera from the eye line; a bone grade would leave the head
## pinned to the camera and compress the torso instead.
const MAX_DROP_M := 0.10
const RATE_MPS := 0.15
## An ask smaller than this is the bone's: the stance does not chase it.
const DEADBAND_M := 0.004


## One solve's player-only result. It carries no camera transform: the game camera follows the rig
## and the view owns its own offsets.
class Plan extends RefCounted:
	var gap := 0.0
	var eye := 0.0
	var yaw := 0.0
	var aim_pitch := 0.0
	var target := Vector3.ZERO
	var neck := Vector3.INF
	## The direction the forced look was aimed along, for the bed's one live proof row.
	var aim := Vector3.INF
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
## The placed standing eye line and the live drop below it. The trim never rises above zero, so
## the act only ever crouches; the release gives the pre-act line back either way.
var _eye_base := 0.0
var _stance_trim := 0.0
## The last placed root, for the view's facing latch after a body change. A refit replaces it with
## the new form's solved spot; the release clears it.
var _placed_transform := Transform3D.IDENTITY
var _placed_yaw := 0.0
var _placed := false


func bind(ctx: T.Context) -> void:
	_ctx = ctx


## The start's one placement. A standing family solves his spot in front of her; a bed family is
## shaped to the body the pose just placed on the bed. False leaves every value alone, which is the
## answer for a rig she is placed in front of, a headset, and a solve that did not land finite.
func place() -> bool:
	if _ctx == null or _ctx.player == null or not WORLD.ready():
		return false
	var family := _family()
	if family == "bed":
		return _place_bed()
	if family != "standing":
		return false
	if bool(_ctx.metrics.player_pony) or WORLD.headset_view():
		return _place_pony_front()
	var body := _ctx.player.rig()
	if not is_instance_valid(body) or not _ctx.mare.live():
		return false
	var plan := _solve(body, _ctx.mare.form())
	if not plan.valid:
		return false
	_apply(body, plan)
	return true


## Re-solve the placement for the presented body after a body change or a form revision. A live
## standing act takes the new form's gap, eye line, root, yaw and aim; a bed act keeps the rig the
## start shaped and only re-locks the facing the suspension dropped. False before a placement has
## landed, so a handover inside Start waits for the start's own placement, and for a rig she rides
## in front of, which the placement never places.
func refit(form: BODY_FORM.BodyForm = null) -> bool:
	if _ctx == null or _ctx.player == null or not _placed:
		return false
	var view := _ctx.camera.view_controller() if _ctx.camera != null else null
	if _family() != "standing":
		if view != null and _placed_transform.is_finite():
			view.lock_facing()
		if _ctx.camera != null:
			_ctx.camera.rebase_view()
		return true
	if bool(_ctx.metrics.player_pony) or WORLD.headset_view():
		return false
	var body := _ctx.player.rig()
	if not is_instance_valid(body) or _ctx.mare == null or not _ctx.mare.live():
		return false
	var plan := _solve(body, form if form != null else _ctx.mare.form())
	if not plan.valid:
		return false
	_apply(body, plan)
	return true


## Give back what the placement took. A standing act leaves him facing where it ended, so the yaw
## stays; a bed act's spot comes back from the scene snapshot. The part keeps no context after
## this, so the act's teardown leaves nothing of the pair behind.
func release() -> void:
	if _captured:
		_captured = false
		if is_instance_valid(_body) and _ctx != null and _ctx.player != null:
			var anon := _ctx.player.anon()
			if _owns_eye:
				anon.set_stand_eye(_saved_stand_eye)
				anon.set_eye_height(_saved_eye_height)
				anon.set_eye_y(_saved_stand_eye)
			anon.set_pitch(_saved_pitch)
			L.debug("frame restores Anon eye=%.3f pitch=%.4f", [_saved_stand_eye, _saved_pitch])
	_owns_eye = false
	_eye_base = 0.0
	_stance_trim = 0.0
	_placed = false
	_placed_transform = Transform3D.IDENTITY
	_placed_yaw = 0.0
	_body = null
	_ctx = null


## Carry the downward part of the standing alignment on the act's eye line: returns the drop this
## step applied to the stance, which the caller must take off the bone offset instead, so the two
## never lower him twice. Zero when this placement cannot own the eye, inside the deadband, or
## asked to rise; the ask never lifts the act above the placed line.
func trim_stand_eye(wanted_y: float, dt: float) -> float:
	if not _can_own_eye() or wanted_y >= -DEADBAND_M:
		return 0.0
	var target := clampf(_stance_trim + wanted_y, -MAX_DROP_M, 0.0)
	var before := _stance_trim
	_stance_trim = move_toward(_stance_trim, target, RATE_MPS * maxf(dt, 0.0))
	if _stance_trim != before:
		_write_stand_eye(_eye_base + _stance_trim)
	return _stance_trim - before


## Let the stance back up when the alignment no longer asks for a drop; without owning the eye,
## it has nothing to write and only forgets the value.
func relax_stand_eye(dt: float) -> void:
	if is_zero_approx(_stance_trim):
		return
	if not _can_own_eye():
		_stance_trim = 0.0
		return
	var before := _stance_trim
	_stance_trim = move_toward(_stance_trim, 0.0, RATE_MPS * maxf(dt, 0.0))
	if _stance_trim != before:
		_write_stand_eye(_eye_base + _stance_trim)


## Put the placed line back and forget the trim, for a fresh phase or the part's removal.
func reset_stand_eye() -> void:
	if not is_zero_approx(_stance_trim) and _can_own_eye():
		_write_stand_eye(_eye_base)
	_stance_trim = 0.0


## True while this placement captured the rig and owns its eye line, so it can move the stance.
func _can_own_eye() -> bool:
	return _captured and _owns_eye and _eye_base > 0.0 and is_instance_valid(_body)


## The one stance write: the three rig fields the game reads the eye line from, together. The
## release gives its own saved triple back, because a rig's eye height may differ from its stand
## line.
func _write_stand_eye(eye: float) -> void:
	if _ctx == null or _ctx.player == null:
		return
	var anon := _ctx.player.anon()
	anon.set_stand_eye(eye)
	anon.set_eye_height(eye)
	anon.set_eye_y(eye)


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


## One solve: the scene reads, the gap, the eye line and the aim. `form` is the presented body's
## descriptor the caller is solving for; it touches nothing.
func _solve(body: Node3D, form: BODY_FORM.BodyForm = null) -> Plan:
	var plan := Plan.new()
	var forward := forward_for(_ctx.mare.node(), body)
	if not forward.is_finite() or forward.length_squared() < 0.0001:
		return plan
	var her_at := _ctx.mare.position()
	plan.gap = _gap(form)
	plan.eye = _stance_eye(body, form)
	plan.yaw = yaw_for(forward)
	plan.target = base_target(her_at, forward, plan.gap, body.global_position.y)
	plan.neck = _neck_point(her_at, body)
	var at_eye := plan.eye if plan.eye > 0.0 else _base_eye()
	plan.aim_pitch = aim_pitch_for(plan.neck, plan.target, at_eye)
	plan.root_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), plan.target)
	plan.valid = is_finite(plan.gap) and is_finite(plan.eye) and is_finite(plan.aim_pitch) \
		and plan.target.is_finite() and plan.root_transform.is_finite()
	return plan


## The bed's one solve: pose his body on the bed frame once, read the eye it landed at, and shape
## the rig to it. The rig's floor keeps his feet and capsule where the game put them; the eye line
## is his eye above that floor, and his yaw and forced pitch are the shipped look, because her live
## face point is still the standing one until the entrance has posed her onto the bed. A bed act
## places the rig once; a per-frame write would move his capsule every frame.
func _place_bed() -> bool:
	if bool(_ctx.metrics.player_pony) or WORLD.headset_view():
		return false
	var body := _ctx.player.rig()
	if not is_instance_valid(body) or not _ctx.mare.live() or _ctx.pose == null:
		return false
	# The start runs before the first render frame, so the body the eye comes from has to be placed
	# here: the same render write the frame will make, on the live bed frame.
	_ctx.pose.write_render_frame(_body_scale())
	var act_body: Variant = _ctx.host.missionary_body()
	if act_body == null or not bool(act_body.live()):
		return false
	var eye_value: Variant = act_body.eye_transform()
	if not (eye_value is Transform3D) or not (eye_value as Transform3D).origin.is_finite():
		return false
	var eye := (eye_value as Transform3D).origin
	var plan := Plan.new()
	plan.eye = eye.y - body.global_position.y
	plan.target = Vector3(eye.x, body.global_position.y, eye.z)
	plan.neck = _ctx.mare.face_point(MOTION.FACE_FORWARD_SHARE) if _ctx.mare != null \
		else Vector3.INF
	# His authored facing is the shipped look, not the act body node's basis: on the bed that node
	# carries the bed's axes, and his own facing lives in the posed skeleton.
	var authored := _authored_look()
	var forward := Vector3.FORWARD
	if authored.is_finite():
		forward = Vector3(authored.x, 0.0, authored.z)
		plan.aim = authored
		plan.aim_pitch = asin(clampf(authored.y, -1.0, 1.0))
	else:
		var placed: Variant = act_body.transform()
		if placed is Transform3D:
			forward = -(placed as Transform3D).basis.z
		forward.y = 0.0
		var at_eye := plan.eye if plan.eye > 0.0 else _base_eye()
		plan.aim_pitch = aim_pitch_for(plan.neck, plan.target, at_eye)
		if plan.neck.is_finite():
			plan.aim = (plan.neck - (plan.target + Vector3.UP * plan.eye)).normalized()
	if forward.length_squared() < 0.0001:
		return false
	forward = forward.normalized()
	plan.yaw = yaw_for(forward)
	plan.root_transform = Transform3D(Basis.looking_at(forward, Vector3.UP), plan.target)
	plan.valid = is_finite(plan.eye) and is_finite(plan.aim_pitch) and plan.eye > 0.0 \
		and plan.target.is_finite() and plan.root_transform.is_finite()
	if not plan.valid:
		return false
	_apply(body, plan, true)
	return true


## The authored look's forward in the live bed frame: the shipped start shot's own direction. Her
## live face point is the wrong aim at the start, because the entrance has not posed her onto the bed
## yet. INF when the pose has no authored asset or no bed frame to carry it.
func _authored_look() -> Vector3:
	if _ctx.pose == null:
		return Vector3.INF
	var view: Variant = _ctx.pose.view()
	if view == null or view.authored == null or not (view.bed_frame is Transform3D):
		return Vector3.INF
	var asset: AUTHORED = view.authored as AUTHORED
	if asset == null:
		return Vector3.INF
	var shots: Variant = asset.active_shots()
	if not shots is Dictionary:
		return Vector3.INF
	var shot: Variant = (shots as Dictionary).get("start")
	if not shot is Transform3D:
		return Vector3.INF
	var world: Basis = (view.bed_frame as Transform3D).basis * (shot as Transform3D).basis
	var direction := -world.z.normalized()
	return direction if direction.is_finite() else Vector3.INF


## The start placement: his stance, then the floor and the footstool, then the spot itself, the
## look the camera reads and the facing lock. The bed family takes the same writes on the solved
## plan and leaves the spot to the scene snapshot.
func _apply(body: Node3D, plan: Plan, bed := false) -> void:
	var first := not _captured
	_capture(body)
	body.rotation.y = plan.yaw
	var anon := _ctx.player.anon()
	anon.set_pitch(plan.aim_pitch)
	if plan.eye > 0.0 and anon.seat() == null:
		_write_stand_eye(plan.eye)
		if not bed:
			_eye_base = plan.eye
			_stance_trim = 0.0
	var target := plan.target
	var floor_y := _floor_y(body, Vector3(target.x, body.global_position.y + 0.4, target.z))
	if not is_finite(floor_y) or absf(floor_y - body.global_position.y) > FLOOR_TOLERANCE_M:
		floor_y = body.global_position.y
	target.y = body.global_position.y
	if _stool_active():
		target = _ctx.stool.place(target, plan.yaw, floor_y)
	body.global_position = target
	if body.get("velocity") != null:
		_ctx.player.set_velocity(Vector3.ZERO)
	body.reset_physics_interpolation()
	_reset_pelvis()
	_write_look(plan)
	plan.root_transform.origin = target
	_placed_transform = plan.root_transform
	_placed_yaw = plan.yaw
	_placed = true
	if bed:
		# The game owns the camera's pitch write only through its own look; the frozen rig writes none
		# else applies it, so the act writes the authored pitch on the camera the placement chose.
		var eye_view := _ctx.player.camera()
		if anon.form() == null and is_instance_valid(eye_view):
			eye_view.rotation.x = plan.aim_pitch
		var view_ctl := _ctx.camera.view_controller() if _ctx.camera != null else null
		if view_ctl != null:
			view_ctl.lock_facing()
		if first:
			L.debug("bed rig eye=%s yaw=%.4f pitch=%.4f aim_dot=%.2f" % [
				str(eye_view.global_position if is_instance_valid(eye_view) else plan.target
					+ Vector3.UP * plan.eye),
				plan.yaw, plan.aim_pitch, _aim_dot(plan)])
		return
	var view := _ctx.camera.view_controller()
	if view != null:
		view.begin_facing(plan.root_transform)
	# The rig has moved and his look is written: let the view re-read its standing base here,
	# because the camera's entry ran before this spot existed.
	if _ctx.camera != null:
		_ctx.camera.rebase_view()
	L.debug("frame places Anon at=(%.4f, %.4f, %.4f) yaw=%.4f pitch=%.4f gap=%.3f eye=%.3f pony=(%.4f, %.4f, %.4f) neck=(%.4f, %.4f, %.4f)", [
		target.x, target.y, target.z, plan.yaw, plan.aim_pitch, plan.gap, plan.eye,
		_ctx.mare.position().x, _ctx.mare.position().y, _ctx.mare.position().z,
		plan.neck.x, plan.neck.y, plan.neck.z])


## The rig's forward at the authored yaw and pitch against the direction the look was aimed at: the
## one live proof that the bed's camera looks where the placement aimed it.
func _aim_dot(plan: Plan) -> float:
	if not plan.aim.is_finite() or plan.aim.length_squared() < 0.000001:
		return 0.0
	var look := Basis(Vector3.UP, plan.yaw) * Basis(Vector3.RIGHT, plan.aim_pitch)
	return (-look.z).dot(plan.aim.normalized())


## An AnonPony rig or a headset has no desktop stance to write: she goes in front of it along its
## own view, and the rig keeps the camera it already had.
func _place_pony_front() -> bool:
	if not _ctx.mare.live():
		return false
	var player := _ctx.player.rig()
	if not is_instance_valid(player):
		return false
	var forward := Vector3.FORWARD
	var view := _ctx.player.camera()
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
	_ctx.mare.reset_motion(Transform3D(Basis.looking_at(forward, Vector3.UP), at))
	_ctx.mare.reset_physics_interpolation()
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
## distance. `form` is the descriptor being solved for; null reads the handle's current form.
func _gap(form: BODY_FORM.BodyForm = null) -> float:
	var gaps := _gaps()
	var size := _ctx.camera.size_name
	if not gaps.has(size):
		size = "same height"
	var entrance := Vector2.ZERO
	var presented := form if form != null else (_ctx.mare.form() if _ctx.mare != null else null)
	if presented != null:
		entrance = _ctx.camera.entrance_offset_for(presented)
	return float(gaps.get(size, 0.0)) * _ctx.camera.same_height_scale + entrance.y \
		+ C.gap_offset_m


## The standing eye line from his own base and the presented form, never from a previous override.
## Zero is the part's "leave his eye alone", which is what a seated rig and a pony rig ask for.
func _stance_eye(body: Node3D, form: BODY_FORM.BodyForm = null) -> float:
	if body.get("_stand_eye") == null or _ctx.player.anon().seat() != null:
		return 0.0
	var presented := form if form != null else (_ctx.mare.form() if _ctx.mare != null else null)
	return _base_eye() * _eye_scale(presented)


## Anon's whole standing body scale for the presented body: the pony size's debug value, or the
## royal value for a body that draws its own rig. His eye line and the game's avatar scale follow
## this one number; her eye and her entrance never move it.
func _eye_scale(form: BODY_FORM.BodyForm) -> float:
	if form != null and not form.rig.is_ordinary():
		return C.standing_anon_royal
	match _ctx.camera.size_name:
		"mounting":
			return C.standing_anon_mounting
		"same height":
			return C.standing_anon_same_height
		"hoers":
			return C.standing_anon_hoers
	return C.standing_anon_canon


## His eye line before the act wrote one: the captured pre-act line once the placement owns the
## rig, so a re-solve never reads a trimmed line, then the rig's own report, then its field.
func _base_eye() -> float:
	if _captured and _owns_eye:
		return _saved_stand_eye
	var reported := _ctx.player.eye_height()
	if not is_nan(reported):
		return reported
	var body := _ctx.player.rig()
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
	var scale := clampf(_ctx.mare.scale(), 0.5, 2.5)
	return Vector3(her_at.x, her_at.y + STANDING_NECK_HEIGHT_M * scale, her_at.z)


## His body scale, the same number the pose placement and the anatomy use.
func _body_scale() -> float:
	if _ctx.mare == null or not _ctx.mare.live():
		return 1.0
	return _ctx.mare.scale()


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
	if _ctx == null or _ctx.player == null:
		return
	var anon := _ctx.player.anatomy() as ANON_ANATOMY
	if not is_instance_valid(anon):
		return
	var handle := anon.handle()
	if handle != null:
		handle.reset_pelvis()


## The pose family the request names; each family's own solve reads it.
func _family() -> String:
	if _ctx == null:
		return ""
	return str(POSE_SPECS.spec(_ctx.request.pose).get("family", ""))
