extends "res://mods/unfplap/act/hands/path_base.gd"
## Standing oral: a single authored node per hand on her head side, no chain and no fallback.

const ORAL_PALM_ROLL_DEG := 24.0


func candidates(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	var out: Array[MODEL.Candidate] = []
	if _body() == null:
		return out
	# Anon faces her, like in missionary, so his left hand holds her right side and his right
	# hand holds her left. The head area is mare-PoV, so read the opposite side.
	var anchor_side := MODEL.side_other(hand_side)
	var path := _path_for(anchor_side)
	if path == null:
		return out
	var world := path.skinned_live()
	if world.size() != 1:
		return out
	var anchor := world[0]
	if context.debug:
		_last_world[MODEL.side_key(hand_side)] = world
	var normal := anchor.normal
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	normal = normal.normalized()
	var forward: Vector3 = (-_body().basis().z).normalized()
	var along := forward - normal * forward.dot(normal)
	if along.length_squared() < 0.0001:
		along = normal.cross(Vector3.UP)
	if along.length_squared() < 0.0001:
		along = Vector3.FORWARD
	along = along.normalized()
	var across := normal.cross(along)
	if across.length_squared() < 0.0001:
		across = normal.cross(Vector3.RIGHT)
	across = across.normalized()
	var candidate := MODEL.Candidate.new()
	candidate.point = anchor.position
	candidate.center = anchor.center
	candidate.radius = anchor.radius
	candidate.normal = normal
	candidate.oval_x = along
	candidate.oval_y = across
	candidate.finger = along
	candidate.mode = path.single_mode
	candidate.roll = oral_palm_roll_deg(hand_side) * anchor.roll
	candidate.exact = true
	out.append(candidate)
	return out


func _make_path(anchor_side: MODEL.Side, _key: String) -> PATH:
	var path := PATH.new()
	return path if path.build_single_area(_body(), _coat(), anchor_side, "head_side") else null


static func oral_palm_roll_deg(side: MODEL.Side) -> float:
	return ORAL_PALM_ROLL_DEG if side == MODEL.Side.RIGHT else -ORAL_PALM_ROLL_DEG
