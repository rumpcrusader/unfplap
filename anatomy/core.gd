extends "res://mods/unfplap/shared/service.gd"
## The anatomy presentation service: roster verbs, act presentation, tail seat and the player part.
## It holds no identity gate: it presents whoever the roster tells it to, and the mare node's
## existence is the membership.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
const COAT_FRAMES := preload("res://mods/unfplap/shared/coat_line_frames.gd")
const GARMENT_HULL := preload("res://mods/unfplap/anatomy/garment_hull.gd")
const PARTS := preload("res://mods/unfplap/anatomy/parts.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/controller.gd")
const ACT := preload("res://mods/unfplap/anatomy/act.gd")
const PLAYER_HOST := preload("res://mods/unfplap/anatomy/player_host.gd")
const IDENTITY := preload("res://mods/unfplap/anatomy/identity.gd")

## The anatomy action status line. The entry connects it to the HUD.
signal status(text: String, seconds: float)

## The selected opening of a presented act.
enum Target { VULVA, ANUS, MOUTH }
## The act phase the stage carries.
enum Phase { POSING_IN, ACTIVE, CLIMAX, AFTERGLOW, RESTORE }

## The pose read model one act fills. The caller owns it and reuses it per change.
class PoseView extends RefCounted:
	var family := ""
	var frame := ""
	var contact_kind := ""
	var contact_target := Vector3.INF
	## Null outside a missionary act; the trims read it.
	var bed_frame: Variant = null

## The per-frame act values one act fills. The caller owns it and reuses it per tick.
class ActStage extends RefCounted:
	var phase := Phase.POSING_IN
	var depth := 0.0
	var penetration_m := 0.0
	var size_scale := 1.0

## One act's presentation handle. Its `end()` is the only teardown.
class ActPresentation extends RefCounted:
	var _controller: CONTROLLER
	var _act: ACT
	var _view: PoseView = null
	var _stage: ActStage = null
	var _target := Target.VULVA
	var _ended := false
	## The two player switches, read live through the owning facade's closures.
	var _holes_on: Callable
	var _oral_on: Callable

	func _init(controller: CONTROLLER, act: ACT, view: PoseView, holes_on: Callable,
			oral_on: Callable) -> void:
		_controller = controller
		_holes_on = holes_on
		_oral_on = oral_on
		_act = act
		_view = view
		if _act != null:
			_act.set_view(view)

	func pose(view: PoseView) -> void:
		if _ended or view == null:
			return
		_view = view
		if _act != null:
			_act.set_view(view)
		_controller.set_act_view(view, _stage, view.bed_frame)
		if str(view.contact_kind) == "mouth":
			if can_target_mouth():
				_target = Target.MOUTH
		elif _target == Target.MOUTH:
			_target = Target.VULVA

	func stage(delta: float, stage: ActStage) -> void:
		if _ended or _act == null:
			return
		_stage = stage
		_act.set_stage(stage)
		_controller.set_act_view(_view, stage, _view.bed_frame if _view != null else null)
		_act.stage(delta, stage)

	func climax() -> void:
		if _ended or _act == null:
			return
		_act.set_climaxed(true)
		_act.climax()

	func end() -> void:
		if _ended:
			return
		_ended = true
		if is_instance_valid(_controller):
			_controller.end_act()
		_act = null

	func _phase() -> int:
		return _stage.phase if _stage != null else -1

	func _contact() -> String:
		return str(_view.contact_kind) if _view != null else ""

	func _family() -> String:
		return str(_view.family) if _view != null else ""

	func can_target_vulva() -> bool:
		if _ended or _phase() not in [Phase.ACTIVE, Phase.CLIMAX]:
			return false
		if not bool(_holes_on.call()):
			return false
		return _contact() not in ["mouth", "face"]

	func can_target_mouth() -> bool:
		if _ended or _phase() != Phase.ACTIVE:
			return false
		if not bool(_oral_on.call()) or _family() != "standing":
			return false
		return _contact() != "face"

	func target_vulva() -> void:
		if _ended or not can_target_vulva():
			return
		_target = Target.VULVA
		if _act != null:
			_act.set_anal(false)

	func target_anus() -> void:
		if _ended or not can_target_vulva():
			return
		_target = Target.ANUS
		if _act != null:
			_act.set_anal(true)

	func target() -> int:
		return _target

	func mouth_point() -> Vector3:
		if _ended or _act == null:
			return Vector3.ZERO
		var value := _act.oral_mouth_point()
		return value if value.is_finite() else Vector3.ZERO

	func hold_mouth() -> void:
		if not _ended and _act != null:
			_act.hold_oral_mouth()

	func set_mouth_viseme(letter: String) -> void:
		if not _ended and _act != null:
			_act.set_oral_viseme(letter)

	## The soft touch/kiss reaction on the persistent mesh.
	func react() -> void:
		if not _ended and is_instance_valid(_controller):
			_controller.react()

	func frame_point() -> Vector3:
		if _ended or _act == null:
			return Vector3.INF
		var value := _act.hole_point()
		return value if value.is_finite() else Vector3.INF

	func frame_axis() -> Vector3:
		if _ended or _act == null:
			return Vector3.ZERO
		var value := _act.opening_normal()
		return value if value.is_finite() and value.length_squared() > 0.000001 \
			else Vector3.ZERO

## The Anon part handle. Its methods are no-ops when the part is absent.
class AnonBody extends RefCounted:
	var _host: PLAYER_HOST

	func _init(host: PLAYER_HOST) -> void:
		_host = host

	## Repoint the shared handle at the live host; the handle is a view, not a snapshot.
	func _bind(host: PLAYER_HOST) -> void:
		_host = host

	func prepare() -> bool:
		return _host.prepare() if _host != null else false

	func showing() -> bool:
		return _host.showing() if _host != null else false

	func root_now() -> Vector3:
		return _host.root_now() if _host != null else Vector3.INF

	func shaft_length_m() -> float:
		return _host.shaft_length_m() if _host != null else 0.0

	func drive_hip(hip: Node3D) -> void:
		if _host != null:
			_host.drive_hip(hip)

	## The wanted pelvis offset: the bed body's own spine solve and the standing pose body both
	## read it.
	func hip_offset() -> Vector3:
		return _host.hip_offset() if _host != null else Vector3.ZERO

	## Record the offset the pose body applied, so next frame measures from the moved body.
	func note_hip_offset(offset: Vector3) -> void:
		if _host != null:
			_host.note_hip_offset(offset)

	## The visible part's world scale, for the act's diagnostic row.
	func debug_scale() -> Vector3:
		return _host.debug_scale() if _host != null else Vector3.INF

	func reset_pelvis() -> void:
		if _host != null:
			_host.reset_pelvis()

	## Debug: the live pelvis handshake and part roots for a body-change trace.
	func debug_state() -> Dictionary:
		return _host.debug_state() if _host != null else {}

	func encounter(on: bool) -> void:
		if _host != null:
			_host.encounter(on)

## The worn-garment depth field handle. A missing anatomy answers null and identity.
class Garment extends RefCounted:
	var _controller: CONTROLLER

	func _init(controller: CONTROLLER) -> void:
		_controller = controller

	## Repoint the handle at the controller now presented for its pony.
	func _bind(controller: CONTROLLER) -> void:
		_controller = controller

	func hull() -> RefCounted:
		if not is_instance_valid(_controller):
			return null
		return _controller.garment_hull()

	## The coat line the garment lift must follow. A detached controller answers null.
	func coat_line() -> COAT_FRAMES:
		if not is_instance_valid(_controller):
			return null
		return _controller.coat_line_frames()

	func transform() -> Transform3D:
		if not is_instance_valid(_controller):
			return Transform3D.IDENTITY
		return _controller.garment_transform()

	func parent() -> Node3D:
		if not is_instance_valid(_controller):
			return null
		return _controller.garment_parent()

	func visible() -> bool:
		if not is_instance_valid(_controller):
			return false
		return _controller.garment_visible()

var _parts: PARTS
var _anon: AnonBody = null
## pony -> its cached handle; a retained handle keeps its pony.
var _garments: Dictionary = {}


func _ready() -> void:
	_parts = PARTS.new()
	_parts.setup(self)
	CHANGE.on_changed(Callable(self, "_on_config_changed"))


# --------------------------------------------------------------------------- roster

## Idempotent. A null form means the pony's own default form. It presents whoever it is told to
## present: the roster creates the mare node only for an anatomy target, so the node's existence is
## the membership and no identity is asked here.
func present(pony: Node3D, handle: Body = null) -> void:
	if not is_instance_valid(pony) or _parts == null:
		return
	_parts.remember(pony, handle)
	_parts.attach(pony, Callable(self, "_emit_status"))
	_follow_body_coat(pony)


## Idempotent. Releases the controller, tail row and form.
func withdraw(pony: Node3D) -> void:
	if is_instance_valid(pony) and _parts != null:
		var handle := _parts.handle_for(pony)
		if handle != null and handle.presented_is(pony):
			handle.coat().clear_targets()
		_parts.detach(pony)
		_garments.erase(pony)


# --------------------------------------------------------------------------- act

## Null when the roster has not presented her; the returned handle owns its own close.
func begin_act(pony: Node3D, view: PoseView) -> ActPresentation:
	if _parts == null:
		return null
	var controller := _parts.controller(pony)
	if not is_instance_valid(controller):
		return null
	var act := controller.begin_act(view, view.bed_frame)
	if act == null:
		return null
	return ActPresentation.new(controller, act, view,
		func() -> bool: return C.anatomy_holes, func() -> bool: return C.anatomy_oral)


# --------------------------------------------------------------------------- anon / stool

## Always returns a handle; its methods no-op when the part is absent.
func anon() -> AnonBody:
	if _anon == null:
		_anon = AnonBody.new(null)
	_anon._bind(_parts.player_host if _parts != null else null)
	return _anon


## World-space vulva point at hole mix 0; INF when absent.
func entrance_point(pony: Node3D) -> Vector3:
	if _parts == null:
		return Vector3.INF
	var controller := _parts.controller(pony)
	if not is_instance_valid(controller) or not controller.is_attached():
		return Vector3.INF
	var value := controller.entrance_point()
	return value if value.is_finite() else Vector3.INF


# --------------------------------------------------------------------------- estrus

## Idle wink only; no-op when absent or an act is presented.
func wink(pony: Node3D, beats: int) -> void:
	if _parts == null:
		return
	var controller := _parts.controller(pony)
	if not is_instance_valid(controller) or controller.act_presented:
		return
	controller.wink_burst(beats)


## Idle resting openness; no-op when absent or an act is presented.
func rest(pony: Node3D, open: float) -> void:
	if _parts == null:
		return
	var controller := _parts.controller(pony)
	if not is_instance_valid(controller) or controller.act_presented:
		return
	controller.set_rest(open)


# --------------------------------------------------------------------------- garment

## Always returns a handle; a detached controller answers null, identity, null and false.
func garment(pony: Node3D) -> Garment:
	if not is_instance_valid(pony):
		return Garment.new(null)
	var controller := _parts.controller(pony) if _parts != null else null
	var handle: Garment = _garments.get(pony) as Garment
	if handle == null:
		handle = Garment.new(controller)
		_garments[pony] = handle
	else:
		handle._bind(controller)
	return handle


## Clear the shared hull cache; the next `hull()` rebuilds once.
func rebuild_garment() -> void:
	if _parts == null:
		return
	GARMENT_HULL.clear_cache()
	for handle: CONTROLLER in _parts.controllers.values():
		if is_instance_valid(handle):
			handle.garment_hull_clear()


# --------------------------------------------------------------------------- body coat

## Her body owns the stock target list, so this hook runs on every present and a rebuilt patch
## gets the anatomy pairs back.
func _follow_body_coat(pony: Node3D) -> bool:
	if _parts == null:
		return false
	var controller := _parts.controller(pony)
	if not is_instance_valid(controller) or not controller.is_attached():
		return false
	var pairs := _coat_pairs(controller)
	if pairs.is_empty():
		return false
	var handle := _parts.handle_for(pony)
	if handle == null:
		return false
	return handle.coat().add_targets(pairs)


## The anatomy's own coat and outline targets, refreshed once when the controller has none.
func _coat_pairs(controller: CONTROLLER) -> Array[Coat.Target]:
	var pairs: Variant = controller.body_coat_targets()
	if pairs is Array and (pairs as Array).is_empty():
		controller.body_coat_refresh()
		pairs = controller.body_coat_targets()
	var out: Array[Coat.Target] = []
	if pairs is Array:
		for pair: Variant in pairs as Array:
			if pair is Array and (pair as Array).size() >= 2 \
					and (pair as Array)[0] is ShaderMaterial \
					and (pair as Array)[1] is MeshInstance3D:
				out.append(Coat.Target.new(pair[0] as ShaderMaterial,
					pair[1] as MeshInstance3D))
	if not out.is_empty():
		return out
	var body: Variant = controller.body_coat_mesh()
	var material: Variant = controller.body_coat_material()
	if not body is MeshInstance3D or not material is ShaderMaterial:
		controller.body_coat_refresh()
		body = controller.body_coat_mesh()
		material = controller.body_coat_material()
	if not body is MeshInstance3D or not material is ShaderMaterial:
		return out
	out.append(Coat.Target.new(material as ShaderMaterial, body as MeshInstance3D))
	var outline: Variant = controller.body_outline_material()
	if outline is ShaderMaterial:
		out.append(Coat.Target.new(outline as ShaderMaterial, body as MeshInstance3D))
	return out


# --------------------------------------------------------------------------- debug

## The body fit a placement row is keyed by, so the debug editor never reads the rig itself.
func debug_body_fit_id(pony: Node3D) -> String:
	if not is_instance_valid(pony):
		return ""
	return IDENTITY.body_fit_id(pony)


func debug_can_dock(pony: Node) -> bool:
	return _parts != null and _parts.can_dock(pony)


func debug_can_seat(pony: Node) -> bool:
	return _parts != null and _parts.can_seat(pony)


func debug_tail_report() -> String:
	return _parts.tail_report() if _parts != null else ""


## Re-apply the live placement and reseat the tails after a debug edit.
func debug_placement_refresh() -> void:
	if _parts != null:
		_parts.apply_live()
		_parts.refresh_tails()


# --------------------------------------------------------------------------- lifecycle

func on_world(_host: Node) -> void:
	if _parts != null:
		_parts.refresh_all()
		_parts.apply_live()
		_parts.refresh_tails()


func on_world_closed() -> void:
	if _parts != null:
		_parts.player_host.on_world_closed()
		_parts.push_part()
	_garments.clear()
	_anon = null


func on_player(body: Node) -> void:
	if _parts == null:
		return
	_parts.player_host.on_player(body)
	_parts.push_part()


func shutdown() -> void:
	CHANGE.off_changed(Callable(self, "_on_config_changed"))
	if _parts != null:
		_parts.clear()
		_parts.player_host.on_world_closed()
	_parts = null
	_garments.clear()
	_anon = null


func _on_config_changed() -> void:
	if _parts == null:
		return
	_parts.player_host.refresh()
	_parts.push_part()
	_parts.refresh_all()
	_parts.apply_live()
	_parts.refresh_tails()


func _emit_status(text: String, seconds := 2.0) -> void:
	status.emit(text, seconds)


func _refresh_dock_color(pony: Node) -> void:
	if _parts != null:
		_parts.refresh_dock_color(pony)
