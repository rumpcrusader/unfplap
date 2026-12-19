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
## near body coat while the far LOD hides it, so the coat line and patch survive the LOD switch;
## a source body's coat still answers ahead of the hidden game body it replaced.
static func resolve(pony: Variant, visible_only := true) -> CoatMesh:
	if pony == null or not is_instance_valid(pony):
		return null
	var model: Variant = pony.get("_model")
	if not model is Node or not is_instance_valid(model):
		return null
	var drawn: Array[MeshInstance3D] = []
	var hidden: Array[MeshInstance3D] = []
	for node: Node in (model as Node).find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		if not is_instance_valid(body) or body.mesh == null \
				or body.mesh.get_surface_count() == 0 or body.layers == 0:
			continue
		if body.is_visible_in_tree():
			drawn.append(body)
		elif not visible_only:
			hidden.append(body)
	var found := _drawn_coat(drawn, pony, true)
	if found != null or hidden.is_empty():
		return found
	# Every body is hidden by the far LOD. The game body is only one of them for a body the game
	# draws: a source body that replaced it still owns the coat, so its own surface answers first.
	return _drawn_coat(hidden, pony, false)


## One candidate set's coat: the game body while it is the drawn one, else a named source coat,
## else the include fallback on a body-named mesh. `game_first` false puts the hidden game body
## last, behind the source body that replaced it.
static func _drawn_coat(bodies: Array[MeshInstance3D], pony: Variant, game_first: bool) -> CoatMesh:
	if game_first:
		# The game body wins while it is the drawn one. Its surface 0 is the body even when a test
		# scene carries no dressing material.
		for body: MeshInstance3D in bodies:
			if String(body.name) != "MareBody":
				continue
			return _entry(body, maxi(coat_surface(body), 0), pony)
	# A source body's coat wins across every drawn mesh before any include match, so the wing or
	# the dock can never take the coat on a mesh that happens to come first. The game body was
	# answered above, or is the hidden pass's last resort.
	for body: MeshInstance3D in bodies:
		if String(body.name) == "MareBody":
			continue
		var named := _named_coat_surface(body)
		if named >= 0:
			return _entry(body, named, pony)
	# An unnamed source body: the include match is trusted only on a mesh named as a body. The
	# game body is never this fallback, so a hidden one cannot take the coat from a source body.
	for body: MeshInstance3D in bodies:
		if String(body.name) == "MareBody" \
				or not String(body.name).to_lower().contains("body"):
			continue
		var surface := coat_surface(body)
		if surface >= 0:
			return _entry(body, surface, pony)
	if not game_first:
		for body: MeshInstance3D in bodies:
			if String(body.name) != "MareBody":
				continue
			return _entry(body, maxi(coat_surface(body), 0), pony)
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
