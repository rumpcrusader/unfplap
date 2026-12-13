extends Node
## integration: the runtime anatomy attachment. One per adult mare, including mares added by
## other mods, persistent across acts. The mesh and textures ship with the mod.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const Body := preload("res://mods/unfplap/body/body.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/geometry.gd")
const SHAPES := preload("res://mods/unfplap/anatomy/shapes.gd")
const ACT := preload("res://mods/unfplap/anatomy/act.gd")
const COAT := preload("res://mods/unfplap/anatomy/coat.gd")
const COAT_LINE := preload("res://mods/unfplap/anatomy/coat_line.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const COAT_LINE_DEBUG := preload("res://mods/unfplap/anatomy/coat_line_debug.gd")
const PLACEMENT := preload("res://mods/unfplap/anatomy/placement.gd")
const APPEARANCE := preload("res://mods/unfplap/anatomy/appearance.gd")
const HEAT := preload("res://mods/unfplap/anatomy/heat.gd")
const ATTACH := preload("res://mods/unfplap/anatomy/attach.gd")
const SURFACE_FIELD := preload("res://mods/unfplap/anatomy/surface_field.gd")
const FLUID := preload("res://mods/unfplap/anatomy/fluid.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const ASSET_DIR := "res://mods/unfplap/assets/anatomy/mare/"
const MARE_BITS_PATH := ASSET_DIR + "mare_bits_v2.scn"

var pony: Node3D
## The presented body's shared handle. The form it carries is what the controller measures from.
var _handle: Body = null
## The rig and fit the placement and the parts were built for. The shared handle revises its form
## in place, so the handle object cannot answer what changed since that build.
var _built_rig_id := ""
var _built_fit_id := ""
## True from `begin_act()` until the internal shell's `end()`; `act` mode hides outside it.
var act_presented := false
## The pose presentation the placement trim and the grip padding follow. The act stage hands only
## the family word and the bed frame; this controller keeps no phase, target or contact.
var _pose_family := ""
var _pose_bed_frame: Variant = null
## The fold-coloring state the live material was built with; the act's family edge rebuilds it.
var _fold_missionary := false

## The persistent mesh/anchor/fluid/visibility attachment.
var attach: ATTACH
## The rig coat's runtime deform and still-zone debug.
var coat: COAT
## The anatomy shell's follow of the body coat's line.
var coat_line: COAT_LINE
## The coat line's debug overlay, parented to the anatomy mesh.
var _line_debug: COAT_LINE_DEBUG
var _line_debug_clock := 0.0
## Saved placement and the missionary trims.
var placement: PLACEMENT
## Persistent shape state: closing/winking, the grip solve, Anon's shaft mask and the V2 anal
## keys. The controller forwards its public shape API.
var shapes: SHAPES
## The current internal act shell; created here and freed with this controller.
var _act: ACT
## Material, skin tones, teats and the skin strip.
var appearance: APPEARANCE
## The creation order that feeds the poll phase.
static var _poll_phase_seq := 0
## integration: visibility is polled, not rewritten every frame, and act-only can hide it. The
## clock starts at a phase spread across the interval; the roster attaches together, so a shared
## phase would poll every controller in the same frame.
var _visibility_clock := 0.0
## The frame-path toggles, read on setup/refresh/apply_live. A live edit applies there.
var _coat_line_on := false
var _draw_coat_line := false
var _anatomy_mode := ""
## Idle heat schedule; the controller supplies state, visibility and the cycle phase.
var heat: HEAT
## The cached `MareBody` for the per-frame surface transform.
var _surface_body: Node3D
## The cached local entrance point: the deformed resting hole, reused until the body is rebuilt.
var _entrance_local := Vector3.ZERO
var _entrance_ready := false
## The cached rest-surface field and the resolution key it was built for.
var _surface_field: SURFACE_FIELD.Field
var _surface_key := ""


func setup(pony_node: Node3D, handle_node: Body) -> void:
	pony = pony_node
	_handle = handle_node
	attach = ATTACH.new()
	attach.setup(self, pony)
	shapes = SHAPES.new()
	shapes.setup(self)
	coat = COAT.new()
	coat.setup(pony, shapes, handle())
	placement = PLACEMENT.new()
	placement.setup(pony)
	coat_line = COAT_LINE.new()
	coat_line.setup(pony, placement)
	heat = HEAT.new()
	heat.setup(shapes)
	appearance = APPEARANCE.new()
	appearance.setup(pony, shapes)
	appearance.set_handle(handle())
	_read_toggles()
	_visibility_clock = ATTACH.VISIBILITY_POLL_S * _next_poll_phase()
	invalidate_entrance()


## The presented body's shared handle; the form it carries is what the controller measures from.
func handle() -> Body:
	return _handle


## A revised form on the same body: adopt the handle, update the placement rig/fit and rebuild the
## parts fitted to the old body. The anatomy mesh is reused; the internal act shell is not touched.
func refresh_handle(value: Body) -> void:
	_handle = value
	# The drawn body can change under a revised form, so the surface's cached model is stale.
	_surface_body = null
	if appearance != null:
		appearance.set_handle(value)
	if coat != null:
		coat.set_handle(value)
	invalidate_entrance()
	if not is_attached():
		return
	var current := handle()
	if current == null:
		return
	attach.mark_owned()
	if _built_rig_id == current.rig_id() and _built_fit_id == current.fit_id():
		apply_live()
		return
	var mesh: MeshInstance3D = attach.mesh
	if not is_instance_valid(mesh):
		return
	placement.set_mesh(mesh, attach.bone_inverse, current.rig_id())
	placement.load(current.fit_id())
	placement.apply(_missionary_pose(), _pose_depth(), _bed_frame_value())
	if appearance != null:
		appearance.set_handle(current)
		appearance.clear()
		appearance.set_mesh(mesh, attach.skeleton)
		appearance.attach_parts()
	_built_rig_id = current.rig_id()
	_built_fit_id = current.fit_id()
	attach.mark_owned()
	_apply_material()
	_apply_place()
	_apply_body_coat()


## Create the internal shell, owned here until `end_act()`.
func begin_act() -> void:
	end_act()
	_act = ACT.new()
	_act.name = "UnfplapAnatomyAct"
	add_child(_act)
	_act.setup(self)
	act_presented = true
	_sync_fold_coloring()


func end_act() -> void:
	act_presented = false
	if is_instance_valid(_act):
		_act.end()
		_act.teardown()
		_act.queue_free()
	_act = null
	_pose_family = ""
	_pose_bed_frame = null
	_sync_fold_coloring()


## The act stage's pose presentation for the placement trim and the grip padding. A family change
## rebuilds the material once; a bed frame arriving later only moves the live trim.
func set_pose_frame(family: String, bed_frame: Variant = null) -> void:
	var changed := _pose_family != family
	_pose_family = family
	if bed_frame is Transform3D:
		_pose_bed_frame = bed_frame
	if changed:
		_sync_fold_coloring()
		_apply_place()


## One act thrust step into the selected opening. The internal shell owns the shape response.
func thrust(opening: int, depth: float, penetration_m: float, shaft_radius: float) -> void:
	if is_instance_valid(_act):
		_act.advance(get_physics_process_delta_time(), opening, depth, penetration_m, shaft_radius)


## Publish the player's shaft mask; the act stage owns the mask's source values.
func set_penetration_params(pivot: Vector3, axis: Vector3, length: float,
		radii: PackedFloat32Array) -> void:
	if shapes != null:
		shapes.set_shaft(pivot, axis, length, radii)


func clear_penetration_params() -> void:
	if shapes != null:
		shapes.clear_shaft()


## The deformed opening point the stage aims and sprays at; INF without a live shell.
func opening_point() -> Vector3:
	if not is_instance_valid(_act):
		return Vector3.INF
	return _act.opening_point()


## The opening's outward normal; ZERO without a live shell.
func opening_axis() -> Vector3:
	if not is_instance_valid(_act):
		return Vector3.ZERO
	return _act.opening_axis()


## Arm a wink train on the internal shell, or the idle heat burst when no act is presented.
func wink(beats: int) -> void:
	if is_instance_valid(_act) and act_presented:
		_act.wink(beats)
		return
	wink_burst(beats)


## The act's one fluid event.
func fluid_burst(point: Vector3, direction: Vector3) -> void:
	if is_instance_valid(_act):
		_act.fluid_burst(point, direction)


## Idle resting openness; a no-op while an act is presented.
func rest(open: float) -> void:
	if act_presented or heat == null:
		return
	heat.set_rest(open)

func refresh() -> void:
	_read_toggles()
	if not _enabled():
		detach()
		return
	_attach()


func _enabled() -> bool:
	return C.anatomy_mode != "never"


## The frame-path toggles. `apply_live()` and the 0.2 s poll read these fields; `_process` never
## reads Settings.
func _read_toggles() -> void:
	_coat_line_on = C.coat_line
	_draw_coat_line = C.draw_coat_line
	_anatomy_mode = C.anatomy_mode


func _attach() -> void:
	_read_toggles()
	if is_attached():
		apply_live()
		return
	if not is_instance_valid(pony):
		return
	if not attach.attach(MARE_BITS_PATH):
		return
	var mesh: MeshInstance3D = attach.mesh
	var refined := GEOMETRY.refined_winking_mesh(mesh.mesh as ArrayMesh)
	if refined != null:
		mesh.mesh = refined
		surface_field_clear()
	var current := handle()
	placement.set_mesh(mesh, attach.bone_inverse, current.rig_id())
	placement.load(current.fit_id())
	placement.apply(_missionary_pose(), _pose_depth(), _bed_frame_value())
	shapes.set_mesh(mesh)
	coat.set_mesh(mesh, attach.skeleton)
	coat_line.setup(pony, placement)
	coat_line.set_mesh(mesh, attach.skeleton)
	_ensure_line_debug()
	appearance.set_handle(current)
	appearance.set_mesh(mesh, attach.skeleton)
	appearance.attach_parts()
	_built_rig_id = current.rig_id()
	_built_fit_id = current.fit_id()
	attach.mark_owned()
	_apply_material()
	coat_line.rebuild()
	set_process(true)
	attach.apply_visibility(_act_visible())
	_apply_body_coat()
	invalidate_entrance()


## The golden-ratio step spreads the attached roster's polls across the interval instead of having
## every controller cross on the same frame.
static func _next_poll_phase() -> float:
	_poll_phase_seq += 1
	return fposmod(float(_poll_phase_seq) * 0.618033988749895, 1.0)


func _process(delta: float) -> void:
	if coat == null or placement == null or coat_line == null or attach == null:
		return
	PERF.begin("anatomy_process")
	coat.tick()
	coat.tick_debug()
	placement.tick(_missionary_pose(), _pose_depth(), _bed_frame_value())
	coat_line.set_enabled(_coat_line_on)
	coat_line.tick(attach.visible())
	_tick_line_debug(delta)
	_visibility_clock -= delta
	if _visibility_clock > 0.0:
		PERF.end("anatomy_process")
		return
	# The modulo keeps each controller's phase across an oversized frame: the load frame every
	# controller shares would otherwise drive them all past zero and reset them to the same phase.
	_visibility_clock = fposmod(_visibility_clock, ATTACH.VISIBILITY_POLL_S)
	if _visibility_clock <= 0.0:
		_visibility_clock = ATTACH.VISIBILITY_POLL_S
	_apply_place()
	shapes.refresh_anal()
	attach.apply_visibility(_act_visible())
	# After visibility, so the vulva coat cut opens and closes with the mesh in the same poll.
	_apply_body_coat()
	PERF.end("anatomy_process")


## integration: the visibility pill. `always` shows while the roster presents her; `act` keeps the
## mesh from the first act stage until the one exit releases the handle, so the restore fade still
## shows it.
func _act_visible() -> bool:
	if _anatomy_mode == "always":
		return true
	return _anatomy_mode == "act" and act_presented


## The act-only placement trim. The lying missionary pose tilts her pelvis, so the rigged vulva can
## sit a little high/low or face the wrong way; these values move only the anatomy mesh.
func _missionary_pose() -> bool:
	return act_presented and _pose_family == "bed"


func _pose_depth() -> float:
	return _act.depth() if is_instance_valid(_act) else 0.0


func _bed_frame_value() -> Variant:
	return _pose_bed_frame


func _apply_place() -> void:
	if placement != null:
		placement.apply(_missionary_pose(), _pose_depth(), _bed_frame_value())


func _apply_material() -> void:
	_fold_missionary = _missionary_pose()
	if appearance != null:
		appearance.apply_material(_fold_missionary)
	if coat_line != null and appearance != null:
		coat_line.set_material(appearance.material())


## The fold hack is per material build, so only the act's family edge rebuilds it, never a tick.
func _sync_fold_coloring() -> void:
	if _missionary_pose() == _fold_missionary or not is_attached():
		return
	_apply_material()


## The coat line's debug overlay is a child of the anatomy mesh, so it shares the mesh's local
## space and hides with it. Created once per attachment.
func _ensure_line_debug() -> void:
	if is_instance_valid(_line_debug):
		return
	if not is_attached() or not is_instance_valid(attach.mesh):
		return
	_line_debug = COAT_LINE_DEBUG.new()
	_line_debug.name = "UnfplapCoatLine"
	attach.mesh.add_child(_line_debug)
	_line_debug.setup()
	_line_debug_clock = 0.0


## Redraw the debug line at 30 Hz while its debug flag is on and the mesh is shown.
func _tick_line_debug(delta: float) -> void:
	if not is_instance_valid(_line_debug):
		return
	if not _draw_coat_line or not coat_line.is_enabled() \
			or not is_attached() or not is_instance_valid(attach.mesh) or not attach.visible():
		_line_debug.update({}, false)
		_line_debug_clock = 0.0
		return
	_line_debug_clock -= delta
	if _line_debug_clock > 0.0:
		return
	_line_debug_clock = 1.0 / 30.0
	_line_debug.update(coat_line.debug_data(), true)


## The attach module computes the mesh visibility; the controller owns the teats and strip
## parts, which live in the appearance module.
func apply_part_visibility(show: bool, teats_on: bool, strip_on: bool) -> void:
	if appearance != null:
		appearance.apply_visibility(show, teats_on, strip_on)


func is_attached() -> bool:
	return attach != null and attach.is_attached()


func body_coat_targets() -> Array:
	return coat.targets() if coat != null else []


## Public coat refresh for the runtime's jiggle fallback.
func body_coat_refresh() -> void:
	_apply_body_coat()


## Patch the drawn coat: rig or merged near, whichever is visible.
func _apply_body_coat() -> void:
	coat.apply()


## integration: a mesh modelled on the shared mare body and skinned with her own weights.
func apply_live() -> void:
	if not is_attached():
		return
	_read_toggles()
	placement.read_settings()
	shapes.read_settings()
	if C.placement_revision != placement.revision():
		placement.load()
	surface_field_clear()
	_apply_material()
	_apply_place()
	shapes.refresh_anal()
	attach.apply_visibility(_act_visible())
	_apply_body_coat()


func detach() -> void:
	end_act()
	invalidate_entrance()
	if is_instance_valid(_line_debug):
		_line_debug.update({}, false)
	_line_debug = null
	_line_debug_clock = 0.0
	if coat_line != null:
		coat_line.clear()
	if coat != null:
		coat.clear_mesh()
	if placement != null:
		placement.clear_mesh()
	if appearance != null:
		appearance.clear()
	if shapes != null:
		shapes.clear_mesh()
	if attach != null:
		attach.detach()
	_surface_body = null
	surface_field_clear()
	set_process(false)


# --------------------------------------------------------------------------- surface

## The coat line frames the cloth lift follows; the line owns and fills the view.
func coat_line_frames() -> COAT_FRAMES:
	return coat_line.frames() if coat_line != null else null


## The rest-surface depth field for the refined anatomy mesh; null when detached. The caller passes
## the grid it needs; the field's own static cache reuses a build for the same mesh and grid.
func surface_field(width: int, height: int, smoothing: int) -> SURFACE_FIELD.Field:
	if not is_attached() or not is_instance_valid(attach.mesh):
		return null
	var mesh := attach.mesh.mesh as ArrayMesh
	if mesh == null:
		return null
	var res_x := maxi(1, width)
	var res_y := maxi(1, height)
	var smooth := maxi(0, smoothing)
	var key := "%d|%d|%d" % [res_x, res_y, smooth]
	if _surface_field != null and _surface_key == key:
		return _surface_field
	_surface_key = key
	_surface_field = SURFACE_FIELD.build(mesh, res_x, res_y, smooth, C.anal_scale - 1.0)
	return _surface_field


## Drop this controller's cached field so the next read rebuilds with the current shape scale.
func surface_field_clear() -> void:
	_surface_field = null
	_surface_key = ""


## Map an anatomy-local point into the surface's model space, the body's rest space.
## The body is cached, so this stays cheap on the every-frame path.
func surface_transform() -> Transform3D:
	if not is_attached() or not is_instance_valid(attach.mesh):
		return Transform3D.IDENTITY
	if not is_instance_valid(_surface_body):
		_surface_body = null
		if is_instance_valid(pony):
			_surface_body = _handle.body_mesh() if _handle != null else null
			if _surface_body == null:
				_surface_body = pony
	if not is_instance_valid(_surface_body):
		return Transform3D.IDENTITY
	return _surface_body.global_transform.affine_inverse() * attach.mesh.global_transform


## True only while the poll shows the mesh; a hidden mesh leaves the cloth alone.
func surface_visible() -> bool:
	return is_attached() and is_instance_valid(attach.mesh) and attach.visible()


## The mesh the field is built in.
func surface_mesh() -> MeshInstance3D:
	return attach.mesh if is_attached() and is_instance_valid(attach.mesh) else null


func winking_mesh() -> MeshInstance3D:
	return shapes.winking_mesh()


## integration: one persistent fluid node per pony, reused by every act.
func fluid() -> FLUID:
	return attach.fluid() if attach != null else null


## Idle heat discharge: drops leave the vulva on a wink burst.
func idle_discharge(count: int) -> void:
	if attach != null:
		attach.idle_discharge(count)


## The act and fluid anchors follow the anatomy's coat line. The shader moves the visible
## opening; these two use the same frames so the shaft, droplets and drips stay on it.
func hole_point(mix := 0.0) -> Vector3:
	var mesh: MeshInstance3D = shapes.winking_mesh()
	if not is_instance_valid(mesh) or coat_line == null:
		return shapes.hole_point(mix)
	var local: Vector3 = shapes.hole_local(mix)
	local = coat_line.deform_point(local)
	return mesh.global_transform * local


## The scan's resting entrance anchor: one deformed local point, mapped by the live mesh.
func entrance_point() -> Vector3:
	var mesh: MeshInstance3D = shapes.winking_mesh()
	if not is_instance_valid(mesh):
		return shapes.hole_point(0.0)
	if not _entrance_ready:
		if coat_line == null:
			return shapes.hole_point(0.0)
		_entrance_local = coat_line.deform_point(shapes.hole_local(0.0))
		_entrance_ready = true
	return mesh.global_transform * _entrance_local


## Drop the cached entrance: the mesh or the body was rebuilt.
func invalidate_entrance() -> void:
	_entrance_ready = false


func hole_rear() -> Vector3:
	var mesh: MeshInstance3D = shapes.winking_mesh()
	if not is_instance_valid(mesh) or coat_line == null:
		return shapes.hole_rear()
	var local: Vector3 = coat_line.deform_direction(Vector3.BACK)
	return (mesh.global_basis * local).normalized()


func drive(closed: float) -> void:
	shapes.drive(closed)


func animate(target: float, seconds: float) -> void:
	shapes.animate(target, seconds)


## Idle heat wink. The shape module owns the tween; the first beat's peak releases the droplets.
func wink_burst(count: int) -> void:
	if heat == null or act_presented:
		return
	heat.wink_burst(count, Callable(self, "idle_discharge"))
	_apply_body_coat()


## Open the lips to the shaft's actual radius. The shape module converts world metres to mesh
## units and applies the hug padding.
func set_grip(shaft_radius: float) -> void:
	shapes.set_grip(shaft_radius, _missionary_pose())
	_apply_body_coat()


func set_shaft(pivot: Vector3, axis: Vector3, length: float, radii: PackedFloat32Array) -> void:
	shapes.set_shaft(pivot, axis, length, radii)


func clear_shaft() -> void:
	shapes.clear_shaft()


func set_fill(fill: float) -> void:
	shapes.set_fill(fill)


## Drive the V2 anal blend shapes from the real shaft radius.
func set_anal_grip(shaft_radius: float) -> void:
	shapes.set_anal_grip(shaft_radius)


func react() -> void:
	shapes.react()


func clear_part() -> void:
	shapes.clear_part()
	_apply_body_coat()


