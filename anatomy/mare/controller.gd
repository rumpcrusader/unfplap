extends Node
## integration: the runtime anatomy attachment. One per adult mare, including mares added by
## other mods, persistent across acts. The mesh and textures ship with the mod.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")
const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")
const ACT := preload("res://mods/unfplap/anatomy/mare/shell/response.gd")
const COAT := preload("res://mods/unfplap/anatomy/mare/coat/deform.gd")
const COAT_LINE := preload("res://mods/unfplap/anatomy/mare/coat/line.gd")
const DEBUG_OVERLAYS := preload("res://mods/unfplap/anatomy/mare/debug_overlays.gd")
const PLACEMENT := preload("res://mods/unfplap/anatomy/mare/shell/placement.gd")
const APPEARANCE := preload("res://mods/unfplap/anatomy/mare/shell/appearance.gd")
const TEATS := preload("res://mods/unfplap/anatomy/mare/parts/teats.gd")
const ATTACH := preload("res://mods/unfplap/anatomy/mare/shell/attach.gd")
const SURFACE := preload("res://mods/unfplap/anatomy/mare/surface.gd")
const FLUID := preload("res://mods/unfplap/anatomy/mare/shell/fluid.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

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
## The pose presentation the placement trim and the grip padding follow. The act stage hands the
## family word, the bed frame and the spec's `contact.trims`; this controller keeps no phase,
## target or contact.
var _pose_family := ""
var _pose_trim := ""
var _pose_bed_frame: Variant = null
## The fold-coloring state the live material was built with; the act's family edge rebuilds it.
var _fold_missionary := false

## The persistent mesh/anchor/fluid/visibility attachment.
var attach: ATTACH
## The rig coat's runtime deform and still-zone debug.
var coat: COAT
## The anatomy shell's follow of the body coat's line.
var coat_line: COAT_LINE
## The clothing-facing surface model, split from this controller so the mesh, coat and act stay here.
var _surface: SURFACE = null
## The coat line's debug overlay, parented to the anatomy mesh.
var _line_debug: DEBUG_OVERLAYS.CoatLine
var _line_debug_clock := 0.0
## Saved placement and the missionary trims.
var placement: PLACEMENT
## Persistent shape state: closing/winking, the grip solve, Anon's shaft mask and the V2 anal
## keys. The controller forwards its public shape API.
var shapes: SHAPES
## The current internal act shell; created here and freed with this controller.
var _act: ACT
## The shell material and skin tones.
var appearance: APPEARANCE
## The extra skinned parts: the teats and the midline skin strip.
var teats: TEATS
## The creation order that feeds the poll phase.
static var _poll_phase_seq := 0
## integration: visibility is polled, not rewritten every frame, and act-only can hide it. The
## clock starts at a phase spread across the interval; the roster attaches together, so a shared
## phase would poll every controller in the same frame.
var _visibility_clock := 0.0
## True while the part is hidden and no act is presented. `_process` then runs only the slow
## visibility probe: the coat, placement and coat-line work stop without losing the wake path.
var _dormant := false
## Seconds left before the next dormant probe; the shown path keeps its own spread clock.
var _dormant_clock := 0.0
## The frame-path toggles, read on setup/refresh/apply_live. A live edit applies there.
var _coat_line_on := false
var _coat_line_range_m := 0.0
var _draw_coat_line := false
var _anatomy_mode := ""
## The extension registry whose per-mare wink and clench overrides shape her mesh; null bare.
var _extensions: EXT = null
## The revision and mare id the shape overrides were last applied for; -1 forces the next sync.
var _shape_revision := -1
var _shape_mare_id := ""


func setup(pony_node: Node3D, handle_node: Body, extensions: EXT = null) -> void:
	pony = pony_node
	_handle = handle_node
	_extensions = extensions
	_shape_revision = -1
	_shape_mare_id = ""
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
	_surface = SURFACE.new()
	_surface.setup(pony, attach, shapes, coat_line, handle())
	appearance = APPEARANCE.new()
	appearance.setup(pony, shapes)
	appearance.set_handle(handle())
	teats = TEATS.new()
	teats.setup(pony)
	teats.set_handle(handle())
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
	_shape_revision = -1
	_shape_mare_id = ""
	# The drawn body can change under a revised form, so the surface's cached model is stale.
	if _surface != null:
		_surface.set_handle(value)
	if appearance != null:
		appearance.set_handle(value)
	if teats != null:
		teats.set_handle(value)
	if coat != null:
		coat.set_handle(value)
	invalidate_entrance()
	if not is_attached():
		return
	var current := handle()
	if current == null:
		return
	# A form revision can replace the body's skeleton. The attachment is re-anchored, never detached
	# and rebuilt, so the mesh and the act shell's shape state survive the revision.
	var rig_swapped := false
	var live_skeleton := current.skeleton()
	if not is_instance_valid(attach.skeleton) or attach.skeleton != live_skeleton:
		if not attach.reanchor(live_skeleton):
			return
		rig_swapped = true
	attach.mark_owned()
	if not rig_swapped and _built_rig_id == current.rig_id() \
			and _built_fit_id == current.fit_id():
		apply_live()
		return
	var mesh: MeshInstance3D = attach.mesh
	if not is_instance_valid(mesh):
		return
	placement.set_mesh(mesh, attach.bone_inverse, current.rig_id())
	placement.load(current.fit_id())
	placement.apply(_missionary_place(), _pose_depth(), _bed_frame_value())
	if coat != null:
		coat.set_mesh(mesh, attach.skeleton)
	if coat_line != null:
		coat_line.set_mesh(mesh, attach.skeleton)
		coat_line.rebuild()
	if appearance != null:
		appearance.set_handle(current)
		appearance.set_mesh(mesh)
	if teats != null:
		teats.set_handle(current)
		teats.clear()
		teats.set_mesh(mesh, attach.skeleton)
		teats.attach_parts()
	_built_rig_id = current.rig_id()
	_built_fit_id = current.fit_id()
	attach.mark_owned()
	_apply_material()
	_wake_and_probe()


## Create the internal shell, owned here until `end_act()`.
func begin_act() -> void:
	end_act()
	_act = ACT.new()
	_act.name = "UnfplapAnatomyAct"
	add_child(_act)
	_act.setup(self)
	act_presented = true
	_sync_fold_coloring()
	_wake_and_probe()


func end_act() -> void:
	var was_presented := act_presented
	act_presented = false
	if is_instance_valid(_act):
		_act.end()
		_act.teardown()
		_act.queue_free()
	_act = null
	_pose_family = ""
	_pose_bed_frame = null
	_sync_fold_coloring()
	# Detach and a fresh begin both call this with no act presented; only a real act exit needs
	# the visibility pass.
	if was_presented:
		_wake_and_probe()


## The act stage's pose presentation for the placement trim and the grip padding. A family or trim
## change rebuilds the material once; a bed frame arriving later only moves the live trim.
func set_pose_frame(family: String, bed_frame: Variant = null, trim := "") -> void:
	var changed := _pose_family != family or _pose_trim != trim
	_pose_family = family
	_pose_trim = trim
	if bed_frame is Transform3D:
		_pose_bed_frame = bed_frame
	if changed:
		_sync_fold_coloring()
		_apply_place()


## One act thrust step into the selected opening. The internal shell owns the shape response.
func thrust(opening: int, depth: float, shaft_radius: float) -> void:
	if is_instance_valid(_act):
		_act.advance(get_physics_process_delta_time(), opening, depth, shaft_radius)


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
	if act_presented or shapes == null:
		return
	shapes.set_idle_rest(open)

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
	_coat_line_range_m = C.coat_line_range_m
	_draw_coat_line = C.draw_coat_line
	_anatomy_mode = C.anatomy_mode


func _attach() -> void:
	_read_toggles()
	if is_attached():
		apply_live()
		return
	if not is_instance_valid(pony):
		return
	PERF.begin("anatomy_attach")
	_attach_stages()
	PERF.end("anatomy_attach")


## The synchronous attach body: the mesh and anchor, the fitted parts, the coat line and the
## material/coat work. The chunk pair stays around the call so an early stage failure is timed too.
func _attach_stages() -> void:
	PERF.begin("anatomy_mesh")
	var attached := attach.attach(MARE_BITS_PATH)
	if attached:
		var fresh: MeshInstance3D = attach.mesh
		var refined := GEOMETRY.refined_winking_mesh(fresh.mesh as ArrayMesh)
		if refined != null:
			fresh.mesh = refined
	PERF.end("anatomy_mesh")
	if not attached:
		return
	var mesh: MeshInstance3D = attach.mesh
	var current := handle()
	# Claim the body materials and warm the coat-cut geometry once at attach rather than on the
	# first act frame or impact.
	if current != null:
		current.claim_body_materials()
	var source_mesh := mesh.mesh as ArrayMesh
	if source_mesh != null:
		var warm_hull := GEOMETRY.vulva_lip_hull(source_mesh, 1.0, 0.0, false)
		if not warm_hull.is_empty():
			GEOMETRY.vulva_rim_profile(warm_hull,
				Vector2(GEOMETRY.WINKING_OPENING.x, GEOMETRY.WINKING_OPENING.y),
				GEOMETRY.WINKING_LIP_RADIUS, 0.0, C.lip_vertical, 0.0)
	PERF.begin("anatomy_placement")
	placement.set_mesh(mesh, attach.bone_inverse, current.rig_id())
	placement.load(current.fit_id())
	placement.apply(_missionary_place(), _pose_depth(), _bed_frame_value())
	PERF.end("anatomy_placement")
	shapes.set_mesh(mesh)
	coat.set_mesh(mesh, attach.skeleton)
	_sync_shape_overrides()
	coat_line.setup(pony, placement)
	coat_line.set_mesh(mesh, attach.skeleton)
	_debug_line_ensure()
	appearance.set_handle(current)
	appearance.set_mesh(mesh)
	teats.set_handle(current)
	teats.set_mesh(mesh, attach.skeleton)
	_built_rig_id = current.rig_id()
	_built_fit_id = current.fit_id()
	attach.mark_owned()
	teats.attach_parts()
	_apply_material()
	coat_line.rebuild()
	_warm_cloth_field()
	set_process(true)
	PERF.begin("anatomy_coat")
	_wake_and_probe()
	PERF.end("anatomy_coat")
	invalidate_entrance()


## The golden-ratio step spreads the attached roster's polls across the interval instead of having
## every controller cross on the same frame.
static func _next_poll_phase() -> float:
	_poll_phase_seq += 1
	return fposmod(float(_poll_phase_seq) * 0.618033988749895, 1.0)


func _process(delta: float) -> void:
	if coat == null or placement == null or coat_line == null or attach == null:
		return
	# The handle now presents a replacement body: this controller was built for the one it left,
	# so a missed node signal still cannot keep the part drawn or ticking.
	if is_instance_valid(pony) and _handle != null and not _handle.presented_is(pony):
		withdraw()
		return
	if _dormant:
		_dormant_clock -= delta
		if _dormant_clock > 0.0:
			return
		_dormant_clock = ATTACH.VISIBILITY_POLL_S
		# The probe did the full apply; resume the per-frame path next frame.
		_probe()
		return
	PERF.begin("anatomy_process")
	_sync_shape_overrides()
	coat.tick()
	if shapes.tween_running():
		coat.refresh_cut()
	if coat.debug_active():
		coat.debug_tick()
	if _missionary_place():
		placement.tick(true, _pose_depth(), _bed_frame_value())
	coat_line.set_enabled(_coat_line_on and _coat_line_in_range())
	coat_line.tick(attach.visible())
	_debug_line_tick(delta)
	_visibility_clock -= delta
	if _visibility_clock > 0.0:
		PERF.end("anatomy_process")
		return
	# The modulo keeps each controller's phase across an oversized frame: the load frame every
	# controller shares would otherwise drive them all past zero and reset them to the same phase.
	_visibility_clock = fposmod(_visibility_clock, ATTACH.VISIBILITY_POLL_S)
	if _visibility_clock <= 0.0:
		_visibility_clock = ATTACH.VISIBILITY_POLL_S
	_probe()
	PERF.end("anatomy_process")


## One visibility pass. Hiding her enters dormancy; showing her applies the placement, shape and
## body coat once. False when the pass left the controller dormant.
func _probe() -> bool:
	# A controller with no attachment has nothing to hide; its process is already off in a
	# shipped path, and the poll stays awake so a test or a late attach keeps its phase.
	if not is_attached():
		return true
	var was_shown := attach.visible()
	attach.apply_visibility(_act_visible())
	if not attach.visible():
		# The first hidden pass patches the coat with the cut closed; a dormant probe leaves it
		# alone. A shown mare going far closes the cut in the same poll.
		if was_shown or not _dormant:
			_apply_body_coat()
		_enter_dormant()
		return false
	_apply_place()
	shapes.refresh_anal()
	coat_line.set_enabled(_coat_line_on and _coat_line_in_range())
	# After visibility, so the vulva coat cut opens and closes with the mesh in the same poll.
	_apply_body_coat()
	if _dormant:
		_leave_dormant()
	return true


## Stop the per-frame coat, placement and line work while keeping the cheap probe alive.
func _enter_dormant() -> void:
	if _dormant:
		return
	_dormant = true
	_dormant_clock = ATTACH.VISIBILITY_POLL_S
	coat_line.tick(false)
	_debug_line_tick(0.0)


func _leave_dormant() -> void:
	_dormant = false
	_visibility_clock = ATTACH.VISIBILITY_POLL_S * _next_poll_phase()


## The act edges and a live apply must not wait for the dormant probe. The settled phase keeps a
## roster-wide settings pass from syncing every shown controller onto one poll frame.
func _wake_and_probe() -> void:
	if coat == null or placement == null or coat_line == null or attach == null:
		return
	_dormant = false
	_dormant_clock = ATTACH.VISIBILITY_POLL_S
	if _visibility_clock <= 0.0:
		_visibility_clock = ATTACH.VISIBILITY_POLL_S * _next_poll_phase()
	_sync_shape_overrides()
	_probe()


## The debug coat-line range gate. A zero range keeps the line everywhere; before the camera is
## bound the line stays on, so a headless or early frame never disables it by accident.
func _coat_line_in_range() -> bool:
	if _coat_line_range_m <= 0.0 or not is_instance_valid(pony):
		return true
	var camera := WORLD.camera()
	if not is_instance_valid(camera):
		return true
	return camera.global_position.distance_squared_to(pony.global_position) \
		<= _coat_line_range_m * _coat_line_range_m


## integration: the visibility pill. `always` shows while the roster presents her; `act` keeps the
## mesh from the first act stage until the one exit releases the handle, so the restore fade still
## shows it.
func _act_visible() -> bool:
	if _anatomy_mode == "always":
		return true
	return _anatomy_mode == "act" and act_presented


## The act-only placement trim. The lying missionary pose tilts her pelvis, so the rigged vulva
## can sit high/low or face the wrong way; these values move only the anatomy mesh. A sitting pose
## passes its own trim word, so the saved placement stands.
func _missionary_place() -> bool:
	return act_presented and _pose_trim == "missionary"


## The outer-skin material trick is limited to the lying and riding poses, so the mesh cannot read
## through the coat there; the face-sit keeps its real inner-fold and clitoris colours.
func _missionary_fold() -> bool:
	return act_presented and _pose_trim in ["missionary", "cowgirl"]


func _pose_depth() -> float:
	return _act.depth() if is_instance_valid(_act) else 0.0


func _bed_frame_value() -> Variant:
	return _pose_bed_frame


func _apply_place() -> void:
	if placement != null:
		placement.apply(_missionary_place(), _pose_depth(), _bed_frame_value())


func _apply_material() -> void:
	_fold_missionary = _missionary_fold()
	if appearance != null:
		appearance.apply_material(_fold_missionary)
	if teats != null and appearance != null:
		teats.apply_teats_material(appearance.material())
	if coat_line != null and appearance != null:
		coat_line.set_material(appearance.material())


## The fold hack is per material build, so only the act's family edge rebuilds it, never a tick.
func _sync_fold_coloring() -> void:
	if _missionary_fold() == _fold_missionary or not is_attached():
		return
	_apply_material()


## The coat line's debug overlay is a child of the anatomy mesh, so it shares the mesh's local
## space and hides with it. Created once per attachment.
func _debug_line_ensure() -> void:
	if not _draw_coat_line:
		return
	if is_instance_valid(_line_debug):
		return
	if not is_attached() or not is_instance_valid(attach.mesh):
		return
	_line_debug = DEBUG_OVERLAYS.CoatLine.new()
	_line_debug.name = "UnfplapCoatLine"
	attach.mesh.add_child(_line_debug)
	_line_debug.setup()
	_line_debug_clock = 0.0


## Redraw the debug line at 30 Hz while its debug flag is on and the mesh is shown.
func _debug_line_tick(delta: float) -> void:
	if not is_instance_valid(_line_debug):
		if not _draw_coat_line:
			return
		_debug_line_ensure()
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


## The attach module computes the mesh visibility; the teats module owns the parts and their
## switches.
func apply_part_visibility(show: bool, teats_on: bool, strip_on: bool) -> void:
	if teats != null:
		teats.apply_visibility(show, teats_on, strip_on)


func is_attached() -> bool:
	return attach != null and attach.is_attached()


## The handle now presents a replacement body: hide this body's part and stop its per-frame work.
## The node that owns this controller detaches and frees it with its own teardown.
func withdraw() -> void:
	if is_instance_valid(attach):
		attach.apply_visibility(false)
		if is_instance_valid(attach.mesh):
			attach.mesh.visible = false
	set_process(false)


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
	_apply_material()
	_sync_shape_overrides()
	_wake_and_probe()


## Build the rest-surface depth field at attach when the cloth pack is active, so the first
## garment frame outside the act does not pay the one-time raster.
func _warm_cloth_field() -> void:
	if _surface == null or not is_attached():
		return
	if not WORLD.mods().active("pantyhose"):
		return
	var width := int(C.pantyhose_hull_width)
	var height := int(C.pantyhose_hull_height)
	var smoothing := int(C.pantyhose_hull_smoothing)
	if width <= 0 or height <= 0:
		return
	_surface.field(width, height, smoothing)


## Apply the registry's wink and clench overrides for this mare when its revision or her body
## changed; a steady frame pays one integer compare. Without a registry the clear runs once.
func _sync_shape_overrides() -> void:
	if shapes == null:
		return
	var mare_id := _handle.id() if _handle != null else ""
	if _extensions == null:
		if _shape_revision == -2 and _shape_mare_id == mare_id:
			return
		_shape_revision = -2
		_shape_mare_id = mare_id
		shapes.set_overrides(-1.0, -1.0)
		_refresh_shape_coat()
		return
	var revision := _extensions.anatomy_revision()
	if revision == _shape_revision and mare_id == _shape_mare_id:
		return
	_shape_revision = revision
	_shape_mare_id = mare_id
	shapes.set_overrides(_extensions.wink_override(mare_id), _extensions.clench_override(mare_id))
	_refresh_shape_coat()


func _refresh_shape_coat() -> void:
	if is_attached() and coat != null:
		coat.refresh_shape()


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
	if teats != null:
		teats.clear()
	if shapes != null:
		shapes.clear_mesh()
	_shape_revision = -1
	_shape_mare_id = ""
	if attach != null:
		attach.detach()
	if _surface != null:
		_surface.invalidate_body()
	set_process(false)


# --------------------------------------------------------------------------- surface

## The surface model the node's view binds to; null before `setup()`.
func surface() -> SURFACE:
	return _surface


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
	return _surface.hole_point(mix) if _surface != null else Vector3.INF


## The scan's resting entrance anchor: one deformed local point, mapped by the live mesh.
func entrance_point() -> Vector3:
	return _surface.entrance_point() if _surface != null else Vector3.INF


## Drop the cached entrance: the mesh or the body was rebuilt.
func invalidate_entrance() -> void:
	if _surface != null:
		_surface.invalidate_entrance()


func hole_rear() -> Vector3:
	return _surface.hole_rear() if _surface != null else Vector3.BACK


func drive(closed: float) -> void:
	shapes.drive(closed)


func animate(target: float, seconds: float) -> void:
	shapes.animate(target, seconds)


## Her rendered wink amount (0..1) from the live shape state; zero before setup.
func applied_wink() -> float:
	return shapes.applied_wink() if shapes != null else 0.0


## Her rendered clench amount (0..1) from the live shape state; zero before setup.
func applied_clench() -> float:
	return shapes.applied_clench() if shapes != null else 0.0


## Idle heat wink. The shape module owns the tween; the first beat's peak releases the droplets.
func wink_burst(count: int) -> void:
	if shapes == null or act_presented:
		return
	shapes.wink_burst(count, Callable(self, "idle_discharge"))
	_apply_body_coat()


## Open the lips to the shaft's actual radius. The shape module converts world metres to mesh
## units and applies the hug padding.
func set_grip(shaft_radius: float) -> void:
	shapes.set_grip(shaft_radius)
	if coat != null:
		coat.refresh_shape()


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


## Debug only: the shell's clitoris shape weights for the show-data rows.
func debug_shape_rows() -> Array[String]:
	if shapes == null:
		return ["shell=absent"]
	return shapes.debug_rows()


