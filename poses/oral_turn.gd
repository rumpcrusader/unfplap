extends RefCounted
## The standing oral turn: root/facing mirror, opening/mouth anchor, style motion, kiss idle.

const Body := preload("res://mods/unfplap/body/body.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
## Her mouth anchor sits this far under her nose at the player's own size, scaled per act.
const ORAL_BELOW_NOSE_M := 0.03
const ORAL_ANCHOR_RATE := 0.8
const ORAL_STYLE_MIN_S := 3.5
const ORAL_STYLE_MAX_S := 8.0
const ORAL_STYLE_BLEND := 2.0
const ORAL_KISS_IDLE_MIN_S := 2.5
const ORAL_KISS_IDLE_MAX_S := 4.5
const ORAL_STYLES := [
	[Vector3(0.085, 0.16, 0.04), 1.0],
	[Vector3(0.05, 0.14, 0.26), 0.85],
	[Vector3(0.06, 0.08, 0.34), 0.75],
	[Vector3(0.03, 0.08, 0.12), 1.6],
	[Vector3(0.1, 0.22, 0.1), 0.6],
]

## The pose bindings the driver reads: the pony, her live mouth and opening, and the soft kiss. They
## are held weakly, so the driver never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null

## True between `begin()` and `restore()`: the forward edge settles, the reverse edge restores.
var active := false
var forward := true
## The live values the session writes into the pose view each tick.
var facing := Basis.IDENTITY
var facing_amount := 0.0
var contact_target := Vector3.INF

## The auto-thrust pace the style sequence follows, written by the service from the live input.
var pace := 1.0

var _captured := false
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _from_basis := Basis.IDENTITY
var _opening := Vector3.INF
var _anchor := Vector3.INF
var _style: Array = ORAL_STYLES[0]
var _style_left := 0.0
var _now := Vector3.ZERO
var _speed := 1.0
var _clock := 0.0
var _side := 1.0
var _kiss_left := 0.0
var _pose_delta: Dictionary = {}


## Point the module at the pose bindings. The session binds once at construction and again when
## the Act hands over the filled record.
func bind(bindings: BINDINGS) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null


## Start the forward or reverse turn. The forward capture is the only read of the root, the facing,
## the opening and the mirrored target; a reverse edge reuses it.
func begin(is_forward: bool, view: Variant) -> bool:
	var mare := _bindings().body if _bindings() != null else null
	if mare == null or not mare.live():
		return false
	forward = is_forward
	active = true
	_kiss_left = 0.0
	if is_forward:
		_capture(mare)
	elif not _captured:
		_capture(mare)
		_to = _from
	if view != null:
		view.contact_target = _opening if _opening.is_finite() else Vector3.INF
	return _captured


func _capture(mare: Body) -> void:
	_from = mare.position()
	_from_basis = mare.basis().orthonormalized()
	_opening = _opening_point()
	var mouth := _mouth_point()
	if mouth.is_finite() and _opening.is_finite():
		var scale: Vector3 = mare.basis().get_scale()
		var local: Vector3 = mare.transform().affine_inverse() * mouth
		var turned: Basis = Basis(Vector3.UP, PI) * _from_basis
		var to: Vector3 = _opening - turned * (local * scale)
		_to = Vector3(to.x, _from.y, to.z)
	else:
		_to = _from
	_anchor = _opening
	_style = ORAL_STYLES[0]
	_style_left = 0.0
	_now = Vector3.ZERO
	_speed = 1.0
	_clock = 0.0
	_side = 1.0
	_captured = true


## Advance the turn from the edge weight: forward eases 0 -> 1, reverse walks the same clock back.
## The style motion writes the oral keys into both config sides.
func tick(delta: float, view: Variant, weight: float) -> void:
	var mare := _bindings().body if _bindings() != null else null
	if not active or not _captured or mare == null or not mare.live():
		return
	var eased := smoothstep(0.0, 1.0, clampf(weight, 0.0, 1.0))
	if not forward:
		eased = 1.0 - eased
	facing = Basis(Vector3.UP, PI * eased) * _from_basis
	facing_amount = eased
	mare.set_position(_from.lerp(_to, eased))
	var mouth := _mouth_point()
	var mouth_contact := view != null and str(view.contact_kind) == "mouth"
	if forward and mouth_contact and eased >= 0.999:
		_anchor = _anchor_step(_anchor, mouth, _opening, 1.0, true, ORAL_ANCHOR_RATE, delta)
	else:
		_anchor = _opening
	if forward and (mouth_contact or eased < 0.999):
		_motion_tick(delta)
	if forward and mouth_contact:
		_kiss_tick(delta)
	else:
		_kiss_left = 0.0
	if view == null:
		return
	view.facing = facing
	view.facing_amount = facing_amount
	view.contact_target = _anchor if _anchor.is_finite() else mouth
	_write_keys(view)


## Drop the mouth contact but keep the turned frame and neck pose. Stop the kiss timer and aim
## the contact back at the opening, without restoring the capture.
func release_contact(view: Variant) -> void:
	_kiss_left = 0.0
	_anchor = _opening
	if view != null and _opening.is_finite():
		view.contact_target = _opening


## Put the captured root and facing back and erase the oral keys once. All three exit routes
## call it, and a repeat call changes nothing.
func restore(view: Variant) -> void:
	var mare := _bindings().body if _bindings() != null else null
	if _captured and mare != null and mare.live():
		mare.set_position(_from)
		var scale: Vector3 = mare.basis().get_scale()
		mare.set_basis(_from_basis.scaled(scale))
	if view != null:
		_erase_keys(view)
		view.facing = Basis.IDENTITY
		view.facing_amount = 0.0
		view.contact_target = Vector3.INF
	active = false
	forward = true
	_captured = false
	_anchor = Vector3.INF
	_opening = Vector3.INF
	_from = Vector3.ZERO
	_to = Vector3.ZERO
	_from_basis = Basis.IDENTITY
	_kiss_left = 0.0
	_pose_delta.clear()
	facing = Basis.IDENTITY
	facing_amount = 0.0
	contact_target = Vector3.INF


## Clear the live state without moving the pony. `begin()` calls it before a fresh act, after the
## one act exit restored the capture.
func reset() -> void:
	active = false
	forward = true
	_captured = false
	_from = Vector3.ZERO
	_to = Vector3.ZERO
	_from_basis = Basis.IDENTITY
	_opening = Vector3.INF
	_anchor = Vector3.INF
	_style = ORAL_STYLES[0]
	_style_left = 0.0
	_now = Vector3.ZERO
	_speed = 1.0
	_clock = 0.0
	_side = 1.0
	_kiss_left = 0.0
	_pose_delta.clear()
	facing = Basis.IDENTITY
	facing_amount = 0.0
	contact_target = Vector3.INF


## Re-apply the live keys after the target snapshot refreshed. A live settings edit replaces that
## config, so an edge would otherwise lose one frame of the delta.
func write_config(view: Variant) -> void:
	if active and view != null:
		_write_keys(view)


## The mouth anchor after one tick: the opening holds while she turns or the contact is released;
## the live mouth is followed once the turn settles.
static func _anchor_step(anchor: Vector3, mouth: Vector3, opening: Vector3, mix: float,
		active_now: bool, rate: float, delta: float) -> Vector3:
	if not opening.is_finite():
		return anchor
	if not active_now:
		if not anchor.is_finite():
			return opening
		return opening.lerp(anchor, clampf(mix, 0.0, 1.0))
	if mix < 1.0 or not mouth.is_finite():
		return opening
	if not anchor.is_finite():
		return mouth
	return anchor.lerp(mouth, 1.0 - exp(-maxf(rate, 0.0) * delta))


func _motion_tick(delta: float) -> void:
	_style_left -= delta
	if _style_left <= 0.0:
		_style_left = randf_range(ORAL_STYLE_MIN_S, ORAL_STYLE_MAX_S)
		_style = ORAL_STYLES.pick_random()
		_side = -_side
	var blend := 1.0 - exp(-delta * ORAL_STYLE_BLEND)
	_now = _now.lerp(_style[0], blend)
	_speed = lerpf(_speed, float(_style[1]), blend)
	_clock = fposmod(_clock + delta * maxf(0.8, pace) * _speed, 16.0)
	var turn := TAU * _clock
	_pose_delta["oral_pitch"] = cos(turn) * _now.y
	_pose_delta["oral_yaw"] = sin(turn * 0.5) * _now.z + _side * _now.z * 0.5
	_pose_delta["oral_roll"] = sin(turn * 0.5 + 1.1) * _now.z * 0.6


func _kiss_tick(delta: float) -> void:
	if _kiss_left <= 0.0:
		_kiss_left = randf_range(ORAL_KISS_IDLE_MIN_S, ORAL_KISS_IDLE_MAX_S)
		return
	_kiss_left -= delta
	if _kiss_left > 0.0:
		return
	_kiss_left = randf_range(ORAL_KISS_IDLE_MIN_S, ORAL_KISS_IDLE_MAX_S)
	if _bindings() != null and _bindings().body_session != null:
		_bindings().body_session.presentation().mouth_kiss()


func _write_keys(view: Variant) -> void:
	var pitch := float(_pose_delta.get("oral_pitch", 0.0))
	var yaw := float(_pose_delta.get("oral_yaw", 0.0))
	var roll := float(_pose_delta.get("oral_roll", 0.0))
	_put_key(view.from_config, "oral_pitch", pitch)
	_put_key(view.from_config, "oral_yaw", yaw)
	_put_key(view.from_config, "oral_roll", roll)
	if not is_same(view.to_config, view.from_config):
		_put_key(view.to_config, "oral_pitch", pitch)
		_put_key(view.to_config, "oral_yaw", yaw)
		_put_key(view.to_config, "oral_roll", roll)


func _erase_keys(view: Variant) -> void:
	_erase_from(view.from_config)
	if not is_same(view.to_config, view.from_config):
		_erase_from(view.to_config)


func _put_key(config: Variant, key: String, value: float) -> void:
	if config is Dictionary:
		(config as Dictionary)[key] = value


func _erase_from(config: Variant) -> void:
	if not config is Dictionary:
		return
	var data := config as Dictionary
	data.erase("oral_pitch")
	data.erase("oral_yaw")
	data.erase("oral_roll")


## Her live mouth point: just under her nose at the player's size scale; INF when she or her nose
## cannot answer, so the turn keeps the opening as its anchor.
func _mouth_point() -> Vector3:
	var mare := _bindings().body if _bindings() != null else null
	if mare == null:
		return Vector3.INF
	var face := mare.face()
	if face == null:
		return Vector3.INF
	var scale: float = float(_bindings().camera.size_scale) if _bindings().camera != null else 1.0
	var value := face.mouth_point(ORAL_BELOW_NOSE_M * scale)
	return value if value.is_finite() else Vector3.INF


## Her live opening point, or INF when the anatomy stage has not written one.
func _opening_point() -> Vector3:
	if _bindings() == null or _bindings().anatomy_stage == null:
		return Vector3.INF
	var value: Vector3 = _bindings().anatomy_stage.opening()
	return value if value.is_finite() else Vector3.INF
