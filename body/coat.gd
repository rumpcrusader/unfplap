extends RefCounted
## The coat query and the flank patch it reads: the nearest point and outward normal on her coat
## for a hand, and the posed patch's frame, points and triangles. One passive view on the body
## handle; it resolves the current node at use and follows a retarget without a rebind.

const World := preload("../world/api.gd")
const BodyPhysical := preload("physical.gd")

var _owner_ref: WeakRef = null


## One coat query answer: the point, its outward normal, and which surface answered it.
class Contact extends RefCounted:
	var point := Vector3.INF
	var normal := Vector3.UP
	var source := "fallback"


## The nearest posed flank face, refined onto its triangle.
class FlankContact extends RefCounted:
	var point := Vector3.ZERO
	var normal := Vector3.UP
	var local := Vector3.ZERO


## One touch-body hull entry, parsed from the game's own dictionary.
class TouchEntry extends RefCounted:
	var region := ""
	var world := Transform3D.IDENTITY
	var a := Vector3.ZERO
	var b := Vector3.ZERO
	var r := 0.0


## The nearest hull to a point, filtered by region.
class TouchHit extends RefCounted:
	var hit := false
	var entry: TouchEntry = null
	var distance := 0.0
	var local := Vector3.ZERO
	var normal := Vector3.UP


## The answer a query gives when the body cannot answer: the asked point and its hint, unchanged.
static func empty(point: Vector3, outward_hint: Vector3) -> Contact:
	var out := Contact.new()
	out.point = point
	out.normal = outward_hint
	return out


## `body` is the owning Body/PlayerBody; stored weakly so the pair can collect.
func _init(body: RefCounted) -> void:
	_owner_ref = weakref(body)


## The owning handle, or null once it was collected. The public members stay typed; this internal
## read is the only Variant the view keeps.
func _owner() -> Variant:
	return _owner_ref.get_ref() if _owner_ref != null else null


## The owning handle's physical sub-view, or null once the handle is collected.
func _physical() -> BodyPhysical:
	var body: Variant = _owner()
	return body.physical() if body != null else null


## The current body node, or null when the handle is gone or unbound.
func _node() -> Node3D:
	var body: Variant = _owner()
	return body.node() if body != null else null


## The raw flank patch node, or null when the current body carries none.
func _flank() -> Node:
	var node := _node()
	return node.get_node_or_null("FlankTouch") if node != null else null


## The typed flank view of the current body, or null when the patch is gone.
func _flank_view() -> World.Flank:
	var physical := _physical()
	return physical.flank() if physical != null else null


## The typed touch-body view, or null when the current body carries none.
func _touch() -> World.Flank:
	var physical := _physical()
	return physical.touch() if physical != null else null


## The posed skeleton, or null when the body is gone or carries none.
func _skeleton() -> Skeleton3D:
	var body: Variant = _owner()
	if body == null:
		return null
	var view: Variant = body.pony()
	return view.skeleton() as Skeleton3D if view != null else null


## Her coat's nearest point and normal for a palm: the flank patch first, then the body hulls.
## The region lists are the caller's coat policy: ignored region prefixes, and the allowed set.
func contact(point: Vector3, outward_hint: Vector3, ignore: Array[String] = [],
		regions: Array[String] = []) -> Contact:
	var out := Contact.new()
	out.point = point
	out.normal = outward_hint
	var body: Variant = _owner()
	if body == null or not body.live():
		return out
	var outward := outward_hint.normalized()
	if outward.length_squared() < 0.5:
		outward = body.basis().x.normalized()
	out.normal = outward
	var physical := _physical()
	var flank := physical.flank_node() if physical != null else null
	var flank_view := physical.flank() if physical != null else null
	if flank != null and flank_view != null and regions.is_empty():
		var surface: Variant = _surface_of(flank)
		var at := _frame_of(flank)
		var sk := _skeleton()
		if surface != null and surface.has_method("contact") and at.is_finite():
			var local_point: Vector3 = at.affine_inverse() * point
			var reach := _radii_of(flank).z
			# The flank patch only covers the cheek. Skip its skinning and query when the point is
			# outside the last posed bounds, so a shoulder caress goes straight to the hulls.
			var bounds: Variant = surface.get("bounds")
			var near_flank := not bounds is AABB or not (bounds as AABB).has_volume() \
				or (bounds as AABB).grow(reach + 0.02).has_point(local_point)
			if near_flank:
				if surface.has_method("update_pose") and sk != null:
					flank_view.update_surface(surface, sk, at)
				var local_palm: Vector3 = (at.basis.inverse() * -outward).normalized()
				var hit := _refine(flank_view, flank, local_point, local_palm)
				if hit != null:
					var hit_world: Vector3 = at * hit.point
					var hit_normal: Vector3 = (at.basis.inverse().transposed() \
						* hit.normal).normalized()
					if hit_normal.dot(outward) < 0.0:
						hit_normal = -hit_normal
					out.point = hit_world
					out.normal = hit_normal
					out.source = "flank"
					return out
	var touch := _touch()
	if touch == null:
		return out
	var near := _nearest_touch(touch, point, ignore, regions)
	if near.hit and near.entry != null:
		var hit_normal: Vector3 = (near.entry.world.basis * near.normal).normalized()
		var distance := near.distance
		if hit_normal.dot(outward) < 0.0:
			hit_normal = -hit_normal
			distance = -distance
		out.point = point - hit_normal * distance
		out.normal = hit_normal
		out.source = "hull"
	return out


## Keep a genuine coat normal: a torso radial tilts the palm off the surface and presses its heel
## in, so a hint that already agrees with the coat wins over the radial.
func stable_outward(point: Vector3, hint: Vector3, use_radial: bool = true) -> Vector3:
	var body: Variant = _owner()
	if body == null or not body.live() or not use_radial:
		return hint.normalized()
	var wanted := hint.normalized()
	if wanted.length_squared() < 0.5:
		return _radial_outward(point, hint)
	var radial := _radial_outward(point, hint)
	if radial.length_squared() < 0.5:
		return wanted
	return radial if wanted.dot(radial) < 0.1 else wanted


## The posed patch frame, in world space; the node transform when the patch carries no pose frame.
func frame() -> Transform3D:
	return _frame_of(_flank())


## The patch node's own world transform, the space its authored points are written in.
func transform() -> Transform3D:
	var flank := _flank()
	return flank.global_transform if is_instance_valid(flank) else Transform3D.IDENTITY


## The patch's hull centres, one per hull, in the patch frame.
func centers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var flank := _flank()
	if not is_instance_valid(flank):
		return out
	var value: Variant = flank.get("centers")
	if not value is Array:
		return out
	for centre: Variant in (value as Array):
		if centre is Vector3:
			out.append(centre)
	return out


## The patch's hull normals, one per hull, in the patch frame.
func normals() -> Array[Vector3]:
	var out: Array[Vector3] = []
	var flank := _flank()
	if not is_instance_valid(flank):
		return out
	var value: Variant = flank.get("normals")
	if not value is Array:
		return out
	for normal: Variant in (value as Array):
		if normal is Vector3:
			out.append(normal)
	return out


## True while her body carries the patch node.
func present() -> bool:
	return is_instance_valid(_flank())


## True while the patch keeps a surface to query.
func has_surface() -> bool:
	return _surface_of(_flank()) != null


## The posed patch's triangle corners, or empty when it has no surface.
func faces() -> PackedVector3Array:
	var surface: Variant = _surface_of(_flank())
	if surface == null:
		return PackedVector3Array()
	var value: Variant = surface.get("faces")
	return value if value is PackedVector3Array else PackedVector3Array()


## The posed patch's triangle normals, or empty when it has no surface.
func vertex_normals() -> PackedVector3Array:
	var surface: Variant = _surface_of(_flank())
	if surface == null:
		return PackedVector3Array()
	var value: Variant = surface.get("vertex_normals")
	return value if value is PackedVector3Array else PackedVector3Array()


## Skin the patch to the posed skeleton before its faces are read.
func update_pose() -> void:
	var flank := _flank()
	var surface: Variant = _surface_of(flank)
	var view := _flank_view()
	if view == null or surface == null or not surface.has_method("update_pose"):
		return
	var sk := _skeleton()
	if sk == null:
		return
	view.update_surface(surface, sk, _frame_of(flank))


## Refine a patch-local point onto its real triangle so the palm normal follows the coat; null
## without a patch.
func contact_local(local_point: Vector3, local_normal: Vector3) -> FlankContact:
	return _refine(_flank_view(), _flank(), local_point, local_normal)


## True while the patch can take the stock jiggle hit.
func impact_ready() -> bool:
	var flank := _flank()
	return is_instance_valid(flank) and flank.has_method("impact")


## The stock jiggle hit at one patch hull.
func impact(index: int, at: Vector3, strength: float) -> void:
	var view := _flank_view()
	if view != null:
		view.impact(index, at, strength)


## The outward direction from her torso axis at a point, a share of her scale above the root.
## Empty when the point sits on the axis.
func _radial_outward(point: Vector3, hint: Vector3) -> Vector3:
	var body: Variant = _owner()
	if body == null or not body.live():
		return hint.normalized()
	var scale := clampf(body.scale(), 0.8, 1.6)
	var centre: Vector3 = body.position() + Vector3.UP * (0.55 * scale)
	var radial: Vector3 = point - centre
	if radial.length_squared() < 0.001:
		return Vector3.ZERO
	return radial.normalized()


## The contact query's shared refinement, given the patch view and node it must read.
func _refine(view: World.Flank, flank: Node, local_point: Vector3,
		local_normal: Vector3) -> FlankContact:
	var surface: Variant = _surface_of(flank)
	if view == null or surface == null or not surface.has_method("contact"):
		return null
	var reach := 0.10
	var radii := _radii_of(flank)
	if radii.z > 0.0:
		reach = radii.z
	var raw := view.surface_contact(surface, local_point, -local_normal, reach)
	if raw.is_empty():
		return null
	var raw_point: Variant = raw.get("position")
	var raw_normal: Variant = raw.get("normal")
	if not raw_point is Vector3 or not raw_normal is Vector3:
		return null
	var out := FlankContact.new()
	out.point = raw_point
	out.normal = (raw_normal as Vector3).normalized()
	return out


## The patch's surface object, or null when it has none.
func _surface_of(flank: Node) -> Variant:
	if not is_instance_valid(flank):
		return null
	return flank.get("surface")


## The patch's three radii, in the patch frame.
func _radii_of(flank: Node) -> Vector3:
	if not is_instance_valid(flank):
		return Vector3.ZERO
	var value: Variant = flank.get("radii")
	return value if value is Vector3 else Vector3.ZERO


## The posed patch frame, or its node transform when it carries no finite pose frame.
func _frame_of(flank: Node) -> Transform3D:
	if not is_instance_valid(flank):
		return Transform3D.IDENTITY
	var value: Variant = flank.get("frame")
	if value is Transform3D and (value as Transform3D).is_finite():
		return value
	return flank.global_transform


## The nearest hull, filtered by the regions the caller ignores and allows.
func _nearest_touch(touch: World.Flank, point: Vector3, ignore: Array[String],
		allowed: Array[String]) -> TouchHit:
	var out := TouchHit.new()
	var near: Dictionary = touch.touch_nearest(point)
	var entry := _entry_of(near.get("entry"))
	if ignore.is_empty() and allowed.is_empty():
		if entry != null:
			_fill_hit(out, near, entry)
		return out
	if entry != null and not _region_ignored(entry.region, ignore) \
			and _region_allowed(entry.region, allowed):
		_fill_hit(out, near, entry)
		return out
	var best_distance := INF
	for value: Variant in touch.touch_entries():
		var parsed := _entry_of(value)
		if parsed == null:
			continue
		if _region_ignored(parsed.region, ignore) or not _region_allowed(parsed.region, allowed):
			continue
		var local: Vector3 = parsed.world.affine_inverse() * point
		var ab := parsed.b - parsed.a
		var t := clampf((local - parsed.a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		var away := local - (parsed.a + ab * t)
		var distance := away.length() - parsed.r
		if distance < best_distance:
			best_distance = distance
			out.hit = true
			out.entry = parsed
			out.distance = distance
			out.local = local
			out.normal = away.normalized() if away.length() > 0.000001 else Vector3.UP
	return out


## Copy the game's nearest answer onto the typed hit.
func _fill_hit(out: TouchHit, near: Dictionary, entry: TouchEntry) -> void:
	out.hit = true
	out.entry = entry
	out.distance = float(near.get("distance", 0.0))
	var local: Variant = near.get("local")
	if local is Vector3:
		out.local = local
	var normal: Variant = near.get("normal")
	if normal is Vector3:
		out.normal = normal


## One hull entry parsed from the game's own dictionary; null for anything else.
func _entry_of(value: Variant) -> TouchEntry:
	if not value is Dictionary:
		return null
	var entry: Dictionary = value
	var out := TouchEntry.new()
	out.region = str(entry.get("region", ""))
	var world: Variant = entry.get("world")
	if world is Transform3D:
		out.world = world
	out.a = entry.get("a", Vector3.ZERO)
	out.b = entry.get("b", Vector3.ZERO)
	out.r = float(entry.get("r", 0.0))
	return out


## True while a region is one of the prefixes the caller ignores.
func _region_ignored(region: String, ignore: Array[String]) -> bool:
	if ignore.is_empty():
		return false
	var name := region.to_lower()
	for value: String in ignore:
		var prefix := value.to_lower()
		if name == prefix or name.begins_with(prefix + "_"):
			return true
	return false


## True while a region is in the caller's allowed set; an empty set allows every region.
func _region_allowed(region: String, allowed: Array[String]) -> bool:
	if allowed.is_empty():
		return true
	var name := region.to_lower()
	for value: String in allowed:
		var wanted := value.to_lower()
		if name == wanted:
			return true
		if wanted == "head" and name.begins_with("head_"):
			return true
	return false
