extends "res://mods/unfplap/act/hands/paths/standing.gd"
## Cowgirl caress path: the same marked areas as standing, with the palm's along-axis reversed.
## Anon lies under her facing up, so a palm pointed at her face reads back-to-front; the fingers
## and the oval's across axis follow her body away from her face instead. Facing him also puts his
## left hand on her right side, so the half of the marked areas is the other one.

static var C := preload("res://mods/unfplap/config/api.gd").CFG


## Anon is under her looking up, so his hand reaches her opposite side; standing keeps its own.
func target_side(hand_side: MODEL.Side) -> MODEL.Side:
	return MODEL.side_other(hand_side)


func candidates(hand_side: MODEL.Side,
		context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	var out: Array[MODEL.Candidate] = super(hand_side, context)
	for candidate: MODEL.Candidate in out:
		candidate.finger = -candidate.finger
		candidate.oval_x = -candidate.oval_x
		_aim_finger(candidate)
	return out


## Set the finger direction in the coat's tangent plane at the configured elevation. The tangent
## plane cannot always reach it (a palm resting on the top of her rump); then the nearest reachable
## direction keeps the hand flat instead of tilting it off the coat. The palm normal itself stays
## the coat normal, so the hand keeps its contact.
func _aim_finger(candidate: MODEL.Candidate) -> void:
	var normal := candidate.normal.normalized()
	if normal.length_squared() < 0.5:
		return
	var base := candidate.finger.slide(normal)
	if base.length_squared() < 0.0001:
		return
	base = base.normalized()
	var across := normal.cross(base)
	if across.length_squared() < 0.0001:
		return
	across = across.normalized()
	var want := clampf(sin(deg_to_rad(C.cowgirl_palm_angle_deg)), -1.0, 1.0)
	var amplitude := sqrt(base.y * base.y + across.y * across.y)
	if amplitude < 0.0001:
		return
	var phase := atan2(across.y, base.y)
	var reach := acos(clampf(want / amplitude, -1.0, 1.0))
	var first := phase + reach
	var second := phase - reach
	var angle := first if absf(angle_difference(first, 0.0)) <= absf(angle_difference(second, 0.0)) \
		else second
	candidate.finger = (base * cos(angle) + across * sin(angle)).normalized()
