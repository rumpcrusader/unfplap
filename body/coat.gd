extends RefCounted
## The coat query and the flank patch it reads: the nearest point and outward normal on her coat
## for a hand, and the posed patch's frame, points and triangles. One passive view on the body
## handle; it resolves the current node at use and follows a retarget without a rebind.

const BodyPhysical := preload("physical.gd")
const BodyFlank := preload("flank.gd")
const GameFlank := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")
const GameSurface := preload("res://world/characters/hybrid_mare/flank_surface.gd")
const COAT_SURFACE := preload("coat_surface.gd")

## The coat neighbourhood the fit reads its radius from, in rest-space metres.
const FIT_RADIUS_M := 0.06
## The radius scan bounds; a patch flatter than the cap is treated as a plane.
const MIN_RADIUS_M := 0.03
const MAX_RADIUS_M := 1.0
const SCAN_STEPS := 24
const REFINE_STEPS := 8
## Faces on the far side of a thin part are not the same coat.
const MIN_NORMAL_DOT := 0.5
## An authored area farther than this from the coat is a miss for this body, not a fit elsewhere.
const MAX_DISTANCE_M := 0.06
## How far a point can miss once mapped onto a body these areas did not come from.
const REMAPPED_DISTANCE_M := 0.12
## A remapped point that misses by more than this is the wrong region of a different body, not a
## local snap: reject it so the path falls back instead of placing the palm on a bad sphere.
const REMAPPED_SNAP_M := 0.035
## The fewest coat vertices a sphere needs; fewer is a flat patch with no curvature to fit.
const MIN_FIT_VERTICES := 4
const CACHE_LIMIT := 32

## The fits are keyed by skin and authored point, so one cache serves every body that shares them.
static var _cache: Dictionary = {}
static var _order: Array = []

var _owner_ref: WeakRef = null
## The coat and outline material/mesh pairs another owner follows, re-added on demand.
var _targets: Array[Target] = []
## The resolved coat mesh per region. The model walk is cold but the caress fit is hot, so the
## resolution is kept until a retarget or a same-body form revision drops it.
var _surfaces: Dictionary[String, COAT_SURFACE.CoatMesh] = {}


## One coat or outline material and the mesh it draws, registered by another owner.
class Target extends RefCounted:
	var material: ShaderMaterial
	var mesh: MeshInstance3D

	func _init(material_in: ShaderMaterial, mesh_in: MeshInstance3D) -> void:
		material = material_in
		mesh = mesh_in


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


## One bone influence of a fitted coat vertex.
class CoatInfluence extends RefCounted:
	var bone_name := ""
	var bind := Transform3D.IDENTITY
	var weight := 0.0

	func _init(name := "", bind_pose := Transform3D.IDENTITY, amount := 0.0) -> void:
		bone_name = name
		bind = bind_pose
		weight = amount


## One fitted rest-space coat sphere.
class CoatPrimitive extends RefCounted:
	var center := Vector3.ZERO
	var normal := Vector3.UP
	var radius := 0.0
	var influences: Array[CoatInfluence] = []
	var residual_mm := 0.0
	var snap_mm := 0.0


## One fitted rest-space coat sphere with its influence names resolved onto a skeleton's bones.
class BoundPrimitive extends RefCounted:
	var skeleton: Skeleton3D = null
	var center := Vector3.ZERO
	var normal := Vector3.UP
	var radius := 0.0
	var bones: PackedInt32Array = PackedInt32Array()
	var binds: Array[Transform3D] = []
	var weights: PackedFloat32Array = PackedFloat32Array()


## One fitted coat sphere skinned onto the posed body, in world space.
class SkinnedPrimitive extends RefCounted:
	var position := Vector3.INF
	var center := Vector3.ZERO
	var radius := 0.0
	var normal := Vector3.UP


## One triangle search answer in the patch frame; a false `hit` means no face answered.
class FlankHit extends RefCounted:
	var hit := false
	var point := Vector3.ZERO
	var normal := Vector3.ZERO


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
func _flank_view() -> BodyFlank:
	var physical := _physical()
	return physical.flank() if physical != null else null


## The typed touch-body view, or null when the current body carries none.
func _touch() -> BodyFlank:
	var physical := _physical()
	return physical.touch() if physical != null else null


## The posed skeleton, or null when the body is gone or carries none.
func _skeleton() -> Skeleton3D:
	var body: Variant = _owner()
	if body == null:
		return null
	return body.skeleton() as Skeleton3D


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
		var surface := _surface_of(flank)
		var at := _frame_of(flank)
		var sk := _skeleton()
		if surface != null and at.is_finite():
			var local_point: Vector3 = at.affine_inverse() * point
			var reach := _radii_of(flank).z
			# The flank patch only covers the cheek. Skip its skinning and query when the point is
			# outside the last posed bounds, so a shoulder caress goes straight to the hulls.
			var bounds := surface.bounds
			var near_flank := not bounds.has_volume() \
				or bounds.grow(reach + 0.02).has_point(local_point)
			if near_flank:
				if sk != null:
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


## The mesh and skeleton one coat region is read from: the game's head on the head region, her
## drawn coat everywhere else; null when the body carries no such mesh.
func mesh(region: String) -> COAT_SURFACE.CoatMesh:
	var node := _node()
	if node == null:
		_surfaces.clear()
		return null
	var cached: COAT_SURFACE.CoatMesh = _surfaces.get(region)
	if _surface_live(cached, region):
		return cached
	var found := _resolve_mesh(node, region)
	if found == null:
		_surfaces.erase(region)
		return null
	_surfaces[region] = found
	return found


## Resolve one region without consulting the memo.
func _resolve_mesh(node: Node3D, region: String) -> COAT_SURFACE.CoatMesh:
	if region == "head":
		var head: Variant = node.get("head")
		if head == null:
			return null
		var model: Variant = head.get("model")
		var sk: Variant = head.get("skeleton")
		if not is_instance_valid(model) or not sk is Skeleton3D:
			return null
		var found := (model as Node).find_child("Head", true, false) as MeshInstance3D
		if found == null:
			return null
		var out := COAT_SURFACE.CoatMesh.new()
		out.mesh = found
		out.skeleton = sk
		out.surface = -1
		return out
	return COAT_SURFACE.resolve(node)


## True while a memoized region still answers for the presented body. The body coat is visible-only
## in `resolve`, so a mesh the LOD hid must be resolved again; the head region is not LOD-gated.
func _surface_live(found: COAT_SURFACE.CoatMesh, region: String) -> bool:
	if found == null or not is_instance_valid(found.mesh) \
			or not is_instance_valid(found.skeleton) or found.mesh.mesh == null:
		return false
	return region == "head" or found.mesh.is_visible_in_tree()


## Drop the region memo; a retarget or a same-body form revision calls this.
func _clear_surfaces() -> void:
	_surfaces.clear()


## The sphere a placed palm rides, fitted to the nearest coat vertices; cached per skin and point.
## `max_distance` is the caller's reach: an authored point's own miss, or a remapped point's.
func primitive(region: String, position: Vector3, max_distance: float) -> CoatPrimitive:
	var found := mesh(region)
	if found == null:
		return null
	var body_mesh: MeshInstance3D = found.mesh
	var sk: Skeleton3D = found.skeleton
	if not is_instance_valid(body_mesh) or body_mesh.mesh == null or body_mesh.skin == null \
			or not is_instance_valid(sk):
		return null
	# The skin carries the bind poses, so a fit serves one pony, not every pony sharing the mesh.
	var key := "%d|%s|%d|%d|%d" % [body_mesh.skin.get_instance_id(), region,
		int(round(position.x * 1000.0)), int(round(position.y * 1000.0)),
		int(round(position.z * 1000.0))]
	if _cache.has(key):
		return _cache[key]
	var fitted := _fit(body_mesh, sk, position, found.surface, max_distance)
	if fitted == null:
		return null
	_cache[key] = fitted
	_order.append(key)
	while _order.size() > CACHE_LIMIT:
		_cache.erase(_order.pop_front())
	return fitted


## Resolve one fitted primitive's influence names onto a skeleton's bones, so a cached fit serves
## every pony that shares the skin. An influence this skeleton does not carry is dropped; when none
## resolves the primitive cannot ride this body at all, and that answers null.
static func bind_primitive(primitive: CoatPrimitive, skeleton: Skeleton3D) -> BoundPrimitive:
	if primitive == null or not is_instance_valid(skeleton):
		return null
	var out := BoundPrimitive.new()
	out.skeleton = skeleton
	out.center = primitive.center
	out.normal = primitive.normal
	out.radius = primitive.radius
	for influence: CoatInfluence in primitive.influences:
		if influence == null:
			continue
		var bone := skeleton.find_bone(influence.bone_name)
		if bone < 0:
			continue
		out.bones.append(bone)
		out.binds.append(influence.bind)
		out.weights.append(influence.weight)
	if out.bones.is_empty():
		return null
	return out


## Skin one bound primitive into `out`: every influence moves the rest sphere through its bone's
## current pose and the weighted results are combined, so the sphere follows a bend instead of a
## rigid parent. The skeleton's world basis supplies the presented scale, which keeps a body shown
## smaller than its rig on the coat it is wearing. The surface point the palm rides is the answer;
## a record with nothing to skin answers position INF.
static func skin_primitive_into(bound: BoundPrimitive, out: SkinnedPrimitive) -> void:
	if out == null:
		return
	out.position = Vector3.INF
	out.center = Vector3.ZERO
	out.radius = 0.0
	out.normal = Vector3.UP
	if bound == null or not is_instance_valid(bound.skeleton) or bound.bones.is_empty():
		return
	var base := bound.skeleton.global_transform
	var center := Vector3.ZERO
	var normal := Vector3.ZERO
	for i in bound.bones.size():
		if i >= bound.binds.size() or i >= bound.weights.size():
			continue
		var bone := bound.bones[i]
		if bone < 0 or bone >= bound.skeleton.get_bone_count():
			continue
		var posed: Transform3D = base * bound.skeleton.get_bone_global_pose(bone) * bound.binds[i]
		center += (posed * bound.center) * bound.weights[i]
		normal += (posed.basis * bound.normal) * bound.weights[i]
	if normal.length_squared() < 0.000001:
		normal = Vector3.UP
	normal = normal.normalized()
	var size := base.basis.get_scale().x
	out.center = center
	out.normal = normal
	out.radius = bound.radius * size
	out.position = center + normal * out.radius


## Skin one bound primitive, allocating the answer record.
static func skin_primitive(bound: BoundPrimitive) -> SkinnedPrimitive:
	var out := SkinnedPrimitive.new()
	skin_primitive_into(bound, out)
	return out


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


## The patch's hulls are in the patch's own order, not a hand's side: the left cheek is hull 0 and
## the right is hull 1. The centre is patch-local, INF when that hull is absent.
func cheek_local_centre(side_key: String) -> Vector3:
	var index := _cheek_index(side_key)
	var hulls := centers()
	if index < 0 or index >= hulls.size():
		return Vector3.INF
	return hulls[index]


## The same hull's normal in the patch frame; empty when the hull carries none.
func cheek_local_normal(side_key: String) -> Vector3:
	var index := _cheek_index(side_key)
	var hulls := normals()
	if index < 0 or index >= hulls.size():
		return Vector3.ZERO
	return hulls[index]


## One cheek's hull centre mapped through the posed patch frame; INF when the hull is absent.
func cheek_centre(side_key: String) -> Vector3:
	var local := cheek_local_centre(side_key)
	return frame() * local if local.is_finite() else Vector3.INF


## One cheek's hull normal in world space. The covector transform keeps it square to the coat under
## the frame's scale; an absent or empty hull normal answers UP.
func cheek_normal(side_key: String) -> Vector3:
	var local := cheek_local_normal(side_key)
	if not local.is_finite() or local.length_squared() < 0.5:
		return Vector3.UP
	var out := (frame().basis.inverse().transposed() * local).normalized()
	return out if out.length_squared() > 0.5 else Vector3.UP


## The patch's own hull order for a cheek key.
func _cheek_index(side_key: String) -> int:
	if side_key == "left":
		return 0
	if side_key == "right":
		return 1
	return -1


## True while her body carries the patch node.
func present() -> bool:
	return is_instance_valid(_flank())


## True while the patch keeps a surface to query.
func has_surface() -> bool:
	return _surface_of(_flank()) != null


## The posed patch's triangle corners, or empty when it has no surface.
func faces() -> PackedVector3Array:
	var surface := _surface_of(_flank())
	return surface.faces if surface != null else PackedVector3Array()


## The posed patch's triangle normals, or empty when it has no surface.
func vertex_normals() -> PackedVector3Array:
	var surface := _surface_of(_flank())
	return surface.vertex_normals if surface != null else PackedVector3Array()


## Skin the patch to the posed skeleton before its faces are read.
func update_pose() -> void:
	var flank := _flank()
	var surface := _surface_of(flank)
	var view := _flank_view()
	if view == null or surface == null:
		return
	var sk := _skeleton()
	if sk == null:
		return
	view.update_surface(surface, sk, _frame_of(flank))


## Register the coat and outline targets another owner follows. The body re-adds them whenever the
## stock patch rebuilds its jiggle targets; false without a patch or a valid target.
func add_targets(pairs: Array[Target]) -> bool:
	_targets.clear()
	for target: Target in pairs:
		if target != null and target.material != null and target.mesh != null:
			_targets.append(target)
	return refresh_targets()


## Re-add the registered targets to the stock patch's target list; false when nothing is
## registered or the patch is absent.
func refresh_targets() -> bool:
	var flank := _flank()
	if flank == null:
		return false
	# The stock patch exposes no public jiggle-target registration, so reading its private target
	# table stays isolated here until one exists.
	var typed := flank as GameFlank
	if typed == null:
		return false
	var targets: Variant = typed._jiggle_targets
	if not targets is Array:
		return false
	for target: Target in _targets:
		var found := false
		for live: Variant in targets as Array:
			if live is Array and not (live as Array).is_empty() \
					and (live as Array)[0] == target.material:
				found = true
				break
		if not found:
			(targets as Array).append([target.material, target.mesh])
	return not _targets.is_empty()


## Drop the registered pairs; the next owner registers its own. The region memo is dropped with
## them because a different presented body may draw another coat.
func clear_targets() -> void:
	_targets.clear()
	_clear_surfaces()


## Refine a patch-local point onto its real triangle so the palm normal follows the coat; null
## without a patch.
func contact_local(local_point: Vector3, local_normal: Vector3) -> FlankContact:
	return _refine(_flank_view(), _flank(), local_point, local_normal)


## Query the posed flank patch for the point under a world target: the winning triangle is refined
## so the palm normal follows the coat, and the body hulls are the caller's own fallback. Null
## without a surface or a finite posed frame.
func nearest_flank_contact(world_point: Vector3) -> FlankContact:
	if not has_surface():
		return null
	var at := frame()
	if not at.is_finite():
		return null
	update_pose()
	var faces := faces()
	var normals := vertex_normals()
	if faces.is_empty() or normals.is_empty():
		return null
	var local := at.affine_inverse() * world_point
	var hit := closest_flank_hit(faces, normals, local)
	if not hit.hit:
		return null
	var local_point := hit.point
	var local_normal := hit.normal
	if local_normal.length_squared() < 0.5:
		local_normal = Vector3.UP
	var refined := contact_local(local_point, local_normal)
	if refined != null:
		local_point = refined.point
		local_normal = refined.normal
	var out := FlankContact.new()
	out.point = at * local_point
	out.normal = (at.basis.inverse().transposed() * local_normal).normalized()
	var toward_hand := world_point - out.point
	if toward_hand.length_squared() > 0.0001 and out.normal.dot(toward_hand) < 0.0:
		out.normal = -out.normal
	out.local = local_point
	return out


## The nearest posed flank triangle to a patch-local point, with the face's barycentric normal.
## The search is exact over the whole triangle (Ericson), so a palm above an edge or a corner gets
## the true closest point instead of a projection behind the face; a face with no usable normals
## answers its geometric one.
static func closest_flank_hit(faces: PackedVector3Array, normals: PackedVector3Array,
		point: Vector3) -> FlankHit:
	var out := FlankHit.new()
	if faces.size() < 3:
		return out
	var best := INF
	var triangles := int(faces.size() / 3.0)
	for triangle: int in triangles:
		var i := triangle * 3
		var a := faces[i]
		var b := faces[i + 1]
		var c := faces[i + 2]
		var closest := _closest_on_triangle(a, b, c, point)
		var distance := closest.distance_squared_to(point)
		if distance >= best:
			continue
		best = distance
		out.hit = true
		out.point = closest
		var barycentric := _triangle_barycentric(a, b, c, closest)
		var normal := Vector3.ZERO
		if normals.size() >= i + 3:
			normal = normals[i] * barycentric.x + normals[i + 1] * barycentric.y \
				+ normals[i + 2] * barycentric.z
		if normal.length_squared() < 0.0001:
			normal = (b - a).cross(c - a)
		out.normal = normal.normalized()
	return out


## Closest point on triangle ABC to P, from Real-Time Collision Detection (Ericson).
static func _closest_on_triangle(a: Vector3, b: Vector3, c: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	return a + ab * (vb * denominator) + ac * (vc * denominator)


static func _triangle_barycentric(a: Vector3, b: Vector3, c: Vector3, p: Vector3) -> Vector3:
	var v0 := b - a
	var v1 := c - a
	var v2 := p - a
	var d00 := v0.dot(v0)
	var d01 := v0.dot(v1)
	var d11 := v1.dot(v1)
	var d20 := v2.dot(v0)
	var d21 := v2.dot(v1)
	var denominator := d00 * d11 - d01 * d01
	if absf(denominator) < 0.0000001:
		return Vector3(1.0, 0.0, 0.0)
	var v := (d11 * d20 - d01 * d21) / denominator
	var w := (d00 * d21 - d01 * d20) / denominator
	return Vector3(1.0 - v - w, v, w)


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
func _refine(view: BodyFlank, flank: Node, local_point: Vector3,
		local_normal: Vector3) -> FlankContact:
	var surface := _surface_of(flank)
	if view == null or surface == null:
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


## The patch's surface object, or null when it has none or carries another script.
func _surface_of(flank: Node) -> GameSurface:
	var typed := flank as GameFlank
	return typed.surface as GameSurface if typed != null else null


## The patch's three radii, in the patch frame.
func _radii_of(flank: Node) -> Vector3:
	var typed := flank as GameFlank
	return typed.radii if typed != null else Vector3.ZERO


## The posed patch frame, or its node transform when it carries no finite pose frame.
func _frame_of(flank: Node) -> Transform3D:
	var typed := flank as GameFlank
	if typed != null and typed.frame.is_finite():
		return typed.frame
	var raw := flank as Node3D
	return raw.global_transform if raw != null else Transform3D.IDENTITY


## The nearest hull, filtered by the regions the caller ignores and allows.
func _nearest_touch(touch: BodyFlank, point: Vector3, ignore: Array[String],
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


## Fit one sphere to the coat around `position`; the nearest vertex fixes the normal and skin.
static func _fit(body_mesh: MeshInstance3D, skeleton: Skeleton3D, position: Vector3,
		surface_index: int, max_distance: float) -> CoatPrimitive:
	var skin: Skin = body_mesh.skin
	var best_surface := -1
	var best_vertex := -1
	var best_distance := INF
	var first := surface_index if surface_index >= 0 else 0
	var last := (surface_index + 1) if surface_index >= 0 else body_mesh.mesh.get_surface_count()
	for si in range(first, last):
		var arrays := body_mesh.mesh.surface_get_arrays(si)
		var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in vs.size():
			var distance := vs[i].distance_squared_to(position)
			if distance < best_distance:
				best_distance = distance
				best_surface = si
				best_vertex = i
	if best_vertex < 0 or best_distance > max_distance * max_distance:
		return null
	if max_distance > MAX_DISTANCE_M and sqrt(best_distance) > REMAPPED_SNAP_M:
		return null
	var arrays := body_mesh.mesh.surface_get_arrays(best_surface)
	var vs: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var ab: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var aw: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	if vs.is_empty():
		return null
	var point := vs[best_vertex]
	var normal: Vector3 = ns[best_vertex] if best_vertex < ns.size() else Vector3.UP
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	normal = normal.normalized()
	var near := PackedVector3Array()
	var r2 := FIT_RADIUS_M * FIT_RADIUS_M
	for i in vs.size():
		if vs[i].distance_squared_to(point) > r2:
			continue
		var vertex_normal: Vector3 = ns[i] if i < ns.size() else Vector3.UP
		if vertex_normal.dot(normal) < MIN_NORMAL_DOT:
			continue
		near.append(vs[i])
	var remapped := max_distance > MAX_DISTANCE_M
	if remapped and near.size() < MIN_FIT_VERTICES:
		return null
	var fitted := CoatPrimitive.new()
	fitted.normal = normal
	fitted.radius = _fit_radius(point, normal, near)
	if remapped and fitted.radius >= MAX_RADIUS_M - 0.000001:
		# The radius scan fell back to the cap: no local curvature, so this is not a sphere the
		# palm can ride. The procedural path is the honest fallback.
		return null
	fitted.center = point - normal * fitted.radius
	fitted.residual_mm = sqrt(_radius_error(point, normal, near, fitted.radius)
		/ maxf(float(near.size()), 1.0)) * 1000.0
	fitted.snap_mm = sqrt(best_distance) * 1000.0 \
		if best_distance > MAX_DISTANCE_M * MAX_DISTANCE_M else 0.0
	fitted.influences = _influences(skin, skeleton, ab, aw, vs.size(), best_vertex)
	if fitted.influences.is_empty():
		return null
	return fitted


## The radius whose centre `point - normal * r` best fits the neighbourhood.
static func _fit_radius(point: Vector3, normal: Vector3, near: PackedVector3Array) -> float:
	if near.size() < 4:
		return MAX_RADIUS_M
	var best := MAX_RADIUS_M
	var best_error := INF
	for step in SCAN_STEPS:
		var radius := MIN_RADIUS_M * pow(MAX_RADIUS_M / MIN_RADIUS_M,
			float(step) / float(SCAN_STEPS - 1))
		var error := _radius_error(point, normal, near, radius)
		if error < best_error:
			best_error = error
			best = radius
	var span := best * 0.10
	for step in REFINE_STEPS:
		var radius := clampf(best - span + span * 2.0 * float(step)
			/ float(REFINE_STEPS - 1), MIN_RADIUS_M, MAX_RADIUS_M)
		var error := _radius_error(point, normal, near, radius)
		if error < best_error:
			best_error = error
			best = radius
	return best


static func _radius_error(point: Vector3, normal: Vector3, near: PackedVector3Array,
		radius: float) -> float:
	var center := point - normal * radius
	var error := 0.0
	for v in near:
		var delta := center.distance_to(v) - radius
		error += delta * delta
	return error


## The skin influences of one vertex, with the bone name kept so a cache serves any pony.
static func _influences(skin: Skin, skeleton: Skeleton3D, ab: PackedInt32Array,
		aw: PackedFloat32Array, vertex_count: int, vertex: int) -> Array[CoatInfluence]:
	var out: Array[CoatInfluence] = []
	var stride := ab.size() / vertex_count if vertex_count > 0 else 0
	for k in stride:
		var at := vertex * stride + k
		if at >= ab.size() or at >= aw.size():
			continue
		var weight := aw[at]
		if weight <= 0.0:
			continue
		var bind := ab[at]
		if bind < 0 or bind >= skin.get_bind_count():
			continue
		var bone_name := String(skin.get_bind_name(bind))
		if bone_name.is_empty():
			var bone := skin.get_bind_bone(bind)
			bone_name = skeleton.get_bone_name(bone) if bone >= 0 else ""
		if bone_name.is_empty():
			continue
		out.append(CoatInfluence.new(bone_name, skin.get_bind_pose(bind), weight))
	return out
