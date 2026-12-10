extends RefCounted
## Pure anatomy geometry: the winking-mesh rebuild, the lip-radius stability rule, the body-local
## mapping, the coat line midline and the V2 anal ring. It takes transforms, vertices and plain
## values; it reads no Node, scene or settings.

## The authored `closed` shape also pulls the anal rim. The runtime rebuild masks that out.
const WINK_ANAL_FROM_Y := 0.020
const WINK_ANAL_TO_Y := 0.050

## Authored lip band radius. The density walk is unreliable on the denser V2 mesh, which can
## collapse the measured value to the 4 mm floor and make the shader open a huge ring.
const WINKING_LIP_RADIUS := 0.018

## The authored vulva opening and lip band in mesh-local space.
const WINKING_OPENING := Vector3(0.0, -0.012, 0.02)
const LIP_OUTER_FACTOR := 3.0

## The authored anal centre the shader reads. The V2 ring below owns the act's live opening.
const ANAL_SHADER_CENTRE := Vector3(0.0, 0.071, 0.019)

## V2 anal blend-shape radii, mesh-local. Each key starts where the previous one ends.
const ANAL_OPEN_R := 0.008
const ANAL_STRETCH_R := 0.020
const ANAL_OVER_R := 0.028
const ANAL_EXTREME_R := 0.056

## The measured V2 outer-ring centres (Godot mesh local) at each additive anal key.
const V2_ANAL_RING_BASE := Vector3(0.00275, 0.06314, 0.01908)
const V2_ANAL_RING_OPEN := Vector3(0.00262, 0.06183, 0.01908)
const V2_ANAL_RING_STRETCH := Vector3(0.00272, 0.06286, 0.01908)
const V2_ANAL_RING_OVER := Vector3(0.00279, 0.05955, 0.01908)
const V2_ANAL_RING_EXTREME := Vector3(0.00303, 0.03996, 0.03310)
const V2_ANAL_RING_PONUT := Vector3(0.00296, 0.06515, 0.03310)

static var _refined_winking_meshes := {}


## Rebuild each winking source mesh once and share it across mares. The authored `closed` and
## `wink` shapes both pull the anal rim; the rebuild masks that out so only the vulva moves.
static func refined_winking_mesh(source: ArrayMesh) -> ArrayMesh:
	if source == null:
		return null
	if _refined_winking_meshes.has(source):
		return _refined_winking_meshes[source] as ArrayMesh
	var rebuilt := ArrayMesh.new()
	rebuilt.blend_shape_mode = source.blend_shape_mode
	var closed_index := -1
	var wink_index := -1
	for i in source.get_blend_shape_count():
		var shape_name := source.get_blend_shape_name(i)
		rebuilt.add_blend_shape(shape_name)
		if shape_name == &"closed":
			closed_index = i
		elif shape_name == &"wink":
			wink_index = i
	for surface in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(surface)
		var shapes: Array = source.surface_get_blend_shape_arrays(surface)
		var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var typed_shapes: Array[Array] = []
		for s in shapes.size():
			var shape: Array = shapes[s]
			var shape_verts: PackedVector3Array = shape[Mesh.ARRAY_VERTEX]
			if (s == closed_index or s == wink_index) and shape_verts.size() == base.size():
				for i in shape_verts.size():
					var p := base[i]
					var anal := 1.0 - smoothstep(WINK_ANAL_FROM_Y, WINK_ANAL_TO_Y, p.y)
					var delta := shape_verts[i] - p
					shape_verts[i] = p + delta * anal
				shape[Mesh.ARRAY_VERTEX] = shape_verts
			typed_shapes.append(shape)
		rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface),
			arrays, typed_shapes, {}, 0)
		rebuilt.surface_set_material(surface, source.surface_get_material(surface))
		rebuilt.surface_set_name(surface, source.surface_get_name(surface))
	_refined_winking_meshes[source] = rebuilt
	return rebuilt


## The V2 mesh's inner folds/high-res patch can make the density walk pick the wrong inner bin.
## Keep the authored band unless the measurement lands near it.
static func stable_lip_radius(measured: float) -> float:
	if not is_finite(measured):
		return WINKING_LIP_RADIUS
	if measured < WINKING_LIP_RADIUS * 0.65 or measured > WINKING_LIP_RADIUS * 1.8:
		return WINKING_LIP_RADIUS
	return measured


static func body_local_point(bind: Transform3D, mesh_transform: Transform3D,
		point: Vector3) -> Vector3:
	return bind.affine_inverse() * (mesh_transform * point)


static func body_local_direction(bind: Transform3D, mesh_transform: Transform3D,
		direction: Vector3) -> Vector3:
	return (bind.basis.inverse() * (mesh_transform.basis * direction)).normalized()


## The body coat's midline through the anatomy: `count` samples across the anatomy's local Y
## range. Curve bins collect the outer-surface coat vertices within `band` of x = 0, and the
## curve is resampled to exactly `count` samples so the shader gets sixteen uniform segments.
## The `z_min`/`z_max` window keeps the far side of the body out. Returns body rest `points`,
## their anatomy-local `local` positions and per-sample normalized bind-name -> weight
## `influences`. A bin without a coat vertex is skipped and curve points closer than
## `min_duplicate` in local Y collapse. The caller passes the untrimmed anatomy placement so the
## line lives in the same local space the shader deforms.
static func coat_line_midline(vertices: PackedVector3Array, bones: PackedInt32Array,
		weights: PackedFloat32Array, names: PackedStringArray, inv_base: Transform3D,
		y_min: float, y_max: float, z_min: float, z_max: float, count: int, band: float,
		outer_slab: float, min_duplicate: float) -> Dictionary:
	var points := PackedVector3Array()
	var local_points := PackedVector3Array()
	var influences: Array = []
	if vertices.is_empty() or count < 1 or y_max <= y_min or z_max <= z_min or band <= 0.0:
		return {"points": points, "local": local_points, "influences": influences}
	var stride := bones.size() / vertices.size() if vertices.size() > 0 else 0
	if stride <= 0 or weights.size() != bones.size() \
			or bones.size() != vertices.size() * stride or names.is_empty():
		return {"points": points, "local": local_points, "influences": influences}
	var span := y_max - y_min
	var curve_count := maxi(count, 16)
	# The inverse placement is the same for every vertex: transform once, then bin and slab from
	# the cached local positions instead of walking the body twice.
	var local_vertices := PackedVector3Array()
	local_vertices.resize(vertices.size())
	for i in vertices.size():
		local_vertices[i] = inv_base * vertices[i]
	var ids: Array[PackedInt32Array] = []
	var top_z := PackedFloat32Array()
	ids.resize(curve_count)
	top_z.resize(curve_count)
	top_z.fill(-INF)
	for i in vertices.size():
		var local := local_vertices[i]
		if local.y < y_min or local.y > y_max or absf(local.x) > band \
				or local.z < z_min or local.z > z_max:
			continue
		var bin := clampi(int(floor((local.y - y_min) / span * curve_count)), 0, curve_count - 1)
		var bucket := ids[bin]
		bucket.append(i)
		ids[bin] = bucket
		top_z[bin] = maxf(top_z[bin], local.z)
	var curve: Array = []
	var floor_slab := maxf(outer_slab, 0.0)
	for bin in curve_count:
		if ids[bin].is_empty():
			continue
		var floor_z := top_z[bin] - floor_slab
		var sum := Vector3.ZERO
		var n := 0
		var sum_weights := {}
		for index: int in ids[bin]:
			var local := local_vertices[index]
			if local.z < floor_z:
				continue
			sum += vertices[index]
			n += 1
			var start := index * stride
			for k in stride:
				var weight := weights[start + k]
				if weight <= 0.0:
					continue
				var bind := bones[start + k]
				if bind < 0 or bind >= names.size():
					continue
				var bone := String(names[bind])
				if bone.is_empty():
					continue
				sum_weights[bone] = float(sum_weights.get(bone, 0.0)) + weight
		if n < 1:
			continue
		var total := 0.0
		for value: Variant in sum_weights.values():
			total += float(value)
		if total <= 0.0:
			continue
		for bone: String in sum_weights.keys():
			sum_weights[bone] = float(sum_weights[bone]) / total
		var point := sum / float(n)
		curve.append({"body": point, "local": inv_base * point, "influence": sum_weights})
	curve.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["local"] as Vector3).y < (b["local"] as Vector3).y)
	var kept: Array = []
	var prev_y := -INF
	for row: Dictionary in curve:
		var local: Vector3 = row["local"]
		if not kept.is_empty() and local.y - prev_y < min_duplicate:
			continue
		kept.append(row)
		prev_y = local.y
	if kept.size() < 2:
		return {"points": points, "local": local_points, "influences": influences}
	var first_y: float = (kept[0]["local"] as Vector3).y
	var last_y: float = (kept[kept.size() - 1]["local"] as Vector3).y
	if last_y - first_y < min_duplicate:
		return {"points": points, "local": local_points, "influences": influences}
	for j in count:
		var t := 0.0 if count == 1 else float(j) / float(count - 1)
		var y := lerpf(first_y, last_y, t)
		var segment := 0
		for k in kept.size():
			if (kept[k]["local"] as Vector3).y <= y:
				segment = k
		segment = mini(segment, kept.size() - 2)
		var low: Dictionary = kept[segment]
		var high: Dictionary = kept[segment + 1]
		var local_low: Vector3 = low["local"]
		var local_high: Vector3 = high["local"]
		var f := clampf((y - local_low.y) / maxf(local_high.y - local_low.y, 0.00001),
			0.0, 1.0)
		var body: Vector3 = (low["body"] as Vector3).lerp(high["body"] as Vector3, f)
		var local := local_low.lerp(local_high, f)
		var sum_weights := {}
		var influence_low: Dictionary = low["influence"]
		var influence_high: Dictionary = high["influence"]
		for bone: String in influence_low.keys():
			sum_weights[bone] = float(sum_weights.get(bone, 0.0)) \
				+ float(influence_low[bone]) * (1.0 - f)
		for bone: String in influence_high.keys():
			sum_weights[bone] = float(sum_weights.get(bone, 0.0)) \
				+ float(influence_high[bone]) * f
		var total := 0.0
		for value: Variant in sum_weights.values():
			total += float(value)
		if total <= 0.0:
			continue
		for bone: String in sum_weights.keys():
			sum_weights[bone] = float(sum_weights[bone]) / total
		points.append(body)
		local_points.append(local)
		influences.append(sum_weights)
	return {"points": points, "local": local_points, "influences": influences}


## Enforce the rest line's total length on the raw skinned line, with the uppermost (last)
## sample pinned to its rest point. The raw line is scaled about its own top and moved onto the
## rest top: directions and relative segment lengths survive, so individual segments may still
## stretch or shrink while the total stays the rest length. `out` is filled in place.
static func coat_line_total_length(rest: PackedVector3Array, raw_live: PackedVector3Array,
		out: PackedVector3Array) -> void:
	if out.size() != rest.size():
		out.resize(rest.size())
	if rest.size() < 2 or raw_live.size() != rest.size():
		for i in rest.size():
			out[i] = rest[i]
		return
	var rest_total := 0.0
	var raw_total := 0.0
	for i in rest.size() - 1:
		rest_total += rest[i].distance_to(rest[i + 1])
		raw_total += raw_live[i].distance_to(raw_live[i + 1])
	var last := rest.size() - 1
	var anchor := rest[last]
	if rest_total <= 0.000001 or raw_total <= 0.000001:
		for i in rest.size():
			out[i] = rest[i]
		return
	var scale := rest_total / raw_total
	var raw_anchor := raw_live[last]
	for i in rest.size():
		out[i] = anchor + (raw_live[i] - raw_anchor) * scale
	out[last] = anchor


## The shortest-arc rotation taking `from` to `to`.
static func rotation_between(from: Vector3, to: Vector3) -> Basis:
	if from.length_squared() < 0.000000000001 or to.length_squared() < 0.000000000001:
		return Basis.IDENTITY
	var a := from.normalized()
	var b := to.normalized()
	var dot := clampf(a.dot(b), -1.0, 1.0)
	if dot > 0.999999:
		return Basis.IDENTITY
	if dot < -0.999999:
		var opposite := a.cross(Vector3.RIGHT)
		if opposite.length_squared() < 0.000001:
			opposite = a.cross(Vector3.UP)
		if opposite.length_squared() < 0.000001:
			opposite = a.cross(Vector3.BACK)
		return Basis(opposite.normalized(), PI)
	return Basis(a.cross(b).normalized(), acos(dot))


## One frame per sample from the rest/live tangents and the segment stretch; extra slots copy
## the last frame so a padded shader buffer is still filled.
static func fill_line_frames(rest: PackedVector3Array, live: PackedVector3Array,
		basis_x: PackedVector3Array, basis_y: PackedVector3Array,
		basis_z: PackedVector3Array, origin: PackedVector3Array) -> void:
	var count := mini(rest.size(), live.size())
	var slots := basis_x.size()
	if count < 1 or slots < count or basis_y.size() < slots or basis_z.size() < slots \
			or origin.size() < slots:
		return
	for i in count:
		var prev := maxi(i - 1, 0)
		var next := mini(i + 1, count - 1)
		var rest_tangent := rest[next] - rest[prev]
		var live_tangent := live[next] - live[prev]
		var rest_length := rest_tangent.length()
		var stretch := 1.0
		var basis := Basis.IDENTITY
		if rest_length > 0.000001 and live_tangent.length_squared() > 0.000000000001:
			var tangent := rest_tangent / rest_length
			stretch = clampf(live_tangent.length() / rest_length, 0.5, 2.0)
			var shear := Basis.IDENTITY
			var amount := stretch - 1.0
			shear.x += tangent * (tangent.x * amount)
			shear.y += tangent * (tangent.y * amount)
			shear.z += tangent * (tangent.z * amount)
			basis = rotation_between(tangent, live_tangent) * shear
		basis_x[i] = basis.x
		basis_y[i] = basis.y
		basis_z[i] = basis.z
		origin[i] = live[i] - basis * rest[i]
	for i in range(count, slots):
		basis_x[i] = basis_x[count - 1]
		basis_y[i] = basis_y[count - 1]
		basis_z[i] = basis_z[count - 1]
		origin[i] = origin[count - 1]


## The segment index and blend factor a local Y falls in. -1 when the line has fewer than two
## samples. The index clamps to the last segment and the factor to 0…1.
static func _line_segment(y: float, rest: PackedVector3Array) -> Vector2:
	var count := rest.size()
	if count < 2:
		return Vector2(-1.0, 0.0)
	var index := 0
	for i in count:
		if rest[i].y <= y:
			index = i
	index = mini(index, count - 2)
	var span := maxf(rest[index + 1].y - rest[index].y, 0.00001)
	return Vector2(float(index), clampf((y - rest[index].y) / span, 0.0, 1.0))


## The line's frame at a local Y, mixed between its two neighbouring samples. Maps an
## anatomy-local point the same way `anatomy.gdshader` maps a vertex.
static func line_point_at(local: Vector3, rest: PackedVector3Array,
		basis_x: PackedVector3Array, basis_y: PackedVector3Array,
		basis_z: PackedVector3Array, origin: PackedVector3Array) -> Vector3:
	var segment := _line_segment(local.y, rest)
	if segment.x < 0.0:
		return local
	var i := int(segment.x)
	var f := segment.y
	var bx := basis_x[i].lerp(basis_x[i + 1], f)
	var by := basis_y[i].lerp(basis_y[i + 1], f)
	var bz := basis_z[i].lerp(basis_z[i + 1], f)
	var o := origin[i].lerp(origin[i + 1], f)
	return bx * local.x + by * local.y + bz * local.z + o


## The line's frame direction at a local Y, normalized.
static func line_direction_at(local: Vector3, rest: PackedVector3Array,
		basis_x: PackedVector3Array, basis_y: PackedVector3Array,
		basis_z: PackedVector3Array, _origin: PackedVector3Array) -> Vector3:
	var segment := _line_segment(local.y, rest)
	if segment.x < 0.0:
		return local.normalized()
	var i := int(segment.x)
	var f := segment.y
	var direction := basis_x[i].lerp(basis_x[i + 1], f) * local.x \
		+ basis_y[i].lerp(basis_y[i + 1], f) * local.y \
		+ basis_z[i].lerp(basis_z[i + 1], f) * local.z
	return direction.normalized() if direction.length_squared() > 0.000001 \
		else local.normalized()


## The additive anal key weights for a local penetration radius.
static func anal_ring_weights(local: float, anal_scale: float) -> Dictionary:
	var open := clampf(local / ANAL_OPEN_R, 0.0, 1.0)
	var stretch := clampf((local - ANAL_OPEN_R) / (ANAL_STRETCH_R - ANAL_OPEN_R), 0.0, 1.0)
	var over := clampf((local - ANAL_STRETCH_R) / (ANAL_OVER_R - ANAL_STRETCH_R), 0.0, 1.0)
	var extreme := maxf(0.0, (local - ANAL_OVER_R) / (ANAL_EXTREME_R - ANAL_OVER_R))
	var ponut := (anal_scale - 1.0) * maxf(0.0, 1.0 - extreme)
	return {"open": open, "stretch": stretch, "over": over, "extreme": extreme,
		"ponut": ponut}


## The V2 anal ring centre for the weights from `anal_ring_weights()`.
static func anal_ring_centre(weights: Dictionary) -> Vector3:
	return V2_ANAL_RING_BASE \
		+ (V2_ANAL_RING_OPEN - V2_ANAL_RING_BASE) * float(weights.get("open", 0.0)) \
		+ (V2_ANAL_RING_STRETCH - V2_ANAL_RING_OPEN) * float(weights.get("stretch", 0.0)) \
		+ (V2_ANAL_RING_OVER - V2_ANAL_RING_STRETCH) * float(weights.get("over", 0.0)) \
		+ (V2_ANAL_RING_EXTREME - V2_ANAL_RING_OVER) * float(weights.get("extreme", 0.0)) \
		+ (V2_ANAL_RING_PONUT - V2_ANAL_RING_BASE) * float(weights.get("ponut", 0.0))
