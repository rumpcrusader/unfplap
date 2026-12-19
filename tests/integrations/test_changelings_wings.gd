extends "res://mods/unfplap/tests/support/suite.gd"
## The changelings queen's own-wing mesh: the two-way split, the root the spine carries, the
## lowered mirrored pose, the afterglow settle and the original's restore.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_changelings_wings.gd

const WINGS := preload("res://mods/unfplap/integrations/changelings_wings.gd")

const OWN_ID := "chrysalis"
const OTHER_ID := "fluttershy"
## The pack's ownership marker: its hide pass removes every visible mesh without it.
const OWN_META := "chrysalis_own"


class FakePony extends Node3D:
	var skeleton: Skeleton3D = null


class Rig extends RefCounted:
	var pony: FakePony = null
	var skeleton: Skeleton3D = null
	var mesh: MeshInstance3D = null


var _rig: Rig
var _other: Rig
var _empty: FakePony
var _bare: FakePony
var _helper: WINGS


func before() -> void:
	_rig = _build("WingsMare")
	_other = _build("OtherWingsMare")
	_empty = FakePony.new()
	_empty.name = "EmptyMare"
	root.add_child(_empty)
	var empty_skeleton := Skeleton3D.new()
	empty_skeleton.name = "Skeleton"
	_empty.add_child(empty_skeleton)
	empty_skeleton.add_bone("pony_spine3")
	_empty.skeleton = empty_skeleton
	_bare = FakePony.new()
	_bare.name = "BareMare"
	root.add_child(_bare)


func teardown() -> void:
	for rig: Rig in [_rig, _other]:
		if is_instance_valid(rig.pony):
			rig.pony.free()
	if is_instance_valid(_empty):
		_empty.free()
	if is_instance_valid(_bare):
		_bare.free()


func run() -> void:
	_check_attach()
	_check_lower()
	_check_hinge()
	_check_afterglow()
	_check_release()
	_check_inert()
	if failures == 0:
		print("INTEGRATIONS_CHANGELINGS_WINGS_PASS")
	finish()


func _build(pony_name: String) -> Rig:
	var rig := Rig.new()
	rig.pony = FakePony.new()
	rig.pony.name = pony_name
	root.add_child(rig.pony)
	rig.skeleton = Skeleton3D.new()
	rig.skeleton.name = "Skeleton"
	rig.pony.add_child(rig.skeleton)
	rig.skeleton.add_bone("pony_spine3")
	rig.pony.skeleton = rig.skeleton
	rig.mesh = MeshInstance3D.new()
	rig.mesh.name = "Wings"
	rig.mesh.mesh = _wing_mesh()
	rig.mesh.set_meta(OWN_META, true)
	rig.skeleton.add_child(rig.mesh)
	return rig


## Two triangles meeting at the centreline roots, both drawn from the pack's single wing surface.
func _wing_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3(-0.03, 0.9, -0.05), Vector3(-0.4, 1.5, 0.2), Vector3(-0.2, 1.4, 0.2),
		Vector3(0.03, 0.9, -0.05), Vector3(0.4, 1.5, 0.2), Vector3(0.2, 1.4, 0.2),
	])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 3, 4, 5])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.resource_name = "cq_Wings"
	mesh.surface_set_material(0, material)
	return mesh


func _check_attach() -> void:
	_helper = WINGS.new()
	check(_helper.attach(_rig.skeleton, OWN_ID), "the queen's own body attaches the wing flutter")
	check(not _rig.mesh.visible, "the original single mesh is hidden")
	var negative := _side(_rig, "UnfplapWingFlutterNeg")
	var positive := _side(_rig, "UnfplapWingFlutterPos")
	check_not_null(negative, "the negative side clone exists")
	check_not_null(positive, "the positive side clone exists")
	if negative == null or positive == null:
		return
	check_eq(_triangles(negative), 1, "the negative clone keeps its half")
	check_eq(_triangles(positive), 1, "the positive clone keeps its half")
	check(_centroid_x(negative) < 0.0, "the negative clone draws the negative side")
	check(_centroid_x(positive) > 0.0, "the positive clone draws the positive side")
	check_same(negative.get_active_material(0), _rig.mesh.get_active_material(0),
		"the negative clone keeps the original material")
	check_same(positive.get_active_material(0), _rig.mesh.get_active_material(0),
		"the positive clone keeps the original material")
	_hide_unowned(_rig.skeleton)
	check(negative.visible, "the negative clone survives her body's hide pass")
	check(positive.visible, "the positive clone survives her body's hide pass")


## Two seconds at the lower's rate reach the pure lowered angle and hold there.
func _check_lower() -> void:
	_helper.tick(2.0)
	var negative := _side(_rig, "UnfplapWingFlutterNeg")
	var positive := _side(_rig, "UnfplapWingFlutterPos")
	if negative == null or positive == null:
		return
	var negative_tip := negative.transform * Vector3(-0.4, 1.5, 0.2)
	var positive_tip := positive.transform * Vector3(0.4, 1.5, 0.2)
	check(negative_tip.y < 1.4, "the negative wing lowers to the side")
	check(positive_tip.y < 1.4, "the positive wing lowers to the side")
	var negative_angle := atan2(negative.transform.basis.x.y, negative.transform.basis.x.x)
	var positive_angle := atan2(positive.transform.basis.x.y, positive.transform.basis.x.x)
	check_approx(negative_angle, deg_to_rad(WINGS.LOWER_DEG),
		"the negative wing lowers to the requested angle", 0.001)
	check_approx(positive_angle, -deg_to_rad(WINGS.LOWER_DEG),
		"the positive wing mirrors the lowering", 0.001)
	check_approx(negative_angle, -positive_angle, "the two wings mirror each other", 0.001)
	_helper.tick(0.1)
	check_approx(_wing_angle(negative), negative_angle,
		"the lowered wing holds its angle without a tremble", 0.000001)


## The hinge is the wing's rest root; the spine3 skin carries the rotated wing with the body.
func _check_hinge() -> void:
	var negative := _side(_rig, "UnfplapWingFlutterNeg")
	if negative == null:
		return
	var rest_root := Vector3(-0.03, 0.9, -0.05)
	_rig.skeleton.set_bone_pose(0, Transform3D(Basis.IDENTITY, Vector3(0.1, 0.2, 0.3)))
	_rig.skeleton.force_update_all_bone_transforms()
	_helper.tick(0.01)
	check((negative.transform * rest_root).is_equal_approx(rest_root),
		"the hinge keeps the wing's rest root fixed")


func _check_afterglow() -> void:
	var negative := _side(_rig, "UnfplapWingFlutterNeg")
	_helper.begin_afterglow(1.0)
	_helper.afterglow_tick(0.5)
	check(not _rig.mesh.visible, "the settle keeps the clones mid-way")
	check(negative != null and negative.visible, "the clones stay visible during the settle")
	check(negative != null and near(_wing_angle(negative), deg_to_rad(WINGS.LOWER_DEG) * 0.5),
		"the settle eases back through half the lower")
	_helper.afterglow_tick(0.6)
	check(_rig.mesh.visible, "the settle restores the original mesh")
	check(not _helper.active(), "a settled helper is inactive")
	check(negative == null or not negative.visible, "the settle drops the clones")


func _check_release() -> void:
	var helper := WINGS.new()
	check(helper.attach(_other.skeleton, OWN_ID), "the second body attaches too")
	helper.tick(0.2)
	var negative := _side(_other, "UnfplapWingFlutterNeg")
	check(not _other.mesh.visible, "the second body's mesh hides")
	helper.release()
	check(_other.mesh.visible, "a release restores the mesh immediately")
	check(negative == null or not negative.visible, "a release drops the clones immediately")
	check(not helper.active(), "a released helper is inactive")


func _check_inert() -> void:
	var helper := WINGS.new()
	check(not helper.attach(_rig.skeleton, OTHER_ID), "another identity does not attach")
	check(_rig.mesh.visible, "a refused identity leaves the mesh alone")
	check(not helper.attach(_bare.skeleton, OWN_ID), "a body with no skeleton does not attach")
	check(not helper.attach(_empty.skeleton, OWN_ID), "a skeleton with no pack wing does not attach")
	helper.tick(0.1)
	helper.afterglow_tick(0.1)
	helper.release()
	check(not helper.active(), "an unattached helper stays inert")


## The pack's hide pass: every visible mesh under her model without the ownership marker goes.
func _hide_unowned(skeleton: Skeleton3D) -> void:
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.has_meta(OWN_META) or not mesh.visible:
			continue
		mesh.visible = false


func _side(rig: Rig, node_name: String) -> MeshInstance3D:
	return rig.skeleton.get_node_or_null(node_name) as MeshInstance3D


func _wing_angle(node: MeshInstance3D) -> float:
	return atan2(node.transform.basis.x.y, node.transform.basis.x.x)


func _triangles(node: MeshInstance3D) -> int:
	return int(node.mesh.surface_get_array_index_len(0) / 3.0)


func _centroid_x(node: MeshInstance3D) -> float:
	var arrays := node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	return (vertices[indices[0]].x + vertices[indices[1]].x + vertices[indices[2]].x) / 3.0
