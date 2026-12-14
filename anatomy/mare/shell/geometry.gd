extends RefCounted
## Pure shell geometry: the winking-mesh rebuild, the lip-band radius rule and its density
## measurement, and the V2 anal ring. It takes transforms, vertices, a mesh instance and plain
## values; it reads no scene or settings.

## The authored `closed` shape also pulls the anal rim. The runtime rebuild masks that out.
const WINK_ANAL_FROM_Y := 0.020
const WINK_ANAL_TO_Y := 0.050

## The clitoris island is the band the mesh tags with mid alpha; the folds are 1 and the skin 0.
const CLIT_ALPHA_MIN := 0.25
const CLIT_ALPHA_MAX := 0.75
## The clitoris' lower glans sits inside the fold shell; this graded outward travel clears it.
## The mesh's outward direction is local -Z; the folds sit in front of the glans there.
const CLIT_OUT_M := 0.016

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
	# The lips share `closed`; the clitoris needs its own hood so its half-retracted state never
	# reads as a bulb. These shapes are the closed and open forms plus the glans' forward travel.
	var clit_shapes := closed_index >= 0
	if clit_shapes:
		rebuilt.add_blend_shape(&"clit_open")
		rebuilt.add_blend_shape(&"clit_hood")
		rebuilt.add_blend_shape(&"clit_out")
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
		if clit_shapes:
			typed_shapes.append(_clit_shape(arrays, shapes[closed_index], true))
			typed_shapes.append(_clit_shape(arrays, shapes[closed_index], false))
			typed_shapes.append(_clit_out_shape(arrays))
		rebuilt.add_surface_from_arrays(source.surface_get_primitive_type(surface),
			arrays, typed_shapes, {}, 0)
		rebuilt.surface_set_material(surface, source.surface_get_material(surface))
		rebuilt.surface_set_name(surface, source.surface_get_name(surface))
	_refined_winking_meshes[source] = rebuilt
	return rebuilt


## One derived clitoris shape from the masked `closed` shape. `open` inverts the delta, so the
## same island carries both authored forms and the drive can pick either without a second asset.
## Every other vertex stays on the base, so the shape moves only the clitoris.
static func _clit_shape(arrays: Array, closed: Array, open: bool) -> Array:
	var out: Array = closed.duplicate(true)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var source: PackedVector3Array = closed[Mesh.ARRAY_VERTEX]
	out[Mesh.ARRAY_VERTEX] = base.duplicate()
	var base_normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var source_normals: Variant = closed[Mesh.ARRAY_NORMAL]
	if base_normals is PackedVector3Array:
		out[Mesh.ARRAY_NORMAL] = (base_normals as PackedVector3Array).duplicate()
	var base_tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	var source_tangents: Variant = closed[Mesh.ARRAY_TANGENT]
	if base_tangents is PackedFloat32Array:
		out[Mesh.ARRAY_TANGENT] = (base_tangents as PackedFloat32Array).duplicate()
	var colors: Variant = arrays[Mesh.ARRAY_COLOR]
	if not colors is PackedColorArray or (colors as PackedColorArray).size() != base.size() \
			or source.size() != base.size():
		return out
	var moved: PackedVector3Array = base.duplicate()
	var moved_normals := PackedVector3Array()
	if base_normals is PackedVector3Array \
			and (base_normals as PackedVector3Array).size() == base.size():
		moved_normals = (base_normals as PackedVector3Array).duplicate()
	var moved_tangents := PackedFloat32Array()
	if base_tangents is PackedFloat32Array \
			and (base_tangents as PackedFloat32Array).size() == base.size() * 4:
		moved_tangents = (base_tangents as PackedFloat32Array).duplicate()
	var normals_ok := source_normals is PackedVector3Array and not moved_normals.is_empty() \
		and (source_normals as PackedVector3Array).size() == base.size()
	var tangents_ok := source_tangents is PackedFloat32Array and not moved_tangents.is_empty() \
		and (source_tangents as PackedFloat32Array).size() == base.size() * 4
	var sign := -1.0 if open else 1.0
	for i in base.size():
		var c: Color = (colors as PackedColorArray)[i]
		if c.a <= CLIT_ALPHA_MIN or c.a >= CLIT_ALPHA_MAX:
			continue
		moved[i] = base[i] + (source[i] - base[i]) * sign
		if normals_ok:
			var n: Vector3 = moved_normals[i]
			moved_normals[i] = n + ((source_normals as PackedVector3Array)[i] - n) * sign
		if tangents_ok:
			for k in 4:
				var t := moved_tangents[i * 4 + k]
				moved_tangents[i * 4 + k] = t \
					+ ((source_tangents as PackedFloat32Array)[i * 4 + k] - t) * sign
	out[Mesh.ARRAY_VERTEX] = moved
	if normals_ok:
		out[Mesh.ARRAY_NORMAL] = moved_normals
	if tangents_ok:
		out[Mesh.ARRAY_TANGENT] = moved_tangents
	return out


## The clitoris' lower glans sits inside the fold shell in the authored open form. This derived
## shape moves it outward in local -Z, graded from the hood end to the lower tip, so the glans
## clears the folds while the hood stays tucked. Normals and tangents stay on the base: the
## shape is a translation, not a new surface.
static func _clit_out_shape(arrays: Array) -> Array:
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	var base: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var moved: PackedVector3Array = base.duplicate()
	var normals: Variant = arrays[Mesh.ARRAY_NORMAL]
	var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
	if normals is PackedVector3Array:
		out[Mesh.ARRAY_NORMAL] = (normals as PackedVector3Array).duplicate()
	if tangents is PackedFloat32Array:
		out[Mesh.ARRAY_TANGENT] = (tangents as PackedFloat32Array).duplicate()
	var colors: Variant = arrays[Mesh.ARRAY_COLOR]
	if colors is PackedColorArray and (colors as PackedColorArray).size() == base.size():
		var min_y := INF
		var max_y := -INF
		for i in base.size():
			var a: Color = (colors as PackedColorArray)[i]
			if a.a <= CLIT_ALPHA_MIN or a.a >= CLIT_ALPHA_MAX:
				continue
			min_y = minf(min_y, base[i].y)
			max_y = maxf(max_y, base[i].y)
		var span := maxf(max_y - min_y, 0.000001)
		for i in base.size():
			var a: Color = (colors as PackedColorArray)[i]
			if a.a <= CLIT_ALPHA_MIN or a.a >= CLIT_ALPHA_MAX:
				continue
			var share := clampf((max_y - base[i].y) / span, 0.0, 1.0)
			moved[i] = base[i] - Vector3(0.0, 0.0, share * CLIT_OUT_M)
	out[Mesh.ARRAY_VERTEX] = moved
	return out


## The V2 mesh's inner folds/high-res patch can make the density walk pick the wrong inner bin.
## Keep the authored band unless the measurement lands near it.
static func stable_lip_radius(measured: float) -> float:
	if not is_finite(measured):
		return WINKING_LIP_RADIUS
	if measured < WINKING_LIP_RADIUS * 0.65 or measured > WINKING_LIP_RADIUS * 1.8:
		return WINKING_LIP_RADIUS
	return measured


## The ring's densest radial band edge, or `fallback` when the mesh has no usable ring.
static func measure_ring_radius(target: MeshInstance3D, centre: Vector3,
		fallback: float) -> float:
	if not is_instance_valid(target) or target.mesh == null:
		return fallback
	var arrays := target.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return fallback
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return fallback
	const STEP := 0.002
	const BINS := 40
	var bin_counts := PackedInt32Array()
	bin_counts.resize(BINS)
	for v: Vector3 in verts:
		var radius := Vector2(v.x - centre.x, v.y - centre.y).length()
		var bin := int(radius / STEP)
		if bin >= 0 and bin < BINS:
			bin_counts[bin] += 1
	var peak := 0
	for bin: int in BINS:
		peak = maxi(peak, bin_counts[bin])
	if peak == 0:
		return fallback
	# Walk inward from the densest band until the density collapses: that edge is the rim.
	var dense := int(float(peak) * 0.25)
	var rim_bin := 0
	for bin: int in BINS:
		if bin_counts[bin] >= dense:
			rim_bin = bin
			break
	return maxf(float(rim_bin) * STEP, 0.004)


## The additive anal key weights for a local penetration radius.
static func anal_ring_weights(local: float, anal_scale: float) -> Dictionary:
	var open := clampf(local / ANAL_OPEN_R, 0.0, 1.0)
	var stretch := clampf((local - ANAL_OPEN_R) / (ANAL_STRETCH_R - ANAL_OPEN_R), 0.0, 1.0)
	var over := clampf((local - ANAL_STRETCH_R) / (ANAL_OVER_R - ANAL_STRETCH_R), 0.0, 1.0)
	var extreme := anal_extreme(local)
	var ponut := (anal_scale - 1.0) * maxf(0.0, 1.0 - extreme)
	return {"open": open, "stretch": stretch, "over": over, "extreme": extreme,
		"ponut": ponut}


## The overstretch weight past `ANAL_OVER_R`, shared by the ring weights and the coat mound.
static func anal_extreme(local: float) -> float:
	return maxf(0.0, (local - ANAL_OVER_R) / (ANAL_EXTREME_R - ANAL_OVER_R))


## The V2 anal ring centre for the weights from `anal_ring_weights()`.
static func anal_ring_centre(weights: Dictionary) -> Vector3:
	return V2_ANAL_RING_BASE \
		+ (V2_ANAL_RING_OPEN - V2_ANAL_RING_BASE) * float(weights.get("open", 0.0)) \
		+ (V2_ANAL_RING_STRETCH - V2_ANAL_RING_OPEN) * float(weights.get("stretch", 0.0)) \
		+ (V2_ANAL_RING_OVER - V2_ANAL_RING_STRETCH) * float(weights.get("over", 0.0)) \
		+ (V2_ANAL_RING_EXTREME - V2_ANAL_RING_OVER) * float(weights.get("extreme", 0.0)) \
		+ (V2_ANAL_RING_PONUT - V2_ANAL_RING_BASE) * float(weights.get("ponut", 0.0))
