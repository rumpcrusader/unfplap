extends "res://mods/unfplap/tests/support/suite.gd"
## Dock attach delegation: the game builds and skins the dock on the body skeleton; the mod only
## asks the game builder to refresh its mesh and never rebuilds a two-bind hair skin or moves the
## dock to the hair skeleton.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/tails/test_dock_attach.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const HYBRID_DOCK := preload("res://world/characters/hybrid_mare/hybrid_dock.gd")
const TAIL_MOUNT := preload("res://world/characters/hybrid_mare/dock_tail_mount.gd")


class FakeIdentity extends Resource:
	var id := "dock_attach_test"
	var filly := false
	var stallion := false


class FakePony extends Node3D:
	var identity: Resource
	var dock: MeshInstance3D


func run() -> void:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	pony.identity = identity
	var body_skeleton := Skeleton3D.new()
	body_skeleton.name = "TestBodySkeleton"
	body_skeleton.add_bone("pony_hips")
	pony.add_child(body_skeleton)
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	var base_skin := Skin.new()
	base_skin.add_bind(0, Transform3D.IDENTITY)
	dock.skin = base_skin
	dock.mesh = HYBRID_DOCK.fitted_mesh(HYBRID_DOCK.read_fit(), false)
	body_skeleton.add_child(dock)
	root.add_child(pony)
	pony.set_meta(TAIL_MOUNT.SEATED, {
		"collar": 0.64, "shift": Vector3(0.0, 0.0, -0.01),
		"dock_y": 0.012, "dock_scale": 1.15})
	var body := BODY.new(pony, identity.id)
	body.refresh_dock()
	check_same(dock.get_parent(), body_skeleton,
		"the dock stays on the body skeleton the game attached it to")
	check_same(dock.skin, base_skin, "the dock keeps the game's body skin")
	var mesh := dock.mesh as ArrayMesh
	check(mesh != null and mesh.get_surface_count() > 0, "the refreshed dock has a mesh")
	if mesh != null:
		check(mesh.get_meta("base_snapped", false) == true,
			"the game dock builder snapped the base ring")
		check(mesh.get_meta("base_indices", PackedInt32Array()).size() > 0,
			"the dock mesh keeps the game's base-ring metadata")
		var expected: ArrayMesh = HYBRID_DOCK.dock_mesh(pony, HYBRID_DOCK.read_fit())
		check(mesh == expected, "the mod uses the game's seated dock mesh")
	pony.free()
	finish()
