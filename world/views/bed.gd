extends RefCounted
## One rest-family node and the rows it answers. A member is bound to whichever of the bed, the
## couch or rest that owns it, one of its seats, or the seating system actually holds that row, so
## one view spans the family and each call names only the nodes that are not the receiver.

const MATTRESS := preload("res://world/life/couch/mattress.gd")
const COUCH_EXIT := preload("res://world/life/couch/exit_space.gd")
const SHARED_BED := preload("res://world/relationships/shared_bed.gd")

var _bed: Node


func _init(bed: Node) -> void:
	_bed = bed


func _bound() -> Node:
	return _bed


## The guest-seat transform a couch rest lays a pony at; an infinite origin when it cannot.
func couch_pony_transform(seat: Node3D) -> Transform3D:
	if not is_instance_valid(_bed) or not _bed is Node3D or not is_instance_valid(seat) \
			or not _bed.has_method("pony_transform"):
		return Transform3D(Basis.IDENTITY, Vector3.INF)
	var value: Variant = _bed.call("pony_transform", seat)
	return value if value is Transform3D else Transform3D(Basis.IDENTITY, Vector3.INF)


## A couch rest's seats, as a typed copy; empty when it has fewer than two.
func couch_seats() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if not is_instance_valid(_bed):
		return out
	var seats: Variant = _bed.get("seats")
	if not seats is Array:
		return out
	for seat: Variant in seats:
		if seat is Node3D and is_instance_valid(seat):
			out.append(seat)
	return out


## Open the couch rest for a guest; false without the op.
func couch_open() -> bool:
	if not is_instance_valid(_bed) or not _bed.has_method("open"):
		return false
	return bool(_bed.call("open"))


## Invite a pony to the guest seat; false without the op or when it refuses.
func couch_invite(pony: Node3D, seat: Node3D) -> bool:
	if not is_instance_valid(_bed) or not _bed.has_method("invite"):
		return false
	return bool(_bed.call("invite", pony, seat))


## The front stand point a couch rest reports; `Vector3.INF` without the op.
func couch_approach(seat: Node3D) -> Vector3:
	if not is_instance_valid(_bed) or not _bed.has_method("approach"):
		return Vector3.INF
	var value: Variant = _bed.call("approach", seat)
	return value if value is Vector3 else Vector3.INF


## The pony lying beside Anon on one couch seat; null without a partner or a live one.
func couch_partner(seat: Node) -> Node:
	if not is_instance_valid(_bed) or not _bed.has_method("partner"):
		return null
	var partner: Variant = _bed.call("partner", seat)
	if partner is Node and is_instance_valid(partner):
		return partner
	return null


## A couch or rest node's own word for what it is; empty when it has no op.
func rest_word() -> String:
	if not is_instance_valid(_bed) or not _bed.has_method("rest_word"):
		return ""
	return str(_bed.call("rest_word"))


## The bed a couch or rest node resolves to; null when it has none.
func rest_bed() -> Node3D:
	if not is_instance_valid(_bed):
		return null
	var bed: Variant = _bed.get("_bed") if _bed.get("_bed") != null else _bed.get("bed_node")
	if bed is Node3D and is_instance_valid(bed):
		return bed
	return null


## Let a bed rest re-measure its bed, seats and sleeper; nothing happens without the op.
func refresh() -> void:
	if is_instance_valid(_bed) and _bed.has_method("refresh"):
		_bed.call("refresh")


## Whether the rest measured that this mare fits; false without the member. The base shared bed
## exposes no public fit getter, so this view keeps the isolated field read.
func fits() -> bool:
	return is_instance_valid(_bed) and _bed.get("_mare_fits") == true


## Whether the rest already holds a guest row; false without the member. The base shared bed has
## no public guest getter, so this view keeps the isolated field read.
func has_guest() -> bool:
	if not is_instance_valid(_bed):
		return false
	var guest: Variant = _bed.get("_guest")
	return guest is Dictionary and not (guest as Dictionary).is_empty()


## The guest row's state word, or "none" without a guest row.
func guest_state() -> String:
	if not has_guest():
		return "none"
	var guest: Variant = _bed.get("_guest")
	return str((guest as Dictionary).get("state", "?"))


## The rest's fallback stand point when its measured front point is unavailable; INF without one.
func fallback_front() -> Vector3:
	if not is_instance_valid(_bed):
		return Vector3.INF
	var value: Variant = _bed.get("_exit")
	return value if value is Vector3 and (value as Vector3).is_finite() else Vector3.INF


## The rest's current sleeper; null when the bed is free or the member is absent.
func sleeper() -> Node3D:
	if not is_instance_valid(_bed):
		return null
	var sleeper: Variant = _bed.get("_sleeper")
	if sleeper is Node3D and is_instance_valid(sleeper):
		return sleeper
	return null


## The rest's front stand point for one pony; `Vector3.INF` when it cannot report one. The base
## shared bed has no public per-actor front getter, so the adapter stays here.
func front(pony: Node3D) -> Vector3:
	if not is_instance_valid(_bed) or not _bed.has_method("_front_for"):
		return Vector3.INF
	var front: Variant = _bed.call("_front_for", pony)
	if front is Vector3 and (front as Vector3).is_finite():
		return front
	return Vector3.INF


## Whether the bed rest accepts this pony through its own gate; false without the op.
func accepts(pony: Node3D) -> bool:
	if not is_instance_valid(_bed) or not _bed.has_method("accept"):
		return false
	return bool(_bed.call("accept", pony))


## Whether the bed rest judged this pony willing; false without the op.
func willing(pony: Node3D) -> bool:
	if not is_instance_valid(_bed) or not _bed.has_method("_willing"):
		return false
	return bool(_bed.call("_willing", pony))


## Whether the bed rest judges this pony eligible; false without the op.
func eligible(pony: Node3D) -> bool:
	if not is_instance_valid(_bed) or not _bed.has_method("eligible"):
		return false
	return bool(_bed.call("eligible", pony))


## Whether a rest seat is free for this pony; false without the seat's op.
func seat_free_for(seat: Node, pony: Node3D) -> bool:
	if not is_instance_valid(seat) or not seat.has_method("free_for"):
		return false
	return bool(seat.call("free_for", pony))


## Mean drawn bedding height (world y) under `points`, over the physics top the caller measured.
func surface_top(points: Array[Vector3], fallback: float) -> float:
	if not is_instance_valid(_bed) or not _bed is Node3D:
		return fallback
	return MATTRESS.visible_top(_bed as Node3D, points, fallback)


## The clear floor to step off this seat, through the stock exit probe; `Vector3.INF` when none.
func exit_point(body: Node, fallback: Vector3, height: float, radius: float) -> Vector3:
	if not body is CharacterBody3D or not (body as Node).is_inside_tree():
		return Vector3.INF
	return COUCH_EXIT.find_exit(body as CharacterBody3D, _bed as Node3D, fallback, height, radius)


## The stock bed rest that owns this bed, installed on first use; null when it cannot answer.
func stock_rest() -> Node3D:
	if not is_instance_valid(_bed) or not _bed is Node3D or not (_bed as Node).is_inside_tree():
		return null
	var rest: Variant = SHARED_BED.for_bed(_bed as Node3D)
	return rest as Node3D if rest is Node3D and is_instance_valid(rest) else null
