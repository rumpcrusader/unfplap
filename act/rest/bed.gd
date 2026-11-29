extends RefCounted
## The bed reads the rest service places and rejoins through: the game's own couch rest, the
## couch that owns a bed, and the mattress anchor a placement lands on.

const WORLD := preload("res://mods/unfplap/world/api.gd")


## One resolved game couch rest: the live node the rejoin seats through, or the guest transform a
## bed rest reports. A missing member answers its typed zero.
class RestState extends RefCounted:
	var node: Node3D = null
	var guest := Transform3D(Basis.IDENTITY, Vector3.INF)

	static func of_node(value: Node3D) -> RestState:
		var out := RestState.new()
		out.node = value
		return out

	static func of_guest(value: Transform3D) -> RestState:
		var out := RestState.new()
		out.guest = value
		return out

	func valid() -> bool:
		return is_instance_valid(node)

	func has_guest() -> bool:
		return guest.origin.is_finite() and guest.origin.length_squared() > 0.0

	func seats() -> Array[Node3D]:
		return WORLD.bed(node).couch_seats()

	func open() -> bool:
		return WORLD.bed(node).couch_open()

	func invite(target: Node3D, seat: Node3D) -> bool:
		return WORLD.bed(node).couch_invite(target, seat)

	func approach(seat: Node3D) -> Vector3:
		return WORLD.bed(node).couch_approach(seat)

	func mare_fits() -> bool:
		return WORLD.bed(node).couch_mare_fits()

	func cooldown_until(target: Node3D) -> int:
		return WORLD.bed(node).couch_cooldown_until(target)


## The place on the mattress: the game's own guest transform from the bed's stock rest, installed on
## first use as the game itself does, otherwise the mattress top at the side Anon stands on.
static func anchor(pony: Node3D, bed_node: Node3D, player: Node3D) -> Transform3D:
	if not is_instance_valid(pony):
		return Transform3D.IDENTITY
	if is_instance_valid(bed_node):
		var rest: Node3D = WORLD.bed(bed_node).stock_rest()
		if is_instance_valid(rest):
			var seats := WORLD.bed(rest).couch_seats()
			if seats.size() >= 2:
				var at := WORLD.bed(rest).couch_pony_transform(seats[1])
				if _sane(at, bed_node):
					return at
	return _fallback(pony, bed_node, player)


## Whether the rest's guest transform lands on this bed rather than at the origin or across the
## house; a rest that cannot measure its own bed is what the fallback is for.
static func _sane(at: Transform3D, bed_node: Node3D) -> bool:
	return at.origin.is_finite() and at.origin.length_squared() > 0.01 \
		and at.origin.distance_to(bed_node.global_position) <= 4.0


## The mattress top at the side Anon stands on. She frames the pose from the bed rather than from
## her own root, so only her landing point and facing are needed here.
static func _fallback(pony: Node3D, bed_node: Node3D, player: Node3D) -> Transform3D:
	var along := -pony.global_basis.z
	along.y = 0.0
	var at := pony.global_position
	if not is_instance_valid(bed_node):
		return Transform3D(Basis.looking_at(along.normalized(), Vector3.UP), at)
	var player_at: Vector3 = player.global_position if is_instance_valid(player) else at
	var top := float(bed_node.get_meta("mattress_top", 0.6))
	var center := bed_node.to_global(Vector3(0.0, top + 0.02, 0.0))
	var side := bed_node.global_basis.x
	side.y = 0.0
	side = side.normalized()
	along = -bed_node.global_basis.z
	along.y = 0.0
	along = along.normalized()
	# The side Anon is on, so a carry from either edge lands on the near half of the mattress.
	at = center + side * signf((player_at - center).dot(side)) * 0.25
	return Transform3D(Basis.looking_at(along, Vector3.UP), at)


## The game's own bed-rest place for a pony lying beside Anon. Using it keeps her along the
## mattress (not across it) and on the drawn bedding.
static func shared_rest(pony: Node3D, bed_node: Node3D) -> RestState:
	if not is_instance_valid(bed_node) or not is_instance_valid(pony):
		return null
	var tree: SceneTree = pony.get_tree()
	if tree == null:
		return null
	for node: Node in tree.get_nodes_in_group("couches"):
		if not node is Node3D or node.get("bed_node") != bed_node:
			continue
		if not node.has_method("pony_transform"):
			continue
		var couch := WORLD.bed(node)
		var seats := couch.couch_seats()
		if seats.size() < 2:
			continue
		var rest := couch.couch_pony_transform(seats[1])
		if not rest.origin.is_finite():
			continue
		if rest.origin.length_squared() < 0.01 \
				or rest.origin.distance_to(bed_node.global_position) > 4.0:
			continue
		return RestState.of_guest(rest)
	return null


## The game's live rest that owns this bed (`world/relationships/shared_bed.gd`).
## `shared_rest()` only returns her transform; the rejoin needs the seats and the invite entry.
static func rest_for(pony: Node3D, bed_node: Node3D) -> RestState:
	if not is_instance_valid(bed_node) or not is_instance_valid(pony):
		return null
	var tree: SceneTree = pony.get_tree()
	if tree == null:
		return null
	for node: Node in tree.get_nodes_in_group("couches"):
		if not node is Node3D or not node.has_method("invite"):
			continue
		if node.get("_bed") != bed_node and node.get("bed_node") != bed_node:
			continue
		if WORLD.bed(node).couch_seats().size() >= 2:
			return RestState.of_node(node)
	return null
