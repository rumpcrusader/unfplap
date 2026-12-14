extends Node
## The markers outlive the act, so the debug service draws them: the stage answers one boolean for
## the live hole, and the view chases both anatomy nodes itself. Keeping them as scene children
## means an act teardown or a body swap cannot leave attachment-bound markers behind.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const HOST := preload("res://mods/unfplap/debug/host.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const VULVA_COLOR := Color(1.0, 0.1, 0.75)
const ANUS_COLOR := Color(1.0, 0.35, 0.05)
const TIP_COLOR := Color(0.1, 1.0, 0.4)

var host: HOST = null
var _opening: MeshInstance3D = null
var _tip: MeshInstance3D = null


func _ready() -> void:
	set_process(false)


## The Debug switch. The debug executor pushes it on every settings refresh and a world enter.
func set_enabled(on: bool) -> void:
	set_process(on)
	if not on:
		_clear()


func _process(_delta: float) -> void:
	PERF.begin("debug_aim_points")
	_tick()
	PERF.end("debug_aim_points")


func _tick() -> void:
	var ctx := host.context() if host != null else null
	if ctx == null or host.anatomy == null:
		_clear()
		return
	var mare := host.anatomy.mare(ctx.mare)
	var anon := host.anatomy.player(ctx.player)
	if not is_instance_valid(_opening):
		_opening = _marker(VULVA_COLOR)
	if not is_instance_valid(_tip):
		_tip = _marker(TIP_COLOR)
	var point := Vector3.INF
	if is_instance_valid(ctx.anatomy_stage):
		point = ctx.anatomy_stage.opening()
	if (not point.is_finite() or point.length_squared() < 0.000001) and is_instance_valid(mare):
		point = mare.opening_point()
	_opening.visible = point.is_finite()
	if point.is_finite():
		_opening.global_position = point
		var anal := is_instance_valid(ctx.anatomy_stage) and ctx.anatomy_stage.debug_targets_anus()
		_tint(_opening, ANUS_COLOR if anal else VULVA_COLOR)
	var tip := anon.tip_world() if is_instance_valid(anon) and anon.showing() else Vector3.INF
	_tip.visible = tip.is_finite()
	if tip.is_finite():
		_tip.global_position = tip


func _clear() -> void:
	if is_instance_valid(_opening):
		_opening.visible = false
		_opening.queue_free()
	if is_instance_valid(_tip):
		_tip.visible = false
		_tip.queue_free()
	_opening = null
	_tip = null


func _marker(color: Color) -> MeshInstance3D:
	var marker := _sphere(color)
	var tree := get_tree()
	var scene: Node = tree.current_scene if tree != null else null
	if is_instance_valid(scene):
		scene.add_child(marker)
	else:
		add_child(marker)
	return marker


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
