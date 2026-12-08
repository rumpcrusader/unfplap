extends RefCounted
## Per-pony coat line: the drawn body coat's midline through the intimate area, skinned with the
## coat's own weights. The shader bends every cross-section of the anatomy to follow it, so a
## stretched or fidgeting coat carries the shell instead of leaving it behind.

const GEOMETRY := preload("res://mods/unfplap/anatomy/geometry.gd")
const BODY_COAT := preload("res://mods/unfplap/shared/body_coat.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const HIPS_BONE := "pony_hips"
## Must match `LINE_N` in `anatomy/anatomy.gdshader` and in the garment line include; a source
## test pins both.
## 16 segments: the coat line carries one sample per segment boundary.
const LINE_SAMPLES := 17
## Samples closer than this in local Y are the same cross-section.
const LINE_MIN_DUPLICATE_M := 0.002
## The midline is the outer-surface slab within this lateral band of the anatomy axis.
const LINE_X_BAND_M := 0.02
const LINE_OUTER_SLAB_M := 0.004
## The coat sampling window extends this far past the anatomy mesh's own depth, so the far side
## of the body can never become the line.
const LINE_Z_MARGIN_M := 0.03
static var L := preload("res://mods/unfplap/shared/log.gd").L("anatomy/coat_line")

var pony: Node3D
var placement: RefCounted
var mesh: MeshInstance3D
var skeleton: Skeleton3D
var material: ShaderMaterial

var last_error := ""

## The line in anatomy-local space: the rest coat line and the skinned live one, padded to the
## sample count with the last frame.
var _rest_local := PackedVector3Array()
var _live := PackedVector3Array()
## The coat's own skinned line before the total-length constraint; debug-only comparison.
var _raw_live := PackedVector3Array()
## The same samples in body rest space, so each pose can skin them with the body bones.
var _rest_body := PackedVector3Array()
var _sample_bone_slots: Array[PackedInt32Array] = []
var _sample_weights: Array[PackedFloat32Array] = []
var _unique_bones := PackedInt32Array()
var _bone_bind: Array[Transform3D] = []
var _bone_matrices: Array[Transform3D] = []
var _bone_slot := {}

var _hips_index := -1
var _hips_rest := Transform3D.IDENTITY
var _built_place := Transform3D.IDENTITY
var _built_mesh_id := 0
## The drawn coat the line was sampled from. A body swap or mesh rebuild invalidates it.
var _body_mesh: MeshInstance3D
var _body_mesh_id := 0
var _built := false
## A missing mesh, skeleton or coat is a stable condition; do not scan for it every frame.
var _retry_at_msec := 0

## The published frames: the anatomy shader and the garment lift read the same table.
var _frames := COAT_FRAMES.new()
var _line_count := 0
## What asked for the last rebuild, for the failure log: the tick's condition or `direct` on the
## attach call.
var _rebuild_reason := ""
## The last failure signature logged, so a retry loop logs once per mare and reason, not per 2 s.
var _failure_logged := ""
## The debug toggle. Off uploads `line_count = 0`, so the mesh stays rigid.
var _enabled := false
## The last visibility the controller passed. The skeleton signal skips while hidden.
var _hidden := true
## True once the signal has supplied a final (modifier-applied) pose.
var _pose_ready := false


func setup(pony_node: Node3D, placement_node: RefCounted) -> void:
	pony = pony_node
	placement = placement_node


func set_mesh(mesh_node: MeshInstance3D, skeleton_node: Skeleton3D) -> void:
	if is_instance_valid(skeleton) and skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	mesh = mesh_node
	skeleton = skeleton_node
	if is_instance_valid(skeleton) \
			and not skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		skeleton.skeleton_updated.connect(_on_skeleton_updated)
	_built = false
	_built_mesh_id = 0
	_line_count = 0
	_retry_at_msec = 0
	_enabled = false
	_hidden = true
	_pose_ready = false
	_reset_frames()


## The material is recreated whenever the anatomy appearance changes; the line keeps its state on
## the new one. Frames stay identity until the next tick.
func set_material(material_node: ShaderMaterial) -> void:
	material = material_node
	if not is_instance_valid(material):
		_frames.active = false
		return
	_pose_ready = false
	_upload_static()
	_reset_frames()
	_upload_frames()


## The frames the anatomy shader bends with, published for the garment lift.
func frames() -> COAT_FRAMES:
	return _frames


## One debug line for the attach log: the sample count and its local Y range.
func summary() -> String:
	if not _built or _rest_local.is_empty():
		return "not built: %s" % last_error
	return "samples=%d y=%.3f..%.3f" % [_rest_local.size(),
		_rest_local[0].y, _rest_local[_rest_local.size() - 1].y]


func clear() -> void:
	if is_instance_valid(skeleton) and skeleton.skeleton_updated.is_connected(_on_skeleton_updated):
		skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
	pony = null
	placement = null
	mesh = null
	skeleton = null
	material = null
	_built = false
	_built_mesh_id = 0
	_line_count = 0
	_retry_at_msec = 0
	_enabled = false
	_hidden = true
	_pose_ready = false
	_frames.active = false
	_rest_local = PackedVector3Array()
	_live = PackedVector3Array()
	_rest_body = PackedVector3Array()
	_sample_bone_slots = []
	_sample_weights = []
	_unique_bones = PackedInt32Array()
	_bone_bind = []
	_bone_matrices = []
	_bone_slot = {}
	_body_mesh = null
	_body_mesh_id = 0
	last_error = ""


## The debug toggle. Off uploads `line_count = 0` so the mesh stays rigid; on re-uploads the line
## and lets the next pose compute the frames.
func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	_pose_ready = false
	if not enabled:
		_hidden = true
		_reset_frames()
		_upload_frames()
	_upload_static()


func is_enabled() -> bool:
	return _enabled


## Called every frame; builds the line lazily and lets the pose signal fill it.
func tick(visible: bool) -> void:
	_hidden = not visible or not _enabled
	if _hidden:
		return
	if not is_instance_valid(mesh) or not is_instance_valid(skeleton) \
			or not is_instance_valid(placement) or not is_instance_valid(material):
		return
	var base_value: Variant = placement.base_place()
	if not base_value is Transform3D:
		return
	var base := base_value as Transform3D
	var body_ok := is_instance_valid(_body_mesh) and _body_mesh.mesh != null \
		and _body_mesh.is_visible_in_tree() \
		and _body_mesh.mesh.get_instance_id() == _body_mesh_id
	if not _built or _built_mesh_id == 0 or not is_instance_valid(mesh.mesh) \
			or mesh.mesh.get_instance_id() != _built_mesh_id \
			or not body_ok or not base.is_equal_approx(_built_place):
		var now := Time.get_ticks_msec()
		if now < _retry_at_msec:
			return
		_rebuild_reason = _trigger_reason(body_ok, base)
		if not rebuild():
			_retry_at_msec = now + 2000
			return
	if not _pose_ready:
		_compute_frames()


## Which condition asked for the rebuild, in the order the tick tests them. The text is for the
## debug log only; the retry and rebuild decisions never branch on it.
func _trigger_reason(body_ok: bool, base: Transform3D) -> String:
	if not _built:
		return "not_built"
	if _built_mesh_id == 0:
		return "no_built_mesh"
	if not is_instance_valid(mesh) or mesh.mesh == null:
		return "no_anatomy_mesh"
	if mesh.mesh.get_instance_id() != _built_mesh_id:
		return "anatomy_mesh_changed"
	if not body_ok:
		return "body_not_ok"
	if not base.is_equal_approx(_built_place):
		return "base_changed"
	return "unknown"


## The skeleton's final pose, after every `SkeletonModifier3D`. Outside this signal the skeleton
## reports its unmodified pose, so the coat's own stretch and fidget rotations would be missed.
func _on_skeleton_updated() -> void:
	if _hidden:
		return
	_compute_frames()
	_pose_ready = true


## Skin every coat sample with its full body influence and build the line frames. The wrapper
## times the skeleton signal's per-frame compute; the body below keeps its early exits.
func _compute_frames() -> void:
	PERF.begin("coat_line_compute")
	_compute_frames_body()
	PERF.end("coat_line_compute")


func _compute_frames_body() -> void:
	if not _enabled or not _built or _line_count < 2 or not is_instance_valid(skeleton) \
			or not is_instance_valid(material):
		return
	_ensure_upload_arrays()
	var hips_delta := skeleton.get_bone_global_pose(_hips_index) * _hips_rest.affine_inverse()
	var to_local := _built_place.affine_inverse() * hips_delta.affine_inverse()
	for i in _unique_bones.size():
		_bone_matrices[i] = skeleton.get_bone_global_pose(_unique_bones[i]) * _bone_bind[i]
	for i in _rest_body.size():
		var skinned := Vector3.ZERO
		var slots := _sample_bone_slots[i]
		var weights := _sample_weights[i]
		for k in slots.size():
			skinned += (_bone_matrices[slots[k]] * _rest_body[i]) * weights[k]
		_raw_live[i] = to_local * skinned
	GEOMETRY.coat_line_total_length(_rest_local, _raw_live, _live)
	GEOMETRY.fill_line_frames(_rest_local, _live, _frames.basis_x, _frames.basis_y,
		_frames.basis_z, _frames.origin)
	var last := _line_count - 1
	for i in LINE_SAMPLES:
		_frames.live_y[i] = _live[mini(i, last)].y
	_frames.active = _enabled and _line_count >= 2
	_upload_frames()


## Rebuild the coat line. The wrapper owns the profiler chunk and the retry log; the private body
## below is the body-coat scan the retry loop is expensive for.
func rebuild() -> bool:
	PERF.begin("coat_line_rebuild")
	var ok := _rebuild()
	PERF.end("coat_line_rebuild")
	if ok:
		_failure_logged = ""
		L.debug("coat line rebuilt id=%s samples=%d trigger=%s", [
			_pony_id(), _line_count, _reason()])
	else:
		_log_failure()
	return ok


## Re-find the drawn body coat, resample the midline and rebuild the frames. Called on attach, a
## body or mesh swap or a placement change; the retry path calls it through the wrapper.
func _rebuild() -> bool:
	_built = false
	_built_mesh_id = 0
	_line_count = 0
	_pose_ready = false
	_frames.active = false
	_rest_local = PackedVector3Array()
	_live = PackedVector3Array()
	_raw_live = PackedVector3Array()
	_rest_body = PackedVector3Array()
	_sample_bone_slots = []
	_sample_weights = []
	_unique_bones = PackedInt32Array()
	_bone_bind = []
	_bone_matrices = []
	_bone_slot = {}
	_body_mesh = null
	_body_mesh_id = 0
	last_error = ""
	# A failed build must not leave the anatomy material or the garment on the old line.
	_upload_static()
	if not is_instance_valid(mesh) or not is_instance_valid(skeleton) \
			or not is_instance_valid(placement):
		last_error = "no anatomy mesh"
		return false
	var source := mesh.mesh as ArrayMesh
	if source == null or source.get_surface_count() != 1:
		last_error = "anatomy mesh is not one surface"
		return false
	var base_value: Variant = placement.base_place()
	if not base_value is Transform3D:
		last_error = "no anatomy placement"
		return false
	var base := base_value as Transform3D
	var hips_index := skeleton.find_bone(HIPS_BONE)
	if hips_index < 0:
		last_error = "no pony_hips bone"
		return false
	var arrays: Array = source.surface_get_arrays(0)
	if arrays.size() != Mesh.ARRAY_MAX or arrays[Mesh.ARRAY_VERTEX] == null:
		last_error = "anatomy mesh has no vertices"
		return false
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty():
		last_error = "anatomy mesh has no vertices"
		return false
	var y_min := vertices[0].y
	var y_max := vertices[0].y
	var z_min := vertices[0].z
	var z_max := vertices[0].z
	for vertex in vertices:
		y_min = minf(y_min, vertex.y)
		y_max = maxf(y_max, vertex.y)
		z_min = minf(z_min, vertex.z)
		z_max = maxf(z_max, vertex.z)
	var found := BODY_COAT.resolve(pony)
	if found.is_empty():
		last_error = "no drawn body coat"
		return false
	var body := found.get("mesh") as MeshInstance3D
	var surface := int(found.get("surface", -1))
	if not is_instance_valid(body) or body.mesh == null or surface < 0 \
			or surface >= body.mesh.get_surface_count() or body.skin == null:
		last_error = "no skinned body coat"
		return false
	var body_arrays: Array = body.mesh.surface_get_arrays(surface)
	if body_arrays.size() != Mesh.ARRAY_MAX or body_arrays[Mesh.ARRAY_VERTEX] == null \
			or body_arrays[Mesh.ARRAY_BONES] == null or body_arrays[Mesh.ARRAY_WEIGHTS] == null:
		last_error = "body coat is not skinned"
		return false
	var body_vertices: PackedVector3Array = body_arrays[Mesh.ARRAY_VERTEX]
	var body_bones: PackedInt32Array = body_arrays[Mesh.ARRAY_BONES]
	var body_weights: PackedFloat32Array = body_arrays[Mesh.ARRAY_WEIGHTS]
	if body_vertices.is_empty():
		last_error = "body coat has no vertices"
		return false
	var names := PackedStringArray()
	var binds: Array[Transform3D] = []
	for i in body.skin.get_bind_count():
		names.append(String(body.skin.get_bind_name(i)))
		binds.append(body.skin.get_bind_pose(i))
	var samples := GEOMETRY.coat_line_midline(body_vertices, body_bones, body_weights,
		names, base.affine_inverse(), y_min, y_max, z_min - LINE_Z_MARGIN_M,
		z_max + LINE_Z_MARGIN_M, LINE_SAMPLES, LINE_X_BAND_M, LINE_OUTER_SLAB_M,
		LINE_MIN_DUPLICATE_M)
	var points: PackedVector3Array = samples.get("points", PackedVector3Array())
	var locs: PackedVector3Array = samples.get("local", PackedVector3Array())
	var influences: Array = samples.get("influences", [])
	if points.size() < 2 or locs.size() != points.size() or influences.size() != points.size():
		last_error = "no body coat at the anatomy"
		return false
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
				slot = _unique_bones.size()
				_bone_slot[bone] = slot
				_unique_bones.append(bone)
				_bone_bind.append(_bind_pose(bone_name, names, binds))
				_bone_matrices.append(Transform3D.IDENTITY)
			slots.append(slot)
			weights.append(weight)
			total += weight
		if slots.is_empty():
			continue
		if total > 0.0:
			for k in weights.size():
				weights[k] /= total
		_rest_body.append(points[i])
		_rest_local.append(locs[i])
		_sample_bone_slots.append(slots)
		_sample_weights.append(weights)
	_line_count = _rest_body.size()
	if _line_count < 2:
		last_error = "anatomy bones are missing"
		return false
	_live.resize(_line_count)
	_raw_live.resize(_line_count)
	_hips_index = hips_index
	_hips_rest = skeleton.get_bone_global_rest(_hips_index)
	_built_mesh_id = mesh.mesh.get_instance_id()
	_body_mesh = body
	_body_mesh_id = body.mesh.get_instance_id()
	_built_place = base
	_built = true
	_retry_at_msec = 0
	_reset_frames()
	_upload_static()
	_upload_frames()
	return true


func _pony_id() -> String:
	if not is_instance_valid(pony):
		return "?"
	var id := str(pony.get_meta("relationship_id", ""))
	return id if not id.is_empty() else String(pony.name)


func _reason() -> String:
	return _rebuild_reason if not _rebuild_reason.is_empty() else "direct"


## One line per mare and failure signature: the retry loop is otherwise silent, and this names
## which side of the build failed (body skin/skeleton, anatomy mesh or the midline scan).
func _log_failure() -> void:
	var body_name := "-"
	var body_visible := false
	var body_skin := false
	var body_skeleton := "-"
	var body_mesh_id := 0
	if is_instance_valid(_body_mesh):
		body_name = String(_body_mesh.name)
		body_visible = _body_mesh.is_visible_in_tree()
		body_skin = _body_mesh.skin != null
		body_skeleton = String(_body_mesh.skeleton)
		if _body_mesh.mesh != null:
			body_mesh_id = _body_mesh.mesh.get_instance_id()
	var anatomy_mesh_id := 0
	if is_instance_valid(mesh) and mesh.mesh != null:
		anatomy_mesh_id = mesh.mesh.get_instance_id()
	var signature := "%s|%s|%s|%s|%s|%d|%d|%d" % [
		_pony_id(), _reason(), last_error, str(body_visible), str(body_skin),
		body_mesh_id, anatomy_mesh_id, _built_mesh_id]
	if signature == _failure_logged:
		return
	_failure_logged = signature
	L.debug("coat line failed id=%s trigger=%s error=%s built=%s line=%d body=%s visible=%s skin=%s skeleton=%s body_mesh=%d anatomy_mesh=%d built_mesh=%d", [
		_pony_id(), _reason(), last_error, str(_built), _line_count, body_name,
		str(body_visible), str(body_skin), body_skeleton, body_mesh_id, anatomy_mesh_id,
		_built_mesh_id])


## The body bind pose for a bone name, in the body skin's bind order.
func _bind_pose(bone_name: String, names: PackedStringArray,
		binds: Array[Transform3D]) -> Transform3D:
	var index := names.find(bone_name)
	if index < 0 or index >= binds.size():
		return Transform3D.IDENTITY
	return binds[index]


## Debug-only view of the built line in anatomy-local space. Empty when the line is not built.
func debug_data() -> Dictionary:
	if not _built or _line_count < 2:
		return {}
	return {
		"rest": _rest_local,
		"raw": _raw_live,
		"live": _live,
		"basis_x": _frames.basis_x,
		"basis_z": _frames.basis_z,
	}


## The deformed local point for the act's hole anchor. Matches the shader's mapping.
func deform_point(local: Vector3) -> Vector3:
	if not _built or _line_count < 2:
		return local
	return GEOMETRY.line_point_at(local, _rest_local, _frames.basis_x, _frames.basis_y,
		_frames.basis_z, _frames.origin)


## The deformed local direction for the act's opening normal. Matches the shader's mapping.
func deform_direction(local: Vector3) -> Vector3:
	if not _built or _line_count < 2:
		return local
	return GEOMETRY.line_direction_at(local, _rest_local, _frames.basis_x, _frames.basis_y,
		_frames.basis_z, _frames.origin)


func _ensure_upload_arrays() -> void:
	if _frames.basis_x.size() == LINE_SAMPLES \
			and _frames.basis_y.size() == LINE_SAMPLES \
			and _frames.basis_z.size() == LINE_SAMPLES \
			and _frames.origin.size() == LINE_SAMPLES \
			and _frames.live_y.size() == LINE_SAMPLES:
		return
	_frames.basis_x.resize(LINE_SAMPLES)
	_frames.basis_y.resize(LINE_SAMPLES)
	_frames.basis_z.resize(LINE_SAMPLES)
	_frames.origin.resize(LINE_SAMPLES)
	_frames.live_y.resize(LINE_SAMPLES)


func _reset_frames() -> void:
	_ensure_upload_arrays()
	for i in LINE_SAMPLES:
		_frames.basis_x[i] = Vector3.RIGHT
		_frames.basis_y[i] = Vector3.UP
		_frames.basis_z[i] = Vector3.BACK
		_frames.origin[i] = Vector3.ZERO
		_frames.live_y[i] = _rest_local[mini(i, _rest_local.size() - 1)].y \
			if not _rest_local.is_empty() else 0.0
	_frames.active = false
	# Debug-only lines: at rest the raw and constrained lines sit on the coat line, not at zero.
	if _live.size() == _rest_local.size():
		for i in _rest_local.size():
			_live[i] = _rest_local[i]
	if _raw_live.size() == _rest_local.size():
		for i in _rest_local.size():
			_raw_live[i] = _rest_local[i]


func _upload_static() -> void:
	if not is_instance_valid(material):
		return
	var padded := PackedVector3Array()
	padded.resize(LINE_SAMPLES)
	var last := _rest_local[_rest_local.size() - 1] if not _rest_local.is_empty() \
		else Vector3.ZERO
	for i in LINE_SAMPLES:
		padded[i] = _rest_local[mini(i, _rest_local.size() - 1)] if not _rest_local.is_empty() \
			else last
	material.set_shader_parameter("line_rest", padded)
	material.set_shader_parameter("line_count", _line_count if _enabled else 0)


func _upload_frames() -> void:
	if not is_instance_valid(material):
		return
	_ensure_upload_arrays()
	material.set_shader_parameter("line_basis_x", _frames.basis_x)
	material.set_shader_parameter("line_basis_y", _frames.basis_y)
	material.set_shader_parameter("line_basis_z", _frames.basis_z)
	material.set_shader_parameter("line_origin", _frames.origin)
