extends RefCounted
## The game dock's two halves: its base ring snapped onto the rump, and its two-bone skin onto her
## hair tail. Both read the same ring frame, so the cuff that snaps and the cuff that skins cannot
## describe different circles.

const WORLD := preload("res://mods/unfplap/world/api.gd")

## How deep the base ring sits inside the rump surface, and how far the correction blends outward.
const EMBED := 0.004
const FALLOFF := 0.35


## The base ring, its centroid and the cuff axis from that centroid to the farthest vertex. Empty
## when the ring does not describe a usable cuff. Both the snap and the weight blend read this.
static func _ring_frame(vertices: PackedVector3Array,
		ring: PackedInt32Array) -> Dictionary:
	if vertices.is_empty() or ring.is_empty():
		return {}
	var valid := PackedInt32Array()
	for index: int in ring:
		if index >= 0 and index < vertices.size():
			valid.append(index)
	if valid.is_empty():
		return {}
	var base := Vector3.ZERO
	for index: int in valid:
		base += vertices[index]
	base /= float(valid.size())
	var tip := base
	var far := 0.0
	for vertex: Vector3 in vertices:
		var distance := vertex.distance_squared_to(base)
		if distance > far:
			far = distance
			tip = vertex
	var length := base.distance_to(tip)
	if length < 0.001:
		return {}
	return {"valid": valid, "base": base, "axis": (tip - base) / length, "length": length}


## Return a copy of `mesh` with its base ring seated in the rump. `body` is "mare" or "stallion"
## (the rump table selects the body). A mesh with no base-ring metadata is returned unchanged.
static func snap_base(mesh: ArrayMesh, body: String) -> ArrayMesh:
	if mesh == null or mesh.get_surface_count() == 0:
		return mesh
	var ring: PackedInt32Array = mesh.get_meta("base_indices", PackedInt32Array())
	if ring.is_empty():
		return mesh
	var arrays: Array = mesh.surface_get_arrays(0).duplicate(true)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var frame := _ring_frame(vertices, ring)
	if frame.is_empty():
		return mesh
	var valid: PackedInt32Array = frame["valid"]
	var base: Vector3 = frame["base"]
	var axis: Vector3 = frame["axis"]
	var length: float = frame["length"]

	var body_name := body if body in ["mare", "stallion"] else "mare"
	var corrections: Dictionary = {}
	var ring_points: Array[Vector3] = []
	for index: int in valid:
		var vertex := vertices[index]
		var surface_z: float = WORLD.dock_rump_z(body_name, vertex.y)
		corrections[index] = surface_z - EMBED - vertex.z
		ring_points.append(vertex)

	for index in vertices.size():
		var vertex := vertices[index]
		var correction := 0.0
		if corrections.has(index):
			correction = float(corrections[index])
		else:
			var nearest := 0
			var nearest_distance := INF
			for at: int in valid.size():
				var distance := vertex.distance_squared_to(ring_points[at])
				if distance < nearest_distance:
					nearest_distance = distance
					nearest = at
			var along := clampf((vertex - base).dot(axis) / length, 0.0, 1.0)
			var falloff := 1.0 - smoothstep(0.0, FALLOFF, along)
			correction = float(corrections[valid[nearest]]) * falloff
		vertex.z += correction
		vertices[index] = vertex
	arrays[Mesh.ARRAY_VERTEX] = vertices
	_recompute_normals(arrays)

	var out := ArrayMesh.new()
	out.add_surface_from_arrays(mesh.surface_get_primitive_type(0), arrays, [], {},
		mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
	out.surface_set_material(0, mesh.surface_get_material(0))
	out.surface_set_name(0, mesh.surface_get_name(0))
	for key: Variant in mesh.get_meta_list():
		out.set_meta(key, mesh.get_meta(key))
	return out


## Rebuild outward normals after the base ring moves; the original normals decide the sign
## because the winding is consistent.
static func _recompute_normals(arrays: Array) -> void:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Accumulate in an Array: Packed arrays are value types, so a passed-in one would only change
	# locally.
	var normals: Array = []
	normals.resize(vertices.size())
	normals.fill(Vector3.ZERO)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	if indices is PackedInt32Array and (indices as PackedInt32Array).size() >= 3:
		var list: PackedInt32Array = indices
		for at in range(0, list.size(), 3):
			_accumulate(normals, vertices, list[at], list[at + 1], list[at + 2])
	else:
		for at in range(0, vertices.size() - 2, 3):
			_accumulate(normals, vertices, at, at + 1, at + 2)
	var original: Variant = arrays[Mesh.ARRAY_NORMAL]
	var sign := 1.0
	if original is PackedVector3Array and (original as PackedVector3Array).size() == normals.size():
		var original_normals: PackedVector3Array = original
		var dot_sum := 0.0
		for i in normals.size():
			var normal: Vector3 = normals[i]
			if normal.length_squared() > 0.0000000001:
				dot_sum += normal.normalized().dot(original_normals[i])
		if dot_sum < 0.0:
			sign = -1.0
	var packed := PackedVector3Array()
	packed.resize(normals.size())
	for i in normals.size():
		var normal: Vector3 = normals[i]
		if normal.length_squared() > 0.0000000001:
			packed[i] = normal.normalized() * sign
		else:
			packed[i] = Vector3.UP
	arrays[Mesh.ARRAY_NORMAL] = packed


static func _accumulate(normals: Array, vertices: PackedVector3Array,
		a: int, b: int, c: int) -> void:
	if a < 0 or b < 0 or c < 0 or a >= vertices.size() or b >= vertices.size() \
			or c >= vertices.size():
		return
	var normal := (vertices[b] - vertices[a]).cross(vertices[c] - vertices[a])
	normals[a] += normal
	normals[b] += normal
	normals[c] += normal


## Body-space blend weight for every dock vertex: 0 at the base ring, 1 at the farthest vertex,
## smoothstepped along the cuff. Empty when the base ring does not describe a usable cuff.
static func _weights_for(vertices: PackedVector3Array,
		ring: PackedInt32Array) -> PackedFloat32Array:
	var weights := PackedFloat32Array()
	var frame := _ring_frame(vertices, ring)
	if frame.is_empty():
		return weights
	var base: Vector3 = frame["base"]
	var axis: Vector3 = frame["axis"]
	var length: float = frame["length"]
	var valid: PackedInt32Array = frame["valid"]
	weights.resize(vertices.size())
	for index in vertices.size():
		var along := clampf((vertices[index] - base).dot(axis) / length, 0.0, 1.0)
		weights[index] = smoothstep(0.0, 1.0, along)
	for index: int in valid:
		weights[index] = 0.0
	return weights


## The dock's local transform under the hair skeleton for one lift. It depends only on the two
## skeletons' global transforms, so a dock offset edit can rewrite it without rebuilding the mesh.
static func lift_transform(body: Skeleton3D, hair: Skeleton3D, dock_lift: float) -> Transform3D:
	var into_hair := hair.global_transform.affine_inverse() * body.global_transform
	return Transform3D(Basis.IDENTITY, into_hair.basis * Vector3(0.0, dock_lift, 0.0))


## Build the skinned dock mesh and skin, or {} when the cuff or rig cannot be skinned.
## The returned transform is the dock's local one under the hair skeleton, lift included.
static func build(mesh: ArrayMesh, body: Skeleton3D, hair: Skeleton3D,
		dock_lift: float) -> Dictionary:
	if mesh == null or mesh.get_surface_count() == 0:
		return {}
	if not is_instance_valid(body) or not is_instance_valid(hair):
		return {}
	var pelvis := hair.find_bone("mPelvis")
	var tail1 := hair.find_bone("mTail1")
	if pelvis < 0 or tail1 < 0:
		return {}
	var arrays: Array = mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var ring: PackedInt32Array = mesh.get_meta("base_indices", PackedInt32Array())
	if vertices.is_empty() or ring.is_empty():
		return {}
	var weights := _weights_for(vertices, ring)
	if weights.is_empty():
		return {}
	var bones := PackedInt32Array()
	var skin_weights := PackedFloat32Array()
	bones.resize(vertices.size() * 4)
	skin_weights.resize(vertices.size() * 4)
	for index in vertices.size():
		bones[index * 4] = 0
		bones[index * 4 + 1] = 1
		skin_weights[index * 4] = 1.0 - weights[index]
		skin_weights[index * 4 + 1] = weights[index]
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = skin_weights
	var skinned := ArrayMesh.new()
	skinned.add_surface_from_arrays(mesh.surface_get_primitive_type(0), arrays)
	skinned.surface_set_material(0, mesh.surface_get_material(0))
	skinned.surface_set_name(0, mesh.surface_get_name(0))
	for key: Variant in mesh.get_meta_list():
		skinned.set_meta(key, mesh.get_meta(key))
	# Body space -> hair bind space. The instance transform is the hair skeleton's global
	# transform, so the engine renders `hair_global * pose * bind * vertex`.
	var into_hair := hair.global_transform.affine_inverse() * body.global_transform
	var skin := Skin.new()
	skin.add_bind(pelvis, hair.get_bone_global_pose(pelvis).affine_inverse() * into_hair)
	skin.add_bind(tail1, hair.get_bone_global_pose(tail1).affine_inverse() * into_hair)
	# The old follower added the lift after the blend, in body space. Apply it through the dock's
	# local transform so it stays a post-skin body-space offset instead of rotating with the tail.
	var lift := lift_transform(body, hair, dock_lift)
	return {"mesh": skinned, "skin": skin, "transform": lift}
