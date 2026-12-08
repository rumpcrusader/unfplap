extends RefCounted
## The changelings queen's own wings in a standing act: her single insect-wing mesh is split into
## a left and right clone so each side can lower to her sides and flutter, quickening through the
## act and fastest at her climax. The clones share the original skin and material; the original is
## hidden for the act and restored on release. The wing is skinned to her spine, so the hinge is
## the mesh-space rest root and the skin carries the rotated wing with the body. A borrowed shape,
## another body or a missing pack mesh is a quiet no-op.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("integrations/changelings_wings")

const ID := "chrysalis"
const WING_SURFACE := "cq_Wings"
const SPINE := "pony_spine3"
## The band around the innermost wing vertices that counts as the root.
const ROOT_BAND := 0.01
const READINESS_MAX := 100.0
const CLIMAX_LEVEL := 0.999
const LOWER_DEG := 40.0
const FLUTTER_DEG := 2.45
const LOWER_SECONDS := 1.6
const HZ_LOW := 14.0
const HZ_PEAK := 20.0
const HZ_CLIMAX := 32.0
const AXIS := Vector3(0.0, 0.0, 1.0)


## One split pass's two side index arrays and the vertices each side actually draws.
class Split extends RefCounted:
	var negative := PackedInt32Array()
	var positive := PackedInt32Array()
	var used_negative: Dictionary = {}
	var used_positive: Dictionary = {}


## The original wing mesh and the two side clones; null until `attach` succeeds.
var _original: MeshInstance3D = null
var _negative: MeshInstance3D = null
var _positive: MeshInstance3D = null
var _skeleton: Skeleton3D = null
var _root_negative := Vector3.ZERO
var _root_positive := Vector3.ZERO
var _rest_visible := true
var _active := false
var _entering := 0.0
var _phase := 0.0
## The afterglow settle's duration, or a negative value while none is running.
var _settle := -1.0
var _settle_progress := 0.0


## Bind to the presented body's single wing mesh. False when this is not her own body, the pack
## mesh is absent, or the rig lacks the spine the wings are weighted to.
func attach(pony: Node3D, identity_id: String) -> bool:
	if identity_id != ID or not is_instance_valid(pony):
		return false
	var skeleton_value: Variant = pony.get("skeleton")
	if not skeleton_value is Skeleton3D:
		return false
	var skeleton := skeleton_value as Skeleton3D
	if skeleton.find_bone(SPINE) < 0:
		return false
	var original := _find_wing(skeleton)
	if original == null:
		return false
	var arrays: Array = original.mesh.surface_get_arrays(0)
	if arrays.is_empty():
		return false
	var vertex_value: Variant = arrays[Mesh.ARRAY_VERTEX]
	if not vertex_value is PackedVector3Array:
		return false
	var vertices := vertex_value as PackedVector3Array
	if vertices.is_empty():
		return false
	var indices := PackedInt32Array()
	var index_value: Variant = arrays[Mesh.ARRAY_INDEX]
	if index_value is PackedInt32Array:
		indices = index_value as PackedInt32Array
	else:
		for vertex in vertices.size():
			indices.append(vertex)
	if indices.is_empty() or indices.size() % 3 != 0:
		return false
	var split := _split(vertices, indices)
	if split == null or split.negative.is_empty() or split.positive.is_empty():
		return false
	var material := original.get_active_material(0)
	var negative := _clone(original, _side_mesh(arrays, split.negative), material,
		"UnfplapWingFlutterNeg")
	var positive := _clone(original, _side_mesh(arrays, split.positive), material,
		"UnfplapWingFlutterPos")
	if not is_instance_valid(negative) or not is_instance_valid(positive):
		return false
	var was_visible := original.visible
	original.visible = false
	_original = original
	_negative = negative
	_positive = positive
	_skeleton = skeleton
	_root_negative = _pivot(vertices, split.used_negative)
	_root_positive = _pivot(vertices, split.used_positive)
	_rest_visible = was_visible
	_active = true
	_entering = 0.0
	_phase = 0.0
	_settle = -1.0
	_settle_progress = 0.0
	L.debug("own-wing flutter attached")
	return true


## True while the clones are the presented wings.
func active() -> bool:
	return _active


## Lower and flutter the wings. `satisfaction` is the act's readiness on its own 0..100 scale; the
## readiness part pins it at the maximum through the climax phase.
func tick(delta: float, satisfaction: float) -> void:
	if not _active:
		return
	if not _live():
		release()
		return
	var step := maxf(delta, 0.0)
	_entering = minf(1.0, _entering + step / LOWER_SECONDS)
	var amount := smoothstep(0.0, 1.0, _entering)
	var level := clampf(satisfaction / READINESS_MAX, 0.0, 1.0)
	var hz := HZ_CLIMAX if level >= CLIMAX_LEVEL else lerpf(HZ_LOW, HZ_PEAK, level)
	_phase += TAU * hz * step
	var base := deg_to_rad(LOWER_DEG) * amount
	_apply(base + _flutter(amount))


## Start the afterglow's return to the folded rest pose over `seconds`. Safe to repeat.
func begin_afterglow(seconds: float) -> void:
	if not _active or _settle >= 0.0:
		return
	_settle = maxf(seconds, 0.001)
	_settle_progress = 0.0


## Drive the afterglow settle; the Afterglow state calls this once per fixed step.
func afterglow_tick(delta: float) -> void:
	if not _active or _settle < 0.0:
		return
	if not _live():
		release()
		return
	_settle_progress = minf(1.0, _settle_progress + maxf(delta, 0.0) / _settle)
	var remain := 1.0 - smoothstep(0.0, 1.0, _settle_progress)
	var amount := smoothstep(0.0, 1.0, _entering)
	var base := deg_to_rad(LOWER_DEG) * amount * remain
	_apply(base + _flutter(amount * remain))
	if _settle_progress >= 1.0:
		_restore()


## Restore the original mesh immediately and drop both clones. Idempotent.
func release() -> void:
	if not _active and _original == null and _negative == null and _positive == null:
		return
	_restore()


## The single wing mesh the pack puts on her skeleton; null for any other body.
func _find_wing(skeleton: Skeleton3D) -> MeshInstance3D:
	for found: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mesh := found as MeshInstance3D
		if mesh.mesh == null or mesh.get_parent() != skeleton:
			continue
		if mesh.mesh.get_surface_count() != 1:
			continue
		if not mesh.transform.is_equal_approx(Transform3D.IDENTITY):
			continue
		var material := mesh.mesh.surface_get_material(0)
		if material != null and str(material.resource_name) == WING_SURFACE:
			return mesh
	return null


## Partition the wing's triangles by centroid side. No triangle of this mesh crosses the centreline.
func _split(vertices: PackedVector3Array, indices: PackedInt32Array) -> Split:
	var split := Split.new()
	for at in range(0, indices.size(), 3):
		var a := indices[at]
		var b := indices[at + 1]
		var c := indices[at + 2]
		if a < 0 or b < 0 or c < 0:
			return null
		if a >= vertices.size() or b >= vertices.size() or c >= vertices.size():
			return null
		var centroid_x := vertices[a].x + vertices[b].x + vertices[c].x
		if centroid_x < 0.0:
			split.negative.append(a)
			split.negative.append(b)
			split.negative.append(c)
			split.used_negative[a] = true
			split.used_negative[b] = true
			split.used_negative[c] = true
		else:
			split.positive.append(a)
			split.positive.append(b)
			split.positive.append(c)
			split.used_positive[a] = true
			split.used_positive[b] = true
			split.used_positive[c] = true
	return split


## The mean of a side's innermost vertices: where the wing meets her back.
static func _pivot(vertices: PackedVector3Array, used: Dictionary) -> Vector3:
	var inner := INF
	for key: Variant in used:
		var index := int(key)
		if index < 0 or index >= vertices.size():
			continue
		inner = minf(inner, absf(vertices[index].x))
	if not is_finite(inner):
		return Vector3.ZERO
	var sum := Vector3.ZERO
	var count := 0
	for key: Variant in used:
		var index := int(key)
		if index < 0 or index >= vertices.size():
			continue
		var point := vertices[index]
		if absf(point.x) <= inner + ROOT_BAND:
			sum += point
			count += 1
	return sum / float(count) if count > 0 else Vector3.ZERO


## One side's mesh: the original vertex data with only that side's triangles.
static func _side_mesh(arrays: Array, indices: PackedInt32Array) -> ArrayMesh:
	var copy := arrays.duplicate()
	copy[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, copy)
	return mesh


## A side clone under the original's parent, keeping its skin, material and draw settings.
func _clone(original: MeshInstance3D, side_mesh: ArrayMesh, material: Material,
		node_name: String) -> MeshInstance3D:
	var clone := MeshInstance3D.new()
	clone.name = node_name
	clone.mesh = side_mesh
	clone.skin = original.skin
	clone.skeleton = original.skeleton
	clone.transform = Transform3D.IDENTITY
	clone.layers = original.layers
	clone.cast_shadow = original.cast_shadow
	clone.extra_cull_margin = original.extra_cull_margin
	clone.material_override = original.material_override
	clone.set_surface_override_material(0, material)
	original.get_parent().add_child(clone)
	return clone


## The oscillation at its eased share of the lower; the switch leaves the lower without it.
func _flutter(scale: float) -> float:
	if not C.queen_wing_flutter:
		return 0.0
	return deg_to_rad(FLUTTER_DEG) * scale * sin(_phase)


## Rotate both clones around their own rest roots. Positive opens both wings down and out; the
## spine skin then carries the rotated wing with the body.
func _apply(angle: float) -> void:
	if not _live():
		return
	_negative.transform = _hinge(_root_negative, angle)
	_positive.transform = _hinge(_root_positive, -angle)


func _hinge(rest_point: Vector3, angle: float) -> Transform3D:
	var basis := Basis(AXIS, angle)
	return Transform3D(basis, rest_point - basis * rest_point)


## True while every node the animation writes still exists.
func _live() -> bool:
	return is_instance_valid(_skeleton) and is_instance_valid(_original) \
		and is_instance_valid(_negative) and is_instance_valid(_positive)


## Hide and free both clones, show the original again and forget the bind.
func _restore() -> void:
	if is_instance_valid(_original):
		_original.visible = _rest_visible
	_drop(_negative)
	_drop(_positive)
	_negative = null
	_positive = null
	_original = null
	_skeleton = null
	_active = false
	_settle = -1.0
	_settle_progress = 0.0
	L.debug("own-wing flutter released")


static func _drop(node: MeshInstance3D) -> void:
	if not is_instance_valid(node):
		return
	node.visible = false
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()
