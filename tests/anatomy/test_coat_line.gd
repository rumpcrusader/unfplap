extends "res://mods/unfplap/tests/support/suite.gd"
## The coat line's cached static sample: the body-coat scan runs once, a hidden body or a live pose
## only skins the cached points, and a rest-placement change resamples.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_coat_line.gd

const COAT_LINE := preload("res://mods/unfplap/anatomy/mare/coat/line.gd")


## The anatomy placement the line samples; the base is the rest placement.
class FakePlacement extends RefCounted:
	var base := Transform3D.IDENTITY

	func base_place() -> Transform3D:
		return base


## A line that counts the frame computes it runs, so the signal's coalescing is visible.
class CountingLine extends "res://mods/unfplap/anatomy/mare/coat/line.gd":
	var computes := 0

	func _compute_frames_body() -> void:
		super()
		computes += 1


## A body coat the line can scan: one skinned surface with two bones, plus the skeleton.
class FakeBody extends Node3D:
	var skeleton: Skeleton3D
	var body: MeshInstance3D
	var _model: Node3D

	func _init() -> void:
		_model = Node3D.new()
		add_child(_model)
		body = MeshInstance3D.new()
		body.name = "MareBody"
		_model.add_child(body)
		skeleton = Skeleton3D.new()
		skeleton.name = "Skeleton"
		add_child(skeleton)
		skeleton.add_bone("pony_hips")
		skeleton.add_bone("pony_spine1")
		var coat := _coat()
		body.mesh = _mesh(coat[0], coat[1], coat[2])
		var skin := Skin.new()
		for i in 2:
			skin.add_bind(i, Transform3D.IDENTITY)
		skin.set_bind_name(0, "pony_hips")
		skin.set_bind_name(1, "pony_spine1")
		body.skin = skin
		body.skeleton = body.get_path_to(skeleton)

	static func _coat() -> Array:
		var vertices := PackedVector3Array()
		var bones := PackedInt32Array()
		var weights := PackedFloat32Array()
		for y: float in [-0.05, -0.025, 0.0, 0.025, 0.05]:
			for z: float in [0.01, -0.01]:
				vertices.append(Vector3(0.0, y, z))
				bones.append_array(PackedInt32Array([0, 1, 0, 0]))
				weights.append_array(PackedFloat32Array([0.75, 0.25, 0.0, 0.0]))
		return [vertices, bones, weights]

	static func _mesh(vertices: PackedVector3Array, bones := PackedInt32Array(),
			weights := PackedFloat32Array()) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		if not bones.is_empty():
			arrays[Mesh.ARRAY_BONES] = bones
			arrays[Mesh.ARRAY_WEIGHTS] = weights
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
		return mesh


func run() -> void:
	var pony := FakeBody.new()
	root.add_child(pony)
	var anatomy := MeshInstance3D.new()
	anatomy.mesh = FakeBody._mesh(PackedVector3Array([
		Vector3(-0.01, -0.07, 0.0), Vector3(0.01, 0.07, 0.0)]))
	root.add_child(anatomy)
	var placement := FakePlacement.new()
	var line := COAT_LINE.new()
	line.setup(pony, placement)
	line.set_mesh(anatomy, pony.skeleton)
	line.set_material(ShaderMaterial.new())
	line.set_enabled(true)
	check(line.rebuild(), "the line builds from the fake body coat")
	var sample: Variant = line.get("_sample")
	check(sample != null, "the static sample is cached")
	var shared_line := COAT_LINE.new()
	shared_line.setup(pony, placement)
	shared_line.set_mesh(anatomy, pony.skeleton)
	check(shared_line.rebuild(), "a second line builds from the same body coat")
	check(shared_line.get("_sample") == sample, "a second line reuses the shared static sample")
	shared_line.clear()
	check(line.rebuild(), "a second rebuild succeeds")
	check(line.get("_sample") == sample, "a second rebuild reuses the sample")
	pony.body.hide()
	line.tick(true)
	check(bool(line.get("_built")), "a hidden body keeps the built line")
	check(line.get("_sample") == sample, "a hidden body does not rebuild the line")
	pony.body.show()
	placement.base = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.01, 0.0))
	line.tick(true)
	check(line.get("_sample") != sample, "a rest placement change resamples the line")
	check(line.rebuild(), "the resampled line still builds")
	# The signal's compute runs at once, while the skeleton still holds the modifiers' final pose;
	# a duplicate update in the same rendered frame reuses it.
	var counted := CountingLine.new()
	counted.setup(pony, placement)
	counted.set_mesh(anatomy, pony.skeleton)
	counted.set_material(ShaderMaterial.new())
	counted.set_enabled(true)
	check(counted.rebuild(), "the counting line builds")
	counted.tick(true)
	var before := counted.computes
	counted.call("_on_skeleton_updated")
	check_eq(counted.computes, before + 1,
		"the first pose signal computes the coat line immediately")
	counted.call("_on_skeleton_updated")
	check_eq(counted.computes, before + 1,
		"a duplicate pose signal in the same rendered frame reuses the compute")
	counted.clear()
	# A pose written just before the signal must bend the line at once; a deferred compute would
	# run after Godot restores the pre-modifier pose and leave the line where it was.
	var probe := Vector3(0.02, 0.0, 0.0)
	var before_pose := line.deform_point(probe)
	pony.skeleton.set_bone_pose_rotation(1, Quaternion(Vector3.RIGHT, 0.6))
	line.call("_on_skeleton_updated")
	var after_pose := line.deform_point(probe)
	check(after_pose.distance_to(before_pose) > 0.0001,
		"the coat line bends with the pose the signal reported")
	pony.skeleton.set_bone_pose_rotation(1, Quaternion.IDENTITY)
	line.clear()
	anatomy.queue_free()
	pony.queue_free()
	if failures == 0:
		print("COAT_LINE_PASS")
	finish()
