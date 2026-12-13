extends RefCounted
## Debug aim markers for the live opening and the player tip. The act owns the contact, so the
## markers are the act's own read of the two nodes its stage resolved; nothing here is act state.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const MareNode := preload("res://mods/unfplap/anatomy/mare/node.gd")
const AnonNode := preload("res://mods/unfplap/anatomy/anon/node.gd")

var _mare: MareNode = null
var _anon: AnonNode = null
var _opening: MeshInstance3D = null
var _tip: MeshInstance3D = null


func setup(mare: MareNode, anon: AnonNode) -> void:
	_mare = mare
	_anon = anon
	_build()


## One frame's marker positions. The current opening is pink on the vulva target and orange on
## the anus; the player tip is green. A missing node hides its marker.
func tick(anal: bool) -> void:
	if not C.debug_aim_points:
		clear()
		return
	if not is_instance_valid(_mare):
		clear()
		return
	if not is_instance_valid(_opening):
		_build()
	if not is_instance_valid(_opening):
		return
	var point := _mare.opening_point()
	var shown := point.is_finite()
	_opening.visible = shown
	if shown:
		_opening.global_position = point
		_tint(_opening, Color(1.0, 0.35, 0.05) if anal else Color(1.0, 0.1, 0.75))
	if not is_instance_valid(_tip):
		return
	var tip_shown := is_instance_valid(_anon) and _anon.showing()
	_tip.visible = tip_shown
	if tip_shown:
		var tip := _anon.tip_world()
		if tip.is_finite():
			_tip.global_position = tip
		else:
			_tip.visible = false


func clear() -> void:
	for point: MeshInstance3D in [_opening, _tip]:
		if is_instance_valid(point):
			point.queue_free()
	_opening = null
	_tip = null


func _build() -> void:
	if not is_instance_valid(_mare) or not C.debug_aim_points:
		return
	_opening = _sphere(Color(1.0, 0.1, 0.75))
	_tip = _sphere(Color(0.1, 1.0, 0.4))
	_mare.add_child(_opening)
	_mare.add_child(_tip)


func _tint(point: MeshInstance3D, color: Color) -> void:
	var material := point.material_override as StandardMaterial3D
	if material != null:
		material.albedo_color = color


func _sphere(color: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = 0.008
	sphere.height = 0.016
	sphere.radial_segments = 8
	sphere.rings = 4
	var mesh := MeshInstance3D.new()
	mesh.mesh = sphere
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.no_depth_test = true
	material.disable_receive_shadows = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = material
	mesh.visible = false
	return mesh
