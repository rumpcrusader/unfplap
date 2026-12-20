extends "res://mods/unfplap/tests/support/suite.gd"
## The Pantyhose & Panties world adapter: the coat line frames the cloth lift follows and the
## per-pony compatibility material that carries them.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_pantyhose.gd

const SURFACE_FIELD := preload("res://mods/unfplap/anatomy/mare/shell/surface_field.gd")
const COAT_LINE := preload("res://mods/unfplap/anatomy/mare/coat/line.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const MARE_NODE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const INTEGRATION := preload("res://mods/unfplap/integrations/pantyhose.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const CUT_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_cut.gdshader")
const SHEER_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_sheer.gdshader")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## One pony's fake anatomy state: the surface field and line its worn nodes read.
class Source extends RefCounted:
	var field: SURFACE_FIELD.Field = null
	var line: COAT_FRAMES = null
	var xform := Transform3D.IDENTITY
	var visible := true
	var rebuilds := 0
	## The resolution the integration asked the surface field for.
	var resolution := Vector3i.ZERO


class FakeSurface extends MARE_NODE.Surface:
	var source: Source = null

	func field(width: int, height: int, smoothing: int) -> SURFACE_FIELD.Field:
		if source == null:
			return null
		source.resolution = Vector3i(width, height, smoothing)
		return source.field

	func transform() -> Transform3D:
		return source.xform if source != null else Transform3D.IDENTITY

	func mesh() -> MeshInstance3D:
		return null

	func visible() -> bool:
		return source.visible if source != null else false

	func coat_line() -> COAT_FRAMES:
		return source.line if source != null else null


class FakeMare extends MARE_NODE:
	var source: Source = null

	func _init() -> void:
		pass

	func surface() -> MARE_NODE.Surface:
		var handle := FakeSurface.new(null)
		handle.source = source
		return handle

	func rebuild_surface() -> void:
		if source != null:
			source.rebuilds += 1


class FakeAnatomy extends Anatomy:
	## presented body id -> the source that pony's own mare node answers with.
	var by_body: Dictionary = {}
	## presented body id -> the one fake node, a child so it dies with the service.
	var _nodes: Dictionary = {}

	func mare(body: BODY_HANDLE) -> MARE_NODE:
		var id := body.presented_id()
		var made: FakeMare = _nodes.get(id)
		if made == null:
			made = FakeMare.new()
			made.source = by_body.get(id)
			_nodes[id] = made
			add_child(made)
		return made


class FakeGame extends Node:
	var mares: Array = []


class FakePony extends Node3D:
	var far_mesh: MeshInstance3D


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
	var fixture := _fixture_mesh()
	var hull := SURFACE_FIELD.build(fixture, 8, 8, 0)
	check(hull != null, "the fixture field builds")
	if hull == null:
		_free_world(scene)
		finish()
		return
	var finer := SURFACE_FIELD.build(fixture, 4, 8, 0)
	check(finer != null and finer.resolution_x == 4 and finer.resolution_y == 8,
		"the field builds at the resolution it is passed")
	check(finer != hull, "a different resolution is a different field")
	var repeated := SURFACE_FIELD.build(fixture, 8, 8, 0)
	check(repeated == hull, "the shared field cache answers a repeated build")
	SURFACE_FIELD.clear_cache()
	var rebuilt := SURFACE_FIELD.build(fixture, 8, 8, 0)
	check(rebuilt != hull, "an explicit clear rebuilds the field")
	var first_line := _line(0.01)
	var second_line := _line(0.02)
	anatomy.by_body[BODY_HANDLE.of(first).presented_id()] = _source(hull, first_line)
	anatomy.by_body[BODY_HANDLE.of(second).presented_id()] = _source(hull, second_line)

	integration.scan()
	var first_material := first_node.get_surface_override_material(0) as ShaderMaterial
	var second_material := second_node.get_surface_override_material(0) as ShaderMaterial
	check_eq((anatomy.by_body[BODY_HANDLE.of(first).presented_id()] as Source).resolution,
		Vector3i(int(C.pantyhose_hull_width), int(C.pantyhose_hull_height),
			int(C.pantyhose_hull_smoothing)),
		"the integration asks the surface for the configured resolution")
	check(first_material != null and second_material != null,
		"the worn nodes copy the pinned pack-look shader")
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

	integration.scan()
	check(first_node.get_surface_override_material(0) == first_material,
		"a steady pass reuses the copied material")
	# A steady frame leaves the per-pony line uniforms alone; a new line revision rewrites them.
	if first_material != null:
		first_material.set_shader_parameter("hull_line_origin", PackedVector3Array())
		integration.scan()
		check((first_material.get_shader_parameter("hull_line_origin") as PackedVector3Array).is_empty(),
			"an unchanged coat line revision is not rewritten every frame")
		first_line.origin[0] = Vector3(0.5, 0.0, 0.0)
		first_line.revision += 1
		integration.scan()
		check(first_material.get_shader_parameter("hull_line_origin") == first_line.origin,
			"a new coat line revision reaches the copied material")
	# Inactive lines clear the flag once; a steady frame does not rewrite it.
	first_line.active = false
	integration.scan()
	check(not bool(first_material.get_shader_parameter("hull_line_on")),
		"an inactive line clears the lift before the steady check")
	if first_material != null:
		first_material.set_shader_parameter("hull_line_on", true)
		integration.scan()
		check(bool(first_material.get_shader_parameter("hull_line_on")),
			"a steady inactive line does not rewrite the flag")
		first_line.active = true
		first_line.revision += 1
		integration.scan()
		check(bool(first_material.get_shader_parameter("hull_line_on")),
			"a reactivated line turns the lift back on")

	# A precision rebuild reaches each tracked pony's own mare node, not one shared service cache.
	check_eq(str(integration.rebuild_hull()), "Garment hull rebuilt.",
		"the rebuild action answers")
	check_eq((anatomy.by_body[BODY_HANDLE.of(first).presented_id()] as Source).rebuilds, 1,
		"the tracked pony's own node rebuilds the field")
	check_eq((anatomy.by_body[BODY_HANDLE.of(second).presented_id()] as Source).rebuilds, 1,
		"every tracked pony's node rebuilds once")

	first_line.active = false
	integration.scan()
	if first_material != null:
		check(not bool(first_material.get_shader_parameter("hull_line_on")),
			"an inactive line clears the lift")
	if second_material != null:
		check(bool(second_material.get_shader_parameter("hull_line_on")),
			"one pony's inactive line leaves the other's on")

	# A garment beyond the game's far LOD rests with its original material; the same piece takes
	# the lift again when the body comes back.
	var far := MeshInstance3D.new()
	far.name = "FarMesh"
	second.far_mesh = far
	second.add_child(far)
	far.visible = true
	integration.scan()
	check_null(second_node.get_surface_override_material(0),
		"a far garment returns to its original material")
	far.visible = false
	integration.scan()
	check_not_null(second_node.get_surface_override_material(0),
		"a near garment takes the lift again")

	# A garment restore is not a field clear: the shared rest field survives the attach cycle.
	integration.call("_restore_all")
	check(SURFACE_FIELD.build(fixture, 8, 8, 0) == rebuilt,
		"a garment restore keeps the shared field cache")

	_free_world(scene)

	scene = _make_world()
	_check_scan_slicing(scene)
	_check_pass_drop(scene)
	_check_roster_retire(scene)
	_check_inactive(scene)
	_free_world(scene)
	# The fixture's RID key must not survive its mesh into a later suite.
	SURFACE_FIELD.clear_cache()
	finish()


func _make_world() -> Dictionary:
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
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
	WORLD.unbind()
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


func _pony(pony_name: String) -> FakePony:
	var pony := FakePony.new()
	pony.name = pony_name
	root.add_child(pony)
	_ponies.append(pony)
	return pony


## A pass walks one pony per frame; the whole roster never lands in one frame.
func _check_scan_slicing(scene: Dictionary) -> void:
	var game: FakeGame = scene["game"]
	var integration: INTEGRATION = scene["integration"]
	var material := _material(CUT_SHADER)
	var ponies: Array[Node3D] = []
	for i in 6:
		var pony := _pony("slice_%d" % i)
		_garment(pony, "panties-slice", material)
		ponies.append(pony)
	game.mares = ponies
	integration._process(1.0 / 60.0)
	check(bool(integration.get("_scanning")), "a six-pony pass needs more than one frame")
	check_size(integration.get("_scan_seen") as Dictionary, 1, "one frame walks one pony")
	check_size(integration.get("_tracked") as Dictionary, 1, "the walked pony is tracked")
	_run_pass(scene)
	check_size(integration.get("_tracked") as Dictionary, 6, "the finished pass tracks every worn node")
	integration._process(1.0 / 60.0)
	integration.call("_cancel_pass")


## A garment that leaves the tree is restored when its pony is re-walked and the pass completes.
func _check_pass_drop(scene: Dictionary) -> void:
	var game: FakeGame = scene["game"]
	var integration: INTEGRATION = scene["integration"]
	var ponies: Array = game.mares
	var first := ponies[0] as Node3D
	var node: MeshInstance3D = first.find_children("Wear_panties-*", "", true, false)[0]
	first.remove_child(node)
	_run_pass(scene)
	check(not (integration.get("_tracked") as Dictionary).has(node),
		"a garment the pass no longer finds leaves the tracked set")
	check_null(node.get_surface_override_material(0),
		"its original material comes back when the pass finishes")
	node.free()


## A pony the roster no longer lists loses her tracked garment at pass end.
func _check_roster_retire(scene: Dictionary) -> void:
	var game: FakeGame = scene["game"]
	var integration: INTEGRATION = scene["integration"]
	var ponies: Array = game.mares
	var last := ponies[ponies.size() - 1] as Node3D
	var node: MeshInstance3D = last.find_children("Wear_panties-*", "", true, false)[0]
	game.mares = ponies.slice(0, ponies.size() - 1)
	_run_pass(scene)
	check(not (integration.get("_tracked") as Dictionary).has(node),
		"a pony dropped from the roster loses her tracked garment")
	check_null(node.get_surface_override_material(0),
		"her garment gets its original material back")


## An inactive pack restores the garments once and drops the pass; the active switch wakes it.
func _check_inactive(scene: Dictionary) -> void:
	var integration: INTEGRATION = scene["integration"]
	integration.mod_active = func() -> bool: return false
	integration.apply_live_settings()
	check(bool(integration.get("_inactive")), "an inactive pack rests the adapter")
	check_size(integration.get("_tracked") as Dictionary, 0,
		"the inactive pass drops the tracked garments")
	integration.mod_active = func() -> bool: return true
	integration.apply_live_settings()
	check(not bool(integration.get("_inactive")), "an active pack wakes the adapter")


## Drive frames until the active discovery pass completes.
func _run_pass(scene: Dictionary) -> void:
	var integration: INTEGRATION = scene["integration"]
	for _tick: int in 64:
		integration._process(1.0 / 60.0)
		if not bool(integration.get("_scanning")):
			return
	fail("the discovery pass did not finish")


func _source(field: SURFACE_FIELD.Field, line: COAT_FRAMES) -> Source:
	var source := Source.new()
	source.field = field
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
