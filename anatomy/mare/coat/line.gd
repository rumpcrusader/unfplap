extends RefCounted
## Per-pony coat line: the drawn body coat's midline through the intimate area, skinned with the
## coat's own weights. The shader bends every cross-section of the anatomy to follow it, so a
## stretched or fidgeting coat carries the shell instead of leaving it behind.

const BODY_COAT := preload("res://mods/unfplap/body/coat_surface.gd")
const LINE_MATH := preload("res://mods/unfplap/anatomy/mare/coat/line_math.gd")
const LINE_SAMPLE := preload("res://mods/unfplap/anatomy/mare/coat/line_sample.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## Must match `LINE_N` in `shaders/anatomy.gdshader` and in the cloth line include
## `integrations/shaders/pantyhose_common.gdshaderinc`; a source test pins both.
## 16 segments: the coat line carries one sample per segment boundary.
const LINE_SAMPLES := 17


var pony: Node3D
var placement: RefCounted
var mesh: MeshInstance3D
var skeleton: Skeleton3D
var material: ShaderMaterial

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

var _hips_index := -1
var _hips_rest := Transform3D.IDENTITY
var _built_mesh_id := 0
## The drawn coat the line was sampled from. A body swap or mesh rebuild invalidates it.
var _body_mesh: MeshInstance3D
var _body_mesh_id := 0
var _built := false
## The cached static sample. A body, anatomy or rest-placement change replaces it; a pose, walk or
## far-LOD change never does.
var _sample: LINE_SAMPLE.Sample = null
## The scan behind the cached sample; one per line so its bone-slot lookup survives a resample.
var _builder := LINE_SAMPLE.Builder.new()
## A missing mesh, skeleton or coat is a stable condition; do not scan for it every frame.
var _retry_at_msec := 0

## The published frames: the anatomy shader and the cloth lift read the same table.
var _frames := COAT_FRAMES.new()
var _line_count := 0
## The debug toggle. Off uploads `line_count = 0`, so the mesh stays rigid.
var _enabled := false
## The last visibility the controller passed. The skeleton signal skips while hidden.
var _hidden := true
## True once the signal has supplied a final (modifier-applied) pose.
var _pose_ready := false
## The rendered frame whose final pose the line has already read.
var _computed_frame := -1
## The live samples of the last uploaded frame set, so an unchanged pose skips the fill and upload.
var _uploaded_live := PackedVector3Array()
var _uploaded_active := false
var _uploaded_valid := false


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
	_computed_frame = -1
	_uploaded_live = PackedVector3Array()
	_uploaded_active = false
	_uploaded_valid = false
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
	_uploaded_valid = false
	_upload_frames()


## The frames the anatomy shader bends with, published for the cloth lift.
func frames() -> COAT_FRAMES:
	return _frames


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
	_computed_frame = -1
	_frames.active = false
	_uploaded_live = PackedVector3Array()
	_uploaded_active = false
	_uploaded_valid = false
	_rest_local = PackedVector3Array()
	_live = PackedVector3Array()
	_rest_body = PackedVector3Array()
	_sample_bone_slots = []
	_sample_weights = []
	_unique_bones = PackedInt32Array()
	_bone_bind = []
	_bone_matrices = []
	_body_mesh = null
	_body_mesh_id = 0
	_sample = null


## The debug toggle. Off uploads `line_count = 0` so the mesh stays rigid; on re-uploads the line
## and lets the next pose compute the frames.
func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	_pose_ready = false
	if not enabled:
		_hidden = true
		_uploaded_valid = false
		_reset_frames()
		_upload_frames()
	_upload_static()


func is_enabled() -> bool:
	return _enabled


## Called every frame; builds the line lazily and lets the pose signal fill it. A hidden body or
## far LOD keeps the built line: the near coat mesh still exists, only its drawing is off.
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
		and _body_mesh.mesh.get_instance_id() == _body_mesh_id
	var base_ok := _sample == null or _sample.base.is_equal_approx(base)
	if not _built or _built_mesh_id == 0 or not is_instance_valid(mesh.mesh) \
			or mesh.mesh.get_instance_id() != _built_mesh_id or not body_ok or not base_ok:
		var now := Time.get_ticks_msec()
		if now < _retry_at_msec:
			return
		if not rebuild():
			_retry_at_msec = now + 2000
			return
	if not _pose_ready:
		_compute_frames()


## The skeleton's final pose, after every `SkeletonModifier3D`. Outside this signal the skeleton
## reports its unmodified pose, so the coat's own stretch and fidget rotations would be missed.
## Godot restores that pose once the signal returns, so the compute runs here and now. A second
## update in the same rendered frame reuses the result instead of rebuilding the line again.
func _on_skeleton_updated() -> void:
	if _hidden:
		return
	_pose_ready = true
	var frame := Engine.get_process_frames()
	if frame == _computed_frame:
		return
	_computed_frame = frame
	_compute_frames()


## Skin every coat sample with its full body influence and build the line frames. The wrapper
## times the skeleton signal's per-frame compute; the body below keeps its early exits.
func _compute_frames() -> void:
	PERF.begin("coat_line_compute")
	_compute_frames_body()
	PERF.end("coat_line_compute")


func _compute_frames_body() -> void:
	if not _enabled or not _built or _line_count < 2 or not is_instance_valid(skeleton) \
			or not is_instance_valid(material) or not is_instance_valid(placement):
		return
	var base_value: Variant = placement.base_place()
	if not base_value is Transform3D:
		return
	var base_inv := (base_value as Transform3D).affine_inverse()
	_ensure_upload_arrays()
	var hips_delta := skeleton.get_bone_global_pose(_hips_index) * _hips_rest.affine_inverse()
	var to_local := base_inv * hips_delta.affine_inverse()
	for i in _unique_bones.size():
		_bone_matrices[i] = skeleton.get_bone_global_pose(_unique_bones[i]) * _bone_bind[i]
	for i in _rest_body.size():
		_rest_local[i] = base_inv * _rest_body[i]
		var skinned := Vector3.ZERO
		var slots := _sample_bone_slots[i]
		var weights := _sample_weights[i]
		for k in slots.size():
			skinned += (_bone_matrices[slots[k]] * _rest_body[i]) * weights[k]
		_raw_live[i] = to_local * skinned
	LINE_MATH.coat_line_total_length(_rest_local, _raw_live, _live)
	var active := _enabled and _line_count >= 2
	var same := _uploaded_valid and _uploaded_active == active \
		and _uploaded_live.size() == _live.size()
	if same:
		for i: int in _live.size():
			if _live[i] != _uploaded_live[i]:
				same = false
				break
	if same:
		return
	if _uploaded_live.size() != _live.size():
		_uploaded_live.resize(_live.size())
	for i: int in _live.size():
		_uploaded_live[i] = _live[i]
	_uploaded_active = active
	_uploaded_valid = true
	LINE_MATH.fill_line_frames(_rest_local, _live, _frames.basis_x, _frames.basis_y,
		_frames.basis_z, _frames.origin)
	var last := _line_count - 1
	for i: int in LINE_SAMPLES:
		_frames.live_y[i] = _live[mini(i, last)].y
	_frames.active = active
	_upload_frames()


## Re-find the drawn body coat, reuse the cached sample or resample the midline, and rebuild the
## frames. The sample depends on the body coat, the anatomy mesh and the rest placement; the live
## pose, walking and the far LOD never invalidate it.
func rebuild() -> bool:
	_built = false
	_built_mesh_id = 0
	_line_count = 0
	_pose_ready = false
	_frames.active = false
	_uploaded_live = PackedVector3Array()
	_uploaded_active = false
	_uploaded_valid = false
	_rest_local = PackedVector3Array()
	_live = PackedVector3Array()
	_raw_live = PackedVector3Array()
	_rest_body = PackedVector3Array()
	_sample_bone_slots = []
	_sample_weights = []
	_unique_bones = PackedInt32Array()
	_bone_bind = []
	_bone_matrices = []
	_body_mesh = null
	_body_mesh_id = 0
	# A failed build must not leave the anatomy material or the cloth on the old line.
	_upload_static()
	if not is_instance_valid(mesh) or not is_instance_valid(skeleton) \
			or not is_instance_valid(placement):
		return false
	var base_value: Variant = placement.base_place()
	if not base_value is Transform3D:
		return false
	var base := base_value as Transform3D
	var sample := _builder.build(pony, mesh, skeleton, base, LINE_SAMPLES)
	if sample == null:
		return false
	_sample = sample
	_apply_sample(sample, base)
	# A shared sample carries the first pony's body mesh; the line itself follows this body.
	var found := BODY_COAT.resolve(pony, false)
	if found != null and is_instance_valid(found.mesh):
		_body_mesh = found.mesh
		_body_mesh_id = found.mesh.mesh.get_instance_id() if found.mesh.mesh != null else 0
	_built = true
	_retry_at_msec = 0
	_uploaded_valid = false
	_reset_frames()
	_upload_static()
	_upload_frames()
	return true


## Copy the cached sample onto the live fields and rebuild the anatomy-local rest line for `base`.
func _apply_sample(sample: LINE_SAMPLE.Sample, base: Transform3D) -> void:
	_rest_body = sample.rest_body
	_sample_bone_slots = sample.bone_slots
	_sample_weights = sample.weights
	_unique_bones = sample.unique_bones
	_bone_bind = sample.bone_bind
	_bone_matrices.resize(_unique_bones.size())
	for i in _unique_bones.size():
		_bone_matrices[i] = Transform3D.IDENTITY
	_hips_index = sample.hips_index
	_hips_rest = sample.hips_rest
	_body_mesh = sample.body_mesh
	_body_mesh_id = sample.body_mesh_id
	_built_mesh_id = sample.anatomy_mesh_id
	_line_count = sample.line_count
	_live.resize(_line_count)
	_raw_live.resize(_line_count)
	_rest_local.resize(_line_count)
	var base_inv := base.affine_inverse()
	for i in _rest_body.size():
		_rest_local[i] = base_inv * _rest_body[i]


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
	return LINE_MATH.line_point_at(local, _rest_local, _frames.basis_x, _frames.basis_y,
		_frames.basis_z, _frames.origin)


## The deformed local direction for the act's opening normal. Matches the shader's mapping.
func deform_direction(local: Vector3) -> Vector3:
	if not _built or _line_count < 2:
		return local
	return LINE_MATH.line_direction_at(local, _rest_local, _frames.basis_x, _frames.basis_y,
		_frames.basis_z)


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
	_frames.revision += 1
	material.set_shader_parameter("line_basis_x", _frames.basis_x)
	material.set_shader_parameter("line_basis_y", _frames.basis_y)
	material.set_shader_parameter("line_basis_z", _frames.basis_z)
	material.set_shader_parameter("line_origin", _frames.origin)
