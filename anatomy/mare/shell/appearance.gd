extends RefCounted
## The anatomy shell material and its skin tones. The teats and the midline skin strip are separate
## skinned parts, so this module colours only the mesh the shape module deforms.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")
const SKIN_TONES := preload("res://mods/unfplap/shared/skin_tones.gd")

var pony: Node3D
var mesh: MeshInstance3D
var shapes: RefCounted
## The presented body's shared handle. The form it carries supplies the identity and skin tones.
var _handle: Body = null


func setup(pony_node: Node3D, shapes_node: RefCounted) -> void:
	pony = pony_node
	shapes = shapes_node
	_handle = Body.for_id(BODY_FORM.default_form(pony).pony_id, pony)


## The presented handle supplies the identity whose coat colours the shell material follows.
func set_handle(value: Body) -> void:
	_handle = value


func _identity() -> Resource:
	return _handle.identity() if _handle != null else null


func _exclude_from_outline(mesh: MeshInstance3D) -> void:
	if _handle != null:
		_handle.exclude_from_outline(mesh)


func set_mesh(mesh_node: MeshInstance3D) -> void:
	mesh = mesh_node


## The material currently applied to the anatomy mesh, for the coat line.
func material() -> ShaderMaterial:
	if not is_instance_valid(mesh):
		return null
	return mesh.get_surface_override_material(0) as ShaderMaterial


## Build the anatomy material and apply it to the mesh. The shape module reapplies the blend
## shapes and the cut after the material exists. `missionary` selects the fold-coloring hack.
func apply_material(missionary: bool) -> void:
	if not is_instance_valid(mesh) or not is_instance_valid(pony) or shapes == null:
		return
	var material := ShaderMaterial.new()
	material.shader = load("res://mods/unfplap/shaders/anatomy.gdshader")
	var tones := _skin_tones()
	material.set_shader_parameter("skin_color", tones[0])
	material.set_shader_parameter("skin_shadow", tones[1])
	var inner_color := C.vulva_inner_color
	var clitoris_color := C.clitoris_color
	material.set_shader_parameter("inner_color", inner_color)
	material.set_shader_parameter("inner_shadow", inner_color.darkened(0.22))
	material.set_shader_parameter("clitoris_color", clitoris_color)
	material.set_shader_parameter("clitoris_shadow", clitoris_color.darkened(0.22))
	material.set_shader_parameter("fold_coloring",
		0.0 if missionary and C.disable_fold_coloring else 1.0)
	var world_scale := maxf(mesh.global_transform.basis.get_scale().x, 0.001)
	material.set_shader_parameter("vulva_centre", GEOMETRY.WINKING_OPENING)
	material.set_shader_parameter("anal_centre", GEOMETRY.ANAL_SHADER_CENTRE)
	# The mesh carries the ponut shape in its blend keys; the coat side reads `anal_scale`.
	material.set_shader_parameter("anal_scale", 1.0)
	material.set_shader_parameter("lip_radius", shapes.lip_radius())
	material.set_shader_parameter("lip_outer", shapes.lip_radius() * GEOMETRY.LIP_OUTER_FACTOR)
	material.set_shader_parameter("lip_vertical",
		clampf(C.lip_vertical, 0.0, 1.0))
	material.set_shader_parameter("vulva_height", C.vulva_height)
	var identity := _identity()
	var coat_fill: Variant = identity.get("coat_fill") if identity != null else null
	var coat_shade: Variant = identity.get("coat_shade") if identity != null else null
	material.set_shader_parameter("coat_color",
		coat_fill if coat_fill is Color else Color(0.8, 0.8, 0.8))
	material.set_shader_parameter("coat_shadow",
		coat_shade if coat_shade is Color else Color(0.68, 0.68, 0.68))
	material.set_shader_parameter("hole_target", shapes.wide() / world_scale)
	mesh.set_surface_override_material(0, material)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_exclude_from_outline(mesh)
	shapes.refresh_winking()


func _skin_tones() -> Array[Color]:
	var identity := _identity()
	var fill: Variant = identity.get("coat_fill") if identity != null else null
	var shade: Variant = identity.get("coat_shade") if identity != null else null
	var base: Color = fill if fill is Color else Color(0.8, 0.8, 0.8)
	var dark: Color = shade if shade is Color else Color(0.68, 0.68, 0.68)
	return SKIN_TONES.of(base, dark, C.skin_tone)
