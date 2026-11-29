extends RefCounted
## The smack swing, impact and pack-sound swap; the target comes from `smack_target.gd`.

const SMACK_AUDIO := preload("res://mods/unfplap/shared/smack_cues.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const PORT := preload("res://mods/unfplap/act/hands/port.gd")

const SMACK_COOLDOWN_MS := 200
const SMACK_SWING_SECONDS := 0.20
const SMACK_CONTACT_PHASE := 0.45
const SMACK_RAISE_SPEED_M_S := 2.0
const SMACK_RAISE_MIN_S := 0.12
const SMACK_RAISE_MAX_S := 0.30
const SMACK_RETURN_SPEED_M_S := 6.0
const SMACK_STRIKE_MIN_S := 0.06
const SMACK_STRIKE_MAX_S := 0.20
const SMACK_RAISE_BACK_M := 0.05
const SMACK_ARC_M := 0.06
const SMACK_SWING_DOWN_RATIO := 0.55
const SMACK_SWING_OUT_RATIO := 0.15
const SMACK_CONTACT_HOLD_SECONDS := 0.03
const SMACK_REST_RETURN_SECONDS := 0.20
const SMACK_IMPACT_STRENGTH := 0.8
const SMACK_PHASE_NONE := 0
const SMACK_PHASE_RAISE := 1
const SMACK_PHASE_STRIKE := 2
const SMACK_PHASE_CONTACT := 3
const SMACK_PHASE_RECOVER := 4


## The stock player state restored when the act ends.
class SoundState extends RefCounted:
	var stream: AudioStream = null
	var volume_db := 0.0
	var pitch_scale := 1.0


## The coordinator, held weakly: it owns this module, so a strong link back would be a cycle.
var _host_ref: WeakRef = null
var _active := false
var _index := 0
var _at := Vector3.INF
var _side: MODEL.Side = MODEL.Side.NONE
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _started := 0
var _impact_done := false
var _phase := SMACK_PHASE_NONE
var _phase_started := 0
var _contact := Transform3D.IDENTITY
var _raised := Transform3D.IDENTITY
var _rest := Transform3D.IDENTITY
var _outward := Vector3.UP
var _raise_seconds := SMACK_RAISE_MIN_S
var _strike_seconds := 0.10
var _from_coat := false
var _standing := false
var _last_ms := -10000
var _streams: Array[AudioStream] = []
var _stream_last := -1
var _sound_restore: SoundState = null
var _sound_installed := false


func _init(port: PORT = null) -> void:
	_host_ref = weakref(port)


## The coordinator, or null once it has released this module.
func _host() -> PORT:
	return _host_ref.get_ref() as PORT


static func pitch_basis(straight: Basis, pitch_deg: float) -> Basis:
	if absf(pitch_deg) < 0.0001:
		return straight
	var axis := straight.x.normalized()
	if axis.length_squared() < 0.5:
		return straight
	var angle := deg_to_rad(absf(pitch_deg))
	var positive := straight.rotated(axis, angle)
	var negative := straight.rotated(axis, -angle)
	var positive_down := (-positive.z).y
	var negative_down := (-negative.z).y
	var down := positive if positive_down < negative_down else negative
	var up := negative if positive_down < negative_down else positive
	return down if pitch_deg > 0.0 else up


static func raise_frame(contact: Transform3D, outward: Vector3, raise_m: float,
		back_m: float, back: Vector3, pitch_deg: float) -> Transform3D:
	var normal := outward.normalized()
	if normal.length_squared() < 0.5:
		normal = Vector3.UP
	var rear := back.normalized()
	if rear.length_squared() < 0.5:
		rear = contact.basis.z
	return Transform3D(pitch_basis(contact.basis, pitch_deg),
		contact.origin + normal * raise_m + rear * back_m)


static func swing_raise_frame(contact: Transform3D, outward: Vector3, back: Vector3,
		raise_m: float, pitch_deg: float) -> Transform3D:
	var distance := raise_m
	var rear := back.normalized()
	if rear.length_squared() < 0.5:
		rear = contact.basis.z
	var normal := outward.normalized()
	if normal.length_squared() < 0.5:
		normal = contact.basis.x
	var origin := contact.origin + rear * distance \
		+ Vector3.DOWN * (distance * SMACK_SWING_DOWN_RATIO) \
		+ normal * (distance * SMACK_SWING_OUT_RATIO)
	return Transform3D(pitch_basis(contact.basis, pitch_deg), origin)


static func raise_blend(from: Transform3D, to: Transform3D, back: Vector3,
		t: float) -> Transform3D:
	var eased := smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0))
	var origin := from.origin.lerp(to.origin, eased) + back * sin(eased * PI)
	var basis := from.basis.slerp(to.basis, eased).orthonormalized()
	return Transform3D(basis, origin)


static func strike_blend(from: Transform3D, to: Transform3D, t: float) -> Transform3D:
	var clamped := clampf(t, 0.0, 1.0)
	var basis := from.basis.slerp(to.basis, pow(clamped, 2.0)).orthonormalized()
	return Transform3D(basis, from.origin.lerp(to.origin, pow(clamped, 3.0)))


static func recover_blend(from: Transform3D, to: Transform3D, t: float) -> Transform3D:
	return from.interpolate_with(to, smoothstep(0.0, 1.0, clampf(t, 0.0, 1.0)))


func can_start(now: int) -> bool:
	return not _active and now - _last_ms >= SMACK_COOLDOWN_MS


func active() -> bool:
	return _active


func owns_hand(side: MODEL.Side) -> bool:
	return _active and _side == side


func begin(side: MODEL.Side, index: int, at: Vector3, from_frame: Transform3D,
		target: Transform3D, outward: Vector3, from_coat: bool, standing: bool,
		now: int) -> void:
	_index = index
	_at = at
	_side = side
	_from = from_frame
	_contact = target
	_outward = outward.normalized()
	_rest = from_frame
	_from_coat = from_coat
	_standing = standing
	_started = now
	_last_ms = now
	_impact_done = false
	_active = true
	if standing:
		_start_standing()
	else:
		_phase = SMACK_PHASE_NONE


func tick(_delta: float) -> void:
	if not _active:
		return
	if _side == MODEL.Side.NONE:
		_active = false
		return
	var driver := _host().driver() if _host() != null else null
	if not is_instance_valid(driver):
		_end_swing()
		return
	if _standing:
		_phase_tick()
		return
	var phase := clampf(float(Time.get_ticks_msec() - _started)
		/ (SMACK_SWING_SECONDS * 1000.0), 0.0, 1.0)
	var arc := sin(phase * PI)
	var frame := _from.interpolate_with(_to, arc)
	_host().hold(_side, frame)
	if not _impact_done and phase >= SMACK_CONTACT_PHASE:
		_impact_done = true
		_impact()
	if phase >= 1.0:
		_end_swing()


func instant(index: int, at: Vector3) -> void:
	_impact_at(index, at)


func cancel() -> void:
	_end_swing()


func reset() -> void:
	_end_swing()
	_restore_sound()


func _start_standing() -> void:
	_rest = _from
	if _from_coat:
		var scale := _host().body_scale()
		_raised = raise_frame(_contact, _outward, _raise_m(),
			SMACK_RAISE_BACK_M * scale, _back_dir(), _pitch_deg())
	else:
		_raised = swing_raise_frame(_contact, _outward, _back_dir(), _raise_m(), _pitch_deg())
	var distance := _from.origin.distance_to(_raised.origin)
	_raise_seconds = clampf(distance / _raise_speed(), SMACK_RAISE_MIN_S, SMACK_RAISE_MAX_S)
	var return_distance := _raised.origin.distance_to(_contact.origin)
	_strike_seconds = clampf(return_distance / _return_speed(), SMACK_STRIKE_MIN_S,
		SMACK_STRIKE_MAX_S)
	_phase = SMACK_PHASE_RAISE
	_phase_started = Time.get_ticks_msec()


func _phase_tick() -> void:
	var now := Time.get_ticks_msec()
	var elapsed := float(now - _phase_started) / 1000.0
	match _phase:
		SMACK_PHASE_RAISE:
			var t := clampf(elapsed / maxf(_raise_seconds, 0.001), 0.0, 1.0)
			var frame := raise_blend(_from, _raised, _back_dir(), t)
			_host().hold(_side, frame)
			if t >= 1.0:
				_phase = SMACK_PHASE_STRIKE
				_phase_started = now
		SMACK_PHASE_STRIKE:
			var t := clampf(elapsed / maxf(_strike_seconds, 0.001), 0.0, 1.0)
			var frame := strike_blend(_raised, _contact, t)
			_host().hold(_side, frame)
			if t >= 1.0:
				_host().hold(_side, _contact)
				_impact()
				_impact_done = true
				_phase = SMACK_PHASE_CONTACT
				_phase_started = now
		SMACK_PHASE_CONTACT:
			_host().hold(_side, _contact)
			if elapsed >= SMACK_CONTACT_HOLD_SECONDS:
				_phase = SMACK_PHASE_RECOVER
				_phase_started = now
		SMACK_PHASE_RECOVER:
			var t := clampf(elapsed / maxf(SMACK_REST_RETURN_SECONDS, 0.001), 0.0, 1.0)
			var frame := recover_blend(_contact, _rest, t)
			_host().hold(_side, frame)
			if t >= 1.0:
				_finish()


func _finish() -> void:
	_host().release_hold(_side)
	_active = false
	_side = MODEL.Side.NONE
	_at = Vector3.INF
	_phase = SMACK_PHASE_NONE
	_from_coat = false


func _end_swing() -> void:
	if not _active:
		return
	if _side != MODEL.Side.NONE:
		_host().release_hold(_side)
	_active = false
	_side = MODEL.Side.NONE
	_at = Vector3.INF
	_impact_done = false
	_phase = SMACK_PHASE_NONE
	_from_coat = false
	_contact = Transform3D.IDENTITY
	_raised = Transform3D.IDENTITY
	_rest = Transform3D.IDENTITY
	_outward = Vector3.UP


func _impact() -> void:
	_impact_at(_index, _at)


func _impact_at(index: int, at: Vector3) -> void:
	var flank := _flank()
	if not is_instance_valid(flank):
		return
	_install_sound()
	var pony := _host().pony() if _host() != null else null
	if not is_instance_valid(pony) or not pony.has_signal("physical_reaction"):
		_host().flank_impact(index, at, SMACK_IMPACT_STRENGTH)
		_notify_jiggle()
		return
	var sig: Signal = pony.physical_reaction
	var links: Array = sig.get_connections()
	for link: Variant in links:
		var entry: Dictionary = link
		var callable: Variant = entry.get("callable")
		if callable is Callable and sig.is_connected(callable):
			sig.disconnect(callable)
	_host().flank_impact(index, at, SMACK_IMPACT_STRENGTH)
	for link: Variant in links:
		var entry: Dictionary = link
		var callable: Variant = entry.get("callable")
		if callable is Callable and not sig.is_connected(callable):
			sig.connect(callable)
	_notify_jiggle()
	_host().touch("smack")


func _notify_jiggle() -> void:
	_host().impact(SMACK_IMPACT_STRENGTH)


func _flank() -> Node:
	return _host().flank() if _host() != null else null


func _back_dir() -> Vector3:
	var pony := _host().pony() if _host() != null else null
	if not is_instance_valid(pony):
		return Vector3.BACK
	var back: Vector3 = pony.global_basis.z.normalized()
	back -= _outward * back.dot(_outward)
	if back.length_squared() < 0.0001:
		back = _contact.basis.z
	return back.normalized()


func _presentation() -> MODEL.SmackPresentation:
	return _host().presentation() if _host() != null else MODEL.SmackPresentation.new()


func _raise_m() -> float:
	return maxf(0.0, _presentation().raise_m) * _host().body_scale()


func _pitch_deg() -> float:
	return _presentation().pitch_deg


func _raise_speed() -> float:
	return maxf(0.05, _presentation().raise_speed)


func _return_speed() -> float:
	return maxf(0.05, _presentation().return_speed)


func _sound_player() -> AudioStreamPlayer3D:
	var flank := _flank()
	if not is_instance_valid(flank):
		return null
	var player: Variant = flank.get("sound")
	if not player is AudioStreamPlayer3D:
		player = flank.get_node_or_null("sound")
	return player if player is AudioStreamPlayer3D else null


func _load_streams() -> void:
	if not _streams.is_empty():
		return
	for path: String in SMACK_AUDIO.PATHS:
		var stream: Resource = load(path)
		if stream is AudioStream:
			_streams.append(stream)


func _next_stream(count: int) -> int:
	if count <= 1:
		return 0
	var index := randi() % count
	if index == _stream_last:
		index = (index + 1) % count
	_stream_last = index
	return index


func _install_sound() -> void:
	var player := _sound_player()
	if player == null:
		return
	_load_streams()
	if _streams.is_empty():
		_restore_sound()
		return
	if not _sound_installed:
		_sound_restore = SoundState.new()
		_sound_restore.stream = player.stream
		_sound_restore.volume_db = player.volume_db
		_sound_restore.pitch_scale = player.pitch_scale
		_sound_installed = true
	var index := _next_stream(_streams.size())
	player.stream = _streams[index]
	player.volume_db = SMACK_AUDIO.VOLUME_DB
	player.pitch_scale = randf_range(SMACK_AUDIO.PITCH_MIN, SMACK_AUDIO.PITCH_MAX)


func _restore_sound() -> void:
	if not _sound_installed:
		return
	_sound_installed = false
	var player := _sound_player()
	if player != null and _sound_restore != null:
		player.stream = _sound_restore.stream
		player.volume_db = _sound_restore.volume_db
		player.pitch_scale = _sound_restore.pitch_scale
	_sound_restore = null
