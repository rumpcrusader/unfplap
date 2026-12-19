extends RefCounted
## The coat line's static half: the body-coat midline scan, its normalized bone influences and the
## cached sample a live pose skins. The scan is the expensive part; a pose, walk or far-LOD change
## only re-skins the cached points.

const BODY_COAT := preload("res://mods/unfplap/body/coat_surface.gd")
const LINE_MATH := preload("res://mods/unfplap/anatomy/mare/coat/line_math.gd")

const HIPS_BONE := "pony_hips"
## Samples closer than this in local Y are the same cross-section.
const LINE_MIN_DUPLICATE_M := 0.002
## The midline is the outer-surface slab within this lateral band of the anatomy axis.
const LINE_X_BAND_M := 0.02
const LINE_OUTER_SLAB_M := 0.004
## The coat sampling window extends this far past the anatomy mesh's own depth, so the far side
## of the body can never become the line.
const LINE_Z_MARGIN_M := 0.03


## The static half of one line: the body-coat midline points, their normalized bone influences and
## the skeleton bind data. The body-coat scan that builds it is the expensive part; the live pose
## only skins these points, so the sample survives every pose, walk and far-LOD change.
class Sample extends RefCounted:
	var key := ""
	var rest_body := PackedVector3Array()
	var bone_slots: Array[PackedInt32Array] = []
	var weights: Array[PackedFloat32Array] = []
	var unique_bones := PackedInt32Array()
	var bone_bind: Array[Transform3D] = []
	var hips_index := -1
	var hips_rest := Transform3D.IDENTITY
	var base := Transform3D.IDENTITY
	var body_mesh: MeshInstance3D = null
	var body_mesh_id := 0
	var anatomy_mesh_id := 0
	var line_count := 0


## The scan behind one line. It keeps the bone-slot lookup between scans, so a resample reuses
## the slot numbers of the line it belongs to.
class Builder extends RefCounted:
	## Shared static half: the midline scan depends on the body mesh, skin, anatomy mesh and rest
	## placement, not on the skeleton instance, so mares of the same body/fit reuse one sample.
	static var _shared: Dictionary = {}
	var _bone_slot := {}

	## The sample for the current body, anatomy mesh and rest placement: a shared sample when the
	## body, skin, anatomy mesh and placement match, otherwise a fresh coat scan. Null when the
	## body coat or the anatomy mesh cannot supply one.
	func build(pony: Node3D, anatomy: MeshInstance3D, skeleton: Skeleton3D, base: Transform3D,
			sample_count: int) -> Sample:
		_bone_slot.clear()
		var source := anatomy.mesh as ArrayMesh
		if source == null or source.get_surface_count() != 1:
			return null
		var hips_index := skeleton.find_bone(HIPS_BONE)
		if hips_index < 0:
			return null
		var found := BODY_COAT.resolve(pony, false)
		if found == null:
			return null
		var body := found.mesh
		var surface := found.surface
		if not is_instance_valid(body) or body.mesh == null or surface < 0 \
				or surface >= body.mesh.get_surface_count() or body.skin == null:
			return null
		var hips_rest := skeleton.get_bone_global_rest(hips_index)
		var key := "%d|%d|%d|%s|%s|%d" % [body.mesh.get_instance_id(),
			source.get_instance_id(), body.skin.get_instance_id(), var_to_str(base),
			var_to_str(hips_rest), sample_count]
		var shared: Variant = _shared.get(key)
		if shared is Sample:
			return shared as Sample
		var arrays: Array = source.surface_get_arrays(0)
		if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX] == null:
			return null
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		if vertices.is_empty():
			return null
		var y_min := vertices[0].y
		var y_max := vertices[0].y
		var z_min := vertices[0].z
		var z_max := vertices[0].z
		for vertex in vertices:
			y_min = minf(y_min, vertex.y)
			y_max = maxf(y_max, vertex.y)
			z_min = minf(z_min, vertex.z)
			z_max = maxf(z_max, vertex.z)
		var body_arrays: Array = body.mesh.surface_get_arrays(surface)
		if body_arrays.size() != Mesh.ARRAY_MAX or body_arrays[Mesh.ARRAY_VERTEX] == null \
				or body_arrays[Mesh.ARRAY_BONES] == null \
				or body_arrays[Mesh.ARRAY_WEIGHTS] == null:
			return null
		var body_vertices: PackedVector3Array = body_arrays[Mesh.ARRAY_VERTEX]
		var body_bones: PackedInt32Array = body_arrays[Mesh.ARRAY_BONES]
		var body_weights: PackedFloat32Array = body_arrays[Mesh.ARRAY_WEIGHTS]
		if body_vertices.is_empty():
			return null
		var names := PackedStringArray()
		var binds: Array[Transform3D] = []
		for i in body.skin.get_bind_count():
			names.append(String(body.skin.get_bind_name(i)))
			binds.append(body.skin.get_bind_pose(i))
		var samples := LINE_MATH.coat_line_midline(body_vertices, body_bones, body_weights,
			names, base.affine_inverse(), y_min, y_max, z_min - LINE_Z_MARGIN_M,
			z_max + LINE_Z_MARGIN_M, sample_count, LINE_X_BAND_M, LINE_OUTER_SLAB_M,
			LINE_MIN_DUPLICATE_M)
		var points: PackedVector3Array = samples.get("points", PackedVector3Array())
		var influences: Array = samples.get("influences", [])
		if points.size() < 2 or influences.size() != points.size():
			return null
		var sample := Sample.new()
		sample.key = key
		sample.rest_body = points
		sample.hips_index = hips_index
		sample.hips_rest = hips_rest
		sample.base = base
		sample.body_mesh = body
		sample.body_mesh_id = body.mesh.get_instance_id()
		sample.anatomy_mesh_id = source.get_instance_id()
		for i in points.size():
			var influence: Dictionary = influences[i]
			var slots := PackedInt32Array()
			var weights := PackedFloat32Array()
			var total := 0.0
			for bone_name: String in influence.keys():
				var weight := float(influence[bone_name])
				if weight <= 0.0:
					continue
				var bone := skeleton.find_bone(bone_name)
				if bone < 0:
					continue
				var slot := int(_bone_slot.get(bone, -1))
				if slot < 0:
					slot = sample.unique_bones.size()
					_bone_slot[bone] = slot
					sample.unique_bones.append(bone)
					sample.bone_bind.append(_bind_pose(bone_name, names, binds))
				slots.append(slot)
				weights.append(weight)
				total += weight
			# Keep the per-point arrays aligned with `rest_body`: a point with no resolvable bone
			# still keeps its slot, so the frame walk never indexes past a shorter array.
			if not slots.is_empty() and total > 0.0:
				for k in weights.size():
					weights[k] /= total
			sample.bone_slots.append(slots)
			sample.weights.append(weights)
		sample.line_count = sample.rest_body.size()
		_shared[key] = sample
		return sample

	## The coat skin's bind pose for `bone_name`, or identity when the skin has no bind for it.
	static func _bind_pose(bone_name: String, names: PackedStringArray,
			binds: Array[Transform3D]) -> Transform3D:
		var index := names.find(bone_name)
		if index < 0 or index >= binds.size():
			return Transform3D.IDENTITY
		return binds[index]
