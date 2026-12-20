extends Node
## The player part: the human player's mesh on his Hips, its placement, shaping and throb.

const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("anatomy/anon/part")

const PIVOT := Vector3(0.0, 0.8226, 0.122)
const TIP_POINT := Vector3(0.0, 0.974, 0.76)
## The visible glans tip sits slightly above the centre-line tip point; aim the debug point there.
const TIP_LIFT_M := 0.02
const PART_LENGTH := 0.655
const WIDTHS := [0.156, 0.133, 0.127, 0.14, 0.15, 0.151, 0.157, 0.159, 0.149, 0.13, 0.104, 0.091, 0.056]
const BEND_MAX := 0.6
const BEND_STIFFNESS := 170.0
const BEND_DAMPING := 13.0
const BEND_INERTIA := 0.55
const BEND_BOB := 0.5
const BEND_SAG := 0.1
const SQUASH_STIFFNESS := 210.0
const SQUASH_DAMPING := 15.0
const SQUASH_INERTIA := 0.006
const SQUASH_MAX := 0.1
const ACCELERATION_MAX := 60.0
const BEND_NEAR := 0.45
const BEND_FAR := 0.75
const AIM_DEPTH := 0.3
## The applied penetration's low-pass, so the act-start contact pull-in and live size edits glide.
const PENETRATION_SMOOTH_S := 0.06
## The glans band: the head multiplier is fully applied from HEAD_FULL to the tip.
const HEAD_START := 0.72
const HEAD_FULL := 0.86
## A two-lobe heartbeat. The amplitude is a fraction of the shaft radius.
const THROB_HZ := 1.1
const THROB_DEPTH_RATE := 0.15
const THROB_REST := 0.012
const THROB_DEPTH := 0.018
## How far the tip rises on a beat while the shaft is out of her, as a fraction of its visible
## length. Full thrust fades the rise to nothing.
const THROB_LIFT := 0.02
## Rainbow: a full hue turn takes 1 / RAINBOW_SPEED seconds; the tip runs a little ahead of the
## pole, and the hue only steps at RAINBOW_HZ so a slow sweep stays smooth on the Quest.
const RAINBOW_HZ := 15.0
const RAINBOW_SPEED := 0.08
const RAINBOW_TIP_LEAD := 0.08
const RAINBOW_POLE_SAT := 0.75
const RAINBOW_TIP_SAT := 0.6
## The shader's shadow tones are derived from the pole and tip rather than stored separately.
const SHADOW_DARKEN := 0.2
const TIP_SHADOW_DARKEN := 0.1

const MESH_PATH := "res://mods/unfplap/assets/anatomy/anon/anon_part.scn"
const ALBEDO_PATH := "res://mods/unfplap/assets/anatomy/anon/anon_part_albedo.png"
const AO_PATH := "res://mods/unfplap/assets/anatomy/anon/anon_part_ao.png"
const NRM_PATH := "res://mods/unfplap/assets/anatomy/anon/anon_part_nrm.png"

var _mesh: MeshInstance3D
var _skeleton: Skeleton3D
var _bone_inverse := Transform3D.IDENTITY
var _pos: Vector3
var _scale: float
var _setting_scale: float
## The cock-forward standoff, read with the other live values and used by the per-frame placement.
var _part_front_m := 0.0
var _girth_base: float
var _girth_mid: float
var _girth_head: float
var _part_length_scale: float
var _throb_gain: float
## The act's beat multiplier: 0 still, 1 the configured Throb, above 1 harder. Every encounter,
## reset and rebuild returns it to the configured level.
var _throb_scale := 1.0
var _throb_clock := 0.0
var _throb_depth := 0.0
var _throb_amount := 0.0
## The beat's upward rise, in local units before the ready blend; only while the shaft is out.
var _throb_lift := 0.0
var _ready_amount := 0.0
## Reused shaft radius buffer, so sampling the part allocates nothing per act step.
var _radii_out := PackedFloat32Array()
## The last shaping shader values written, so a steady step skips unchanged uniforms.
var _written_throb := NAN
var _written_throb_lift := NAN
var _written_throb_up := Vector3.INF
var _written_bend := Vector3.INF
var _written_squish_at := -INF
var _written_squish := -INF
var _written_compress := INF
## The last palette uniforms written, so a steady tick leaves the material alone.
var _palette_ready := false
var _written_pole := Color()
var _written_pole_shade := Color()
var _written_tip := Color()
var _written_tip_shade := Color()
## Rainbow runtime phase; it is never persisted and starts again when Rainbow is switched on.
var _rainbow_active := false
var _rainbow_hue := 0.0
var _rainbow_accum := 0.0
var _tween: Tween
## The player handle the part was built on, so the legs it changed are restored on the same body.
var _body: PlayerBody = null
var _bend := Vector3.ZERO
var _bend_speed := Vector3.ZERO
var _squash := 0.0
var _squash_speed := 0.0
var _last_root := Vector3.INF
var _last_velocity := Vector3.ZERO
## The applied penetration in metres and whether it has been seeded from the act's stance yet.
var _p_smooth := 0.0
var _p_started := false
## The total Hips-bone offset the standing controller applied last frame, and the offset this
## frame asks for. The pelvis carries the part, so the two always move as one body.
var hip_offset_applied := Vector3.ZERO
var _hip_offset_wanted := Vector3.ZERO
## Aim tilt in degrees around the shaft base; positive turns the shaft toward Anon's head.
var aim_pitch_deg := 0.0
## Her opening's outward normal and the point itself, set by the act each frame.
var aim_normal := Vector3.ZERO
var aim_opening := Vector3.ZERO


func _ensure() -> bool:
	var player := PlayerBody.bound()
	if player.is_young() or player.is_pony():
		return false
	if is_instance_valid(_mesh) and not _mesh.is_inside_tree():
		_drop_mesh()
	if is_instance_valid(_mesh):
		return true
	# integration: the VR rig holds the same Anon body deeper down.
	var skeleton_value := player.part_anchor()
	if skeleton_value == null:
		return false
	_skeleton = skeleton_value
	var bone := _skeleton.find_bone("Hips")
	if bone < 0:
		return false
	var scene: PackedScene = load(MESH_PATH)
	if scene == null:
		L.error("cannot load %s", [MESH_PATH])
		return false
	var instance: Node = scene.instantiate()
	var meshes: Array = instance.find_children("*", "MeshInstance3D", true, false)
	if instance is MeshInstance3D:
		meshes = [instance]
	if meshes.is_empty():
		instance.queue_free()
		return false
	_mesh = meshes[0]
	_mesh.owner = null
	if _mesh.get_parent() != null:
		_mesh.get_parent().remove_child(_mesh)
	if instance != _mesh:
		instance.queue_free()
	_mesh.name = "UnfplapAnonPart"
	var anchor := BoneAttachment3D.new()
	anchor.name = "UnfplapAnonAnchor"
	anchor.bone_name = "Hips"
	_skeleton.add_child(anchor)
	anchor.add_child(_mesh)
	_bone_inverse = _skeleton.get_bone_global_rest(bone).affine_inverse()
	_body = player
	_read_settings()
	_load_place()
	_apply_place()
	_apply_material()
	_apply_ready()
	_mesh.visible = false
	return true


## Drop a part built on a body that has left the tree, so the next `prepare()` or encounter
## rebuilds it on the current player body instead of returning a mesh that can never be seen.
func _drop_mesh() -> void:
	if _tween != null:
		_tween.kill()
		_tween = null
	_throb_scale = 1.0
	_rainbow_active = false
	_rainbow_hue = 0.0
	_rainbow_accum = 0.0
	if _body != null:
		_body.set_bare_legs(false)
	_body = null
	if is_instance_valid(_mesh):
		_mesh.queue_free()
	_mesh = null
	_skeleton = null
	_invalidate_shader_cache()


## Force the next shaping step to write its uniforms, after a material or mesh rebuild.
func _invalidate_shader_cache() -> void:
	_written_throb = NAN
	_written_throb_lift = NAN
	_written_throb_up = Vector3.INF
	_written_bend = Vector3.INF
	_written_squish_at = -INF
	_written_squish = -INF
	_written_compress = INF
	_palette_ready = false


func _apply_material() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://mods/unfplap/shaders/player.gdshader")
	mat.set_shader_parameter("shaft_root", PIVOT)
	mat.set_shader_parameter("shaft_axis", (TIP_POINT - PIVOT).normalized())
	mat.set_shader_parameter("shaft_length", _part_length())
	mat.set_shader_parameter("length_scale", _part_length_scale)
	mat.set_shader_parameter("head_start", HEAD_START)
	mat.set_shader_parameter("head_full", HEAD_FULL)
	mat.set_shader_parameter("girth_base", _girth_base)
	mat.set_shader_parameter("girth_mid", _girth_mid)
	mat.set_shader_parameter("girth_head", _girth_head)
	mat.set_shader_parameter("throb", _throb_amount)
	mat.set_shader_parameter("throb_lift", _throb_lift * _ready_amount)
	mat.set_shader_parameter("throb_up", _throb_up())
	mat.set_shader_parameter("base_texture", load(ALBEDO_PATH))
	mat.set_shader_parameter("ao_texture", load(AO_PATH))
	mat.set_shader_parameter("normal_texture", load(NRM_PATH))
	_mesh.set_surface_override_material(0, mat)
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_invalidate_shader_cache()
	_apply_palette(mat)


## Write the four palette uniforms for a pole and a tip, skipping colours the material already
## shows. The shadow tones are derived from the chosen colours, not stored separately.
func _write_palette(material: ShaderMaterial, pole: Color, tip: Color) -> void:
	var pole_shade := pole.darkened(SHADOW_DARKEN)
	var tip_shade := tip.darkened(TIP_SHADOW_DARKEN)
	if not _palette_ready or _written_pole != pole:
		_written_pole = pole
		material.set_shader_parameter("color", pole)
	if not _palette_ready or _written_pole_shade != pole_shade:
		_written_pole_shade = pole_shade
		material.set_shader_parameter("shadow_color", pole_shade)
	if not _palette_ready or _written_tip != tip:
		_written_tip = tip
		material.set_shader_parameter("tip_color", tip)
	if not _palette_ready or _written_tip_shade != tip_shade:
		_written_tip_shade = tip_shade
		material.set_shader_parameter("tip_shadow", tip_shade)
	_palette_ready = true


## Apply the configured palette, or the Rainbow frame when Rainbow is on. Switching Rainbow on
## resets the hue; switching it off puts the configured static colours back.
func _apply_palette(material: ShaderMaterial = null) -> void:
	if material == null:
		if not is_instance_valid(_mesh):
			return
		material = _mesh.get_surface_override_material(0) as ShaderMaterial
	if material == null:
		return
	if not C.part_rainbow:
		_rainbow_active = false
		_rainbow_accum = 0.0
		_write_palette(material, C.part_color, C.part_tip_color)
		return
	if not _rainbow_active:
		_rainbow_active = true
		_rainbow_hue = 0.0
		_rainbow_accum = 0.0
	var pole := Color.from_hsv(_rainbow_hue, RAINBOW_POLE_SAT, 1.0)
	var tip := Color.from_hsv(fposmod(_rainbow_hue + RAINBOW_TIP_LEAD, 1.0),
		RAINBOW_TIP_SAT, 1.0)
	_write_palette(material, pole, tip)


## Advance the Rainbow hue on the part's own visible tick, stepping at RAINBOW_HZ.
func _rainbow_tick(delta: float) -> void:
	if delta <= 0.0:
		return
	if not C.part_rainbow:
		if _rainbow_active:
			_rainbow_active = false
			_rainbow_accum = 0.0
			_apply_palette()
		return
	if not _rainbow_active:
		_rainbow_active = true
		_rainbow_hue = 0.0
		_rainbow_accum = 0.0
	_rainbow_accum += delta
	if _rainbow_accum < 1.0 / RAINBOW_HZ:
		return
	_rainbow_hue = fposmod(_rainbow_hue + _rainbow_accum * RAINBOW_SPEED, 1.0)
	_rainbow_accum = 0.0
	_apply_palette()


func _apply_ready() -> void:
	var shape := _mesh.find_blend_shape_by_name("ready")
	if shape >= 0:
		_mesh.set_blend_shape_value(shape, _ready_amount)


func _read_settings() -> void:
	_setting_scale = C.player_scale
	_girth_base = maxf(C.part_base_scale, 0.01)
	_girth_mid = maxf(C.part_mid_scale, 0.01)
	_girth_head = maxf(C.part_head_scale, 0.01)
	_part_length_scale = maxf(C.part_length_scale, 0.01)
	_throb_gain = maxf(C.part_throb, 0.0)
	_part_front_m = C.part_front_m


## integration: the user-facing scale sits on top of the saved placement.
func _placed() -> Transform3D:
	var basis := Basis.IDENTITY.scaled(Vector3.ONE * _scale * _setting_scale)
	# `Cock forward` slides the base out along the shaft, so it can sit on the front of the hips
	# instead of inside the pelvis.
	var front := _part_front_m
	var axis := (TIP_POINT - PIVOT).normalized()
	return _bone_inverse * Transform3D(basis, _pos + axis * front)


func _apply_place() -> void:
	_mesh.transform = _placed()


## True while the part is inside the tree; a closing world removes it first.
func _in_tree() -> bool:
	return is_instance_valid(_mesh) and _mesh.is_inside_tree()


## The shader multiplies each cross-section; keep the reported girth in step with it so the holes
## stretch to the visible size.
func _apply_girth() -> void:
	var material := _mesh.get_surface_override_material(0) as ShaderMaterial
	if material != null:
		material.set_shader_parameter("shaft_length", _part_length())
		material.set_shader_parameter("length_scale", _part_length_scale)
		material.set_shader_parameter("girth_base", _girth_base)
		material.set_shader_parameter("girth_mid", _girth_mid)
		material.set_shader_parameter("girth_head", _girth_head)
	_apply_throb()


## The heartbeat uniforms, together: the girth pulse, the upward rise and the axis it lifts along.
## The rise is scaled by the ready blend so it folds away with the mesh.
func _apply_throb() -> void:
	if not is_instance_valid(_mesh):
		return
	var material := _mesh.get_surface_override_material(0) as ShaderMaterial
	if material == null:
		return
	if not is_equal_approx(_written_throb, _throb_amount):
		_written_throb = _throb_amount
		material.set_shader_parameter("throb", _throb_amount)
	var lift := _throb_lift * _ready_amount
	if not is_equal_approx(_written_throb_lift, lift):
		_written_throb_lift = lift
		material.set_shader_parameter("throb_lift", lift)
	var up := _throb_up()
	if not _written_throb_up.is_equal_approx(up):
		_written_throb_up = up
		material.set_shader_parameter("throb_up", up)


## World up in the mesh's frame: the bed placement lays the shaft flat, so a fixed local axis
## would lift it sideways. A unit value keeps the uniform finite with no world placement.
func _throb_up() -> Vector3:
	if not _in_tree():
		return Vector3.UP
	var up := _mesh.global_basis.inverse() * Vector3.UP
	return up.normalized() if up.length_squared() > 0.000001 else Vector3.UP


## The shaped shaft length, in the mesh's local units. Every placement and report uses it so the
## visible part, the hole grip and the fluid point can never drift apart.
func _part_length() -> float:
	return PART_LENGTH * _part_length_scale


## The visible tip on the local shaft axis. The shader stretches positive axial geometry by the
## same factor.
func _visible_tip_local() -> Vector3:
	var axis := (TIP_POINT - PIVOT).normalized()
	return PIVOT + axis * ((TIP_POINT - PIVOT).length() * _part_length_scale)


## The head multiplier's share at normalized length `u`, matching the shader.
func _head_scale_at(u: float) -> float:
	return lerpf(1.0, _girth_head, smoothstep(HEAD_START, HEAD_FULL, u))


## The placed shaft's visible length in metres, from the pelvis pivot to the tip on its axis. The
## act's depth scale and every placement are built on it, so a size or length change is physical.
func shaft_length_m() -> float:
	if not _in_tree():
		return 0.0
	return _part_length() * _world_scale()


## The applied penetration, eased so the act-start pull-in and live size edits glide.
## In standing the first frame blends in through `POSING_IN` instead of snapping.
func _smooth_penetration(penetration_m: float, delta: float, target: Vector3) -> float:
	if not _p_started:
		_p_started = true
		_p_smooth = shaft_length_m() - root_now().distance_to(target)
	if delta <= 0.0:
		return _p_smooth
	_p_smooth = lerpf(_p_smooth, penetration_m, 1.0 - exp(-delta / PENETRATION_SMOOTH_S))
	return _p_smooth


## integration: live user-facing size/rotation update.
func apply_live() -> void:
	_read_settings()
	_load_place()
	_apply_palette()
	if _in_tree():
		_apply_place()
		_apply_girth()


## Place the part for this frame on his hips; `penetration_m` is metres past her lips, negative
## for the back-out standoff. `rear` is her opening's axis, which the bend solve reads.
func track(target: Vector3, rear: Vector3, penetration_m: float, delta: float) -> void:
	if not _in_tree() or not _mesh.visible:
		return
	_rainbow_tick(delta)
	_throb_tick(delta, penetration_m / maxf(shaft_length_m(), 0.001))
	var shown := _smooth_penetration(penetration_m, delta, target)
	_aim_part(target, shown)
	if delta <= 0.0:
		return
	var root := root_now()
	var velocity := Vector3.ZERO if _last_root == Vector3.INF else (root - _last_root) / delta
	var acceleration := ((velocity - _last_velocity) / delta).limit_length(ACCELERATION_MAX)
	_last_root = root
	_last_velocity = velocity
	var to_mesh := _mesh.global_basis.inverse().orthonormalized()
	var axis := (TIP_POINT - PIVOT).normalized()
	var reach := _part_length() * _world_scale()
	var aim := (to_mesh * (target - rear * reach * AIM_DEPTH - root)).normalized()
	var near := 1.0 - smoothstep(BEND_NEAR, BEND_FAR, root.distance_to(target))
	var wanted := axis.cross(aim).normalized() * minf(axis.angle_to(aim) * 2.0, BEND_MAX) * near
	wanted += Vector3.RIGHT * BEND_SAG * (1.0 - near)
	var along := (to_mesh * acceleration).dot(axis)
	var pull := axis.cross(to_mesh * -acceleration) * BEND_INERTIA + Vector3.RIGHT * along * BEND_BOB
	_bend_speed += (pull + (wanted - _bend) * BEND_STIFFNESS - _bend_speed * BEND_DAMPING) * delta
	_bend = (_bend + _bend_speed * delta).limit_length(BEND_MAX)
	_squash_speed += (along * SQUASH_INERTIA * SQUASH_STIFFNESS - _squash * SQUASH_STIFFNESS
		- _squash_speed * SQUASH_DAMPING) * delta
	_squash = clampf(_squash + _squash_speed * delta, -SQUASH_MAX, SQUASH_MAX)
	_set_bend(_bend)
	var material := _mesh.get_surface_override_material(0) as ShaderMaterial
	if material != null:
		var at := root.distance_to(target) / _world_scale()
		if not is_equal_approx(_written_squish_at, at):
			_written_squish_at = at
			material.set_shader_parameter("squish_at", at)
		var squish := near * clampf((_part_length() - at) / (_part_length() * 0.12), 0.0, 1.0)
		if not is_equal_approx(_written_squish, squish):
			_written_squish = squish
			material.set_shader_parameter("squish", squish)
		if not is_equal_approx(_written_compress, _squash):
			_written_compress = _squash
			material.set_shader_parameter("compress", _squash)


## A slight heartbeat that rises with depth, two lobes so it reads as a pulse.
## While the shaft is out the beat lifts it too, fading to nothing at full depth.
func _throb_tick(delta: float, depth: float) -> void:
	if delta <= 0.0:
		return
	_throb_depth = lerpf(_throb_depth, clampf(depth, 0.0, 1.0), 1.0 - exp(-delta / 0.15))
	_throb_clock = fposmod(_throb_clock
		+ delta * THROB_HZ * lerpf(1.0, 1.0 + THROB_DEPTH_RATE, _throb_depth), 1.0)
	var t := _throb_clock
	var first := exp(-pow((t - 0.10) / 0.075, 2.0))
	var second := 0.55 * exp(-pow((t - 0.30) / 0.09, 2.0))
	var beat := clampf(first + second, 0.0, 1.0)
	_throb_amount = _ready_amount * _throb_gain * _throb_scale \
		* (THROB_REST + THROB_DEPTH * _throb_depth) * beat
	_throb_lift = _throb_gain * _throb_scale * THROB_LIFT * _part_length() * beat \
		* (1.0 - smoothstep(0.0, 1.0, _throb_depth))
	_apply_throb()


## Aim the part at the entrance; the controller moves the pelvis instead, so crotch and part
## travel together.
func _aim_part(target: Vector3, penetration_m: float) -> void:
	if not is_instance_valid(_mesh) or not target.is_finite():
		return
	_apply_place()
	_aim_attached(target, penetration_m)


## Standing: rotate the part about its base in the hips' frame and ask the controller to move the
## pelvis by the distance the entrance needs, so the base never leaves his crotch.
func _aim_attached(target: Vector3, penetration_m: float) -> void:
	var parent := _mesh.get_parent() as Node3D
	if not is_instance_valid(parent):
		return
	var local := _mesh.transform
	var posed := parent.global_transform * local
	var pivot_natural := posed * PIVOT - hip_offset_applied
	var tip_natural := posed * _visible_tip_local() - hip_offset_applied
	var to_tip := tip_natural - pivot_natural
	var to_open := target - pivot_natural
	if to_tip.length_squared() < 0.000001 or to_open.length_squared() < 0.000001:
		return
	# The shaft must run along her opening's normal, not any line that happens to reach the hole:
	# that is what keeps it out of her rump when she sways. `aim_normal` points at Anon, so into
	# her is its negation.
	var on_normal: bool = aim_normal.length_squared() > 0.0001
	var shaft_dir: Vector3 = (-aim_normal.normalized()) if on_normal else to_open.normalized()
	var turn := Basis(Quaternion(to_tip.normalized(), shaft_dir))
	if not is_zero_approx(aim_pitch_deg):
		# A positive pitch carries the shaft toward his head, whatever way the bed faces.
		var axis := aim_pitch_axis(shaft_dir, _head_direction())
		turn = Basis(axis, deg_to_rad(aim_pitch_deg)) * turn
	var pivot := posed * PIVOT
	var turned := Transform3D(turn * posed.basis, pivot + turn * (posed.origin - pivot))
	_mesh.transform = parent.global_transform.affine_inverse() * turned
	# Place his pelvis so the tip is exactly `penetration_m` past her lips along her opening's
	# normal, or the back-out standoff behind them when it is negative. `penetration_reach()` in
	# the runtime already stops his body on `Pelvis gap`, so there is no second clamp here.
	var aim_dir := (turn * to_tip.normalized()).normalized()
	if on_normal and aim_opening != Vector3.ZERO:
		# `aim_dir` points into her, so step *back* from the opening by the remaining shaft.
		var pivot_target: Vector3 = aim_opening - aim_dir * (to_tip.length() - penetration_m)
		_hip_offset_wanted = pivot_target - pivot_natural
	else:
		_hip_offset_wanted = to_open - aim_dir * (to_tip.length() - penetration_m)


## The axis the aim pitch turns about: the shaft's lateral axis that carries a positive angle
## toward Anon's head. A missing head direction keeps the world-up lateral axis.
static func aim_pitch_axis(shaft_dir: Vector3, head_dir: Vector3) -> Vector3:
	if head_dir.length_squared() > 0.000001:
		var head_axis := shaft_dir.cross(head_dir)
		if head_axis.length_squared() > 0.000001:
			return head_axis.normalized()
	var up_axis := Vector3.UP.cross(shaft_dir)
	return up_axis.normalized() if up_axis.length_squared() > 0.000001 else Vector3.RIGHT


## Anon's hips-to-head direction in world space, or zero when the rig cannot answer. The aim
## pitch rotates the shaft toward this direction.
func _head_direction() -> Vector3:
	if not is_instance_valid(_skeleton):
		return Vector3.ZERO
	var hips := _skeleton.find_bone("Hips")
	var head := _skeleton.find_bone("Head")
	if hips < 0 or head < 0:
		return Vector3.ZERO
	var origin := _skeleton.global_transform
	var hips_at := origin * _skeleton.get_bone_global_pose(hips).origin
	var head_at := origin * _skeleton.get_bone_global_pose(head).origin
	var direction := head_at - hips_at
	return direction.normalized() if direction.length_squared() > 0.000001 else Vector3.ZERO


## The act's one aim write: her opening's outward normal and point, plus the aim tilt. The
## fields stay the placement inputs; the act no longer sets them by property name.
func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
	aim_normal = normal
	aim_opening = opening
	aim_pitch_deg = pitch


## The act's one throb write: a multiplier over the configured Throb, 0 still and above 1 harder.
## It applies on the next throb tick, which the act's own step drives.
func set_throb(scale: float) -> void:
	_throb_scale = maxf(scale, 0.0)


## The Hips-bone offset, in world space, that puts the part at the entrance for this depth.
func hip_offset_wanted() -> Vector3:
	return _hip_offset_wanted


## Drop the pelvis handshake and the smoothed penetration when the body changes.
## The old offset belongs to another Hips pose and would aim from the wrong pivot.
func reset_pelvis() -> void:
	_clear_motion()
	if _in_tree():
		_apply_place()


## The aim, bend and penetration state shared by the two reset scopes.
func _clear_motion() -> void:
	hip_offset_applied = Vector3.ZERO
	_hip_offset_wanted = Vector3.ZERO
	aim_normal = Vector3.ZERO
	aim_opening = Vector3.ZERO
	aim_pitch_deg = 0.0
	_bend = Vector3.ZERO
	_bend_speed = Vector3.ZERO
	_last_root = Vector3.INF
	_last_velocity = Vector3.ZERO
	_p_smooth = 0.0
	_p_started = false


func _set_bend(turn: Vector3) -> void:
	var material := _mesh.get_surface_override_material(0) as ShaderMaterial
	if material != null and not _written_bend.is_equal_approx(turn):
		_written_bend = turn
		material.set_shader_parameter("bend_turn", turn)


## integration: world radius of the shaft where it passes through `opening`.
func girth_at(opening: Vector3) -> float:
	if not _in_tree() or not _mesh.visible:
		return -1.0
	var along := root_now().distance_to(opening) / (_part_length() * _world_scale())
	if along >= 1.0:
		return 0.0
	return _radius_at(clampf(along, 0.0, 1.0), _world_scale())


## The shaft's world radius at `u` from base (0) to tip (1): the width profile times the girth,
## head and throb scale the shader and the grip solve both read.
func _radius_at(u: float, world_scale: float) -> float:
	var at := clampf(u, 0.0, 1.0) * (WIDTHS.size() - 1)
	var below := floori(at)
	var width := lerpf(WIDTHS[below], WIDTHS[mini(below + 1, WIDTHS.size() - 1)], at - below)
	var profile := lerpf(_girth_base, _girth_mid, smoothstep(0.0, 0.35, clampf(u, 0.0, 1.0)))
	profile *= _head_scale_at(clampf(u, 0.0, 1.0)) * (1.0 + _throb_amount)
	return width * world_scale * profile


## Advance the outside-act resting placement and heartbeat without an act target.
func rest_tick(delta: float) -> void:
	if not _in_tree() or not _mesh.visible:
		return
	_apply_place()
	_rainbow_tick(delta)
	_throb_tick(delta, 0.0)


## The part's world placement while it is visibly in the tree; identity when absent or hidden.
func transform_world() -> Transform3D:
	if not _in_tree() or not _mesh.visible:
		return Transform3D.IDENTITY
	return _mesh.global_transform


func showing() -> bool:
	return _in_tree() and _mesh.visible


func tip_world() -> Vector3:
	if not _in_tree():
		return Vector3.INF
	return _mesh.global_transform * (_visible_tip_local() + Vector3(0.0, TIP_LIFT_M, 0.0))


## The modelled tip on the shaft axis, without the debug aim lift `tip_world()` carries. The act
## measures the tip against her lips with this, so a tuning offset cannot make a touch look far.
func tip_center() -> Vector3:
	if not _in_tree():
		return Vector3.INF
	return _mesh.global_transform * _visible_tip_local()


## Radius profile along the shaft, world metres, sampled evenly from base to tip. The anatomy
## shader projects any vulva vertex inside this swept circle onto its surface.
func shaft_radii() -> PackedFloat32Array:
	const COUNT := 8
	if _radii_out.size() != COUNT:
		_radii_out.resize(COUNT)
	var scale := _world_scale()
	for i: int in COUNT:
		_radii_out[i] = _radius_at(float(i) / float(COUNT - 1), scale)
	return _radii_out


func root_now() -> Vector3:
	if not _in_tree():
		return Vector3.INF
	return _mesh.global_transform * PIVOT


## Build the mesh hidden so its root can be measured before an encounter; also the rebuild path.
func prepare() -> bool:
	return _ensure()


func _world_scale() -> float:
	return _mesh.global_transform.basis.get_scale().x


func _set_ready(value: float) -> void:
	_ready_amount = value
	if is_instance_valid(_mesh):
		_apply_ready()
		_apply_throb()


func _animate(target: float, seconds: float, hide_after := false) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(_set_ready, _ready_amount, target, seconds)
	if hide_after:
		_tween.tween_callback(_hide)


func _hide() -> void:
	if is_instance_valid(_mesh):
		_mesh.visible = false
	if _body != null:
		_body.set_bare_legs(false)


## Complete per-act reset. The part is a child of the player's Hips, so a stale local transform,
## aim or pelvis offset from one act is visible in the next one; every transient is cleared here.
func reset_state() -> void:
	_throb_scale = 1.0
	_squash = 0.0
	_squash_speed = 0.0
	_throb_amount = 0.0
	_throb_depth = 0.0
	_throb_lift = 0.0
	_clear_motion()
	if not is_instance_valid(_mesh):
		return
	if not _in_tree():
		# Outside the tree: a world transform would error, so the mesh keeps its place until the
		# next build.
		return
	_set_bend(Vector3.ZERO)
	_apply_place()
	_apply_girth()
	var material := _mesh.get_surface_override_material(0) as ShaderMaterial
	if material != null:
		material.set_shader_parameter("squish", 0.0)
		material.set_shader_parameter("squish_at", 0.0)
		material.set_shader_parameter("compress", 0.0)
		material.set_shader_parameter("throb", 0.0)
		material.set_shader_parameter("throb_lift", 0.0)
		_written_squish = 0.0
		_written_squish_at = 0.0
		_written_compress = 0.0
		_written_throb = 0.0
		_written_throb_lift = 0.0


func encounter(on: bool) -> void:
	_throb_scale = 1.0
	if on:
		if not _ensure():
			return
		reset_state()
		_mesh.visible = true
		if _body != null:
			_body.set_bare_legs(true)
		_animate(1.0, 1.4)
	elif is_instance_valid(_mesh):
		reset_state()
		_animate(0.0, 1.2, true)


func _load_place() -> void:
	var placement := C.char("anon").placement
	_pos = Vector3(0.0, float(placement.get("offset_y", 0.0)), float(placement.get("offset_z", 0.0)))
	_scale = maxf(0.05, float(placement.get("scale", 0.0)))
