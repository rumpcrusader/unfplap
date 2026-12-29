extends RefCounted
## The rig and merged-near coat's runtime deform: the duplicate-and-patch, the vulva/anal spread,
## the vulva cut, the vulva no-jiggle zone and the debug overlay. It owns the coat material copies
## and restores the game shaders exactly.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const PERF := preload("../../../shared/perf.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")
const BODY_COAT_PATCH := preload("res://mods/unfplap/anatomy/mare/coat/patch.gd")
const BODY_COAT := preload("res://mods/unfplap/body/coat_surface.gd")
const DEBUG_OVERLAYS := preload("res://mods/unfplap/anatomy/mare/debug_overlays.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("anatomy/mare/coat/deform")

const BODY_ANAL_REACH := 0.09
const VULVA_RELIEF_M := 0.002
const JIGGLE_STILL_MIN_M := 0.05
const PALETTE_ENTRIES := 32
## The shader parameters in the order the uniform values are built.
const UNIFORM_NAMES := [
	"body_coat_anal_centre", "body_coat_anal_scale", "body_coat_anal_reach",
	"body_coat_anal_out", "body_coat_anal_depth", "body_coat_anal_hole_reach",
	"body_coat_vulva_centre", "body_coat_vulva_out", "body_coat_vulva_scale",
	"body_coat_vulva_reach", "body_coat_vulva_depth", "body_coat_vulva_rim",
	"body_coat_vulva_rim_margin", "body_coat_vulva_hole_open", "body_coat_still_centre",
	"body_coat_still_radius", "body_coat_still_right", "body_coat_still_up",
	"body_coat_still_oval", "body_coat_still_fade",
]

var pony: Node3D
var _handle: Body = null
var mesh: MeshInstance3D
var skeleton: Skeleton3D
var shapes: RefCounted
var _patch_log := ""

var _body_mesh: MeshInstance3D
var _body_surface := 0
var _body_material: ShaderMaterial
var _body_outline: ShaderMaterial
var _body_original_shader: Shader
var _body_outline_original_shader: Shader
var _body_patched := false
## The two debug toggles, read on the visibility poll so the per-frame ring check is a field read.
var _body_coat_deform := false
var _draw_still_zones := false
var _zone_debug: DEBUG_OVERLAYS.StillZone
var _zone_vulva_centre := Vector3.ZERO
var _zone_vulva_radius := 0.0
var _zone_oval: float
var _zone_fade: float
var _near_state: Dictionary = {}
var _near_entries: Dictionary = {}
var _materials: Array = []
## The material-set identity and the shared uniform values last written. Every material takes one
## input set, so a poll that changes neither writes no parameter at all.
var _material_key := PackedInt64Array()
var _uniform_values: Array = []
var _last_uniforms: Array = []
var _uniforms_valid := false
## The last cut-profile inputs and their profile, so a steady frame skips the hull and rim math.
var _cut_valid := false
var _cut_mesh_id := 0
var _cut_closed := -1.0
var _cut_wink := -1.0
var _cut_lip := -1.0
var _cut_hole := -1.0
var _cut_vertical := -1.0
var _cut_margin := -1.0
var _cut_scale := -1.0
var _cut_profile := PackedFloat32Array()


func setup(pony_node: Node3D, shapes_node: RefCounted, handle_node: Body = null) -> void:
	pony = pony_node
	shapes = shapes_node
	_handle = handle_node


## The presented handle the coat reads; a later retarget keeps the same object.
func set_handle(value: Body) -> void:
	_handle = value


func set_mesh(mesh_node: MeshInstance3D, skeleton_node: Skeleton3D) -> void:
	mesh = mesh_node
	skeleton = skeleton_node


func clear_mesh() -> void:
	var body := _body_mesh
	var material := _body_material
	var surface := _body_surface
	restore()
	# A despawned pony can already be a surface-less mesh; releasing the surface then errors in
	# the rendering server.
	if is_instance_valid(body) and is_instance_valid(material) \
			and body.mesh != null and body.mesh.get_surface_count() > surface:
		body.set_surface_override_material(surface, null)
	mesh = null
	skeleton = null


## The live material/mesh pairs the patch drives; the caller wraps them in `Coat.Target`.
func targets() -> Array:
	return _materials


## Apply or remove the patch and write the current uniforms. Idempotent and safe to call live.
func apply() -> void:
	_body_coat_deform = C.body_coat_deform
	_draw_still_zones = C.draw_still_zones
	if not _body_coat_deform:
		restore()
		return
	if not is_instance_valid(pony):
		restore()
		return
	# The near coat exists while the far LOD hides it: keep the patch across the LOD switch.
	var found := BODY_COAT.resolve(pony, false)
	if found == null:
		if _body_drawn():
			_log_once("body coat skipped: no drawn coat for %s" % pony.name)
		restore()
		return
	var body := found.mesh
	var surface := found.surface
	if not is_instance_valid(body) or body.mesh == null or surface < 0 \
			or surface >= body.mesh.get_surface_count():
		_log_once("body coat skipped: invalid body surface")
		restore()
		return
	if _body_mesh != body or _body_surface != surface or not is_instance_valid(_body_material) \
			or body.get_active_material(surface) != _body_material:
		restore()
		# The body material is shared across an identity, so the per-pony copy lives on FlankTouch
		# along with the outline.
		if _handle != null:
			_handle.claim_body_materials()
		var source := body.get_active_material(surface) as ShaderMaterial
		if source == null:
			var active := body.get_active_material(surface)
			_log_once("body coat skipped: body=%s surface=%d material=%s" % [
				str(body.name), surface, active.get_class() if active != null else "none"])
			return
		if not source.has_meta("jiggle_own"):
			source = source.duplicate() as ShaderMaterial
			var own_hull := source.next_pass as ShaderMaterial
			if own_hull != null:
				source.next_pass = own_hull.duplicate()
			source.set_meta("jiggle_own", true)
			body.set_surface_override_material(surface, source)
		_body_mesh = body
		_body_surface = surface
		_body_material = source
		_body_original_shader = source.shader
		var hull := source.next_pass as ShaderMaterial
		_body_outline = hull
		_body_outline_original_shader = hull.shader if hull != null else null
	if not _body_patched:
		var shader_path := _body_original_shader.resource_path \
			if is_instance_valid(_body_original_shader) and not _body_original_shader.resource_path.is_empty() \
			else "inline"
		var patched := BODY_COAT_PATCH.patched(_body_original_shader)
		if patched == null:
			_log_once("body coat skipped: body=%s surface=%d shader=%s" % [
				str(_body_mesh.name) if is_instance_valid(_body_mesh) else "?",
				_body_surface, shader_path])
			return
		_body_material.shader = patched
		if _body_outline != null and _body_outline_original_shader != null:
			var hull_patched := BODY_COAT_PATCH.patched(_body_outline_original_shader)
			if hull_patched != null:
				_body_outline.shader = hull_patched
		_body_patched = true
	_refresh_near()
	_rebuild_materials()
	_ensure_zone_debug()
	_apply_uniforms()
	tick()


## Put the game shaders back; the per-pony material copies stay.
func restore() -> void:
	if _body_patched:
		if is_instance_valid(_body_material) and is_instance_valid(_body_original_shader):
			_body_material.shader = _body_original_shader
		if is_instance_valid(_body_outline) and is_instance_valid(_body_outline_original_shader):
			_body_outline.shader = _body_outline_original_shader
	_body_patched = false
	_restore_near()
	_materials.clear()
	_material_key.clear()
	_uniforms_valid = false
	_cut_valid = false
	if is_instance_valid(_zone_debug):
		_zone_debug.queue_free()
	_zone_debug = null
	_body_material = null
	_body_outline = null
	_body_mesh = null
	_body_surface = 0
	_body_original_shader = null
	_body_outline_original_shader = null


## True when the pony is drawn at rig detail: her model shows and the far LOD is not on.
## A culled model and the far/impostor LOD are not a missing coat.
func _body_drawn() -> bool:
	if not is_instance_valid(pony) or _handle == null:
		return false
	if _handle.far_mesh_shown():
		return false
	var model := _handle.model()
	if not model is Node3D:
		return false
	return (model as Node3D).is_visible_in_tree()


## Advance the body-to-anatomy matrices used by the cut and the still zone. The static uniforms
## are rewritten on the visibility poll; these two follow the pose and the act trims every frame.
## The game swaps its near table without a signal, so the table is also checked here: a retired
## mesh must stop receiving transforms and its material must be restored before the next poll.
func tick() -> void:
	if not _body_patched or not is_instance_valid(mesh) or not mesh.is_inside_tree():
		return
	_sync_near()
	if _materials.is_empty():
		return
	var anatomy_inverse := mesh.global_transform.affine_inverse()
	for item: Array in _materials:
		var material := item[0] as ShaderMaterial
		var target := item[1] as MeshInstance3D
		if not is_instance_valid(material) or not is_instance_valid(target) \
				or not target.is_inside_tree() or not target.is_visible_in_tree():
			continue
		var body_to_anatomy := anatomy_inverse * target.global_transform
		if item.size() >= 5 and bool(item[4]) and item[2] == body_to_anatomy:
			continue
		if item.size() < 5:
			item.resize(5)
		item[2] = body_to_anatomy
		item[3] = body_to_anatomy.affine_inverse()
		item[4] = true
		material.set_shader_parameter("body_coat_anatomy_inverse", item[2])
		material.set_shader_parameter("body_coat_anatomy_to_body", item[3])


## Re-publish the cut profile during a shape tween. The visibility poll is too coarse for a wink:
## the lips can open past a cut that is still on its closed shape, which leaves the body showing
## through the pink interior.
func refresh_cut() -> void:
	_apply_uniforms()


## Publish the live grip values into an already-patched coat. The full apply resolves the body,
## rebuilds the material set and refreshes the zone debug; none of that changes on a thrust tick.
func refresh_shape() -> void:
	if not _body_patched:
		apply()
		return
	if not C.body_coat_deform:
		apply()
		return
	_apply_uniforms()


## Debug only: whether the still-zone overlay exists and is enabled this frame.
func debug_active() -> bool:
	return _draw_still_zones and is_instance_valid(_zone_debug)


## Debug-only rings for the still zone.
func debug_tick() -> void:
	if not is_instance_valid(_zone_debug):
		_zone_debug = null
		return
	var show := _draw_still_zones and _body_patched \
		and _body_coat_deform and is_instance_valid(mesh) and mesh.is_inside_tree()
	if not show:
		_zone_debug.visible = false
		return
	# The zone is anatomy-local; the anatomy node carries the pose, the placement and the
	# missionary trims, so the rings land on the same opening the shader tests.
	_zone_debug.update(mesh.global_transform, _zone_vulva_centre,
		_zone_vulva_radius, _zone_oval, _zone_fade)


func _sync_near() -> void:
	if not is_instance_valid(pony):
		return
	var near_v: Variant = pony.get("_near")
	if near_v is Dictionary:
		if is_same(near_v, _near_state):
			return
	elif _near_entries.is_empty():
		return
	_refresh_near()
	_rebuild_materials()
	_apply_uniforms()


func _refresh_near() -> void:
	if not is_instance_valid(pony) or not is_instance_valid(_body_mesh):
		_restore_near()
		return
	var near_v: Variant = pony.get("_near")
	if not near_v is Dictionary:
		_restore_near()
		return
	var near := near_v as Dictionary
	if near.is_empty():
		if not _near_entries.is_empty():
			_restore_near()
		_near_state = near
		return
	if is_same(near, _near_state):
		return
	_near_state = near
	var found := {}
	var groups_v: Variant = near.get("groups")
	if groups_v is Array:
		for group_v: Variant in groups_v as Array:
			if not group_v is Dictionary:
				continue
			var group := group_v as Dictionary
			var near_mesh_v: Variant = group.get("mi")
			var plan_v: Variant = group.get("group")
			var built_v: Variant = group.get("built")
			if not near_mesh_v is MeshInstance3D or not plan_v is Dictionary \
					or not built_v is Dictionary:
				continue
			var near_mesh := near_mesh_v as MeshInstance3D
			if not is_instance_valid(near_mesh) or not near_mesh.is_inside_tree():
				continue
			var plan := plan_v as Dictionary
			var built := built_v as Dictionary
			var variants_v: Variant = plan.get("variants")
			if not variants_v is Dictionary:
				continue
			var variants := variants_v as Dictionary
			for variant_key: Variant in built.keys():
				var variant_name := str(variant_key)
				if not variants.has(variant_name):
					continue
				var variant_v: Variant = variants[variant_name]
				var build_v: Variant = built[variant_name]
				if not variant_v is Dictionary or not build_v is Dictionary:
					continue
				var outputs_v: Variant = (variant_v as Dictionary).get("outputs")
				var materials_v: Variant = (build_v as Dictionary).get("materials")
				if not outputs_v is Array or not materials_v is Array:
					continue
				var outputs := outputs_v as Array
				var materials := materials_v as Array
				for i in mini(outputs.size(), materials.size()):
					var output_v: Variant = outputs[i]
					var material_v: Variant = materials[i]
					if not output_v is Dictionary or not material_v is ShaderMaterial:
						continue
					var entries_v: Variant = (output_v as Dictionary).get("entries")
					if not entries_v is Array:
						continue
					var mask := _body_entry_mask(entries_v as Array)
					if not _mask_has_body(mask):
						continue
					var material := material_v as ShaderMaterial
					_add_near_material(found, material, near_mesh, mask)
					var hull_v: Variant = material.next_pass
					if hull_v is ShaderMaterial:
						_add_near_material(found, hull_v as ShaderMaterial, near_mesh, mask)
	var stale: Array = []
	for key: Variant in _near_entries.keys():
		if not found.has(key):
			stale.append(key)
	for key: Variant in stale:
		var entry := _near_entries[key] as Dictionary
		var old_material := entry.get("material") as ShaderMaterial
		var original := entry.get("original") as Shader
		if is_instance_valid(old_material) and is_instance_valid(original):
			old_material.shader = original
		_near_entries.erase(key)
	for key: Variant in found.keys():
		var target := found[key] as Dictionary
		var material := target.get("material") as ShaderMaterial
		var mask := target.get("mask") as PackedFloat32Array
		if not _near_entries.has(key):
			var original := material.shader
			var patched := BODY_COAT_PATCH.patched(original)
			if patched == null:
				continue
			material.shader = patched
			_near_entries[key] = {"material": material, "original": original,
				"mesh": target.get("mesh"), "mask": mask}
		material.set_shader_parameter("jiggle_entry", mask)
		material.set_shader_parameter("body_coat_entry", mask)


func _restore_near() -> void:
	for entry_v: Variant in _near_entries.values():
		var entry := entry_v as Dictionary
		var material := entry.get("material") as ShaderMaterial
		var original := entry.get("original") as Shader
		if is_instance_valid(material) and is_instance_valid(original):
			material.shader = original
	_near_entries.clear()
	_near_state = {}


func _body_entry_mask(entries: Array) -> PackedFloat32Array:
	var mask := PackedFloat32Array()
	mask.resize(PALETTE_ENTRIES)
	for i in mini(entries.size(), PALETTE_ENTRIES):
		var entry_v: Variant = entries[i]
		if not entry_v is Array:
			continue
		var entry := entry_v as Array
		if entry.is_empty():
			continue
		var path := str(entry[0])
		if not path.is_empty() and pony.get_node_or_null(path) == _body_mesh:
			mask[i] = 1.0
	return mask


static func _mask_has_body(mask: PackedFloat32Array) -> bool:
	for value: float in mask:
		if value > 0.5:
			return true
	return false


func _add_near_material(found: Dictionary, material: ShaderMaterial,
		near_mesh: MeshInstance3D, mask: PackedFloat32Array) -> void:
	var key := material.get_instance_id()
	var existing_v: Variant = found.get(key)
	if existing_v is Dictionary:
		var merged := (existing_v as Dictionary).get("mask") as PackedFloat32Array
		for i in mini(merged.size(), mask.size()):
			if mask[i] > 0.5:
				merged[i] = 1.0
		return
	found[key] = {"material": material, "mesh": near_mesh, "mask": mask}


func _rebuild_materials() -> void:
	# The identity key is the whole rebuild trigger: a form, LOD or near rebuild changes it, and a
	# steady poll must not clear and refill the lists or drop the uniform cache.
	var key := PackedInt64Array()
	if _body_patched:
		if is_instance_valid(_body_material) and is_instance_valid(_body_mesh):
			key.append(_body_material.get_instance_id())
			key.append(_body_mesh.get_instance_id())
			if is_instance_valid(_body_outline):
				key.append(_body_outline.get_instance_id())
				key.append(_body_mesh.get_instance_id())
	for entry_v: Variant in _near_entries.values():
		var entry := entry_v as Dictionary
		var material := entry.get("material") as ShaderMaterial
		var target := entry.get("mesh") as MeshInstance3D
		if is_instance_valid(material) and is_instance_valid(target):
			key.append(material.get_instance_id())
			key.append(target.get_instance_id())
	if key == _material_key:
		return
	_material_key = key
	_uniforms_valid = false
	_materials.clear()
	if not _body_patched:
		return
	if is_instance_valid(_body_material) and is_instance_valid(_body_mesh):
		_materials.append([_body_material, _body_mesh, Transform3D.IDENTITY,
			Transform3D.IDENTITY, false])
		if is_instance_valid(_body_outline):
			_materials.append([_body_outline, _body_mesh, Transform3D.IDENTITY,
				Transform3D.IDENTITY, false])
	for entry_v: Variant in _near_entries.values():
		var entry := entry_v as Dictionary
		var material := entry.get("material") as ShaderMaterial
		var target := entry.get("mesh") as MeshInstance3D
		if is_instance_valid(material) and is_instance_valid(target):
			_materials.append([material, target, Transform3D.IDENTITY,
				Transform3D.IDENTITY, false])


func _apply_uniforms() -> void:
	if not _body_patched or not is_instance_valid(mesh) or not mesh.is_inside_tree() \
			or shapes == null:
		_uniforms_valid = false
		return
	PERF.begin("coat_uniform_values")
	var scale := maxf(mesh.transform.basis.get_scale().x, 0.0001)
	var lip: float = float(shapes.lip_radius())
	var lip_denom := maxf(lip, 0.004)
	var hole_target := float(shapes.hole_target())
	var spread := maxf(hole_target / lip_denom, 1.0)
	spread = 1.0 + (spread - 1.0) * C.coat_spread
	var reach := maxf(lip * GEOMETRY.LIP_OUTER_FACTOR * 1.1, 0.02 / scale)
	var depth := (spread - 1.0) * VULVA_RELIEF_M / scale
	var margin := C.coat_cut_margin_mm / 1000.0 / scale
	var lip_vertical := C.lip_vertical
	var closed_now := float(shapes.closed_amount())
	var wink_now := float(shapes.wink_amount())
	var source := mesh.mesh as ArrayMesh
	var mesh_id := source.get_instance_id() if source != null else 0
	var profile: PackedFloat32Array
	if _cut_valid and mesh_id == _cut_mesh_id and closed_now == _cut_closed \
			and wink_now == _cut_wink and lip == _cut_lip and hole_target == _cut_hole \
			and lip_vertical == _cut_vertical and margin == _cut_margin and scale == _cut_scale:
		profile = _cut_profile
	else:
		PERF.begin("coat_cut_profile")
		PERF.begin("coat_lip_hull")
		var hull := GEOMETRY.vulva_lip_hull(source, closed_now, wink_now, false)
		PERF.end("coat_lip_hull")
		PERF.begin("coat_rim_profile")
		profile = GEOMETRY.vulva_rim_profile(hull,
			Vector2(GEOMETRY.WINKING_OPENING.x, GEOMETRY.WINKING_OPENING.y),
			lip, hole_target, lip_vertical, margin)
		PERF.end("coat_rim_profile")
		PERF.end("coat_cut_profile")
		_cut_valid = true
		_cut_mesh_id = mesh_id
		_cut_closed = closed_now
		_cut_wink = wink_now
		_cut_lip = lip
		_cut_hole = hole_target
		_cut_vertical = lip_vertical
		_cut_margin = margin
		_cut_scale = scale
		_cut_profile = profile
	var profile_ok := not profile.is_empty()
	if not profile_ok:
		# A mesh without the band tags still has to give the fixed-size uniform a valid array;
		# the open gate stays off so nothing is cut.
		profile.resize(GEOMETRY.COAT_PROFILE_BINS)
	var hole_open: float = 1.0 if mesh.is_visible_in_tree() and profile_ok else 0.0
	var still_centre := GEOMETRY.WINKING_OPENING \
		+ Vector3.UP * (C.still_height_mm / 1000.0 / scale)
	var still_radius := maxf(lip * GEOMETRY.LIP_OUTER_FACTOR * 1.3,
		JIGGLE_STILL_MIN_M / scale) * C.jiggle_still
	var still_oval: float = C.still_oval
	var still_fade: float = C.still_fade
	var anal_centre: Vector3 = shapes.anal_mouth()
	var anal_local: float = float(shapes.anal_local())
	var anal_extreme := GEOMETRY.anal_extreme(anal_local)
	_zone_vulva_centre = still_centre
	_zone_vulva_radius = still_radius
	_zone_oval = C.still_oval
	_zone_fade = C.still_fade
	# Follow the extrapolated V2 extreme so the visible body mound wraps the same ring.
	var anal_scale := C.anal_scale * (1.0 + anal_extreme)
	var anal_depth := C.anal_body_depth_mm / 1000.0 / scale * (1.0 + anal_extreme)
	# Keep the body under the V2 lip: the indent must not reach past the outer lip. Slightly wider
	# than the shaft; the extra 3 mm side lip flange covers the wall.
	var anal_hole := maxf(anal_local, GEOMETRY.ANAL_OPEN_R) + 0.0015 / scale
	# Every material takes the same values, so the set is compared once. A poll that did not move
	# the shape, the pose scale or the visibility writes no parameter at all.
	var values := _uniform_values
	values.resize(UNIFORM_NAMES.size())
	values[0] = anal_centre
	values[1] = anal_scale
	values[2] = BODY_ANAL_REACH / scale
	values[3] = Vector3.BACK
	values[4] = anal_depth
	values[5] = anal_hole
	values[6] = GEOMETRY.WINKING_OPENING
	values[7] = Vector3.BACK
	values[8] = spread
	values[9] = reach
	values[10] = depth
	values[11] = profile
	values[12] = margin
	values[13] = hole_open
	values[14] = still_centre
	values[15] = still_radius
	values[16] = Vector3.RIGHT
	values[17] = Vector3.UP
	values[18] = still_oval
	values[19] = still_fade
	PERF.end("coat_uniform_values")
	var dirty := 0
	if not _uniforms_valid or _last_uniforms.size() != values.size():
		dirty = (1 << values.size()) - 1
		if _last_uniforms.size() != values.size():
			_last_uniforms.resize(values.size())
	else:
		for i: int in values.size():
			if _last_uniforms[i] != values[i]:
				dirty |= 1 << i
	if dirty == 0:
		return
	for item: Array in _materials:
		var material := item[0] as ShaderMaterial
		if not is_instance_valid(material):
			continue
		for i: int in values.size():
			if (dirty & (1 << i)) == 0:
				continue
			material.set_shader_parameter(UNIFORM_NAMES[i], values[i])
	for i: int in values.size():
		if (dirty & (1 << i)) != 0:
			_last_uniforms[i] = values[i]
	_uniforms_valid = true


func _ensure_zone_debug() -> void:
	if not _draw_still_zones:
		if is_instance_valid(_zone_debug):
			_zone_debug.queue_free()
		_zone_debug = null
		return
	if is_instance_valid(_zone_debug) or not is_instance_valid(pony):
		return
	_zone_debug = DEBUG_OVERLAYS.StillZone.new()
	pony.add_child(_zone_debug)
	_zone_debug.setup()


## One patch log line per body/material state, so a form change speaks and a steady frame does
## not. A skipped patch on a drawn body is a warning; a body she is not drawing is a quiet skip.
func _log_once(text: String) -> void:
	if _patch_log == text:
		return
	_patch_log = text
	L.warning(text)
