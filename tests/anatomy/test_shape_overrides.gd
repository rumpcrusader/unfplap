extends "res://mods/unfplap/tests/support/suite.gd"
## The mare shape override layer: applied accessors, blend-shape writes, clitoris derivation, the
## coat cut, clamping, clearing back to the live base, idempotent refresh and clear_mesh.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_shape_overrides.gd

const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")


func _mesh() -> MeshInstance3D:
	var scene: PackedScene = load(CONTROLLER.MARE_BITS_PATH)
	var instance: Node = scene.instantiate()
	var found := instance as MeshInstance3D
	if found != null:
		found.mesh = GEOMETRY.refined_winking_mesh(found.mesh as ArrayMesh)
		found.transform = Transform3D.IDENTITY
		return found
	found = instance.find_child("*", true, false) as MeshInstance3D
	if found == null:
		instance.free()
		return null
	found.owner = null
	var parent := found.get_parent()
	if parent != null:
		parent.remove_child(found)
	instance.free()
	found.mesh = GEOMETRY.refined_winking_mesh(found.mesh as ArrayMesh)
	found.transform = Transform3D.IDENTITY
	return found


func _blend(mesh: MeshInstance3D, shape_name: String) -> float:
	var index := mesh.find_blend_shape_by_name(shape_name)
	if index < 0:
		return -1.0
	return mesh.get_blend_shape_value(index)


func run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var mesh := _mesh()
	check(mesh != null, "the anatomy mesh asset loads")
	if mesh == null:
		host.free()
		finish()
		return
	var material := ShaderMaterial.new()
	mesh.set_surface_override_material(0, material)
	host.add_child(mesh)
	var shapes := SHAPES.new()
	shapes.setup(host)
	shapes.set_mesh(mesh)

	# Rest state: closed carries the live base and no override is active.
	check(near(shapes.applied_clench(), 1.0), "rest clench is the base closed weight")
	check(near(shapes.applied_wink(), 0.0), "rest wink is the base wink weight")
	check(near(shapes.closed_amount(), 1.0) and near(shapes.wink_amount(), 0.0),
		"the coat accessors read the applied values")
	check(near(_blend(mesh, "closed"), 1.0) and near(_blend(mesh, "wink"), 0.0),
		"the blend shapes carry the applied rest weights")

	shapes.drive(0.4)
	check(near(shapes.applied_clench(), 0.4) and near(_blend(mesh, "closed"), 0.4),
		"the act drive moves the base and its blend shape")

	# An override wins the applied reads, the blend shapes and the derived clitoris shapes.
	shapes.set_overrides(0.25, 0.4)
	check(near(shapes.applied_wink(), 0.25) and near(shapes.applied_clench(), 0.4),
		"the override becomes the applied wink and clench")
	check(near(shapes.wink_amount(), 0.25) and near(shapes.closed_amount(), 0.4),
		"the coat accessors follow the override")
	check(near(_blend(mesh, "closed"), 0.4) and near(_blend(mesh, "wink"), 0.25),
		"the closed and wink blend shapes are written from the applied values")
	var hood := smoothstep(SHAPES.CLIT_HOOD_FROM, SHAPES.CLIT_HOOD_TO, 0.4)
	check(near(_blend(mesh, "clit_open"), maxf(0.4 - hood, 0.0)),
		"the clitoris open shape derives from the applied closed weight")
	check(near(_blend(mesh, "clit_hood"), maxf(hood - 0.4, 0.0)),
		"the clitoris hood shape derives from the applied closed weight")
	check(near(_blend(mesh, "clit_out"), maxf(1.0 - hood, 0.0)),
		"the clitoris out shape derives from the applied closed weight")

	# Out-of-range values clamp into 0..1; zero is a real override, only negative clears.
	shapes.set_overrides(1.5, 2.0)
	check(near(shapes.applied_wink(), 1.0) and near(shapes.applied_clench(), 1.0),
		"an override over one clamps to one")
	shapes.set_overrides(0.0, 0.0)
	check(near(shapes.applied_wink(), 0.0) and near(shapes.applied_clench(), 0.0),
		"a zero override is applied, not cleared")
	shapes.set_overrides(-1.0, -1.0)
	check(near(shapes.applied_wink(), 0.0) and near(shapes.applied_clench(), 0.4),
		"clearing the override returns to the live base")

	# The base drive, idle wink and idle rest keep moving while the override holds.
	shapes.set_overrides(0.2, 0.3)
	shapes.drive(0.8)
	check(near(shapes.applied_clench(), 0.3) and near(_blend(mesh, "closed"), 0.3),
		"the act drive updates the base underneath without breaking the override")
	shapes.set_idle_wink(0.6)
	check(near(shapes.applied_wink(), 0.2) and near(shapes.applied_clench(), 0.3),
		"the idle wink updates the base underneath without breaking the override")
	shapes.set_overrides(-1.0, -1.0)
	check(near(shapes.applied_wink(), 0.6) and near(shapes.applied_clench(), 0.4),
		"clearing returns to the live idle base")
	check(near(_blend(mesh, "wink"), 0.6) and near(_blend(mesh, "closed"), 0.4),
		"clearing writes the live idle base to the blend shapes")

	# The shader cut follows an override even while the idle crossfade owns the base shapes;
	# without an override the idle crossfade keeps the cut off.
	shapes.set_fill(1.0)
	shapes.drive(0.0)
	var cut_open := float(material.get_shader_parameter("cut_depth"))
	check(cut_open > 0.0, "an open act shape opens the cut")
	shapes.set_idle_wink(0.5)
	check(is_zero_approx(float(material.get_shader_parameter("cut_depth"))),
		"the idle wink keeps the cut off without an override")
	shapes.set_overrides(-1.0, 0.0)
	var cut_override := float(material.get_shader_parameter("cut_depth"))
	check(cut_override > 0.0, "a clench override wins the cut while the idle wink runs")
	check(near(cut_override, cut_open), "the zero clench override projects the open cut")
	shapes.set_overrides(-1.0, -1.0)
	check(is_zero_approx(float(material.get_shader_parameter("cut_depth"))),
		"clearing the override lets the idle wink suppress the cut again")

	# A repeated override write and refresh_winking are idempotent.
	shapes.set_idle_wink(0.0)
	shapes.set_overrides(0.75, 0.25)
	var closed_before := _blend(mesh, "closed")
	var wink_before := _blend(mesh, "wink")
	shapes.set_overrides(0.75, 0.25)
	check(near(_blend(mesh, "closed"), closed_before) and near(_blend(mesh, "wink"), wink_before),
		"writing the same override twice leaves the mesh unchanged")
	shapes.refresh_winking()
	check(near(shapes.applied_wink(), 0.75) and near(shapes.applied_clench(), 0.25)
		and near(_blend(mesh, "closed"), closed_before) and near(_blend(mesh, "wink"), wink_before),
		"refresh_winking reapplies the override idempotently")
	# A rebuilt material or mesh can drop the blend shapes and the cut write; refresh forces the
	# cached writes back even when the shape values themselves did not change.
	shapes.set_idle_wink(0.0)
	shapes.set_overrides(-1.0, -1.0)
	shapes.set_fill(1.0)
	shapes.drive(0.2)
	var cut_before := float(material.get_shader_parameter("cut_depth"))
	check(cut_before > 0.0, "the open act shape publishes the cut before the refresh")
	mesh.set_blend_shape_value(mesh.find_blend_shape_by_name("closed"), 0.0)
	material.set_shader_parameter("cut_depth", 0.0)
	shapes.refresh_winking()
	check(near(_blend(mesh, "closed"), 0.2), "refresh_winking reasserts the closed blend shape")
	check(near(float(material.get_shader_parameter("cut_depth")), cut_before),
		"refresh_winking reasserts the cut depth")
	shapes.set_fill(0.0)
	shapes.set_overrides(0.75, 0.25)

	# clear_mesh drops the override and the transient base state.
	shapes.clear_mesh()
	check(near(shapes.applied_wink(), 0.0) and near(shapes.applied_clench(), 1.0),
		"clear_mesh resets the applied values to the cleared base")
	shapes.set_mesh(mesh)
	check(near(shapes.applied_wink(), 0.0) and near(shapes.applied_clench(), 1.0),
		"a reattached mesh sees the cleared overrides")
	check(near(_blend(mesh, "closed"), 1.0) and near(_blend(mesh, "wink"), 0.0),
		"the reattached mesh carries the base shapes, not the old override")

	root.remove_child(host)
	host.free()
	finish()
