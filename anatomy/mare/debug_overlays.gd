extends RefCounted
## The anatomy's debug drawings, together because they are one recipe: an unshaded, alpha,
## no-depth-test mesh drawn in the anatomy's own space, so the coat it sits inside cannot hide it.
## The coat line draws the rest, raw and live polylines with a cross-section marker at every
## sample; the still zone draws the ellipsoid the body-coat jiggle mask cuts at and its
## fully-still core.


## The recipe both drawings share: unshaded, alpha-blended, drawn above the anatomy with no depth
## test and both faces, so a drawing stays readable through the coat.
class Overlay extends Node3D:
	func _overlay_material(priority: int) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.no_depth_test = true
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		material.render_priority = priority
		return material


## The coat line's overlay, parented to the anatomy mesh so it shares the mesh's local space and
## hides with it.
class CoatLine extends Overlay:
	const REST_COLOR := Color(0.35, 0.55, 1.0, 0.55)
	const LIVE_COLOR := Color(0.25, 1.0, 0.45, 0.95)
	const STRETCH_COLOR := Color(1.0, 0.35, 0.15, 0.95)
	const SQUASH_COLOR := Color(0.25, 0.75, 1.0, 0.95)
	## The coat's own skinned line before the total-length constraint.
	const RAW_COLOR := Color(1.0, 0.55, 0.2, 0.85)
	const FRAME_COLOR := Color(1.0, 0.85, 0.20, 0.85)
	## Anatomy-local half-width of each cross-section marker.
	const FRAME_SCALE := 0.012
	const RING_PRIORITY := 11

	var _mesh := ImmediateMesh.new()
	var _instance := MeshInstance3D.new()
	var _material: StandardMaterial3D

	func setup() -> void:
		_material = _overlay_material(RING_PRIORITY)
		_material.vertex_color_use_as_albedo = true
		_instance.name = "CoatLineMesh"
		_instance.mesh = _mesh
		_instance.material_override = _material
		_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_instance.extra_cull_margin = 2.0
		add_child(_instance)
		visible = false

	## `data` is the line's debug view in its own local space; empty hides the overlay.
	func update(data: Dictionary, shown: bool) -> void:
		if not shown or data.is_empty():
			if visible:
				visible = false
				_mesh.clear_surfaces()
			return
		var rest: PackedVector3Array = data.get("rest", PackedVector3Array())
		var raw: PackedVector3Array = data.get("raw", PackedVector3Array())
		var live: PackedVector3Array = data.get("live", PackedVector3Array())
		var basis_x: PackedVector3Array = data.get("basis_x", PackedVector3Array())
		var basis_z: PackedVector3Array = data.get("basis_z", PackedVector3Array())
		if rest.size() < 2 or live.size() != rest.size():
			visible = false
			return
		_mesh.clear_surfaces()
		_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
		for i in rest.size() - 1:
			_segment(rest[i], rest[i + 1], REST_COLOR)
			if raw.size() == rest.size():
				_segment(raw[i], raw[i + 1], RAW_COLOR)
			_segment(live[i], live[i + 1], _live_color(rest[i], rest[i + 1],
				live[i], live[i + 1]))
		for i in live.size():
			if i < basis_x.size():
				_segment(live[i] - basis_x[i] * FRAME_SCALE,
					live[i] + basis_x[i] * FRAME_SCALE, FRAME_COLOR)
			if i < basis_z.size():
				_segment(live[i] - basis_z[i] * FRAME_SCALE,
					live[i] + basis_z[i] * FRAME_SCALE, FRAME_COLOR)
		_mesh.surface_end()
		visible = true

	## The live segment colour: green at rest, warm above, cool below.
	func _live_color(rest_from: Vector3, rest_to: Vector3,
			live_from: Vector3, live_to: Vector3) -> Color:
		var rest_length := rest_from.distance_to(rest_to)
		var ratio := live_from.distance_to(live_to) / maxf(rest_length, 0.000001)
		if ratio >= 1.0:
			return LIVE_COLOR.lerp(STRETCH_COLOR, clampf(ratio - 1.0, 0.0, 1.0))
		return LIVE_COLOR.lerp(SQUASH_COLOR, clampf(1.0 - ratio, 0.0, 1.0))

	func _segment(from: Vector3, to: Vector3, color: Color) -> void:
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(from)
		_mesh.surface_set_color(color)
		_mesh.surface_add_vertex(to)


## The body-coat still zone, parented to the pony. Two line rings: the outer ellipsoid and the
## fully-still core, placed each frame through the anatomy mesh transform.
class StillZone extends Overlay:
	const SEGMENTS := 48
	const VULVA_COLOR := Color(1.0, 0.35, 0.60, 0.90)
	const CORE_ALPHA := 0.45
	const RING_PRIORITY := 10

	var _ring_mesh: ArrayMesh
	var _outer: Array[MeshInstance3D] = []
	var _core: Array[MeshInstance3D] = []

	func setup() -> void:
		name = "UnfplapStillZones"
		_ring_mesh = _build_ring_mesh()
		_outer.append(_make_ring(VULVA_COLOR))
		var core_color := VULVA_COLOR
		core_color.a = CORE_ALPHA
		_core.append(_make_ring(core_color))
		visible = false

	func _make_ring(color: Color) -> MeshInstance3D:
		var ring := MeshInstance3D.new()
		ring.mesh = _ring_mesh
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := _overlay_material(RING_PRIORITY)
		mat.albedo_color = color
		ring.material_override = mat
		add_child(ring)
		return ring

	## Place the outer ellipsoid and its fully-still core. `body_to_world` is the anatomy mesh
	## transform (anatomy local -> world); the zone frame is the anatomy's own.
	func update(body_to_world: Transform3D, centre: Vector3,
			radius: float, oval: float, fade: float) -> void:
		if _outer.is_empty() or radius <= 0.0:
			visible = false
			return
		visible = true
		_place(_outer[0], body_to_world, centre, radius, oval, 1.0)
		_place(_core[0], body_to_world, centre, radius, oval, 1.0 - fade)

	func _place(ring: MeshInstance3D, body_to_world: Transform3D, centre: Vector3,
			radius: float, oval: float, fade_scale: float) -> void:
		if radius <= 0.0:
			ring.visible = false
			return
		ring.visible = true
		var radii := Vector3(radius, radius * maxf(oval, 0.05), radius) * fade_scale
		ring.global_transform = Transform3D(body_to_world.basis * Basis.from_scale(radii),
			body_to_world * centre)

	## One unit-radius ring in each principal plane. The ellipsoid is the scaled transform of this
	## mesh, so the vertices are built once per zone and shared by its rings.
	func _build_ring_mesh() -> ArrayMesh:
		var vertices := PackedVector3Array()
		for plane in 3:
			for i in SEGMENTS:
				var a := TAU * i / SEGMENTS
				var b := TAU * (i + 1) / SEGMENTS
				var p := Vector3.ZERO
				var q := Vector3.ZERO
				match plane:
					0:
						p = Vector3(cos(a), sin(a), 0.0)
						q = Vector3(cos(b), sin(b), 0.0)
					1:
						p = Vector3(cos(a), 0.0, sin(a))
						q = Vector3(cos(b), 0.0, sin(b))
					_:
						p = Vector3(0.0, cos(a), sin(a))
						q = Vector3(0.0, cos(b), sin(b))
				vertices.append(p)
				vertices.append(q)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
		return mesh
