extends RefCounted
## The clothing-facing surface model, split from the per-mare controller so a garment reads the
## body-space transform, the rest-depth field and the cached opening anchors without the mesh,
## coat, placement, teats or act shell.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const ATTACH := preload("res://mods/unfplap/anatomy/mare/shell/attach.gd")
const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")
const COAT_LINE := preload("res://mods/unfplap/anatomy/mare/coat/line.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const SURFACE_FIELD := preload("res://mods/unfplap/anatomy/mare/shell/surface_field.gd")
const Body := preload("res://mods/unfplap/body/body.gd")

var _pony: Node3D
var _attach: ATTACH
var _shapes: SHAPES
var _coat_line: COAT_LINE
var _handle: Body = null
## The cached `MareBody` for the per-frame surface transform.
var _surface_body: Node3D
## The cached local entrance point: the deformed resting hole, reused until the body is rebuilt.
var _entrance_local := Vector3.ZERO
var _entrance_ready := false


func setup(pony_node: Node3D, attach_node: ATTACH, shapes_node: SHAPES,
		coat_line_node: COAT_LINE, handle_node: Body) -> void:
	_pony = pony_node
	_attach = attach_node
	_shapes = shapes_node
	_coat_line = coat_line_node
	_handle = handle_node


## The presented body's shared handle. A revised form can change the drawn body, so the cached
## model goes stale with it.
func set_handle(value: Body) -> void:
	_handle = value
	_surface_body = null


## Drop the cached drawn body; a detach leaves the handle for the next attachment.
func invalidate_body() -> void:
	_surface_body = null


## The rest-surface depth field for the refined anatomy mesh; null when detached. The caller passes
## the grid it needs; the field's own static cache reuses a build for the same mesh, grid and shape.
func field(width: int, height: int, smoothing: int) -> SURFACE_FIELD.Field:
	if not _is_attached() or not is_instance_valid(_attach.mesh):
		return null
	var mesh := _attach.mesh.mesh as ArrayMesh
	if mesh == null:
		return null
	return SURFACE_FIELD.build(mesh, width, height, smoothing, C.anal_scale - 1.0)


## Drop the shared field cache so the next read rebuilds with the current shape scale.
func clear_field_cache() -> void:
	SURFACE_FIELD.clear_cache()


## Map an anatomy-local point into the surface's model space, the body's rest space.
## The body is cached, so this stays cheap on the every-frame path.
func transform() -> Transform3D:
	if not _is_attached() or not is_instance_valid(_attach.mesh):
		return Transform3D.IDENTITY
	if not is_instance_valid(_surface_body):
		_surface_body = null
		if is_instance_valid(_pony):
			_surface_body = _handle.body_mesh() if _handle != null else null
			if _surface_body == null:
				_surface_body = _pony
	if not is_instance_valid(_surface_body):
		return Transform3D.IDENTITY
	return _surface_body.global_transform.affine_inverse() * _attach.mesh.global_transform


## True only while the poll shows the mesh; a hidden mesh leaves the cloth alone.
func visible() -> bool:
	return _is_attached() and is_instance_valid(_attach.mesh) and _attach.visible()


## The mesh the field is built in.
func mesh() -> MeshInstance3D:
	return _attach.mesh if _is_attached() and is_instance_valid(_attach.mesh) else null


## The coat line the cloth lift follows; the line owns and fills the view.
func coat_line() -> COAT_FRAMES:
	return _coat_line.frames() if _coat_line != null else null


## The act and fluid anchors follow the anatomy's coat line. The shader moves the visible
## opening; these two use the same frames so the shaft, droplets and drips stay on it.
func hole_point(mix := 0.0) -> Vector3:
	var mesh: MeshInstance3D = _shapes.winking_mesh()
	if not is_instance_valid(mesh) or _coat_line == null:
		return _shapes.hole_point(mix)
	var local: Vector3 = _shapes.hole_local(mix)
	local = _coat_line.deform_point(local)
	return mesh.global_transform * local


## The scan's resting entrance anchor: one deformed local point, mapped by the live mesh.
func entrance_point() -> Vector3:
	var mesh: MeshInstance3D = _shapes.winking_mesh()
	if not is_instance_valid(mesh):
		return _shapes.hole_point(0.0)
	if not _entrance_ready:
		if _coat_line == null:
			return _shapes.hole_point(0.0)
		_entrance_local = _coat_line.deform_point(_shapes.hole_local(0.0))
		_entrance_ready = true
	return mesh.global_transform * _entrance_local


## Drop the cached entrance: the mesh or the body was rebuilt.
func invalidate_entrance() -> void:
	_entrance_ready = false


func hole_rear() -> Vector3:
	var mesh: MeshInstance3D = _shapes.winking_mesh()
	if not is_instance_valid(mesh) or _coat_line == null:
		return _shapes.hole_rear()
	var local: Vector3 = _coat_line.deform_direction(Vector3.BACK)
	return (mesh.global_basis * local).normalized()


## Drop the shared field and the resting entrance together; a precision rebuild takes both.
func rebuild() -> void:
	clear_field_cache()
	invalidate_entrance()


func _is_attached() -> bool:
	return _attach != null and _attach.is_attached()
