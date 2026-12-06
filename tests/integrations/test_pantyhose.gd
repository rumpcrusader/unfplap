extends "res://mods/unfplap/tests/support/suite.gd"
## The Pantyhose & Panties world adapter: the coat line frames the cloth lift follows and the
## per-pony compatibility material that carries them.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_pantyhose.gd

const HULL := preload("res://mods/unfplap/anatomy/garment_hull.gd")
const COAT_LINE := preload("res://mods/unfplap/anatomy/coat_line.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const INTEGRATION := preload("res://mods/unfplap/integrations/pantyhose.gd")
const CUT_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_cut.gdshader")
const SHEER_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_sheer.gdshader")


## One pony's fake anatomy state: the hull and line its worn nodes read.
class Source extends RefCounted:
	var hull: HULL.Hull = null
	var line: COAT_FRAMES = null
	var xform := Transform3D.IDENTITY
	var visible := true


class FakeGarment extends ANATOMY.Garment:
	var source: Source = null

	func hull() -> RefCounted:
		return source.hull if source != null else null

	func transform() -> Transform3D:
		return source.xform if source != null else Transform3D.IDENTITY

	func parent() -> Node3D:
		return null

	func visible() -> bool:
		return source.visible if source != null else false

	func coat_line() -> COAT_FRAMES:
		return source.line if source != null else null


class FakeAnatomy extends ANATOMY:
	var by_pony: Dictionary = {}

	func garment(pony: Node3D) -> ANATOMY.Garment:
		var handle := FakeGarment.new(null)
		handle.source = by_pony.get(pony)
		return handle

	func rebuild_garment() -> void:
		pass


class FakeGame extends Node:
	var mares: Array = []


var _ponies: Array[Node] = []


func run() -> void:
	var scene := _make_world()
	var game: FakeGame = scene["game"]
	var anatomy: FakeAnatomy = scene["anatomy"]
	var integration: INTEGRATION = scene["integration"]
	var first := _pony("Rarity")
	var second := _pony("Applejack")
	game.mares = [first, second]
	var source_material := _material(CUT_SHADER)
	var first_node := _garment(first, "panties-lace", source_material)
	var second_node := _garment(second, "pantyhose-fishnet", source_material)
	var sheer_node := _garment(first, "pantyhose-sheer", _material(SHEER_SHADER))
	var hull := HULL.build(_fixture_mesh(), 8, 8, 0)
	check(hull != null, "the fixture hull builds")
	if hull == null:
		_free_world(scene)
		finish()
		return
	var first_line := _line(0.01)
	var second_line := _line(0.02)
	anatomy.by_pony[first] = _source(hull, first_line)
	anatomy.by_pony[second] = _source(hull, second_line)

	integration.scan()
	var first_material := first_node.get_surface_override_material(0) as ShaderMaterial
	var second_material := second_node.get_surface_override_material(0) as ShaderMaterial
	check(first_material != null and second_material != null,
		"the worn nodes copy the verified pack shader")
	check(first_material != second_material,
		"one shared source material becomes a copy per pony")
	if first_material != null:
		check(bool(first_material.get_shader_parameter("hull_line_on")),
			"the first pony's line is on")
		check(first_material.get_shader_parameter("hull_line_origin") == first_line.origin,
			"the first pony's line frames reach its copied material")
		check(first_material.get_shader_parameter("hull_line_live_y") == first_line.live_y,
			"the first pony's live Y reaches its copied material")
	if second_material != null:
		check(bool(second_material.get_shader_parameter("hull_line_on")),
			"the second pony's line is on")
		check(second_material.get_shader_parameter("hull_line_origin") == second_line.origin,
			"the second pony's line frames reach its copied material")
		check(second_material.get_shader_parameter("hull_line_live_y") == second_line.live_y,
			"the second pony's live Y reaches its copied material")
	var sheer_material := sheer_node.get_surface_override_material(0) as ShaderMaterial
	check(sheer_material != null, "the sheer pack shader also copies")
	if sheer_material != null:
		check(bool(sheer_material.get_shader_parameter("hull_line_on")),
			"the sheer copy carries the pony's line")

	first_line.active = false
	integration.scan()
	if first_material != null:
		check(not bool(first_material.get_shader_parameter("hull_line_on")),
			"an inactive line clears the lift")
	if second_material != null:
		check(bool(second_material.get_shader_parameter("hull_line_on")),
			"one pony's inactive line leaves the other's on")

	_free_world(scene)
	finish()


func _make_world() -> Dictionary:
	var game := FakeGame.new()
	root.add_child(game)
	var anatomy := FakeAnatomy.new()
	var integration := INTEGRATION.new()
	integration.name = "TestPantyhose"
	integration.mod_active = func() -> bool: return true
	integration.setup()
	integration.wire(anatomy)
	root.add_child(integration)
	integration.on_world(game)
	integration.set_process(false)
	return {"game": game, "anatomy": anatomy, "integration": integration}


func _free_world(scene: Dictionary) -> void:
	var integration: Node = scene.get("integration")
	if is_instance_valid(integration):
		integration.call("on_world_closed")
		integration.free()
	var game: Node = scene.get("game")
	if is_instance_valid(game):
		game.free()
	var anatomy: Node = scene.get("anatomy")
	if is_instance_valid(anatomy):
		anatomy.free()
	for pony: Node in _ponies:
		if is_instance_valid(pony):
			pony.free()
	_ponies.clear()


func _pony(pony_name: String) -> Node3D:
	var pony := Node3D.new()
	pony.name = pony_name
	root.add_child(pony)
	_ponies.append(pony)
	return pony


func _source(hull: HULL.Hull, line: COAT_FRAMES) -> Source:
	var source := Source.new()
	source.hull = hull
	source.line = line
	return source


func _line(offset_x: float) -> COAT_FRAMES:
	var frames := COAT_FRAMES.new()
	frames.active = true
	var count := COAT_LINE.LINE_SAMPLES
	frames.basis_x.resize(count)
	frames.basis_y.resize(count)
	frames.basis_z.resize(count)
	frames.origin.resize(count)
	frames.live_y.resize(count)
	for i in count:
		frames.basis_x[i] = Vector3.RIGHT
		frames.basis_y[i] = Vector3.UP
		frames.basis_z[i] = Vector3.BACK
		frames.origin[i] = Vector3(offset_x, 0.0, 0.0)
		frames.live_y[i] = 0.1 + float(i) * 0.01
	return frames


func _fixture_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(0.0, 0.0, 0.01), Vector3(0.02, 0.0, 0.01),
		Vector3(0.02, 0.02, 0.01), Vector3(0.0, 0.02, 0.01),
		Vector3(0.0, 0.0, -0.02), Vector3(0.02, 0.0, -0.02),
		Vector3(0.02, 0.02, -0.02), Vector3(0.0, 0.02, -0.02),
	])
	var normals := PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK,
		Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD,
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _garment_mesh(material: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array([
		Vector3(0.0, 0.0, 0.0), Vector3(0.01, 0.0, 0.0), Vector3(0.0, 0.01, 0.0),
	])
	var normals := PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var indices := PackedInt32Array([0, 1, 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh


func _garment(pony: Node3D, kind: String, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = "Wear_" + kind
	node.mesh = _garment_mesh(material)
	pony.add_child(node)
	return node


func _material(shader: Shader) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.render_priority = 2
	material.set_shader_parameter("colour", Color(0.1, 0.2, 0.3, 1.0))
	return material
