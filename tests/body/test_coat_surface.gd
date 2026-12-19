extends "res://mods/unfplap/tests/support/suite.gd"
## The drawn coat resolve: the hidden game body, the named surface over an earlier cel surface, a
## wing drawn before the body, the layers skip and the unnamed include fallback.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_coat_surface.gd

const COAT_SURFACE := preload("res://mods/unfplap/body/coat_surface.gd")


## A pony whose model node the resolve walks.
class FakeCoatPony extends Node3D:
	var _model: Node3D


func run() -> void:
	# The drawn coat: a source body that hides the game MareBody still resolves its visible
	# coat, and the game body wins while it is visible.
	var coat_shader := Shader.new()
	coat_shader.code = "shader_type spatial;\n" \
		+ "#include \"res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc\"\n" \
		+ "void vertex() { VERTEX += flank_jiggle(VERTEX); }\n"
	var coat_material := ShaderMaterial.new()
	coat_material.shader = coat_shader
	var coat_arrays := []
	coat_arrays.resize(Mesh.ARRAY_MAX)
	coat_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	coat_arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
	var coat_mesh := ArrayMesh.new()
	coat_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	coat_mesh.surface_set_material(0, coat_material)
	var coat_model := Node3D.new()
	root.add_child(coat_model)
	var hidden_game_body := MeshInstance3D.new()
	hidden_game_body.name = "MareBody"
	hidden_game_body.mesh = coat_mesh
	hidden_game_body.visible = false
	coat_model.add_child(hidden_game_body)
	var source_body := MeshInstance3D.new()
	source_body.name = "ChrysalisBody"
	source_body.mesh = coat_mesh
	coat_model.add_child(source_body)
	var coat_pony := FakeCoatPony.new()
	coat_pony._model = coat_model
	var drawn := COAT_SURFACE.resolve(coat_pony)
	check(drawn != null and drawn.mesh == source_body,
		"a hidden game body falls back to the drawn source coat")
	check(drawn != null and drawn.surface == 0, "the drawn coat surface is found")
	# The anatomy patch and the coat line keep the near coat while the far LOD hides it; that
	# fallback must not put the hidden game body back in front of a source body's coat.
	var held := COAT_SURFACE.resolve(coat_pony, false)
	check(held != null and held.mesh == source_body,
		"the hidden fallback keeps a source body's coat over the game body")
	source_body.visible = false
	var all_hidden := COAT_SURFACE.resolve(coat_pony, false)
	check(all_hidden != null and all_hidden.mesh == source_body,
		"a source body's coat answers after the LOD hides every body")
	source_body.visible = true
	hidden_game_body.visible = true
	var drawn_game := COAT_SURFACE.resolve(coat_pony)
	check(drawn_game != null and drawn_game.mesh == hidden_game_body,
		"a visible game body is the drawn coat")
	coat_pony.free()
	coat_model.queue_free()

	# A game pony at the far LOD still falls back to its own hidden body; there is no source coat
	# to answer instead.
	var far_model := Node3D.new()
	root.add_child(far_model)
	var far_body := MeshInstance3D.new()
	far_body.name = "MareBody"
	far_body.mesh = coat_mesh
	far_body.visible = false
	far_model.add_child(far_body)
	var far_pony := FakeCoatPony.new()
	far_pony._model = far_model
	var far := COAT_SURFACE.resolve(far_pony, false)
	check(far != null and far.mesh == far_body,
		"a game pony's far LOD resolves its hidden body coat")
	far_pony.free()
	far_model.queue_free()

	# A source mesh carries several cel surfaces, and every one of them includes the coat
	# shader; the named coat surface must win over the first include match (her teeth).
	var teeth_source := StandardMaterial3D.new()
	teeth_source.resource_name = "cq_Teeth"
	var body_source := StandardMaterial3D.new()
	body_source.resource_name = "cq_Body"
	var multi_mesh := ArrayMesh.new()
	multi_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	multi_mesh.surface_set_material(0, teeth_source)
	multi_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	multi_mesh.surface_set_material(1, body_source)
	var multi_model := Node3D.new()
	root.add_child(multi_model)
	var multi_body := MeshInstance3D.new()
	multi_body.name = "ChrysalisBody"
	multi_body.mesh = multi_mesh
	multi_body.set_surface_override_material(0, coat_material)
	multi_model.add_child(multi_body)
	# Her pack keeps the game body under her own, hidden; the far-LOD fallback must not take it.
	var multi_game := MeshInstance3D.new()
	multi_game.name = "MareBody"
	multi_game.mesh = coat_mesh
	multi_game.visible = false
	multi_model.add_child(multi_game)
	var multi_pony := FakeCoatPony.new()
	multi_pony._model = multi_model
	var multi := COAT_SURFACE.resolve(multi_pony)
	check(multi != null and multi.mesh == multi_body,
		"a multi-surface source body is the drawn coat")
	check(multi != null and multi.surface == 1,
		"the named coat surface wins over an earlier cel surface")
	check(COAT_SURFACE.coat_surface(multi_body) == 1,
		"a cel surface that includes the coat shader is not the coat")
	var multi_held := COAT_SURFACE.resolve(multi_pony, false)
	check(multi_held != null and multi_held.mesh == multi_body and multi_held.surface == 1,
		"a named source coat beats the hidden game body at the far LOD")
	multi_pony.free()
	multi_model.queue_free()

	# The dresser gives the folded wings the same coat shader. A wing drawn before a source body
	# must not take the coat: the named body surface wins across meshes, like the surface rule.
	var wing_mesh := ArrayMesh.new()
	wing_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	wing_mesh.surface_set_material(0, coat_material)
	var wing_model := Node3D.new()
	root.add_child(wing_model)
	var wing := MeshInstance3D.new()
	wing.name = "wing folded_L"
	wing.mesh = wing_mesh
	wing_model.add_child(wing)
	var named_mesh := ArrayMesh.new()
	named_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	named_mesh.surface_set_material(0, teeth_source)
	named_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	named_mesh.surface_set_material(1, teeth_source)
	named_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, coat_arrays)
	named_mesh.surface_set_material(2, body_source)
	var named_body := MeshInstance3D.new()
	named_body.name = "ChrysalisBody"
	named_body.mesh = named_mesh
	named_body.set_surface_override_material(0, coat_material)
	wing_model.add_child(named_body)
	var wing_pony := FakeCoatPony.new()
	wing_pony._model = wing_model
	var wing_resolved := COAT_SURFACE.resolve(wing_pony)
	check(wing_resolved != null and wing_resolved.mesh == named_body,
		"a source coat beats a wing drawn before it")
	check(wing_resolved != null and wing_resolved.surface == 2,
		"the named source coat wins across meshes")
	check(COAT_SURFACE.coat_surface(wing) == 0,
		"the wing itself carries an include-bearing coat surface")
	# A mesh off the layers is not drawn even while its own visible flag is on; a drawn wing still
	# must not take the coat in its place.
	named_body.layers = 0
	check_null(COAT_SURFACE.resolve(wing_pony),
		"a wing is never the coat when the body is not drawn")
	wing_pony.free()
	wing_model.queue_free()

	# An unnamed source body keeps the include fallback, so a mod body without a coat material
	# name still gets the deform; a wing drawn before it is not the fallback.
	var custom_model := Node3D.new()
	root.add_child(custom_model)
	var custom_wing := MeshInstance3D.new()
	custom_wing.name = "wing folded_R"
	custom_wing.mesh = coat_mesh
	custom_model.add_child(custom_wing)
	var custom_body := MeshInstance3D.new()
	custom_body.name = "CustomBody"
	custom_body.mesh = coat_mesh
	custom_model.add_child(custom_body)
	var custom_pony := FakeCoatPony.new()
	custom_pony._model = custom_model
	var custom := COAT_SURFACE.resolve(custom_pony)
	check(custom != null and custom.mesh == custom_body,
		"an unnamed source body still resolves by the coat include")
	custom_pony.free()
	custom_model.queue_free()

	if failures == 0:
		print("BODY_COAT_SURFACE_PASS")
	finish()
