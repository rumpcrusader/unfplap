extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy mesh and the body coat: the refined winking mesh, the V2 anal keys, the rig and
## near-palette shader patch, the vulva cut and the still zone.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_coat.gd

const ANATOMY := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const APPEARANCE := preload("res://mods/unfplap/anatomy/mare/shell/appearance.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const COAT := preload("res://mods/unfplap/anatomy/mare/coat/deform.gd")
const COAT_DEFORM := preload("res://mods/unfplap/shaders/body_coat_deform.gdshaderinc")
const COAT_PATCH := preload("res://mods/unfplap/anatomy/mare/coat/patch.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")
const TEATS := preload("res://mods/unfplap/anatomy/mare/parts/teats.gd")
const DEBUG_OVERLAYS := preload("res://mods/unfplap/anatomy/mare/debug_overlays.gd")


class NearCoatPony extends Node3D:
	var _near: Dictionary = {}


## A coat line whose deformation the test drives, so the entrance cache is observable.
class FakeCoatLine extends "res://mods/unfplap/anatomy/mare/coat/line.gd":
	var offset := Vector3.ZERO
	var calls := 0

	func deform_point(local: Vector3) -> Vector3:
		calls += 1
		return local + offset


class FakeCoatPony extends Node3D:
	var _model: Node3D
	var far_mesh: MeshInstance3D = null


class FakeAppearanceIdentity extends Resource:
	var id := "test_mare"
	var display_name := "Test Mare"
	var filly := false
	var stallion := false
	var coat_fill := Color(0.55, 0.35, 0.75)
	var coat_shade := Color(0.35, 0.2, 0.5)


class FakeAppearancePony extends Node3D:
	var identity: Resource


class FakeFoldView extends RefCounted:
	var family := "bed"
	var bed_frame: Variant = null


class FakeFoldAttach extends "res://mods/unfplap/anatomy/mare/shell/attach.gd":
	func is_attached() -> bool:
		return true


class FakeFoldAppearance extends "res://mods/unfplap/anatomy/mare/shell/appearance.gd":
	var fold_builds: Array[bool] = []

	func apply_material(missionary: bool) -> void:
		fold_builds.append(missionary)


## Counts the optional part builds without touching the assets or a body skin.
class CountingTeats extends "res://mods/unfplap/anatomy/mare/parts/teats.gd":
	var builds := 0

	func _attach_teats() -> void:
		if is_instance_valid(teats_mesh):
			return
		builds += 1
		teats_mesh = MeshInstance3D.new()
		if is_instance_valid(pony):
			pony.add_child(teats_mesh)

	func _attach_skin_strip() -> void:
		builds += 1

func run() -> void:
	# The V2 mesh's density walk can collapse to the 4 mm floor; keep the authored band.
	check(is_equal_approx(GEOMETRY.stable_lip_radius(0.004), GEOMETRY.WINKING_LIP_RADIUS),
		"a collapsed lip radius falls back to the authored band")
	check(is_equal_approx(GEOMETRY.stable_lip_radius(GEOMETRY.WINKING_LIP_RADIUS),
		GEOMETRY.WINKING_LIP_RADIUS), "the authored lip radius is kept")
	check(is_equal_approx(GEOMETRY.stable_lip_radius(0.030), 0.030),
		"a nearby measured lip radius is kept")

	# The coat cut follows the lip band's own contour. The synthetic band is a long teardrop with
	# one off-band point and one anal-ring point; both must stay out of the hull, and the live
	# opening must widen the rim instead of leaving a fixed oval behind.
	var profile_mesh := _profile_mesh()
	var profile_hull := GEOMETRY.vulva_lip_hull(profile_mesh)
	check(profile_hull.size() >= 3, "the lip band yields a closed cut hull")
	var hull_min := Vector2(INF, INF)
	var hull_max := Vector2(-INF, -INF)
	for point: Vector2 in profile_hull:
		hull_min.x = minf(hull_min.x, point.x)
		hull_min.y = minf(hull_min.y, point.y)
		hull_max.x = maxf(hull_max.x, point.x)
		hull_max.y = maxf(hull_max.y, point.y)
	check(hull_max.y < GEOMETRY.VULVA_TOP_Y, "the hull leaves the anal ring out")
	check(hull_min.x >= -0.0142 and hull_max.x <= 0.0142,
		"the hull leaves off-band vertices out")
	var centre := Vector2(GEOMETRY.WINKING_OPENING.x, GEOMETRY.WINKING_OPENING.y)
	var rest_profile := GEOMETRY.vulva_rim_profile(profile_hull, centre, 0.018, 0.0, 1.0, 0.0)
	check(rest_profile.size() == GEOMETRY.COAT_PROFILE_BINS,
		"the cut profile has one radius per bin")
	check(rest_profile[32] > 0.012 and rest_profile[32] < 0.016,
		"the side rim follows the lip band")
	check(rest_profile[47] > 0.04, "the top rim reaches the lip band's long axis")
	var opened_profile := GEOMETRY.vulva_rim_profile(profile_hull, centre, 0.018, 0.030, 1.0, 0.0)
	check(opened_profile[32] > rest_profile[32], "the cut widens with the act's opening")
	check(opened_profile[47] > rest_profile[47], "the cut follows the vertical band solve")
	var margined := GEOMETRY.vulva_rim_profile(profile_hull, centre, 0.018, 0.0, 1.0, 0.001)
	check(margined[32] > rest_profile[32] + 0.0008,
		"the cut margin moves the rim under the lip")

	# The refined mare bits mesh leaves the default resting mesh alone and masks the anal rim out
	# of the authored `closed` shape.
	var wink_scene: PackedScene = load(ANATOMY.MARE_BITS_PATH)
	var wink_root: Node = wink_scene.instantiate()
	var wink_mi := wink_root as MeshInstance3D
	var source_mesh := wink_mi.mesh as ArrayMesh
	var refined_mesh := GEOMETRY.refined_winking_mesh(source_mesh)
	check(refined_mesh != null, "the winking mesh rebuilds")
	if refined_mesh != null:
		check(refined_mesh.get_blend_shape_count() >= 2, "the wink keeps its shape keys")
		check(str(refined_mesh.get_blend_shape_name(0)) == "closed",
			"the closed shape keeps its name")
		check(wink_mi.find_blend_shape_by_name("wink") >= 0,
			"the mare bits mesh has the clitoris wink key")
		var src_base: PackedVector3Array = source_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var src_closed: PackedVector3Array = source_mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
		var ref_base: PackedVector3Array = refined_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var ref_closed: PackedVector3Array = refined_mesh.surface_get_blend_shape_arrays(0)[0][Mesh.ARRAY_VERTEX]
		check(ref_base == src_base, "the default resting mesh is unchanged")
		var anal_index := -1
		for i in src_base.size():
			if src_base[i].y > 0.06 and (src_closed[i] - src_base[i]).length() > 0.001:
				anal_index = i
				break
		check(anal_index >= 0, "an anal rim vertex moves in the source shape")
		if anal_index >= 0:
			check((ref_closed[anal_index] - ref_base[anal_index]).length() < 0.0001,
				"the anal rim no longer winks")

		# The live coat cut follows the authored closed shape at rest and the wider open band
		# during a wink or act, so the closed cut does not expose the anatomy's outer skin.
		var open_hull := GEOMETRY.vulva_lip_hull(refined_mesh, 0.0)
		var closed_hull := GEOMETRY.vulva_lip_hull(refined_mesh, 1.0)
		var open_x := 0.0
		var open_y := -INF
		var closed_x := 0.0
		var closed_y := -INF
		for point: Vector2 in open_hull:
			open_x = maxf(open_x, point.x)
			open_y = maxf(open_y, point.y)
		for point: Vector2 in closed_hull:
			closed_x = maxf(closed_x, point.x)
			closed_y = maxf(closed_y, point.y)
		check(open_x > closed_x + 0.002, "the closed cut is narrower than the open band")
		check(open_y > closed_y + 0.002, "the closed cut is shorter than the open band")
		check(closed_y < GEOMETRY.VULVA_TOP_Y, "the closed cut leaves the anal ring out")

		# The clitoris island carries its own open and hood shapes, so the drive can keep it
		# hooded apart from the lips. The shapes are the authored closed form, its inverse and the
		# glans' outward travel; every other vertex stays on the base.
		var open_index := -1
		var hood_index := -1
		var out_index := -1
		for i in refined_mesh.get_blend_shape_count():
			var name := str(refined_mesh.get_blend_shape_name(i))
			if name == "clit_open":
				open_index = i
			elif name == "clit_hood":
				hood_index = i
			elif name == "clit_out":
				out_index = i
		check(open_index >= 0 and hood_index >= 0 and out_index >= 0,
			"the clitoris gets its open, hood and out shapes")
		if open_index >= 0 and hood_index >= 0 and out_index >= 0:
			var ref_shapes: Array = refined_mesh.surface_get_blend_shape_arrays(0)
			var ref_open: PackedVector3Array = ref_shapes[open_index][Mesh.ARRAY_VERTEX]
			var ref_hood: PackedVector3Array = ref_shapes[hood_index][Mesh.ARRAY_VERTEX]
			var ref_out: PackedVector3Array = ref_shapes[out_index][Mesh.ARRAY_VERTEX]
			var ref_colors: Variant = refined_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var min_y := INF
			var max_y := -INF
			var clit := 0
			var tip_i := -1
			var tip_y := INF
			if ref_colors is PackedColorArray:
				for i in ref_base.size():
					var alpha := (ref_colors as PackedColorArray)[i].a
					if alpha > GEOMETRY.CLIT_ALPHA_MIN and alpha < GEOMETRY.CLIT_ALPHA_MAX:
						clit += 1
						min_y = minf(min_y, ref_base[i].y)
						max_y = maxf(max_y, ref_base[i].y)
						if ref_base[i].y < tip_y:
							tip_y = ref_base[i].y
							tip_i = i
			var hood_ok := true
			var open_ok := true
			var rest_ok := true
			var out_ok := true
			var tip_out := 0.0
			var hood_out := 0.0
			if ref_colors is PackedColorArray and clit > 0:
				for i in ref_base.size():
					var alpha := (ref_colors as PackedColorArray)[i].a
					if alpha > GEOMETRY.CLIT_ALPHA_MIN and alpha < GEOMETRY.CLIT_ALPHA_MAX:
						hood_ok = hood_ok and ref_hood[i].distance_to(ref_closed[i]) < 0.00001
						open_ok = open_ok and ref_open[i].distance_to(
							ref_base[i] * 2.0 - ref_closed[i]) < 0.00001
						out_ok = out_ok and ref_out[i].x == ref_base[i].x \
							and ref_out[i].y == ref_base[i].y and ref_out[i].z <= ref_base[i].z
						tip_out = maxf(tip_out, ref_base[i].z - ref_out[i].z)
						if ref_base[i].y >= max_y - 0.0001:
							hood_out = maxf(hood_out, ref_base[i].z - ref_out[i].z)
					else:
						rest_ok = rest_ok and ref_hood[i].is_equal_approx(ref_base[i]) \
							and ref_open[i].is_equal_approx(ref_base[i]) \
							and ref_out[i].is_equal_approx(ref_base[i])
			check(clit > 200, "the clitoris island keeps its mask on all three shapes")
			check(hood_ok, "the hood shape is the authored closed form on the clitoris")
			check(open_ok, "the open shape is the authored open form on the clitoris")
			check(out_ok and tip_out > 0.010 and hood_out < 0.001,
				"the out shape pushes the glans outward and leaves the hood tucked")
			check(rest_ok, "the clit shapes leave the rest of the mesh on the base")
			# The out form has to clear the fold surface in front of the lower glans, not just move
			# away from the base: local -Z is outward.
			var fold_front := INF
			if tip_i >= 0 and ref_colors is PackedColorArray:
				var tip_x: float = absf(ref_base[tip_i].x) + 0.006
				for i in ref_base.size():
					var alpha := (ref_colors as PackedColorArray)[i].a
					if alpha >= GEOMETRY.CLIT_ALPHA_MAX \
							and absf(ref_base[i].y - tip_y) < 0.005 \
							and absf(ref_base[i].x) <= tip_x:
						fold_front = minf(fold_front, ref_base[i].z)
			check(tip_i >= 0 and fold_front < INF and ref_out[tip_i].z < fold_front - 0.001,
				"the out glans clears the fold surface")
			var clit_mi := MeshInstance3D.new()
			clit_mi.mesh = refined_mesh
			root.add_child(clit_mi)
			var clit_shapes: RefCounted = SHAPES.new()
			clit_shapes.set_mesh(clit_mi)
			clit_shapes.drive(1.0)
			check(near(clit_mi.get_blend_shape_value(open_index), 0.0)
				and near(clit_mi.get_blend_shape_value(hood_index), 0.0)
				and near(clit_mi.get_blend_shape_value(out_index), 0.0),
				"a resting shell leaves the clitoris on the authored closed shape")
			clit_shapes.drive(0.6)
			check(near(clit_mi.get_blend_shape_value(open_index), 0.0)
				and near(clit_mi.get_blend_shape_value(hood_index), 0.4)
				and near(clit_mi.get_blend_shape_value(out_index), 0.0),
				"the act's resting openness hoods the clitoris fully")
			clit_shapes.drive(0.25)
			check(near(clit_mi.get_blend_shape_value(open_index), 0.25)
				and near(clit_mi.get_blend_shape_value(hood_index), 0.0)
				and near(clit_mi.get_blend_shape_value(out_index), 1.0),
				"a wink pushes the clitoris fully out")
			clit_shapes.drive(0.0)
			check(near(clit_mi.get_blend_shape_value(open_index), 0.0)
				and near(clit_mi.get_blend_shape_value(hood_index), 0.0)
				and near(clit_mi.get_blend_shape_value(out_index), 1.0),
				"a fully open shell leaves the clitoris out")
			root.remove_child(clit_mi)
			clit_mi.free()
	wink_root.free()

	# The mare bits mesh owns the anal hole: the cup/ring are gone.
	var v2_scene: PackedScene = load(ANATOMY.MARE_BITS_PATH)
	var v2_root: Node = v2_scene.instantiate()
	var v2_mi := v2_root as MeshInstance3D
	var v2_mesh := v2_mi.mesh as ArrayMesh
	check(v2_mesh.get_blend_shape_count() >= 8, "the mare bits mesh keeps its anal keys")
	check(v2_mi.find_blend_shape_by_name("wink") >= 0,
		"the mesh has the clitoris wink key")
	for shape_name: String in ["anal_open", "anal_stretch", "anal_overstretch",
			"anal_extreme", "ponut_scale"]:
		check(v2_mi.find_blend_shape_by_name(shape_name) >= 0,
			"the mesh has the %s key" % shape_name)
	var v2_arrays: Array = v2_mesh.surface_get_arrays(0)
	var v2_colors: Variant = v2_arrays[Mesh.ARRAY_COLOR]
	check(v2_colors != null and (v2_colors as PackedColorArray).size()
		== (v2_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		"the mare bits colours cover every vertex")
	var folds := 0
	var clits := 0
	if v2_colors != null:
		for c: Color in v2_colors:
			if c.a > 0.9:
				folds += 1
			elif c.a > 0.4:
				clits += 1
	check(folds > 500, "the inner folds keep their mask")
	check(clits > 200, "the clitoris keeps its mask")
	get_root().add_child(v2_mi)
	v2_mi.transform = Transform3D.IDENTITY
	var v2_anatomy: Node = ANATOMY.new()
	v2_anatomy.setup(null, null)
	v2_anatomy.shapes.set_mesh(v2_mi)
	v2_anatomy.shapes.set_anal_grip(0.030 - C.anal_hug_mm / 1000.0)
	var open_i := v2_mi.find_blend_shape_by_name("anal_open")
	var stretch_i := v2_mi.find_blend_shape_by_name("anal_stretch")
	var over_i := v2_mi.find_blend_shape_by_name("anal_overstretch")
	var extreme_i := v2_mi.find_blend_shape_by_name("anal_extreme")
	check(is_equal_approx(v2_mi.get_blend_shape_value(open_i), 1.0),
		"30 mm opens the V2 anus")
	check(is_equal_approx(v2_mi.get_blend_shape_value(stretch_i), 1.0),
		"30 mm reaches the normal V2 stretch")
	check(is_equal_approx(v2_mi.get_blend_shape_value(over_i), 1.0),
		"30 mm reaches the V2 overstretch")
	check(near(v2_mi.get_blend_shape_value(extreme_i), 0.0714, 0.002),
		"30 mm starts the V2 extreme")
	var mouth: Vector3 = v2_anatomy.shapes.anal_mouth()
	check(mouth.y < 0.062 and mouth.y > 0.041,
		"30 mm tracks the V2 ring down from the old cup point")
	v2_anatomy.shapes.set_anal_grip(0.056 - C.anal_hug_mm / 1000.0)
	mouth = v2_anatomy.shapes.anal_mouth()
	check(near(mouth.y, GEOMETRY.V2_ANAL_RING_EXTREME.y, 0.001),
		"56 mm puts the anal aim on the extreme ring")
	var aim: Vector3 = v2_anatomy.call("hole_point", 1.0)
	var aim_offset: Vector3 = v2_mi.global_transform.basis.y.normalized() \
		* (C.anal_aim_mm / 1000.0)
	check(aim.distance_to(v2_mi.global_transform * GEOMETRY.V2_ANAL_RING_EXTREME
		+ aim_offset) < 0.0001, "the anal act aims at the deformed V2 ring")
	v2_anatomy.shapes.set_anal_grip(0.080 - C.anal_hug_mm / 1000.0)
	check(v2_mi.get_blend_shape_value(extreme_i) > 1.5,
		"an oversized shaft extrapolates the V2 extreme")

	# The cached entrance point: one deformed local point per body revision, mapped by the live
	# mesh transform. The live hole point keeps deforming on every call.
	var fake_line := FakeCoatLine.new()
	v2_anatomy.surface()._coat_line = fake_line
	v2_anatomy.invalidate_entrance()
	var entrance: Vector3 = v2_anatomy.call("entrance_point")
	var rest: Vector3 = v2_anatomy.shapes.hole_local(0.0)
	check(fake_line.calls == 1, "the entrance point deforms its local point once")
	check(entrance.is_equal_approx(v2_mi.global_transform * (rest + fake_line.offset)),
		"the entrance point maps the deformed local point through the live transform")
	var reused: Vector3 = v2_anatomy.call("entrance_point")
	check(fake_line.calls == 1 and reused.is_equal_approx(entrance),
		"the entrance point is reused until the body is rebuilt")
	fake_line.offset = Vector3(0.01, 0.0, 0.0)
	check(v2_anatomy.call("entrance_point").is_equal_approx(entrance),
		"a moved coat line waits for the invalidation")
	v2_anatomy.invalidate_entrance()
	check(v2_anatomy.call("entrance_point").is_equal_approx(
		v2_mi.global_transform * (rest + fake_line.offset)),
		"the body revision recomputes the local point")
	var live_calls := fake_line.calls
	v2_anatomy.call("hole_point", 0.0)
	check(fake_line.calls == live_calls + 1, "the live hole point still deforms every call")
	v2_anatomy.free()
	v2_root.free()

	var zones := DEBUG_OVERLAYS.StillZone.new()
	root.add_child(zones)
	zones.call("setup")
	check(zones.get_child_count() == 2, "two debug rings are built")
	zones.call("update", Transform3D.IDENTITY, Vector3.ZERO, 0.1, 0.7, 0.25)
	check(zones.visible, "debug rings show when asked")
	var outer: MeshInstance3D = zones.get_child(0)
	check(outer.global_transform.basis.get_scale().is_equal_approx(Vector3(0.1, 0.07, 0.1)),
		"the outer ring is the oval ellipsoid")
	zones.call("update", Transform3D.IDENTITY, Vector3.ZERO, 0.0, 0.7, 0.25)
	check(not zones.visible, "a zero-radius zone hides its rings")
	zones.free()
	# The controller's coat accessors answer before a body is attached.
	var coat_owner := ANATOMY.new()
	check(not bool(coat_owner.call("is_attached")), "a fresh controller is not attached")
	coat_owner.free()

	# A despawned body can already have no surfaces; clearing the coat must not index surface 0.
	var thin_body := MeshInstance3D.new()
	thin_body.mesh = ArrayMesh.new()
	var thin_coat := COAT.new()
	thin_coat.set("_body_mesh", thin_body)
	thin_coat.set("_body_material", ShaderMaterial.new())
	thin_coat.call("clear_mesh")
	thin_body.free()

	# A normal surface still loses its override on clear.
	var real_body := MeshInstance3D.new()
	real_body.mesh = BoxMesh.new()
	real_body.set_surface_override_material(0, ShaderMaterial.new())
	var real_coat := COAT.new()
	real_coat.set("_body_mesh", real_body)
	real_coat.set("_body_material", ShaderMaterial.new())
	real_coat.call("clear_mesh")
	check(real_body.get_surface_override_material(0) == null,
		"the coat clear removes the surface override")
	real_body.free()

	# A culled or far body has no coat to patch: that skip is quiet. The warning is kept for a
	# drawn body whose coat cannot be found.
	var view_pony := FakeCoatPony.new()
	var view_model := Node3D.new()
	get_root().add_child(view_model)
	view_pony._model = view_model
	var view_body := BODY_HANDLE.new(view_pony, "coat_view")
	var view_coat := COAT.new()
	view_coat.setup(view_pony, null, view_body)
	check(bool(view_coat.call("_body_drawn")), "a visible model is drawn")
	view_model.hide()
	check(not bool(view_coat.call("_body_drawn")), "a culled model is not drawn")
	view_model.show()
	var far_mesh := MeshInstance3D.new()
	far_mesh.visible = true
	view_pony.far_mesh = far_mesh
	check(not bool(view_coat.call("_body_drawn")), "the far LOD is not the rig coat")
	far_mesh.visible = false
	var saved_deform := C.body_coat_deform
	C._set_value("body_coat_deform", true)
	view_model.hide()
	view_coat.apply()
	C._set_value("body_coat_deform", saved_deform)
	far_mesh.free()
	view_pony.free()
	view_model.queue_free()

	# The rig coat patch only replaces the flank_jiggle include and one call; a shader without
	# those hooks is left alone instead of being half-patched.
	var patch_source := Shader.new()
	patch_source.code = "shader_type spatial;\n" \
		+ "#include \"includes/base-cel-shader.gdshaderinc\"\n" \
		+ "#include \"res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc\"\n" \
		+ "void vertex() { VERTEX += flank_jiggle(VERTEX); }\n" \
		+ "void fragment() { ALBEDO = vec3(1.0); }"
	var patched := COAT_PATCH.patched(patch_source)
	check(patched != null, "the coat shader patch finds its two required hooks")
	if patched != null:
		check(patched.code.contains("body_coat_deform.gdshaderinc"),
			"the patch swaps the include")
		check(patched.code.contains("body_coat_deform(VERTEX)"),
			"the patch swaps the deform call")
		check(patched.code.contains(
			"body_coat_vertex = (body_coat_anatomy_inverse * vec4(VERTEX, 1.0)).xyz;"),
			"the patch records the anatomy-local coat position")
		check(patched.code.contains(
			"body_coat_normal = mat3(body_coat_anatomy_inverse) * NORMAL;"),
			"the patch records the anatomy-local coat normal")
		check(patched.code.contains(
			"body_coat_vulva_cut(body_coat_vertex, body_coat_normal)"),
			"the patch cuts the coat inside the vulva opening")
		check(patched.code.contains("res://addons/cel-shader/includes/base-cel-shader.gdshaderinc"),
			"the patch makes the cel includes absolute")
	check(COAT_DEFORM.code.contains("abs(depth) > body_coat_vulva_reach"),
		"the vulva cut is bounded along the opening axis")
	var no_fragment := Shader.new()
	no_fragment.code = "shader_type spatial;\n" \
		+ "#include \"res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc\"\n" \
		+ "void vertex() { VERTEX += flank_jiggle(VERTEX); }"
	var deform_only := COAT_PATCH.patched(no_fragment)
	check(deform_only != null and deform_only.code.contains("body_coat_deform(VERTEX)"),
		"a shader without a fragment hook still gets the coat deform")
	check(deform_only == null or not deform_only.code.contains("body_coat_vulva_cut"),
		"a shader without a fragment hook leaves the vulva cut out")
	var near_source := Shader.new()
	near_source.code = "shader_type spatial;\n" \
		+ "const int ENTRIES = 32;\n" \
		+ "varying flat int pal;\n" \
		+ "#include \"res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc\"\n" \
		+ "uniform float jiggle_entry[ENTRIES];\n" \
		+ "void vertex() { pal = 0; VERTEX += flank_jiggle(VERTEX) * jiggle_entry[pal]; }\n" \
		+ "void fragment() { ALBEDO = vec3(1.0); }"
	var near_patched := COAT_PATCH.patched(near_source)
	check(near_patched != null, "the near palette shader patch finds its hooks")
	if near_patched != null:
		check(near_patched.code.contains("uniform float body_coat_entry[ENTRIES];"),
			"the near patch adds the body entry mask")
		check(near_patched.code.contains("body_coat_deform(body_coat_posed)"),
			"the near patch swaps in the coat deform")
		check(near_patched.code.contains(
			"body_coat_vulva_cut(body_coat_vertex, body_coat_normal)"),
			"the near patch cuts the body entry")
		check(near_patched.code.contains(
			"body_coat_entry[pal] > 0.5 && body_coat_vulva_cut(body_coat_vertex, body_coat_normal)"),
			"the near cut is gated on the body palette entry")
	var unpatched := Shader.new()
	unpatched.code = "shader_type spatial;"
	check(COAT_PATCH.patched(unpatched) == null, "a shader without the hooks is left alone")
	var game_body: Shader = load("res://addons/cel-shader/cel-shader-base.gdshader")
	var game_cutout: Shader = load("res://addons/cel-shader/cel-shader-cutout.gdshader")
	var game_occlusion: Shader = load("res://addons/cel-shader/cel-shader-occlusion.gdshader")
	var game_near: Shader = load("res://world/characters/hybrid_mare/near_pony.gdshader")
	var game_near_occlusion: Shader = load(
		"res://world/characters/hybrid_mare/near_pony_occlusion.gdshader")
	var game_near_outline: Shader = load(
		"res://world/characters/hybrid_mare/near_pony_outline.gdshader")
	check(COAT_PATCH.patched(game_body) != null, "the real body shader patches")
	check(COAT_PATCH.patched(game_cutout) != null,
		"the alpha-cutout body shader gets the coat hook")
	check(COAT_PATCH.patched(game_occlusion) != null,
		"the occlusion body shader gets the coat hook")
	check(COAT_PATCH.patched(game_near) != null, "the real near pony shader patches")
	var compiled := ShaderMaterial.new()
	for source: Shader in [game_body, game_cutout, game_occlusion, game_near,
			game_near_occlusion, game_near_outline]:
		var real_patch := COAT_PATCH.patched(source)
		check(real_patch != null, "the real coat shader compiles")
		if real_patch != null:
			check(real_patch.code.contains(
				"body_coat_vulva_cut(body_coat_vertex, body_coat_normal)"),
				"the real coat shader carries the vulva cut")
			compiled.shader = real_patch
	var near_pony := NearCoatPony.new()
	root.add_child(near_pony)
	var near_body := MeshInstance3D.new()
	near_body.name = "MareBody"
	near_pony.add_child(near_body)
	var near_head := MeshInstance3D.new()
	near_head.name = "Head"
	near_pony.add_child(near_head)
	var near_mesh := MeshInstance3D.new()
	near_pony.add_child(near_mesh)
	var near_coat_source := Shader.new()
	near_coat_source.code = "shader_type spatial;\n" \
		+ "const int ENTRIES = 32;\n" \
		+ "varying flat int pal;\n" \
		+ "#include \"res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc\"\n" \
		+ "uniform float jiggle_entry[ENTRIES];\n" \
		+ "void vertex() { pal = 0; VERTEX += flank_jiggle(VERTEX) * jiggle_entry[pal]; }\n" \
		+ "void fragment() { ALBEDO = vec3(1.0); }"
	var palette := ShaderMaterial.new()
	palette.shader = near_coat_source
	var hull := ShaderMaterial.new()
	hull.shader = near_coat_source
	palette.next_pass = hull
	var entries := [[near_pony.get_path_to(near_body), 0],
		[near_pony.get_path_to(near_head), 0]]
	near_pony._near = {"groups": [{"mi": near_mesh,
		"group": {"variants": {"full": {"outputs": [{"entries": entries}]}}},
		"built": {"full": {"materials": [palette]}}}]}
	var near_coat := COAT.new()
	near_coat.setup(near_pony, null)
	near_coat.set("_body_mesh", near_body)
	near_coat.set("_body_patched", true)
	near_coat.call("_refresh_near")
	check(palette.shader != near_coat_source and hull.shader != near_coat_source,
		"the merged near body and outline are patched")
	var near_mask: Variant = palette.get_shader_parameter("body_coat_entry")
	check(near_mask is PackedFloat32Array and (near_mask as PackedFloat32Array).size() == 32,
		"the near palette gets a full body-entry mask")
	if near_mask is PackedFloat32Array:
		var mask := near_mask as PackedFloat32Array
		check(mask[0] > 0.5 and mask[1] < 0.5,
			"only the MareBody palette entry gets the coat deform")
	# The poll compares one shared value set for every material: a steady poll writes nothing, and
	# a changed shape or an added material is rewritten at the next poll.
	near_mesh.mesh = BoxMesh.new()
	var coat_shapes := SHAPES.new()
	coat_shapes.setup(near_pony)
	coat_shapes.set_mesh(near_mesh)
	near_coat.setup(near_pony, coat_shapes)
	near_coat.set_mesh(near_mesh, null)
	near_coat.call("_rebuild_materials")
	near_coat.call("_apply_uniforms")
	check(palette.get_shader_parameter("body_coat_vulva_scale") is float,
		"the poll publishes the vulva scale")
	check(palette.get_shader_parameter("body_coat_vulva_reach") is float,
		"the poll publishes the vulva deform reach the cut bounds against")
	palette.set_shader_parameter("body_coat_vulva_scale", 42.0)
	near_coat.call("_apply_uniforms")
	check(is_equal_approx(float(palette.get_shader_parameter("body_coat_vulva_scale")), 42.0),
		"an unchanged value set is not rewritten")
	coat_shapes.set_grip(0.03)
	near_coat.call("_apply_uniforms")
	check(not is_equal_approx(float(palette.get_shader_parameter("body_coat_vulva_scale")), 42.0),
		"a changed shape is rewritten on the next poll")
	var deform_was := C.body_coat_deform
	C._set_value("body_coat_deform", true)
	palette.set_shader_parameter("body_coat_vulva_scale", 42.0)
	coat_shapes.set_grip(0.06)
	near_coat.call("refresh_shape")
	check(not is_equal_approx(float(palette.get_shader_parameter("body_coat_vulva_scale")), 42.0),
		"a live grip shape refreshes the patched coat without a full apply")
	C._set_value("body_coat_deform", deform_was)
	near_mesh.mesh = _profile_mesh()
	coat_shapes.set_mesh(near_mesh)
	near_coat.call("_apply_uniforms")
	var rim: Variant = palette.get_shader_parameter("body_coat_vulva_rim")
	check(rim is PackedFloat32Array
		and (rim as PackedFloat32Array).size() == GEOMETRY.COAT_PROFILE_BINS,
		"the poll publishes the mesh-derived cut profile")
	check(float(palette.get_shader_parameter("body_coat_vulva_hole_open")) > 0.5,
		"a visible anatomy mesh opens the computed coat cut")
	check(is_equal_approx(float(palette.get_shader_parameter("body_coat_vulva_rim_margin")),
		0.0005), "the cut margin is published in anatomy-local metres")
	var palette2 := ShaderMaterial.new()
	palette2.shader = near_coat_source
	near_pony._near = {"groups": [{"mi": near_mesh,
		"group": {"variants": {"full": {"outputs": [{"entries": entries}, {"entries": entries}]}}},
		"built": {"full": {"materials": [palette, palette2]}}}]}
	near_coat.call("_refresh_near")
	near_coat.call("_rebuild_materials")
	near_coat.call("_apply_uniforms")
	check(palette2.get_shader_parameter("body_coat_vulva_scale") is float,
		"a material added to the set receives the values")
	# The game swaps its near table without a signal. A tick must follow the swap immediately,
	# restore the retired palette, and never read a target the game removed from the tree.
	var retired_mesh := MeshInstance3D.new()
	retired_mesh.mesh = BoxMesh.new()
	near_pony.add_child(retired_mesh)
	var retired_material := ShaderMaterial.new()
	retired_material.shader = near_coat_source
	var retired_hull := ShaderMaterial.new()
	retired_hull.shader = near_coat_source
	retired_material.next_pass = retired_hull
	near_pony._near = {"groups": [{"mi": retired_mesh,
		"group": {"variants": {"full": {"outputs": [{"entries": entries}]}}},
		"built": {"full": {"materials": [retired_material]}}}]}
	near_coat.tick()
	check(retired_material.shader != near_coat_source and retired_hull.shader != near_coat_source,
		"a near swap on tick patches the new palette without waiting for the poll")
	check(retired_material.get_shader_parameter("body_coat_vulva_scale") is float,
		"a near swap on tick publishes the coat uniforms")
	check(palette.shader == near_coat_source and palette2.shader == near_coat_source,
		"a near swap on tick restores the retired palette")
	var sentinel := Transform3D(Basis.from_scale(Vector3(2.0, 3.0, 4.0)), Vector3(1.0, 2.0, 3.0))
	retired_material.set_shader_parameter("body_coat_anatomy_inverse", sentinel)
	near_pony.remove_child(retired_mesh)
	near_coat.tick()
	check(retired_material.get_shader_parameter("body_coat_anatomy_inverse") == sentinel,
		"tick skips a target removed from the tree while the near table still lists it")
	near_pony.add_child(retired_mesh)
	near_pony._near = {}
	near_coat.tick()
	check(retired_material.shader == near_coat_source and retired_hull.shader == near_coat_source,
		"tick restores the near palette when the game clears the near table")
	check(near_coat.targets().is_empty(),
		"a cleared near table leaves no retired near target in the material set")
	var fresh_mesh := MeshInstance3D.new()
	fresh_mesh.mesh = BoxMesh.new()
	near_pony.add_child(fresh_mesh)
	var fresh_material := ShaderMaterial.new()
	fresh_material.shader = near_coat_source
	near_pony._near = {"groups": [{"mi": fresh_mesh,
		"group": {"variants": {"full": {"outputs": [{"entries": entries}]}}},
		"built": {"full": {"materials": [fresh_material]}}}]}
	near_coat.tick()
	check(fresh_material.shader != near_coat_source,
		"tick patches a near table that arrives after a clear")
	check(fresh_material.get_shader_parameter("body_coat_anatomy_inverse") is Transform3D,
		"tick advances the new near target's coat matrix")
	near_pony.remove_child(fresh_mesh)
	fresh_mesh.free()
	near_pony.remove_child(retired_mesh)
	retired_mesh.free()
	near_coat.call("restore")
	check(palette.shader == near_coat_source and hull.shader == near_coat_source
		and fresh_material.shader == near_coat_source,
		"the near palette shaders restore exactly")
	# A mesh re-set rebuilds the material, and the fold hack is scoped to one material build.
	var appearance_pony := FakeAppearancePony.new()
	appearance_pony.identity = FakeAppearanceIdentity.new()
	get_root().add_child(appearance_pony)
	var appearance_mesh := MeshInstance3D.new()
	appearance_mesh.mesh = BoxMesh.new()
	appearance_pony.add_child(appearance_mesh)
	var shapes := SHAPES.new()
	shapes.setup(appearance_pony)
	shapes.set_mesh(appearance_mesh)
	var appearance := APPEARANCE.new()
	appearance.setup(appearance_pony, shapes)
	appearance.set_mesh(appearance_mesh)
	appearance.apply_material(false)
	var initial_material := appearance_mesh.get_surface_override_material(0) as ShaderMaterial
	check(initial_material != null, "the anatomy mesh gets an override material")
	check(appearance_mesh.material_overlay == null,
		"the anatomy shell adds no outline exclusion overlay")
	check(not appearance_mesh.has_meta("post_outline_exclusion"),
		"the anatomy shell adds no outline exclusion mask")
	if initial_material != null:
		check(initial_material.shader != null, "the anatomy shader loads")
		check(initial_material.get_shader_parameter("skin_color") is Color,
			"the skin color is a color")
		check(initial_material.get_shader_parameter("lip_radius") is float,
			"the lip radius is published to the shader")
		check(initial_material.get_shader_parameter("hole_target") is float,
			"the hole target is published to the shader")
	var teats := TEATS.new()
	teats.setup(appearance_pony)
	# The teats' rig and fit come from the presented form, not the pony identity.
	check((teats.call("_profile") as Array).is_empty(),
		"an ordinary form keeps the shared mare profile")
	check(str(teats.call("_fit_id")) == "test_mare",
		"the form's fit names the body row")
	var princess_form := BODY_FORM.default_form(appearance_pony)
	princess_form.fit_id = "celestia"
	princess_form.rig_id = "celestia"
	var princess_handle := BODY_HANDLE.for_id("appearance_mare", appearance_pony, princess_form)
	appearance.set_handle(princess_handle)
	teats.set_handle(princess_handle)
	var princess_profile: Array = teats.call("_profile")
	check(princess_profile.size() == 3 \
		and near(float(princess_profile[2]), BODY_RIG.size_of("celestia")),
		"the teats read the princess rig from the presented form")
	check(is_equal_approx(float(teats.call("_teat_size")), 1.0),
		"the form fit selects the princess teat look")
	appearance.set_handle(null)
	teats.set_handle(null)
	shapes.set_mesh(appearance_mesh)
	appearance.apply_material(false)
	check(appearance_mesh.get_surface_override_material(0) is ShaderMaterial,
		"the material rebuilds on a re-set mesh")
	var saved_fold := C.disable_fold_coloring
	C._set_value("disable_fold_coloring", true)
	appearance.apply_material(true)
	var appearance_material := appearance_mesh.get_surface_override_material(0) as ShaderMaterial
	check(appearance_material != null and is_zero_approx(
		float(appearance_material.get_shader_parameter("fold_coloring"))),
		"the missionary build drops the fold coloring")
	appearance.apply_material(false)
	appearance_material = appearance_mesh.get_surface_override_material(0) as ShaderMaterial
	check(appearance_material != null and is_equal_approx(
		float(appearance_material.get_shader_parameter("fold_coloring")), 1.0),
		"a non-missionary rebuild restores the fold coloring")
	C._set_value("disable_fold_coloring", saved_fold)
	_check_fold_coloring_act_edge()

	# The generated teats carry their sway weight in CUSTOM0.x, so they get their own material with
	# `sway_custom` on; the old mare-shaped asset keeps the vertex-alpha sway.
	var teats_mesh := MeshInstance3D.new()
	teats_mesh.mesh = BoxMesh.new()
	appearance_pony.add_child(teats_mesh)
	teats.teats_mesh = teats_mesh
	teats.generated_teats = true
	teats.apply_teats_material(appearance_material)
	var teats_material := teats_mesh.get_surface_override_material(0) as ShaderMaterial
	check(teats_material != null and teats_material != appearance_material,
		"the generated teats get their own material")
	if teats_material != null:
		check(is_equal_approx(float(teats_material.get_shader_parameter("sway_custom")), 1.0),
			"the generated teats use their own sway weight")
	teats.generated_teats = false
	teats.apply_teats_material(appearance_material)
	teats_material = teats_mesh.get_surface_override_material(0) as ShaderMaterial
	if teats_material != null:
		var sway: Variant = teats_material.get_shader_parameter("sway_custom")
		check(sway == null or is_zero_approx(float(sway)),
			"the old teats asset keeps the vertex-alpha sway")
	teats.teats_mesh = null
	teats_mesh.queue_free()
	# Both part switches off skip the build entirely; a switch turned on builds its part lazily on
	# the first shown pass, and a repeated pass does not build it again.
	var counting := CountingTeats.new()
	counting.setup(appearance_pony)
	var saved_teats := C.teats
	var saved_strip := C.skin_strip
	C._set_value("teats", false)
	C._set_value("skin_strip", false)
	counting.attach_parts()
	check_eq(counting.builds, 0, "both part switches off skip the part build")
	C._set_value("teats", true)
	counting.apply_visibility(true, true, false)
	check_eq(counting.builds, 1, "a part switch turned on builds on the first shown pass")
	counting.apply_visibility(true, true, false)
	check_eq(counting.builds, 1, "a repeated shown pass does not rebuild the part")
	C._set_value("teats", saved_teats)
	C._set_value("skin_strip", saved_strip)
	appearance_pony.queue_free()
	near_pony.free()

	finish()


## The fold hack is rebuilt on the act's pose-trim edge, not on every tick: the lying missionary
## builds with it, a repeated read does nothing, and the sitting bed poses rebuild with the normal
## inner folds. The act end restores the authored colors.
func _check_fold_coloring_act_edge() -> void:
	var controller := ANATOMY.new()
	var appearance := FakeFoldAppearance.new()
	controller.appearance = appearance
	controller.attach = FakeFoldAttach.new()
	var view := FakeFoldView.new()
	controller.act_presented = true
	controller.set_pose_frame(str(view.family), view.bed_frame, "missionary")
	check(appearance.fold_builds.size() == 1 and appearance.fold_builds[0],
		"the lying missionary rebuilds the material with the fold hack")
	controller.set_pose_frame(str(view.family), view.bed_frame, "missionary")
	check(appearance.fold_builds.size() == 1,
		"a repeated family read never rebuilds the material")
	controller.end_act()
	check(appearance.fold_builds.size() == 2 and not appearance.fold_builds[1],
		"the act end rebuilds the material without the fold hack")
	controller.free()

	# The face-sit and cowgirl use the same bed material but must not inherit the missionary hack.
	var sitting := ANATOMY.new()
	var sitting_appearance := FakeFoldAppearance.new()
	sitting.appearance = sitting_appearance
	sitting.attach = FakeFoldAttach.new()
	sitting.act_presented = true
	sitting.set_pose_frame(str(view.family), view.bed_frame, "missionary")
	sitting.set_pose_frame(str(view.family), view.bed_frame, "sitting")
	check(sitting_appearance.fold_builds.size() == 2 and sitting_appearance.fold_builds[0]
		and not sitting_appearance.fold_builds[1],
		"a sitting bed pose keeps the normal inner folds")
	sitting.set_pose_frame(str(view.family), view.bed_frame, "cowgirl")
	check(sitting_appearance.fold_builds.size() == 3 and sitting_appearance.fold_builds[2],
		"the cowgirl keeps the fold-coloring hack")
	sitting.free()


## A synthetic long lip band for the coat profile: six tagged ring points, one off-band point and
## one tagged anal point above the vulva split. Geometry alone is enough; the hull never needs a
## valid triangulation of the ring.
func _profile_mesh() -> ArrayMesh:
	var verts := PackedVector3Array([
		Vector3(0.0, 0.033, 0.0),
		Vector3(0.014, 0.0, 0.0),
		Vector3(0.014, -0.04, 0.0),
		Vector3(0.0, -0.055, 0.0),
		Vector3(-0.014, -0.04, 0.0),
		Vector3(-0.014, 0.0, 0.0),
		Vector3(0.05, 0.0, 0.0),
		Vector3(0.0, 0.06, 0.0),
		Vector3(0.0, 0.0, 0.0),
	])
	var colors := PackedColorArray()
	colors.resize(verts.size())
	for i in verts.size():
		var tag := 0.0 if i == 6 else 1.0
		colors[i] = Color(0.5, tag, 0.0, 0.0)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 8])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
