extends "res://mods/unfplap/act/hands/path_base.gd"
## Missionary caress path: the authored area chain with the reach-aware walk back.

const HAND := preload("res://mods/unfplap/act/hands/palm.gd")

const MISSIONARY_CARESS_PALM_ROLL_DEG := 30.0


## The half of the authored chain a hand reads. The missionary anchors are written from Anon's
## side, so the default keeps the hand's own chain; a pose that turns the pair around overrides it.
func target_side(hand_side: MODEL.Side) -> MODEL.Side:
	return hand_side


func candidates(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	if _body() == null:
		return []
	return _precise_candidates(hand_side, context)


func _precise_candidates(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	var out: Array[MODEL.Candidate] = []
	var path := _path_for(target_side(hand_side))
	if path == null:
		return out
	var world := path.skinned_live()
	if world.size() < 3:
		return out
	if context.debug:
		_last_world[MODEL.side_key(hand_side)] = world
	var body := _body()
	if body == null:
		return out
	var lean := clampf(context.lean, -1.0, 1.0)
	var body_right: Vector3 = body.basis().x.normalized()
	var body_axis := body.body_axis()
	var u_wanted: float = PATH.u_for(lean, 0.0, path.belly_u)
	var radii := context.oval
	var hover := context.hover
	var phase := context.phase
	var max_reach := 0.0
	var shoulder := Vector3.ZERO
	if context.reach != null and context.reach.valid:
		max_reach = _max_reach(context.reach)
		shoulder = context.reach.origin
	var chosen: MODEL.Candidate = null
	var best: MODEL.Candidate = null
	var best_distance := INF
	var steps := 32
	for i in steps:
		var try_u := u_wanted * (1.0 - float(i) / float(steps - 1))
		var sample := PATH.sample_world(world, try_u, hand_side, body_right)
		if sample == null:
			continue
		var candidate := _precise_candidate(sample, hand_side, body_axis)
		var contact := candidate.point \
			+ candidate.oval_x * (cos(phase) * radii.x) \
			+ candidate.oval_y * (sin(phase) * radii.y)
		var preview := HAND.place(contact, candidate.normal, candidate.finger,
			MODEL.side_key(hand_side), candidate.mode, candidate.roll, hover)
		if max_reach <= 0.0:
			chosen = candidate
			break
		var distance := shoulder.distance_to(preview.origin)
		if distance < best_distance:
			best_distance = distance
			best = candidate
		if distance <= max_reach:
			chosen = candidate
			break
	if chosen == null:
		chosen = best
	if chosen == null:
		return out
	out.append(chosen)
	return out


func _precise_candidate(sample: MODEL.Sample, hand_side: MODEL.Side,
		body_axis: Vector3) -> MODEL.Candidate:
	var normal := sample.normal
	var centre := sample.point
	var center := sample.center
	var lateral := sample.side
	var along := body_axis - normal * body_axis.dot(normal)
	if along.length_squared() < 0.0001:
		along = sample.finger
	if along.length_squared() < 0.0001:
		along = sample.side
	along = along.normalized()
	var across := lateral - normal * lateral.dot(normal)
	if across.length_squared() < 0.0001:
		across = normal.cross(along)
	across = across.normalized()
	var u := sample.u
	var mode := "fingertip" if u >= 0.75 else "palm"
	var out := MODEL.Candidate.new()
	out.point = centre
	out.center = center
	out.radius = sample.radius
	out.normal = normal
	out.oval_x = along
	out.oval_y = across
	out.finger = along
	out.mode = mode
	out.roll = missionary_palm_roll_deg(hand_side) * sample.roll
	return out


func _make_path(hand_side: MODEL.Side, _key: String) -> PATH:
	var path := PATH.new()
	return path if path.build(_body(), _coat(), hand_side) else null


func _max_reach(reach: MODEL.ReachInfo) -> float:
	return reach.upper + reach.lower + reach.hand


static func missionary_palm_roll_deg(side: MODEL.Side) -> float:
	return MISSIONARY_CARESS_PALM_ROLL_DEG if side == MODEL.Side.RIGHT \
		else -MISSIONARY_CARESS_PALM_ROLL_DEG
