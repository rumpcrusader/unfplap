extends Node
## The optional mare anatomy; it never replaces the body or
## the rig. The node owns the controller and the Surface handle; the handle wraps the controller's
## surface model (`surface.gd`); the service only resolves the node, and membership is the node the
## roster attached. It offers purpose-neutral thrust, opening, wink and fluid verbs, never the act's
## phase, target or contact. The roster wires the heat scheduling to `wink` and `rest`, so the node
## reads no heat and anatomy never polls it.

const EXT := preload("res://mods/unfplap/extensions/api.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const SURFACE := preload("res://mods/unfplap/anatomy/mare/surface.gd")
const SURFACE_FIELD := preload("res://mods/unfplap/anatomy/mare/shell/surface_field.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")

## The name the roster parents it under and the Act finds it by.
const NODE_NAME := "UnfplapAnatomy"

## The two openings a thrust may select. Values mirror the internal act's enum.
enum Opening { NONE, VULVA, ANUS }

## The surface view the clothing integrations read. A missing surface model answers null, identity,
## null and false.
class Surface extends RefCounted:
	var _model: SURFACE

	func _init(model: SURFACE) -> void:
		_model = model

	## Repoint the view at the surface model now presented for its pony.
	func _bind(model: SURFACE) -> void:
		_model = model

	## The rest-surface depth field at the resolution the caller needs.
	func field(width: int, height: int, smoothing: int) -> SURFACE_FIELD.Field:
		if not is_instance_valid(_model):
			return null
		return _model.field(width, height, smoothing)

	## The coat line the cloth lift must follow. A detached model answers null.
	func coat_line() -> COAT_FRAMES:
		if not is_instance_valid(_model):
			return null
		return _model.coat_line()

	func transform() -> Transform3D:
		if not is_instance_valid(_model):
			return Transform3D.IDENTITY
		return _model.transform()

	func mesh() -> MeshInstance3D:
		if not is_instance_valid(_model):
			return null
		return _model.mesh()

	func visible() -> bool:
		if not is_instance_valid(_model):
			return false
		return _model.visible()

	## Drop the shared field and the resting entrance together; the next read rebuilds both.
	func _rebuild() -> void:
		if is_instance_valid(_model):
			_model.rebuild()
			return
		SURFACE_FIELD.clear_cache()


var _pony: Node3D
var _handle: Body = null
## The extension registry that owns per-mare wink and clench overrides; null in bare tests.
var _extensions: EXT = null
## This mare's one controller: a child of the node, created on the first presentation and freed with
## the node.
var _controller: CONTROLLER = null
## The surface handle, created on the first ask and repointed when the controller is rebuilt.
var _surface: Surface = null


func _init(pony: Node3D, extensions: EXT = null) -> void:
	_pony = pony
	_extensions = extensions


func _ready() -> void:
	_handle = Body.of(_pony)
	if _handle != null:
		if not _handle.form_revised.is_connected(_on_body_changed):
			_handle.form_revised.connect(_on_body_changed)
		if not _handle.transformed.is_connected(_on_body_changed):
			_handle.transformed.connect(_on_body_changed)
		if _handle.presented_is(_pony):
			_present(_handle)
	CHANGE.on_changed(Callable(self, "_on_config_changed"))


func _on_body_changed() -> void:
	if _handle == null:
		return
	if not _handle.presented_is(_pony):
		_withdraw()
		return
	_present(_handle)


## The handle now presents a replacement body: this node's part belongs to the body it left, so
## release it at once. The roster withdraws the node on its next cycle; until then a marked part
## must not hang where that body stood.
func _withdraw() -> void:
	if is_instance_valid(_controller):
		_controller.withdraw()
	_handle = null


## A settings edit reaches every live mare: a Never mode detaches the mesh and Act or Always
## reattaches it, without waiting for the roster's next pass.
func _on_config_changed() -> void:
	if _handle == null or not _handle.presented_is(_pony):
		return
	_present(_handle)


# --------------------------------------------------------------------------- presentation

## The roster's presentation, internal: create the controller once, or revise the existing one in
## place. The body's own default form answers a null handle. Not called by the act.
func _present(handle: Body = null) -> void:
	if handle == null:
		handle = Body.of(_pony)
	if handle == null or not handle.presented_is(_pony):
		return
	_handle = handle
	if is_instance_valid(_controller):
		_controller.refresh_handle(handle)
	else:
		var fresh := CONTROLLER.new()
		fresh.name = "UnfplapAnatomyController"
		add_child(fresh)
		fresh.setup(_pony, handle, _extensions)
		_controller = fresh
		if _surface != null:
			_surface._bind(fresh.surface())
	_controller.refresh()
	_follow_body_coat()


## True while her live controller exists and is attached.
func anatomy_available() -> bool:
	return is_instance_valid(_controller) and _controller.is_attached()


## Her rendered wink amount (0..1); zero when the anatomy is absent or detached.
func applied_wink() -> float:
	if not anatomy_available():
		return 0.0
	return _controller.applied_wink()


## Her rendered clench amount (0..1); zero when the anatomy is absent or detached.
func applied_clench() -> float:
	if not anatomy_available():
		return 0.0
	return _controller.applied_clench()


## The node's life is the membership: when the roster frees it, its controller, shell and surface
## handle go with it.
func _exit_tree() -> void:
	CHANGE.off_changed(Callable(self, "_on_config_changed"))
	end_act()
	_surface = null
	if is_instance_valid(_controller):
		if _handle != null and _handle.presented_is(_pony):
			_handle.coat().clear_targets()
		_controller.detach()
		_controller.queue_free()
		_controller = null
	_handle = null


# --------------------------------------------------------------------------- act

## The Act's begin edge. The node keeps no act handle: its controller owns the internal shell and
## ends it on `end_act()`. A missing controller begins nothing.
func begin_act() -> void:
	if is_instance_valid(_controller):
		_controller.begin_act()


## The Act's one end edge; a second call and an absent controller are no-ops.
func end_act() -> void:
	if is_instance_valid(_controller):
		_controller.end_act()


## Apply one thrust step to the selected opening. `shaft_radius` is world metres; zero is the
## metered fallback. `Opening.NONE` relaxes the shell.
func thrust(opening: Opening, depth: float, shaft_radius: float) -> void:
	if is_instance_valid(_controller):
		_controller.thrust(opening, depth, shaft_radius)


## Publish his shaft mask through the controller's shape module.
func set_penetration_params(pivot: Vector3, axis: Vector3, length: float,
		radii: PackedFloat32Array) -> void:
	if is_instance_valid(_controller):
		_controller.set_penetration_params(pivot, axis, length, radii)


## Drop the shaft mask; the closed shell no longer projects onto a shaft.
func clear_penetration_params() -> void:
	if is_instance_valid(_controller):
		_controller.clear_penetration_params()


## The deformed hole point at the live opening mix; INF when the anatomy is absent or detached.
func opening_point() -> Vector3:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return Vector3.INF
	var value := _controller.opening_point()
	return value if value.is_finite() else Vector3.INF


## The deformed anus point at the current shape; INF when the anatomy is absent or detached.
func anus_point() -> Vector3:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return Vector3.INF
	var value := _controller.hole_point(1.0)
	return value if value.is_finite() else Vector3.INF


## The deformed vulva point at the current shape; INF when the anatomy is absent or detached.
func vulva_point() -> Vector3:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return Vector3.INF
	var value := _controller.hole_point(0.0)
	return value if value.is_finite() else Vector3.INF


## The opening's outward normal; ZERO when the anatomy is absent or detached.
func opening_axis() -> Vector3:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return Vector3.ZERO
	var value := _controller.opening_axis()
	return value if value.is_finite() else Vector3.ZERO


## Arm one pulse train of `beats` winks. The controller plays it on the act when one is presented,
## or the idle burst when none is; the roster wires the heat node's scheduled burst here.
func wink(beats: int) -> void:
	if is_instance_valid(_controller):
		_controller.wink(beats)


## The idle resting openness the roster wires from the heat node's phase; a no-op while an act is
## presented.
func rest(open: float) -> void:
	if is_instance_valid(_controller):
		_controller.rest(open)


## The act's one fluid event at the live opening.
func fluid_burst(point: Vector3, direction: Vector3) -> void:
	if is_instance_valid(_controller):
		_controller.fluid_burst(point, direction)


## The soft touch reaction on the persistent mesh; purpose-neutral and outside the act's state.
func react() -> void:
	if is_instance_valid(_controller):
		_controller.react()


## The pose frame the placement trim follows. This is presentation, not act state: the stage hands
## the family and bed frame it owns, and the controller keeps no phase or target.
func set_pose_frame(family: String, bed_frame: Variant = null, trim := "") -> void:
	if is_instance_valid(_controller):
		_controller.set_pose_frame(family, bed_frame, trim)


## The world-space vulva point at hole mix 0; INF when the anatomy is absent or detached.
func entrance_point() -> Vector3:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return Vector3.INF
	var value := _controller.entrance_point()
	return value if value.is_finite() else Vector3.INF


# --------------------------------------------------------------------------- surface

## Always returns a handle; a detached surface model answers null, identity, null and false.
func surface() -> Surface:
	if _surface == null:
		var model: SURFACE = null
		if is_instance_valid(_controller):
			model = _controller.surface()
		_surface = Surface.new(model)
	return _surface


## Drop the shared field cache and the resting entrance, so the next read rebuilds both.
func rebuild_surface() -> void:
	surface()._rebuild()


# --------------------------------------------------------------------------- body coat

## Her body owns the stock target list, so this hook runs on every present and a rebuilt patch
## gets the anatomy pairs back.
func _follow_body_coat() -> void:
	if not is_instance_valid(_controller) or not _controller.is_attached():
		return
	var pairs := _coat_pairs()
	if pairs.is_empty() or _handle == null:
		return
	_handle.coat().add_targets(pairs)


## The anatomy's own coat and outline targets, refreshed once when the controller has none.
func _coat_pairs() -> Array[Coat.Target]:
	var pairs: Variant = _controller.body_coat_targets()
	if pairs is Array and (pairs as Array).is_empty():
		_controller.body_coat_refresh()
		pairs = _controller.body_coat_targets()
	var out: Array[Coat.Target] = []
	if pairs is Array:
		for pair: Variant in pairs as Array:
			if pair is Array and (pair as Array).size() >= 2 \
					and (pair as Array)[0] is ShaderMaterial \
					and (pair as Array)[1] is MeshInstance3D:
				out.append(Coat.Target.new(pair[0] as ShaderMaterial,
					pair[1] as MeshInstance3D))
	return out


# --------------------------------------------------------------------------- debug

## The body fit a placement row is keyed by, so the debug editor never reads the rig itself.
func debug_body_fit_id() -> String:
	return BODY_FORM.body_fit_id(_pony)


## Re-apply the live placement after a debug edit.
func debug_placement_refresh() -> void:
	if is_instance_valid(_controller):
		_controller.apply_live()


## Debug only: the live shell's clitoris shape weights for the show-data rows.
func debug_shape_rows() -> Array[String]:
	if not is_instance_valid(_controller):
		return ["shell=absent"]
	return _controller.debug_shape_rows()
