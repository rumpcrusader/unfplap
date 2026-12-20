extends "res://mods/unfplap/shared/service.gd"
## Pantyhose & Panties world adapter: keeps worn panties and pantyhose clear of the optional
## anatomy, lets the cloth follow the coat line and the rump wobble, and starts each act undressed.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const CUT_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_cut.gdshader")
const SHEER_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_sheer.gdshader")
## The per-node cloth jiggle.
const GARMENT_JIGGLE := preload("res://mods/unfplap/integrations/garment_jiggle.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const MOD_ID := "pantyhose"
## The pack version this adapter was built against; an older pack stays off.
const VERIFIED_VERSION := "0.1.2"
## The garment nodes are children of the body's parent, next to `MareBody`.
const PREFIXES := ["Wear_panties-", "Wear_pantyhose-"]
## The same two families as item kinds, so `wanted()` names the pieces to take off.
const KIND_PREFIXES := ["panties-", "pantyhose-"]
## Every walked pony counts against this, so a steady pass never lands the whole roster in one
## frame. The hull transform and instance uniforms update every frame; the pass only catches a
## new or removed garment.
const DISCOVER_PONIES_PER_FRAME := 1
## An inactive pack keeps only this wake check; the garment pass itself is off.
const INACTIVE_POLL_S := 0.5
## A precision edit waits for the drag to settle before the one-time rebuild.
const REBUILD_DELAY_S := 0.3
## Runs after the coat's own `FlankTouch` pass, so the cloth reads this frame's wobble. A game
## change that delays `FlankTouch` must delay this too.
const PROCESS_PRIORITY := 100
## The debug heatmap sits this far in front of the field surface (anatomy-local metres).
const OVERLAY_Z_LIFT := 0.0015
const OVERLAY_ALPHA := 0.78


## One garment node's saved overrides, so a feature-off, a mod-off or a world close restores
## exactly what was there before this adapter wrote it.
class Applied:
	var mesh_id := 0
	var count := 0
	var originals: Array = []
	## Per surface: the compatibility material, the source material it was built from and the
	## override this adapter last set. Reusing them keeps the steady pass off the string key and
	## the override getter.
	var compat: Array = []
	var sources := PackedInt64Array()
	var overrides: Array = []
	## The hull field the material uniforms were written for, and the scale/margin epoch that
	## last wrote the two instance margins.
	var hull_id := 0
	var scale := -1.0
	var margin_revision := -1
	## The hull transform last written to the node's instance uniforms.
	var hull_xform_valid := false
	var hull_xform := Transform3D.IDENTITY
	## The coat-line state last written to the surface materials.
	var line_active_valid := false
	var line_active := false
	var line_revision := -1
	## True while the hull uniforms say the lift is on.
	var hull_on := false
	## True while the six cloth-jiggle uniforms are this adapter's, so every restore clears them.
	var jiggling := false


## Test seam for the pack-active check. Production sets it in `setup()`.
var mod_active := Callable()
## The anatomy facade the cloth follows; the composition root wires it before the first world.
var _anatomy_service: Anatomy = null

var _game: Node
## The pack's version is fixed for a launch, so the readable-version check runs once while active.
var _version_checked := false
var _version_ok := false
## The per-node cloth follower every worn node reads; it caches one pony's coat sample per pass.
var _jiggle := GARMENT_JIGGLE.new()
## True once the first field build has been warmed; the static field cache is kept across
## settings/attach/detach, so this only moves the one-time build to the first tracked garment.
var _field_warmed := false
var _hull_width: int
var _hull_height: int
var _hull_smoothing: int
var _hull_margin_mm: float
var _hull_min_margin_mm: float
var _show_hull: bool
var _rebuild_at := -1.0
## Bumped whenever a garment margin setting changes, so a steady pass re-writes only the two
## instance margins instead of every frame.
var _margin_revision := 0
## True while the pack is inactive: the garment pass is restored once and only the wake check
## remains.
var _inactive := false
var _inactive_clock := 0.0

## The active discovery pass. Its roster snapshot is the index the cursor walks; the nodes it
## found are tracked as it goes, and a node the pass did not see is restored when it finishes.
var _scan_ponies: Array[Node3D] = []
var _scan_cursor := 0
var _scan_seen: Dictionary = {}
var _scanning := false

## garment node -> the pony it belongs to
var _tracked: Dictionary = {}
## The tracked nodes in discovery order, kept beside the map so the every-frame pass allocates no
## key array.
var _tracked_nodes: Array[MeshInstance3D] = []
## garment node -> Applied
var _applied: Dictionary = {}
## garment nodes already rested at the game's far LOD or while hidden.
var _resting: Dictionary = {}
## pony -> {token, surface}; the anatomy surface handle is stable for a presented body token.
var _surfaces: Dictionary = {}
## original material instance id + variant + pony -> compatibility material
var _materials: Dictionary = {}
## The debug heatmap. It is top-level and copies the anatomy transform, so a hidden anatomy
## still shows it.
var _overlay: MeshInstance3D
var _overlay_texture: Variant = null
var _overlay_parent: Node3D = null


func _ready() -> void:
	setup()


func setup() -> void:
	process_priority = PROCESS_PRIORITY
	if mod_active.is_null():
		mod_active = Callable(self, "_mod_active")
	set_process(false)
	apply_live_settings()
	CHANGE.on_changed(Callable(self, "apply_live_settings"))


## Takes the anatomy facade; the composition root is the only caller.
func wire(anatomy: Anatomy) -> void:
	_anatomy_service = anatomy


## Called by the entry when the world is ready.
func on_world(host: Node) -> void:
	_game = host
	_cancel_pass()
	_rebuild_at = -1.0
	_inactive = false
	_inactive_clock = 0.0
	set_process(true)
	apply_live_settings()
	if not _inactive:
		scan()


## The host's world close. Restore every override before the game and its ponies go away.
func on_world_closed() -> void:
	_restore_all()
	_hide_overlay()
	_free_overlay()
	_materials.clear()
	_game = null
	_cancel_pass()
	_rebuild_at = -1.0
	_inactive = false
	_inactive_clock = 0.0
	set_process(false)


## The entry node's teardown. Idempotent.
func shutdown() -> void:
	CHANGE.off_changed(Callable(self, "apply_live_settings"))
	on_world_closed()
	_anatomy_service = null


func _exit_tree() -> void:
	on_world_closed()


## Cache every setting this adapter reads. The settings change notification calls this on every
## edit; there is no per-frame settings read.
func apply_live_settings() -> void:
	# A settings edit can attach or withdraw a mare's anatomy node without changing her body, so
	# the surface handles are re-asked on the next garment frame.
	_surfaces.clear()
	var margin_mm := C.pantyhose_hull_margin_mm
	var min_margin_mm := C.pantyhose_hull_min_margin_mm
	if not is_equal_approx(margin_mm, _hull_margin_mm) \
			or not is_equal_approx(min_margin_mm, _hull_min_margin_mm):
		_margin_revision += 1
	_hull_margin_mm = margin_mm
	_hull_min_margin_mm = min_margin_mm
	_show_hull = C.pantyhose_hull_show
	var width := int(C.pantyhose_hull_width)
	var height := int(C.pantyhose_hull_height)
	var smoothing := int(C.pantyhose_hull_smoothing)
	if width != _hull_width or height != _hull_height or smoothing != _hull_smoothing:
		_hull_width = width
		_hull_height = height
		_hull_smoothing = smoothing
		_field_warmed = false
		_queue_rebuild()
	if not _mod_active_now():
		_go_inactive()
		return
	_inactive = false
	_inactive_clock = 0.0
	if not _show_hull:
		_free_overlay()
	if is_instance_valid(_game):
		_update_garments()


## While the pack is inactive the garment pass is off: one restore, then only the slow wake
## check. A mid-world pack switch has no signal, so the check is the wake path.
func _go_inactive() -> void:
	if _inactive:
		return
	_inactive = true
	_inactive_clock = INACTIVE_POLL_S
	_restore_all()
	_hide_overlay()
	_free_overlay()
	_cancel_pass()
	_rebuild_at = -1.0


## The hull transform and every per-instance uniform update every frame. The worn nodes are
## re-discovered by a spread pass, not by a user setting.
func _process(delta: float) -> void:
	if not is_instance_valid(_game):
		return
	if _inactive:
		_inactive_clock -= delta
		if _inactive_clock > 0.0:
			return
		_inactive_clock = INACTIVE_POLL_S
		if not _mod_active_now():
			return
		_inactive = false
		apply_live_settings()
		scan()
		return
	if not _mod_active_now():
		_go_inactive()
		return
	PERF.begin("pantyhose_process")
	if _rebuild_at >= 0.0:
		_rebuild_at -= delta
		if _rebuild_at < 0.0:
			rebuild_hull()
	_update_overlay_transform()
	PERF.begin("pantyhose_garments")
	_update_garments()
	PERF.end("pantyhose_garments")
	var anatomy := _anatomy()
	if _scanning:
		_discover_slice()
	else:
		_start_pass()
		_discover_slice()
	var mares: Variant = _game.get("mares")
	if _show_hull and anatomy != null and mares is Array:
		_scan_overlay(mares, anatomy)
	elif _show_hull:
		_hide_overlay()
	else:
		_free_overlay()
	PERF.end("pantyhose_process")


## One full pass, for the Rebuild action and the tests: re-discover the worn nodes and update
## the hull.
func scan() -> void:
	if not is_instance_valid(_game) or not _mod_active_now():
		_restore_all()
		_hide_overlay()
		return
	var anatomy := _anatomy()
	_start_pass()
	while _scanning:
		_discover_slice()
	_update_garments()
	var mares: Variant = _game.get("mares")
	if _show_hull and anatomy != null and mares is Array:
		_scan_overlay(mares, anatomy)
	elif _show_hull:
		_hide_overlay()
	else:
		_free_overlay()


## Rebuild the depth field after a precision edit or the debug Rebuild button. Every presented
## pony's own mare node drops its cached field, so the next `scan()` applies the rebuilt texture.
func rebuild_hull() -> String:
	if not is_instance_valid(_game) or not _mod_active_now():
		return "Pantyhose integration is inactive."
	var anatomy := _anatomy()
	if anatomy == null:
		return "No anatomy service."
	var seen: Dictionary = {}
	for node: Variant in _tracked.keys():
		var pony: Variant = _tracked.get(node)
		if not is_instance_valid(pony) or seen.has(pony):
			continue
		seen[pony] = true
		var mare := anatomy.mare(Body.of(pony))
		if mare != null:
			mare.rebuild_surface()
	scan()
	return "Garment hull rebuilt."


# --------------------------------------------------------------------------- garment surfaces

## Begin one discovery pass: pin the list the cursor walks, not a fresh copy each frame. Worn nodes
## are tracked whenever the lift or the jiggle can use them, so a hidden anatomy, or one the player
## never shows, still gets the cloth wobble.
func _start_pass() -> void:
	_scan_ponies = WORLD.mares()
	_scan_cursor = 0
	_scan_seen.clear()
	_scanning = true


## Walk a bounded slice of the roster. Every walked pony counts, so the whole roster never lands
## in one frame. The pass always starts at index zero; reaching it again is the whole roster seen.
func _discover_slice() -> void:
	if _scan_ponies.is_empty():
		_finish_pass()
		return
	var walked := 0
	var complete := false
	while true:
		var pony := _scan_ponies[_scan_cursor]
		_scan_cursor = (_scan_cursor + 1) % _scan_ponies.size()
		walked += 1
		if is_instance_valid(pony):
			_discover_pony(pony, _scan_seen)
		if _scan_cursor == 0:
			complete = true
			break
		if walked == DISCOVER_PONIES_PER_FRAME:
			break
	if complete:
		_finish_pass()


## Close the pass: a garment the roster no longer carries gets its original material back.
func _finish_pass() -> void:
	_drop_missing(_scan_seen)
	_scan_seen.clear()
	_scanning = false


## Drop an unfinished pass; a world close and a fresh world both start from no pass.
func _cancel_pass() -> void:
	_scan_ponies.clear()
	_scan_cursor = 0
	_scan_seen.clear()
	_scanning = false


func _discover_pony(pony: Node3D, seen: Dictionary) -> void:
	for prefix: String in PREFIXES:
		for node: Node in pony.find_children(prefix + "*", "", true, false):
			if not node is MeshInstance3D or node.is_queued_for_deletion():
				continue
			var mesh_node := node as MeshInstance3D
			seen[mesh_node] = true
			if _tracked.has(mesh_node) and _tracked[mesh_node] != pony:
				_restore_if_applied(mesh_node)
				_resting.erase(mesh_node)
			if not _tracked.has(mesh_node):
				_tracked_nodes.append(mesh_node)
			_tracked[mesh_node] = pony


## The every-frame pass: the hull transform and every instance uniform follow the anatomy, and a
## worn piece carries its pony's live flank wobble. A far or hidden piece rests entirely; a near
## piece whose anatomy is act-hidden still carries the wobble, only the lift is skipped.
func _update_garments() -> void:
	if not is_instance_valid(_game):
		_restore_all()
		return
	var anatomy := _anatomy()
	_jiggle.begin_frame()
	for i: int in range(_tracked_nodes.size() - 1, -1, -1):
		var mesh_node := _tracked_nodes[i]
		if not is_instance_valid(mesh_node):
			_tracked.erase(mesh_node)
			_resting.erase(mesh_node)
			_tracked_nodes.remove_at(i)
			continue
		var pony_value: Variant = _tracked.get(mesh_node)
		if not pony_value is Node3D or not is_instance_valid(pony_value):
			_tracked.erase(mesh_node)
			_resting.erase(mesh_node)
			_tracked_nodes.remove_at(i)
			_restore_if_applied(mesh_node)
			continue
		var pony := pony_value as Node3D
		var handle := Body.of(pony)
		if handle.far_mesh_shown() or not mesh_node.is_visible_in_tree():
			if not _resting.has(mesh_node):
				_restore_if_applied(mesh_node)
				_resting[mesh_node] = true
			continue
		_resting.erase(mesh_node)
		var surface: Variant = _surface(anatomy, handle, pony) if anatomy != null else null
		# Warm the shared field at the first tracked garment even while the anatomy is hidden:
		# the build is one-time and the field cache survives every later attach and settings pass.
		if surface != null and not _field_warmed:
			_field_warmed = surface.field(_hull_width, _hull_height, _hull_smoothing) != null
		var visible: bool = surface != null and bool(surface.visible())
		var hull: Variant = null
		var xform := Transform3D.IDENTITY
		var line: COAT_FRAMES = null
		if visible:
			hull = surface.field(_hull_width, _hull_height, _hull_smoothing)
			if hull != null:
				xform = surface.transform()
				line = surface.coat_line()
		_apply_node(mesh_node, pony, hull, xform, line)


## Gives the surfaces the compatibility override plus the lift values and the pony's wobble.
## Restores the node when it cannot take the copied shader.
func _apply_node(node: MeshInstance3D, pony: Node3D, hull: Variant, xform: Transform3D,
		line: COAT_FRAMES) -> void:
	var mesh := node.mesh
	if mesh == null:
		_restore_if_applied(node)
		return
	var count := mesh.get_surface_count()
	var mesh_id := mesh.get_rid().get_id()
	var applied_value: Variant = _applied.get(node)
	if applied_value is Applied \
			and (applied_value.mesh_id != mesh_id or applied_value.count != count):
		_restore_node(node, applied_value)
		applied_value = null
	if not applied_value is Applied:
		var fresh := Applied.new()
		fresh.mesh_id = mesh_id
		fresh.count = count
		fresh.originals.resize(count)
		fresh.compat.resize(count)
		fresh.sources.resize(count)
		fresh.overrides.resize(count)
		for i in count:
			fresh.originals[i] = node.get_surface_override_material(i)
		_applied[node] = fresh
		applied_value = fresh
	var applied := applied_value as Applied
	var texture: Variant = null
	var domain_vec := Vector4.ZERO
	var z_range := Vector2.ZERO
	if hull != null:
		var domain: Rect2 = hull.domain
		texture = hull.texture
		domain_vec = Vector4(domain.position.x, domain.position.y, domain.size.x, domain.size.y)
		z_range = Vector2(float(hull.z_min), float(hull.z_max))
	var hull_id: int = hull.get_instance_id() if hull != null else 0
	var hull_changed := applied.hull_id != hull_id
	var any := false
	for i in count:
		var original := mesh.surface_get_material(i)
		var source_id := 0
		if original != null:
			source_id = original.get_instance_id()
		var compat: ShaderMaterial = null
		var fresh_compat := false
		if i < applied.compat.size() and applied.sources[i] == source_id:
			compat = applied.compat[i] as ShaderMaterial
		else:
			compat = _compat_material(original, pony)
			applied.compat[i] = compat
			applied.sources[i] = source_id
			fresh_compat = true
			hull_changed = true
		if compat == null:
			var saved: Variant = applied.originals[i] if i < applied.originals.size() else null
			var fallback: Material = saved if saved is Material else null
			if i < applied.overrides.size() and applied.overrides[i] == fallback:
				continue
			node.set_surface_override_material(i, fallback)
			if i < applied.overrides.size():
				applied.overrides[i] = fallback
			continue
		if hull != null and hull_changed:
			compat.set_shader_parameter("hull_texture", texture)
			compat.set_shader_parameter("hull_domain", domain_vec)
			compat.set_shader_parameter("hull_z_range", z_range)
		_apply_line(compat, line, applied, fresh_compat)
		if i < applied.overrides.size() and applied.overrides[i] == compat:
			any = true
			continue
		node.set_surface_override_material(i, compat)
		if i < applied.overrides.size():
			applied.overrides[i] = compat
		any = true
	applied.hull_id = hull_id
	if not any:
		_restore_node(node, applied)
		return
	if hull != null:
		var basis := xform.basis
		if not applied.hull_on:
			node.set_instance_shader_parameter("hull_on", 1.0)
			applied.hull_on = true
		if not applied.hull_xform_valid or applied.hull_xform != xform:
			var inverse := Basis.IDENTITY
			if absf(basis.determinant()) > 0.0000001:
				inverse = basis.inverse()
			node.set_instance_shader_parameter("hull_origin", xform.origin)
			node.set_instance_shader_parameter("hull_basis_x", basis.x)
			node.set_instance_shader_parameter("hull_basis_y", basis.y)
			node.set_instance_shader_parameter("hull_basis_z", basis.z)
			node.set_instance_shader_parameter("hull_basis_inv_x", inverse.x)
			node.set_instance_shader_parameter("hull_basis_inv_y", inverse.y)
			node.set_instance_shader_parameter("hull_basis_inv_z", inverse.z)
			applied.hull_xform = xform
			applied.hull_xform_valid = true
		var scale := (basis * Vector3(0.0, 0.0, 1.0)).length()
		if not is_equal_approx(scale, applied.scale) \
				or applied.margin_revision != _margin_revision:
			applied.scale = scale
			applied.margin_revision = _margin_revision
			node.set_instance_shader_parameter("hull_margin",
				_margin_local(xform, _hull_margin_mm))
			node.set_instance_shader_parameter("hull_min_margin",
				_margin_local(xform, _hull_min_margin_mm))
	else:
		if applied.hull_on:
			node.set_instance_shader_parameter("hull_on", 0.0)
			applied.hull_on = false
		applied.hull_xform_valid = false
		applied.scale = -1.0
		applied.margin_revision = -1
	if _jiggle.sample(pony):
		_jiggle.apply(node)
		applied.jiggling = true
	elif applied.jiggling:
		GARMENT_JIGGLE.clear(node)
		applied.jiggling = false


## The coat line frames are per pony, so they live on the per-pony copied material. An inactive
## line clears the flag and the shader takes the rest-only path. A fresh copy always receives the
## full state; a steady frame writes only when the line's revision or activity changed.
func _apply_line(compat: ShaderMaterial, line: COAT_FRAMES, applied: Applied,
		force := false) -> void:
	var active := line != null and line.active
	if not active:
		if not force and applied.line_active_valid and not applied.line_active:
			return
		compat.set_shader_parameter("hull_line_on", false)
		applied.line_active_valid = true
		applied.line_active = false
		applied.line_revision = -1
		return
	if not force and applied.line_active_valid and applied.line_active \
			and applied.line_revision == line.revision:
		return
	compat.set_shader_parameter("hull_line_on", true)
	compat.set_shader_parameter("hull_line_basis_x", line.basis_x)
	compat.set_shader_parameter("hull_line_basis_y", line.basis_y)
	compat.set_shader_parameter("hull_line_basis_z", line.basis_z)
	compat.set_shader_parameter("hull_line_origin", line.origin)
	compat.set_shader_parameter("hull_line_live_y", line.live_y)
	applied.line_active_valid = true
	applied.line_active = true
	applied.line_revision = line.revision


## Millimetres as anatomy-local units. The shader scales the push back, so the slider reads
## world millimetres.
static func _margin_local(xform: Transform3D, millimetres: float) -> float:
	var scale := (xform.basis * Vector3(0.0, 0.0, 1.0)).length()
	return (millimetres / 1000.0) / maxf(scale, 0.0001)


func _restore_if_applied(node: MeshInstance3D) -> void:
	var applied: Variant = _applied.get(node)
	if applied is Applied:
		_restore_node(node, applied)


func _restore_node(node: Node, applied: Applied) -> void:
	_applied.erase(node)
	_resting.erase(node)
	if not is_instance_valid(node) or not node is MeshInstance3D:
		return
	var mesh_node := node as MeshInstance3D
	# Clear the uniforms before the pack material returns; it lacks these names.
	mesh_node.set_instance_shader_parameter("hull_on", 0.0)
	if applied.jiggling:
		GARMENT_JIGGLE.clear(mesh_node)
		applied.jiggling = false
	var mesh := mesh_node.mesh
	if mesh == null:
		return
	var count := mini(applied.count, mesh.get_surface_count())
	for i in count:
		var saved: Variant = applied.originals[i] if i < applied.originals.size() else null
		mesh_node.set_surface_override_material(i, saved if saved is Material else null)


func _drop_missing(seen: Dictionary) -> void:
	var missing: Array = []
	for node: Variant in _tracked:
		if not is_instance_valid(node) or not seen.has(node):
			missing.append(node)
	for node: Variant in missing:
		_tracked.erase(node)
		_resting.erase(node)
		_tracked_nodes.erase(node)
		var applied: Variant = _applied.get(node)
		if applied is Applied:
			_restore_node(node, applied)
		else:
			_applied.erase(node)


## Restore every override and forget the sampled wobble; the pack-off, feature-off and world-close
## path.
func _restore_all() -> void:
	_jiggle.reset()
	_field_warmed = false
	_tracked.clear()
	_tracked_nodes.clear()
	_resting.clear()
	_surfaces.clear()
	var nodes: Array = _applied.keys()
	for node: Variant in nodes:
		var applied: Variant = _applied.get(node)
		if is_instance_valid(node) and node is Node and applied is Applied:
			_restore_node(node, applied)
	_applied.clear()


# --------------------------------------------------------------------------- compatibility material

func _compat_material(original: Material, pony: Node3D) -> ShaderMaterial:
	if not original is ShaderMaterial:
		return null
	var source := original as ShaderMaterial
	var shader := source.shader
	if shader == null:
		return null
	var variant := _variant_of(shader)
	if variant.is_empty():
		return null
	var key := "%d|%s|%d" % [source.get_instance_id(), variant, pony.get_instance_id()]
	var cached: Variant = _materials.get(key)
	if cached is ShaderMaterial:
		return cached as ShaderMaterial
	var compat := ShaderMaterial.new()
	compat.shader = SHEER_SHADER if variant == "sheer" else CUT_SHADER
	compat.render_priority = source.render_priority
	var rows: Array = shader.get_shader_uniform_list()
	for row: Dictionary in rows:
		var name := str(row.get("name", ""))
		if name.is_empty() or name.begins_with("hull_"):
			continue
		var value: Variant = source.get_shader_parameter(name)
		if value != null:
			compat.set_shader_parameter(name, value)
	_materials[key] = compat
	return compat


## Which copied shader the original material needs. The pack's shader paths are the contract; the
## `edge_alpha` fallback keeps a renamed copy working.
static func _variant_of(shader: Shader) -> String:
	var path := shader.resource_path
	if path.ends_with("hosiery_sheer.gdshader") or path.ends_with("pantyhose_sheer.gdshader"):
		return "sheer"
	if path.ends_with("hosiery_cut.gdshader") or path.ends_with("pantyhose_cut.gdshader"):
		return "cut"
	var rows: Array = shader.get_shader_uniform_list()
	for row: Dictionary in rows:
		if str(row.get("name", "")) == "edge_alpha":
			return "sheer"
	return ""


# --------------------------------------------------------------------------- act undress

## The act start: one `take_off` per worn kind, so dialogue records the undress; the body takes the
## kinds off through the wardrobe when that path cannot run.
func act_started(body: Body) -> void:
	if not _mod_active_now():
		return
	if not is_instance_valid(_game) or body == null or not body.live():
		return
	var kinds := _worn_hosiery(body.worn())
	if kinds.is_empty():
		return
	if _take_off_action(body, kinds):
		return
	body.undress(kinds)


## The worn kinds among `worn()`'s kinds that are this pack's lower garments.
static func _worn_hosiery(worn: Array[String]) -> Array[String]:
	var kinds: Array[String] = []
	for kind: String in worn:
		for prefix: String in KIND_PREFIXES:
			if kind.begins_with(prefix):
				kinds.append(kind)
				break
	return kinds


## The `take_off` action her own reply would use, so its outcome reaches her prompt. False when
## it cannot run or the pieces survive, and the caller then takes the direct path.
func _take_off_action(body: Body, kinds: Array[String]) -> bool:
	if not is_inside_tree():
		return false
	var director := WORLD.director()
	var game_id := PONY_ID.game_id(body.id())
	if not director.present() or not director.has_action_executor(game_id):
		return false
	var actions: Array = []
	for kind: String in kinds:
		actions.append({"id": "undress_" + kind, "type": "take_off", "kind": kind})
	var error := director.commit_action(game_id, actions, director.action_turn())
	if not error.is_empty():
		return false
	return _worn_hosiery(body.worn()).is_empty()


# --------------------------------------------------------------------------- debug heatmap

func _scan_overlay(mares: Array, anatomy: Anatomy) -> void:
	if DisplayServer.get_name() == "headless":
		_hide_overlay()
		return
	if anatomy == null:
		_hide_overlay()
		return
	for pony: Variant in mares:
		if not is_instance_valid(pony) or not (pony is Node3D):
			continue
		# The anatomy may be hidden (far mesh or act mode); the field still exists, and the
		# heatmap is the debug way to inspect it. Only a detached anatomy has no mesh or field.
		var at := pony as Node3D
		var surface: Variant = _surface(anatomy, Body.of(at), at)
		var parent_value: Variant = surface.mesh() if surface != null else null
		if not parent_value is Node3D:
			continue
		var value: Variant = surface.field(_hull_width, _hull_height, _hull_smoothing)
		if value == null:
			continue
		_show_overlay(value, parent_value as Node3D)
		return
	_hide_overlay()


func _show_overlay(hull: Variant, parent: Node3D) -> void:
	var overlay := _ensure_overlay()
	if overlay == null:
		return
	_overlay_parent = parent
	if overlay.get_parent() != self:
		if overlay.get_parent() != null:
			overlay.get_parent().remove_child(overlay)
		add_child(overlay)
	# The field lives in anatomy-mesh space; copy the transform rather than parenting, so a
	# hidden mesh leaves the heatmap visible.
	overlay.top_level = true
	overlay.global_transform = parent.global_transform
	if _overlay_texture != hull.texture:
		overlay.mesh = _hull_mesh(hull)
		_overlay_texture = hull.texture
	overlay.visible = overlay.mesh != null


func _ensure_overlay() -> MeshInstance3D:
	if is_instance_valid(_overlay):
		return _overlay
	_overlay = MeshInstance3D.new()
	_overlay.name = "UnfplapPantyhoseHull"
	_overlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(1.0, 1.0, 1.0, OVERLAY_ALPHA)
	material.render_priority = 10
	_overlay.material_override = material
	return _overlay


func _update_overlay_transform() -> void:
	if not is_instance_valid(_overlay) or not _overlay.visible:
		return
	if not is_instance_valid(_overlay_parent):
		_hide_overlay()
		return
	_overlay.global_transform = _overlay_parent.global_transform


func _hide_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.visible = false
	_overlay_texture = null
	_overlay_parent = null


func _free_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
	_overlay_texture = null
	_overlay_parent = null


## A continuous corner-grid surface coloured from blue (low) to red (high). The mesh is in the
## anatomy's local space; the overlay copies the anatomy mesh's global transform every frame.
func _hull_mesh(hull: Variant) -> ArrayMesh:
	var field: PackedFloat32Array = hull.field
	var domain: Rect2 = hull.domain
	var res_x: int = hull.resolution_x
	var res_y: int = hull.resolution_y
	if res_x <= 0 or res_y <= 0 or field.size() != res_x * res_y \
			or domain.size.x <= 0.0 or domain.size.y <= 0.0:
		return null
	var z_min: float = hull.z_min
	var z_max: float = hull.z_max
	var span := z_max - z_min
	var cell := Vector2(domain.size.x / float(res_x), domain.size.y / float(res_y))
	var stride := res_x + 1
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	# A shared corner grid: each corner takes the maximum of the up-to-four cells touching it, so
	# adjacent quads meet exactly instead of floating at different heights.
	var corners := PackedFloat32Array()
	corners.resize(stride * (res_y + 1))
	corners.fill(-1.0)
	for j in res_y + 1:
		for i in stride:
			var value := -1.0
			for dj in range(-1, 1):
				for di in range(-1, 1):
					var ci := i + di
					var cj := j + dj
					if ci < 0 or cj < 0 or ci >= res_x or cj >= res_y:
						continue
					var cell_value := field[cj * res_x + ci]
					if cell_value >= 0.0:
						value = maxf(value, cell_value)
			corners[j * stride + i] = value
	for j in res_y + 1:
		for i in stride:
			var value := maxf(corners[j * stride + i], 0.0)
			var x := domain.position.x + float(i) * cell.x
			var y := domain.position.y + float(j) * cell.y
			var z := z_min + value * span + OVERLAY_Z_LIFT
			vertices.append(Vector3(x, y, z))
			colors.append(Color(value, 0.25, 1.0 - value, OVERLAY_ALPHA))
	for j in res_y:
		for i in res_x:
			var a := j * stride + i
			var b := a + 1
			var c := a + stride + 1
			var d := a + stride
			if corners[a] < 0.0 or corners[b] < 0.0 \
					or corners[c] < 0.0 or corners[d] < 0.0:
				continue
			indices.append(a)
			indices.append(b)
			indices.append(c)
			indices.append(a)
			indices.append(c)
			indices.append(d)
	if indices.is_empty():
		return null
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# --------------------------------------------------------------------------- host

func _anatomy() -> Anatomy:
	return _anatomy_service


## One pony's surface view from her own mare node, cached for a presented body token. A body swap
## changes the token and resolves the replacement node; null when the mare node is absent.
func _surface(anatomy: Anatomy, handle: Body, pony: Node3D) -> Variant:
	if anatomy == null or handle == null or not is_instance_valid(pony):
		return null
	var token := handle.presented_id()
	var row: Variant = _surfaces.get(pony)
	if row is Dictionary and int(row.get("token", 0)) == token:
		return row.get("surface")
	var mare := anatomy.mare(handle)
	var surface: Variant = mare.surface() if mare != null else null
	# A null surface means the roster has not attached her node yet; re-ask next frame instead
	# of caching the gap. A non-null handle is reused until the presented body changes.
	if surface == null:
		_surfaces.erase(pony)
		return null
	_surfaces[pony] = {"token": token, "surface": surface}
	return surface


## True when the active pack is the verified generation or newer.
func compatible() -> bool:
	return _mod_active_now()


func _mod_active() -> bool:
	if not WORLD.mods().active(MOD_ID):
		_version_checked = false
		_version_ok = false
		return false
	if not _version_checked:
		_version_checked = true
		_version_ok = WORLD.mods().at_least(MOD_ID, VERIFIED_VERSION)
	return _version_ok


func _mod_active_now() -> bool:
	return not mod_active.is_null() and bool(mod_active.call())


func _queue_rebuild() -> void:
	if is_instance_valid(_game):
		_rebuild_at = REBUILD_DELAY_S


