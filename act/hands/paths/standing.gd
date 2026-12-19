extends "res://mods/unfplap/act/hands/path_base.gd"
## Standing caress path: the marked-area chain with the procedural flank/rump fallback.

const CARESS_UP_BIAS_M := 0.05
## Backward lean reaches the rump top at this magnitude, not at a full -1 lean.
const CARESS_RUMP_LEAN := 0.5

var _last_centres: Dictionary = {}
var _last_normals: Dictionary = {}
## One reusable reach target per hand, refreshed from the fitted shoulder sphere each tick.
var _shoulder_candidates: Dictionary = {}
var _shoulder_skinned := Coat.SkinnedPrimitive.new()


func candidates(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	var out: Array[MODEL.Candidate] = []
	if _body() == null:
		return out
	var lean := clampf(context.lean, -1.0, 1.0)
	var authored := _authored_candidates(hand_side, lean, context)
	if not authored.is_empty():
		return authored
	var candidate := _procedural_candidate(hand_side, context)
	if candidate != null:
		out.append(candidate)
	return out


## The side of her body a hand reads. Standing has Anon behind her, so a hand keeps its own side;
## a pose that puts them face to face overrides this.
func target_side(hand_side: MODEL.Side) -> MODEL.Side:
	return hand_side


## The marked-area path moves from the flank at no lean through the shoulder to the neck base.
func _authored_candidates(hand_side: MODEL.Side, lean: float,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	var out: Array[MODEL.Candidate] = []
	var anchor_side := target_side(hand_side)
	var path := _path_for(anchor_side)
	if path == null:
		return out
	var world := path.skinned_live()
	if world.size() < 3:
		return out
	var body_right: Vector3 = _body().basis().x.normalized()
	var u: float = PATH.u_for(lean, 0.0, path.belly_u)
	var sample := PATH.sample_world(world, u, hand_side, body_right)
	if sample == null:
		return out
	var normal: Vector3 = sample.normal
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	normal = normal.normalized()
	var up := Vector3.UP.slide(normal)
	if up.length_squared() < 0.001:
		up = -_body().basis().z.slide(normal)
	up = up.normalized()
	var across := up.cross(normal).normalized()
	if context.debug:
		_last_world[MODEL.side_key(hand_side)] = world
	var candidate := MODEL.Candidate.new()
	candidate.point = sample.point
	candidate.center = sample.center
	candidate.radius = sample.radius
	candidate.normal = normal
	candidate.oval_x = across
	candidate.oval_y = up
	candidate.finger = -_body().basis().z.normalized()
	candidate.mode = "palm"
	candidate.roll = 0.0
	out.append(candidate)
	return out


func _procedural_candidate(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> MODEL.Candidate:
	var coat := _coat()
	if coat == null or not coat.present():
		return null
	var anchor_side := target_side(hand_side)
	var centre_world := coat.cheek_centre(MODEL.side_key(anchor_side))
	if not centre_world.is_finite():
		return null
	var normal := coat.cheek_normal(MODEL.side_key(anchor_side))
	# Keep the offset on the outside of the body even if the stored normal is inverted.
	var outward: Vector3 = _body().basis().x.normalized()
	if anchor_side == MODEL.Side.LEFT:
		outward = -outward
	if normal.dot(outward) < 0.0:
		normal = -normal
	var size := maxf(context.size, 0.1)
	var profile: MODEL.CaressProfile = context.profile
	var up := 0.16
	var back := 0.08
	var out_m := 0.0
	if profile != null:
		up = profile.up
		back = profile.back
		out_m = profile.out
	var flank_world: Vector3 = centre_world \
		+ Vector3.UP * (up + CARESS_UP_BIAS_M) \
		+ _body().basis().z.normalized() * back \
		+ outward * out_m
	var shoulder_info := shoulder_point(anchor_side)
	var shoulder_world: Vector3 = flank_world
	if shoulder_info != null:
		shoulder_world = shoulder_info.palm
	var side_world: Vector3 = flank_world.lerp(shoulder_world, 0.5) + Vector3.DOWN * (0.06 * size)
	var rump_top: Vector3 = flank_world + Vector3.UP * (0.12 * size) + outward * (0.02 * size)
	var lean := clampf(context.lean, -1.0, 1.0)
	var target_normal := outward
	if lean < 0.0:
		var t := clampf(-lean / CARESS_RUMP_LEAN, 0.0, 1.0)
		centre_world = flank_world.lerp(rump_top, t)
		target_normal = normal.lerp(Vector3.UP, t).normalized()
	elif lean <= 0.5:
		var t := lean * 2.0
		centre_world = flank_world.lerp(side_world, t)
		target_normal = normal.lerp(outward, t).normalized()
	else:
		var t := (lean - 0.5) * 2.0
		centre_world = side_world.lerp(shoulder_world, t)
	normal = target_normal
	var up_axis := Vector3.UP.slide(normal)
	if up_axis.length_squared() < 0.001:
		# On the rump top the world-up tangent collapses; use the body axis instead.
		up_axis = -_body().basis().z.slide(normal)
	up_axis = up_axis.normalized()
	var across := up_axis.cross(normal).normalized()
	if context.debug:
		_last_world.erase(MODEL.side_key(hand_side))
		_last_centres[MODEL.side_key(hand_side)] = centre_world
		_last_normals[MODEL.side_key(hand_side)] = normal
	var candidate := MODEL.Candidate.new()
	candidate.point = centre_world
	candidate.center = centre_world
	candidate.radius = 0.0
	candidate.normal = normal
	candidate.oval_x = across
	candidate.oval_y = up_axis
	candidate.finger = -_body().basis().z.normalized()
	candidate.mode = "palm"
	candidate.roll = 0.0
	return candidate


## The reach hand's shoulder contact: the fitted shoulder sphere on the marked-area chain, or
## the shoulder bone point without a mesh scan when a remapped coat rejects the fit.
func shoulder_candidate(side: MODEL.Side) -> MODEL.Candidate:
	if side == MODEL.Side.NONE:
		return null
	var body := _body()
	if body == null:
		return null
	var key := MODEL.side_key(side)
	var out: MODEL.Candidate = _shoulder_candidates.get(key)
	if out == null:
		out = MODEL.Candidate.new()
		_shoulder_candidates[key] = out
	out.mode = "palm"
	out.finger = -body.basis().z.normalized()
	out.oval_x = Vector3.RIGHT
	out.oval_y = Vector3.UP
	out.exact = false
	var path := _path_for(side)
	var anchor: PATH.Anchor = path.anchor_by_id("shoulder") if path != null else null
	if anchor != null:
		Coat.skin_primitive_into(anchor.bound, _shoulder_skinned)
		if _shoulder_skinned.position.is_finite() and _shoulder_skinned.radius > 0.0:
			out.point = _shoulder_skinned.position
			out.center = _shoulder_skinned.center
			out.radius = _shoulder_skinned.radius
			out.normal = _shoulder_skinned.normal
			out.roll = 0.0
			return out
	var fallback := shoulder_point(side)
	if fallback == null:
		return null
	out.point = fallback.palm
	out.center = fallback.palm
	out.radius = 0.0
	out.normal = fallback.outward
	out.roll = 0.0
	return out


func shoulder_point(side: MODEL.Side) -> MODEL.ShoulderPoint:
	if side == MODEL.Side.NONE or _body() == null:
		return null
	var body := _body()
	if body == null:
		return null
	var palm := body.shoulder_point(MODEL.side_letter(side))
	if not palm.is_finite():
		return null
	var outward: Vector3 = body.basis().x.normalized()
	if side == MODEL.Side.LEFT:
		outward = -outward
	return MODEL.ShoulderPoint.new(palm, outward)


func _make_path(hand_side: MODEL.Side, _key: String) -> PATH:
	var path := PATH.new()
	return path if path.build_areas(_body(), _coat(), hand_side, "standing") else null


## The chain when the authored path built, else the procedural point the fallback used.
func debug_world(hand_side: MODEL.Side) -> Array[MODEL.AnchorWorld]:
	var out := super(hand_side)
	if not out.is_empty():
		return out
	var centre: Variant = _last_centres.get(MODEL.side_key(hand_side))
	if centre is Vector3 and (centre as Vector3).is_finite():
		var normal: Variant = _last_normals.get(MODEL.side_key(hand_side), Vector3.UP)
		var anchor := MODEL.AnchorWorld.new()
		anchor.position = centre as Vector3
		anchor.normal = normal if normal is Vector3 else Vector3.UP
		out.append(anchor)
	return out


func reset() -> void:
	super()
	_last_centres.clear()
	_last_normals.clear()
	_shoulder_candidates.clear()
