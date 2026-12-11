extends "res://mods/unfplap/shared/service.gd"
## Pantyhose & Panties world adapter: keeps worn panties and pantyhose clear of the optional
## anatomy, lets the cloth follow the coat line and the rump wobble, and starts each act undressed.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const ANATOMY := preload("res://mods/unfplap/anatomy/core.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("integrations/pantyhose")
const CUT_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_cut.gdshader")
const SHEER_SHADER := preload("res://mods/unfplap/integrations/shaders/pantyhose_sheer.gdshader")
## The per-node cloth jiggle.
const GARMENT_JIGGLE := preload("res://mods/unfplap/integrations/garment_jiggle.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const MOD_ID := "pantyhose"
## The garment nodes are children of the body's parent, next to `MareBody`.
const PREFIXES := ["Wear_panties-", "Wear_pantyhose-"]
## The same two families as item kinds, so `wanted()` names the pieces to take off.
const KIND_PREFIXES := ["panties-", "pantyhose-"]
## Every walked pony counts against this, so a steady pass never lands the whole roster in one
## frame. The hull transform and instance uniforms update every frame; the pass only catches a
## new or removed garment.
const DISCOVER_PONIES_PER_FRAME := 1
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
	## True while the six cloth-jiggle uniforms are this adapter's, so every restore clears them.
	var jiggling := false


## Test seam for the pack-active check. Production sets it in `setup()`.
var mod_active := Callable()
## The anatomy facade the cloth follows; the composition root wires it before the first world.
var _anatomy_service: ANATOMY = null

var _game: Node
var _undress: bool
var _bulge: bool
## The per-node cloth follower every worn node reads; it caches one pony's coat sample per pass.
var _jiggle := GARMENT_JIGGLE.new()
var _jiggle_enabled: bool
var _hull_width: int
var _hull_height: int
var _hull_smoothing: int
var _hull_margin_mm: float
var _hull_min_margin_mm: float
var _show_hull: bool
var _rebuild_at := -1.0
var _mismatch_logged := false

## The active discovery pass. Its roster snapshot is the index the cursor walks; the nodes it
## found are tracked as it goes, and a node the pass did not see is restored when it finishes.
var _scan_ponies: Array[Node3D] = []
var _scan_cursor := 0
var _scan_seen: Dictionary = {}
var _scanning := false

## garment node -> the pony it belongs to
var _tracked: Dictionary = {}
## garment node -> Applied
var _applied: Dictionary = {}
## original material instance id + variant + pony -> compatibility material
var _materials: Dictionary = {}
## The debug heatmap. It is top-level and copies the anatomy transform, so a hidden anatomy
## still shows it.
var _overlay: MeshInstance3D
var _overlay_texture: Variant = null
var _overlay_parent: Node3D = null
var _overlay_reason := ""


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
func wire(anatomy: ANATOMY) -> void:
	_anatomy_service = anatomy


## Called by the entry when the world is ready.
func on_world(host: Node) -> void:
	_game = host
	_cancel_pass()
	_rebuild_at = -1.0
	_mismatch_logged = false
	_overlay_reason = ""
	set_process(true)
	apply_live_settings()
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
	_undress = C.pantyhose_undress
	_bulge = C.pantyhose_bulge
	_jiggle_enabled = C.pantyhose_jiggle
	_hull_margin_mm = C.pantyhose_hull_margin_mm
	_hull_min_margin_mm = C.pantyhose_hull_min_margin_mm
	_show_hull = C.pantyhose_hull_show
	var width := int(C.pantyhose_hull_width)
	var height := int(C.pantyhose_hull_height)
	var smoothing := int(C.pantyhose_hull_smoothing)
	if width != _hull_width or height != _hull_height or smoothing != _hull_smoothing:
		_hull_width = width
		_hull_height = height
		_hull_smoothing = smoothing
		_queue_rebuild()
	if (not _bulge and not _jiggle_enabled) or not _mod_active_now():
		_restore_all()
	if not _show_hull:
		_hide_overlay()
	_overlay_reason = ""
	if is_instance_valid(_game):
		_update_garments()


## The hull transform and every per-instance uniform update every frame. The worn nodes are
## re-discovered by a spread pass, not by a user setting.
func _process(delta: float) -> void:
	PERF.begin("pantyhose_process")
	if is_instance_valid(_game):
		if _rebuild_at >= 0.0:
			_rebuild_at -= delta
			if _rebuild_at < 0.0:
				rebuild_hull()
		_update_overlay_transform()
		_update_garments()
		var anatomy := _anatomy()
		if _scanning:
			_discover_slice()
		elif _mod_active_now() and (anatomy != null or _jiggle_enabled):
			_start_pass()
			_discover_slice()
		var mares: Variant = _game.get("mares")
		if _show_hull and anatomy != null and mares is Array:
			_scan_overlay(mares, anatomy)
		else:
			_hide_overlay()
	PERF.end("pantyhose_process")


## One full pass, for the Rebuild action and the tests: re-discover the worn nodes and update
## the hull.
func scan() -> void:
	if not is_instance_valid(_game) or not _mod_active_now():
		_restore_all()
		_hide_overlay()
		return
	var anatomy := _anatomy()
	if anatomy != null or _jiggle_enabled:
		_start_pass()
		while _scanning:
			_discover_slice()
	_update_garments()
	var mares: Variant = _game.get("mares")
	if _show_hull and anatomy != null and mares is Array:
		_scan_overlay(mares, anatomy)
	else:
		_hide_overlay()


## Rebuild the shared depth field after a precision edit or the debug Rebuild button. The
## build is one-time; `scan()` applies the new texture on the same call.
func rebuild_hull() -> String:
	if not is_instance_valid(_game) or not _mod_active_now():
		return "Pantyhose integration is inactive."
	var anatomy := _anatomy()
	if anatomy == null:
		return "No anatomy service."
	PERF.begin("garment_hull")
	anatomy.rebuild_garment()
	scan()
	PERF.end("garment_hull")
	L.debug("garment hull rebuilt")
	return "Garment hull rebuilt."


## True while the debug heatmap is shown. Headless runs never create it.
func overlay_active() -> bool:
	return is_instance_valid(_overlay) and _overlay.visible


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
			_tracked[mesh_node] = pony


## The every-frame pass: the hull transform and every instance uniform follow the anatomy, and a
## worn piece carries its pony's live flank wobble while the cloth-jiggle flag is on.
func _update_garments() -> void:
	if not is_instance_valid(_game) or not _mod_active_now():
		_restore_all()
		return
	if not _bulge and not _jiggle_enabled:
		_restore_all()
		return
	var anatomy := _anatomy()
	_jiggle.begin_frame()
	var nodes: Array = _tracked.keys()
	for node: Variant in nodes:
		if not is_instance_valid(node) or not node is MeshInstance3D:
			_tracked.erase(node)
			continue
		var mesh_node := node as MeshInstance3D
		var pony: Variant = _tracked.get(mesh_node)
		if not is_instance_valid(pony) or not (pony is Node3D):
			_tracked.erase(mesh_node)
			_restore_if_applied(mesh_node)
			continue
		var garment: Variant = anatomy.garment(pony) if anatomy != null else null
		var visible: bool = _bulge and garment != null and bool(garment.visible())
		var hull: Variant = null
		var xform := Transform3D.IDENTITY
		var line: COAT_FRAMES = null
		if visible:
			hull = garment.hull()
			if hull != null:
				xform = garment.transform()
				line = garment.coat_line()
		_apply_node(mesh_node, pony as Node3D, hull, xform, line)


## Gives the surfaces the compatibility override plus the lift values and, with the flag on, the
## pony's wobble. Restores the node when neither is needed.
func _apply_node(node: MeshInstance3D, pony: Node3D, hull: Variant, xform: Transform3D,
		line: COAT_FRAMES) -> void:
	if hull == null and not _jiggle_enabled:
		_restore_if_applied(node)
		return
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
	var any := false
	for i in count:
		var original := mesh.surface_get_material(i)
		var compat := _compat_material(original, pony)
		if compat == null:
			var saved: Variant = applied.originals[i] if i < applied.originals.size() else null
			var fallback: Material = saved if saved is Material else null
			if node.get_surface_override_material(i) != fallback:
				node.set_surface_override_material(i, fallback)
			continue
		if hull != null:
			compat.set_shader_parameter("hull_texture", texture)
			compat.set_shader_parameter("hull_domain", domain_vec)
			compat.set_shader_parameter("hull_z_range", z_range)
			_apply_line(compat, line)
		if node.get_surface_override_material(i) != compat:
			node.set_surface_override_material(i, compat)
		any = true
	if not any:
		_restore_node(node, applied)
		return
	if hull != null:
		var basis := xform.basis
		var inverse := Basis.IDENTITY
		if absf(basis.determinant()) > 0.0000001:
			inverse = basis.inverse()
		node.set_instance_shader_parameter("hull_on", 1.0)
		node.set_instance_shader_parameter("hull_origin", xform.origin)
		node.set_instance_shader_parameter("hull_basis_x", basis.x)
		node.set_instance_shader_parameter("hull_basis_y", basis.y)
		node.set_instance_shader_parameter("hull_basis_z", basis.z)
		node.set_instance_shader_parameter("hull_basis_inv_x", inverse.x)
		node.set_instance_shader_parameter("hull_basis_inv_y", inverse.y)
		node.set_instance_shader_parameter("hull_basis_inv_z", inverse.z)
		node.set_instance_shader_parameter("hull_margin", _margin_local(xform, _hull_margin_mm))
		node.set_instance_shader_parameter("hull_min_margin",
			_margin_local(xform, _hull_min_margin_mm))
	else:
		node.set_instance_shader_parameter("hull_on", 0.0)
	if _jiggle_enabled and _jiggle.sample(pony):
		_jiggle.apply(node)
		applied.jiggling = true
	elif applied.jiggling:
		GARMENT_JIGGLE.clear(node)
		applied.jiggling = false


## The coat line frames are per pony, so they live on the per-pony copied material. An inactive
## line clears the flag and the shader takes the rest-only path.
func _apply_line(compat: ShaderMaterial, line: COAT_FRAMES) -> void:
	if line == null or not line.active:
		compat.set_shader_parameter("hull_line_on", false)
		return
	compat.set_shader_parameter("hull_line_on", true)
	compat.set_shader_parameter("hull_line_basis_x", line.basis_x)
	compat.set_shader_parameter("hull_line_basis_y", line.basis_y)
	compat.set_shader_parameter("hull_line_basis_z", line.basis_z)
	compat.set_shader_parameter("hull_line_origin", line.origin)
	compat.set_shader_parameter("hull_line_live_y", line.live_y)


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
		var applied: Variant = _applied.get(node)
		if applied is Applied:
			_restore_node(node, applied)
		else:
			_applied.erase(node)


## Restore every override and forget the sampled wobble; the pack-off, feature-off and world-close
## path.
func _restore_all() -> void:
	_jiggle.reset()
	_tracked.clear()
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
		if not _mismatch_logged:
			_mismatch_logged = true
			L.debug("garment material is not the verified pantyhose shader; cloth left alone")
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


## Which copied shader the original material needs. The 0.1.1 paths are the contract; the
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
	if not _undress or not _mod_active_now():
		return
	if not is_instance_valid(_game) or body == null or not body.live():
		return
	var kinds := _worn_hosiery(body.worn())
	if kinds.is_empty():
		return
	if _take_off_action(body, kinds):
		L.debug("undress %s (%s) through take_off", [body.id(), ", ".join(kinds)])
		return
	if body.undress(kinds):
		L.debug("undress %s (%s)", [body.id(), ", ".join(kinds)])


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
	var tree := get_tree()
	if tree == null:
		return false
	var director: Node = tree.get_first_node_in_group("conversation_director")
	if director == null:
		return false
	var coordinator: Variant = director.get("actions")
	if not coordinator is Node or not is_instance_valid(coordinator) \
			or not (coordinator as Node).has_method("commit"):
		return false
	var executors: Variant = coordinator.get("executors")
	if not executors is Dictionary or not (executors as Dictionary).has(body.id()):
		return false
	var turn_value: Variant = director.get("_turn_id")
	var turn: int = int(turn_value) if turn_value is int else 0
	var actions: Array = []
	for kind: String in kinds:
		actions.append({"id": "undress_" + kind, "type": "take_off", "kind": kind})
	var error := str(coordinator.call("commit", body.id(), actions, {}, turn))
	if not error.is_empty():
		L.debug("take_off refused: %s", [error])
		return false
	return _worn_hosiery(body.worn()).is_empty()


# --------------------------------------------------------------------------- debug heatmap

func _scan_overlay(mares: Array, anatomy: ANATOMY) -> void:
	if DisplayServer.get_name() == "headless":
		_hide_overlay()
		return
	if anatomy == null:
		_hide_overlay()
		_note_overlay_reason("no anatomy reads")
		return
	for pony: Variant in mares:
		if not is_instance_valid(pony) or not (pony is Node3D):
			continue
		# The anatomy may be hidden (far mesh or act mode); the field still exists, and the
		# heatmap is the debug way to inspect it. Only a detached controller has no parent/hull.
		var garment := anatomy.garment(pony as Node3D)
		var parent_value: Variant = garment.parent()
		if not parent_value is Node3D:
			continue
		var value: Variant = garment.hull()
		if value == null:
			continue
		_show_overlay(pony as Node3D, value, parent_value as Node3D)
		return
	_hide_overlay()
	_note_overlay_reason("no anatomy controller or hull")


func _show_overlay(pony: Node3D, hull: Variant, parent: Node3D) -> void:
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
	if overlay.visible:
		_note_overlay_reason("shown pony=%s res=%dx%d" % [pony.name, hull.resolution_x,
			hull.resolution_y])
	else:
		_note_overlay_reason("empty hull mesh")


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
	if _overlay_reason.begins_with("shown"):
		L.debug("hull overlay hidden")
	_overlay_reason = ""


func _free_overlay() -> void:
	if is_instance_valid(_overlay):
		_overlay.queue_free()
	_overlay = null
	_overlay_texture = null
	_overlay_parent = null
	_overlay_reason = ""


## Log the overlay state once per change. Debug logs only; the state changes rarely.
func _note_overlay_reason(reason: String) -> void:
	if _overlay_reason == reason:
		return
	_overlay_reason = reason
	L.debug("hull overlay: %s", [reason])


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

func _anatomy() -> ANATOMY:
	return _anatomy_service


func _mod_active() -> bool:
	return WORLD.mods().active(MOD_ID)


func _mod_active_now() -> bool:
	return not mod_active.is_null() and bool(mod_active.call())


func _queue_rebuild() -> void:
	if is_instance_valid(_game):
		_rebuild_at = REBUILD_DELAY_S


