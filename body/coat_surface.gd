extends RefCounted
## The drawn body coat: the mesh, surface and skeleton the coat shader and the caress read.
##
## `MareBody` is not always the coat: a source body hides it and draws its own, and the wings and
## dock are dressed with the same shader, so a coat material name is matched across the drawn
## meshes before the include is trusted.

const BODY_INCLUDE := "res://world/characters/hybrid_mare/flank_jiggle.gdshaderinc"
## The game coat surface, and the changelings pack's own coat surface.
const BODY_MATERIAL_NAMES := ["MareBody", "cq_Body"]


## The mesh and skeleton a coat region is read from.
class CoatMesh extends RefCounted:
	var mesh: MeshInstance3D = null
	var skeleton: Skeleton3D = null
	var surface := -1


## The drawn body coat for this pony, or null when there is none. `visible_only` false keeps the
## near body coat while the far LOD hides it, so the coat line and patch survive the LOD switch.
static func resolve(pony: Variant, visible_only := true) -> CoatMesh:
	if pony == null or not is_instance_valid(pony):
		return null
	var model: Variant = pony.get("_model")
	if not model is Node or not is_instance_valid(model):
		return null
	var bodies: Array[MeshInstance3D] = []
	for node: Node in (model as Node).find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		if not is_instance_valid(body) or body.mesh == null \
				or body.mesh.get_surface_count() == 0 \
				or (visible_only and not body.is_visible_in_tree()) \
				or body.layers == 0:
			continue
		bodies.append(body)
	# The game body wins while it is the drawn one. Its surface 0 is the body even when a test
	# scene carries no dressing material.
	for body: MeshInstance3D in bodies:
		if String(body.name) != "MareBody":
			continue
		return _entry(body, maxi(coat_surface(body), 0), pony)
	# A source body's coat wins across every drawn mesh before any include match, so the wing or
	# the dock can never take the coat on a mesh that happens to come first.
	for body: MeshInstance3D in bodies:
		var named := _named_coat_surface(body)
		if named >= 0:
			return _entry(body, named, pony)
	# An unnamed source body: the include match is trusted only on a mesh named as a body.
	for body: MeshInstance3D in bodies:
		if not String(body.name).to_lower().contains("body"):
			continue
		var surface := coat_surface(body)
		if surface >= 0:
			return _entry(body, surface, pony)
	return null


## One body entry, with the skeleton its skin reads.
static func _entry(body: MeshInstance3D, surface: int, pony: Variant) -> CoatMesh:
	var sk: Variant = null
	if not body.skeleton.is_empty():
		sk = body.get_node_or_null(body.skeleton)
	if not sk is Skeleton3D and pony != null and is_instance_valid(pony):
		sk = pony.get("skeleton")
	var out := CoatMesh.new()
	out.mesh = body
	out.surface = surface
	out.skeleton = sk
	return out


## The surface whose source material is a known coat material, or -1.
static func _named_coat_surface(body: MeshInstance3D) -> int:
	if not is_instance_valid(body) or body.mesh == null:
		return -1
	for i in body.mesh.get_surface_count():
		var source: Variant = body.mesh.surface_get_material(i)
		if source is Material:
			var name := String((source as Material).resource_name)
			if name in BODY_MATERIAL_NAMES:
				return i
	return -1


## The surface whose material is the game body coat: a coat material name, then the include.
static func coat_surface(body: MeshInstance3D) -> int:
	var named := _named_coat_surface(body)
	if named >= 0:
		return named
	if not is_instance_valid(body) or body.mesh == null:
		return -1
	for i in body.mesh.get_surface_count():
		var active: Variant = body.get_active_material(i)
		if active is ShaderMaterial:
			var shader: Variant = (active as ShaderMaterial).shader
			if shader is Shader and (shader as Shader).code.contains(BODY_INCLUDE):
				return i
	return -1
