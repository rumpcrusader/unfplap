extends RefCounted
## The scene adapter behind her proposal: it alone reads navigators, posture and beds, and it
## returns plain values. The node owns the reasons, the pacing and the wording.

const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const POLICY := preload("policy.gd")


func pony_id(pony: Node) -> String:
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.from(str(pony.get_meta("relationship_id", "")), pony.get("identity"))


func region_of(at: Vector3) -> String:
	return str(WorldLayout.nearest(at).get("id", ""))


## The flat direction Anon faces: the view first, his body as the fallback.
func camera_forward() -> Vector3:
	var node := WORLD.player_rig()
	var forward := Vector3.FORWARD
	var view := WORLD.camera()
	if is_instance_valid(view):
		forward = -view.global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.0001 and is_instance_valid(node):
		forward = -node.global_basis.z
	return forward.normalized()


## A standing offer needs a navigator free near Anon, in his region.
func can_approach(pony: Node3D) -> bool:
	var node := WORLD.player_rig()
	if not is_instance_valid(node) or not is_instance_valid(pony):
		return false
	var nav := WORLD.navigator(pony)
	if not nav.present() or not nav.reserved().is_empty():
		return false
	var owner := nav.owner()
	if not (owner.is_empty() or owner.begins_with("life:")):
		return false
	if nav.has_target():
		return false
	if region_of(node.global_position) != region_of(pony.global_position):
		return false
	return node.global_position.distance_to(pony.global_position) <= POLICY.STANDING_RANGE_M


## Ask her to stand only when she is not already heading there.
func ensure_stand(body: Body) -> void:
	if body == null:
		return
	if body.posture() == "stand":
		return
	body.request_posture("stand")


## Claim the navigator for a request route and return its previous state:
## `{nav, owner, wander, limit, pace}`, or `{}` when she has no navigator.
func claim_nav(pony: Node3D, token: String) -> Dictionary:
	if not is_instance_valid(pony):
		return {}
	var nav := WORLD.navigator(pony)
	var found := nav.node()
	if found == null:
		return {}
	var before := {
		"nav": found,
		"owner": nav.owner(),
		"wander": nav.wander(),
		"limit": nav.speed_limit(),
		"pace": nav.pace_target(),
	}
	nav.stay()
	nav.set_owner(token)
	nav.set_wander(false)
	nav.set_speed_limit(INF)
	nav.set_pace_target(-1.0)
	return before


func nav_owned(pony: Node3D, token: String) -> bool:
	var nav := WORLD.navigator(pony)
	return nav.present() and nav.owner() == token


func nav_has_target(pony: Node3D) -> bool:
	return WORLD.navigator(pony).has_target()


func stay(pony: Node3D) -> void:
	WORLD.navigator(pony).stay()


## Hand the navigator back. The owner is restored only when the route still owns it; the wander,
## speed and pace values are always restored.
func release_nav(pony: Node3D, token: String, prev_owner: String, prev_wander: bool,
		prev_limit: float, prev_pace: float) -> void:
	var nav := WORLD.navigator(pony)
	if not nav.present():
		return
	if nav.owner() == token:
		nav.set_owner(prev_owner)
	nav.set_wander(prev_wander)
	if not is_nan(prev_limit):
		nav.set_speed_limit(prev_limit)
	if not is_nan(prev_pace):
		nav.set_pace_target(prev_pace)


## Restore the route claim's speed and pace overrides before the lock hands her to the act.
func restore_limits(pony: Node3D, limit: float, pace: float) -> void:
	var nav := WORLD.navigator(pony)
	if not nav.present():
		return
	if not is_nan(limit):
		nav.set_speed_limit(limit)
	if not is_nan(pace):
		nav.set_pace_target(pace)


## The bed under her own body, resolved to the real mattress; the cuddle option's place.
func bed_under(pony: Node3D) -> Node3D:
	if not is_instance_valid(pony):
		return null
	var exclude := (pony as CollisionObject3D).get_rid() if pony is CollisionObject3D else RID()
	return WORLD.bed_under(pony.global_position, exclude)


## True while she is in an active cuddle, which is the only source of the cuddle option.
func cuddle_active(pony: Node3D) -> bool:
	if not is_instance_valid(pony):
		return false
	if pony.has_meta("cuddle_active"):
		return true
	if not pony.has_meta("cuddle_session"):
		return false
	var session: Variant = pony.get_meta("cuddle_session")
	if session == null or not is_instance_valid(session):
		return false
	if bool(session.get("enabled")):
		return true
	var blend: Variant = session.get("blend")
	return blend != null and float(blend) > 0.01


## The nearest free bed within reach, as `{bed, rest, front, distance}` or `{}`.
func find_bed_for(pony: Node3D) -> Dictionary:
	var node := WORLD.player_rig()
	if not is_instance_valid(node) or not is_instance_valid(pony):
		return {}
	var own := player_bed_node()
	if own != null:
		var own_row := bed_row(own, pony, node)
		if not own_row.is_empty():
			return own_row
	var best: Dictionary = {}
	var best_distance := POLICY.BED_SEARCH_M
	for bed: Node3D in beds_near(node):
		var row := bed_row(bed, pony, node)
		if row.is_empty():
			continue
		var distance := float(row.get("distance", POLICY.BED_SEARCH_M))
		if distance < best_distance:
			best_distance = distance
			best = row
	return best


## The bed the player is already on, through his couch's rest view.
func player_bed_node() -> Node3D:
	var seat := PlayerBody.bound().seat()
	if not is_instance_valid(seat) or not seat.has_meta("couch"):
		return null
	var couch: Variant = seat.get_meta("couch")
	if not is_instance_valid(couch):
		return null
	return WORLD.bed(couch).rest_bed()


## Every loaded bed near Anon: the `couches` group beds and the house's mattress tops.
func beds_near(node: Node3D) -> Array:
	var found: Array = []
	var seen: Dictionary = {}
	if node.is_inside_tree():
		for item: Variant in node.get_tree().get_nodes_in_group("couches"):
			if not is_instance_valid(item) or not (item as Node).has_method("rest_word"):
				continue
			if WORLD.bed(item).rest_word() != "bed":
				continue
			var bed := WORLD.bed(item).rest_bed()
			if bed != null and not seen.has(bed.get_instance_id()):
				seen[bed.get_instance_id()] = true
				found.append(bed)
	var house := WORLD.house_at(node.global_position)
	if house != null:
		for child: Node in house.find_children("*", "Node3D", true, false):
			if not child.has_meta("mattress_top") and not child.has_meta("soft_support"):
				continue
			if seen.has(child.get_instance_id()):
				continue
			seen[child.get_instance_id()] = true
			found.append(child)
	return found


## One bed row: readable, in range, same floor and region, with a free seat and a front spot.
func bed_row(bed: Node3D, pony: Node3D, node: Node3D) -> Dictionary:
	if not is_instance_valid(bed) or not bed.is_inside_tree():
		return {}
	var at := bed.global_position
	if at.distance_to(node.global_position) > POLICY.BED_SEARCH_M:
		return {}
	if absf(at.y - node.global_position.y) > 1.5:
		return {}
	if region_of(at) != region_of(node.global_position):
		return {}
	var rest: Variant = bed.get_meta("bed_rest") if bed.has_meta("bed_rest") else null
	if not is_instance_valid(rest):
		rest = WORLD.bed(bed).stock_rest()
	if not is_instance_valid(rest):
		return {}
	var view := WORLD.bed(rest)
	view.refresh()
	if not view.fits() or view.has_guest() or view.sleeper() != null:
		return {}
	if bool(WORLD.bed_occupied(bed, pony)):
		return {}
	var front := view.front(pony)
	if not front.is_finite():
		return {}
	return {
		"bed": bed, "rest": rest, "front": front,
		"distance": at.distance_to(node.global_position),
	}


## The plain placement facts for one mare: a cuddle bed under her, a free bed near Anon with its
## front spot, and a free standing approach. One pass answers every option.
func placement_for(pony: Node3D) -> POSE_OPTIONS.Placement:
	var out := POSE_OPTIONS.Placement.new()
	if not is_instance_valid(pony):
		return out
	var node := WORLD.player_rig()
	if cuddle_active(pony):
		var under := bed_under(pony)
		if is_instance_valid(under):
			out.cuddle = true
			out.cuddle_bed = under
	var found := find_bed_for(pony)
	if not found.is_empty():
		out.bed = found.get("bed")
		out.bed_front = found.get("front")
	if is_instance_valid(node) and can_approach(pony):
		out.standing_free = true
	return out
