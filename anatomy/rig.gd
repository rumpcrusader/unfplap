extends RefCounted
## The single seam between the anatomy modules and the live world: every body read goes through
## the body component, and the Anon read through the world facade.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const DOCK_FIT := preload("res://mods/unfplap/shared/dock_fit.gd")


func identity_of(pony: Node) -> Resource:
	return Body.of(pony).identity()


func skeleton_of(pony: Node) -> Skeleton3D:
	return Body.of(pony).skeleton()


func body_of(pony: Node) -> MeshInstance3D:
	return Body.of(pony).body_mesh()


func body_scale_of(pony: Node) -> float:
	return Body.of(pony).scale()


func model_of(pony: Node) -> Node:
	return Body.of(pony).model()


func hair_of(pony: Node) -> Node3D:
	return Body.of(pony).hair()


func hair_skeleton_of(pony: Node) -> Skeleton3D:
	return Body.of(pony).hair_skeleton()


func hair_link_of(pony: Node) -> Node:
	return Body.of(pony).hair_link()


func dock_of(pony: Node) -> MeshInstance3D:
	return Body.of(pony).dock()


func dock_anchor(pony: Node) -> Vector3:
	return Body.of(pony).dock_anchor()


func dock_fit(pony: Node) -> DOCK_FIT:
	return Body.of(pony).dock_fit()


func dock_fitted_mesh(pony: Node, fit: DOCK_FIT) -> ArrayMesh:
	return Body.of(pony).dock_fitted_mesh(fit)


func dock_reach(pony: Node, mesh: ArrayMesh) -> ArrayMesh:
	return Body.of(pony).dock_reach(mesh)


func far_mesh_shown(pony: Node) -> bool:
	return Body.of(pony).far_mesh_shown()


func forget_far_mesh(pony: Node) -> void:
	Body.of(pony).forget_far_mesh()


func exclude_from_outline(pony: Node, mesh: MeshInstance3D) -> void:
	Body.of(pony).exclude_from_outline(mesh)


func head_skeleton_of(pony: Node) -> Skeleton3D:
	return Body.of(pony).head_skeleton()


func nose_world(pony: Node) -> Vector3:
	return Body.of(pony).nose_world()


func anon_body() -> Node3D:
	return WORLD.anon().body()


func hair_link_pelvis(pony: Node) -> Transform3D:
	return Body.of(pony).hair_link_pelvis()


func hair_link_ready(pony: Node) -> bool:
	return Body.of(pony).hair_link_ready()


func own_body_materials(pony: Node) -> void:
	Body.of(pony).claim_body_materials()


func set_viseme(pony: Node, letter: String) -> void:
	Body.of(pony).set_viseme(letter)


func clear_viseme(pony: Node) -> void:
	Body.of(pony).clear_viseme()


func notify_hair_link(pony: Node) -> void:
	Body.of(pony).notify_hair_link()


func set_hair_link_pelvis(pony: Node, value: Transform3D) -> void:
	Body.of(pony).set_hair_link_pelvis(value)


func set_near_mesh(pony: Node, on: bool) -> void:
	Body.of(pony).set_near_mesh(on)
