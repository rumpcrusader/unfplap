extends RefCounted
## The smack swing, impact and pack-sound swap; the target comes from `smack_target.gd`.

const HT := preload("res://mods/unfplap/act/hands/types.gd")
const SMACK_AUDIO := preload("res://mods/unfplap/shared/smack_cues.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const ARBITER := preload("res://mods/unfplap/act/hands/arbiter.gd")
const Body := preload("res://mods/unfplap/body/body.gd")

const SMACK_COOLDOWN_MS := 200
const SMACK_SWING_SECONDS := 0.20
const SMACK_CONTACT_PHASE := 0.45
const SMACK_RAISE_MIN_S := 0.12
const SMACK_RAISE_MAX_S := 0.30
const SMACK_STRIKE_MIN_S := 0.06
const SMACK_STRIKE_MAX_S := 0.20
const SMACK_RAISE_BACK_M := 0.05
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


## The part, held weakly: it owns this module, so a strong link back would be a cycle.
var _hands_ref: WeakRef = null
## The one claim record the hands part shares with the actions.
var _arbiter: ARBITER = null
## The stable body the swing marks; kept across a reset so the sound can be put back.
var _body: Body = null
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
## The presentation the swing was started with; the act resolves it once per smack.
var _presentation: MODEL.SmackPresentation = MODEL.SmackPresentation.new()
var _last_ms := -10000
var _streams: Array[AudioStream] = []
var _stream_last := -1
var _sound_installed := false


func _init(hands: HANDS = null, arbiter: ARBITER = null) -> void:
	_hands_ref = weakref(hands) if hands != null else null
	_arbiter = arbiter if arbiter != null else ARBITER.new()


## The part, or null once it has released this module.
func _hands() -> HANDS:
	return _hands_ref.get_ref() as HANDS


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


func begin(frame: HT.Frame, side: MODEL.Side, index: int, at: Vector3, from_frame: Transform3D,
		target: Transform3D, outward: Vector3, from_coat: bool, standing: bool,
		presentation: MODEL.SmackPresentation, now: int) -> void:
	_presentation = presentation if presentation != null else MODEL.SmackPresentation.new()
	_index = index
	_at = at
	_side = side
	_from = from_frame
	_to = target
	_contact = target
	_outward = outward.normalized()
	_rest = from_frame
	_from_coat = from_coat
	_standing = standing
	_started = now
	_last_ms = now
	_impact_done = false
	_active = true
	_body = frame.body
	_arbiter.set_smack(side)
	if standing:
		_start_standing(frame)
	else:
		_phase = SMACK_PHASE_NONE


## One fixed step of the swing; the impact's one-shot output lands on the frame it happens on.
func tick(frame: HT.Frame) -> void:
	if not _active:
		return
	if _side == MODEL.Side.NONE:
		_clear_state()
		return
	var hands := _hands()
	if hands == null or not hands.can_hold():
		_end_swing()
		return
	if frame.body != null:
		_body = frame.body
	if _standing:
		_phase_tick(frame)
		return
	var phase := clampf(float(Time.get_ticks_msec() - _started)
		/ (SMACK_SWING_SECONDS * 1000.0), 0.0, 1.0)
	var arc := sin(phase * PI)
	var blend := _from.interpolate_with(_to, arc)
	hands.hold(_side, blend)
	if not _impact_done and phase >= SMACK_CONTACT_PHASE:
		_impact_done = true
		_impact(frame)
	if phase >= 1.0:
		_end_swing()


## A targetless fallback still starts the cooldown, so a refused target cannot be spammed.
func instant(frame: HT.Frame, index: int, at: Vector3) -> void:
	_last_ms = Time.get_ticks_msec()
	if frame.body != null:
		_body = frame.body
	_impact_at(frame, index, at)


func cancel() -> void:
	_end_swing()


func reset() -> void:
	_end_swing()
	_restore_sound()


func _start_standing(frame: HT.Frame) -> void:
	_rest = _from
	if _from_coat:
		_raised = raise_frame(_contact, _outward, _raise_m(frame),
			SMACK_RAISE_BACK_M * frame.scale, _back_dir(frame), _pitch_deg())
	else:
		_raised = swing_raise_frame(_contact, _outward, _back_dir(frame), _raise_m(frame),
			_pitch_deg())
	var distance := _from.origin.distance_to(_raised.origin)
	_raise_seconds = clampf(distance / _raise_speed(), SMACK_RAISE_MIN_S, SMACK_RAISE_MAX_S)
	var return_distance := _raised.origin.distance_to(_contact.origin)
	_strike_seconds = clampf(return_distance / _return_speed(), SMACK_STRIKE_MIN_S,
		SMACK_STRIKE_MAX_S)
	_phase = SMACK_PHASE_RAISE
	_phase_started = Time.get_ticks_msec()


func _phase_tick(frame: HT.Frame) -> void:
	var now := Time.get_ticks_msec()
	var elapsed := float(now - _phase_started) / 1000.0
	var hands := _hands()
	match _phase:
		SMACK_PHASE_RAISE:
			var t := clampf(elapsed / maxf(_raise_seconds, 0.001), 0.0, 1.0)
			var blend := raise_blend(_from, _raised, _back_dir(frame), t)
			hands.hold(_side, blend)
			if t >= 1.0:
				_phase = SMACK_PHASE_STRIKE
				_phase_started = now
		SMACK_PHASE_STRIKE:
			var t := clampf(elapsed / maxf(_strike_seconds, 0.001), 0.0, 1.0)
			var blend := strike_blend(_raised, _contact, t)
			hands.hold(_side, blend)
			if t >= 1.0:
				hands.hold(_side, _contact)
				_impact(frame)
				_phase = SMACK_PHASE_CONTACT
				_phase_started = now
		SMACK_PHASE_CONTACT:
			hands.hold(_side, _contact)
			if elapsed >= SMACK_CONTACT_HOLD_SECONDS:
				_phase = SMACK_PHASE_RECOVER
				_phase_started = now
		SMACK_PHASE_RECOVER:
			var t := clampf(elapsed / maxf(SMACK_REST_RETURN_SECONDS, 0.001), 0.0, 1.0)
			var blend := recover_blend(_contact, _rest, t)
			hands.hold(_side, blend)
			if t >= 1.0:
				_end_swing()


## The one exit: drop this hand's hold, then clear every field the swing owns.
func _end_swing() -> void:
	var side := _side
	_clear_state()
	if side == MODEL.Side.NONE:
		return
	var hands := _hands()
	if hands != null:
		hands.release_hold(side)


func _clear_state() -> void:
	_active = false
	_side = MODEL.Side.NONE
	_index = 0
	_at = Vector3.INF
	_started = 0
	_impact_done = false
	_phase = SMACK_PHASE_NONE
	_phase_started = 0
	_from = Transform3D.IDENTITY
	_to = Transform3D.IDENTITY
	_contact = Transform3D.IDENTITY
	_raised = Transform3D.IDENTITY
	_rest = Transform3D.IDENTITY
	_outward = Vector3.UP
	_from_coat = false
	_standing = false
	_arbiter.set_smack(MODEL.Side.NONE)


func _impact(frame: HT.Frame) -> void:
	_impact_at(frame, _index, _at)


func _impact_at(frame: HT.Frame, index: int, at: Vector3) -> void:
	var view: Variant = _flank_view()
	if view == null or not view.impact_ready():
		return
	_install_sound()
	view.impact_quiet(index, at, SMACK_IMPACT_STRENGTH)
	frame.impact = true
	frame.touch_kind = "smack"


## The stock flank view of the presented body, or null outside an act.
func _flank_view() -> Variant:
	return _body.physical().flank() if _body != null else null


func _back_dir(frame: HT.Frame) -> Vector3:
	var body := frame.body
	if body == null or not body.live():
		return Vector3.BACK
	var back: Vector3 = body.basis().z.normalized()
	back -= _outward * back.dot(_outward)
	if back.length_squared() < 0.0001:
		back = _contact.basis.z
	return back.normalized()


func _raise_m(frame: HT.Frame) -> float:
	return maxf(0.0, _presentation.raise_m) * frame.scale


func _pitch_deg() -> float:
	return _presentation.pitch_deg


func _raise_speed() -> float:
	return maxf(0.05, _presentation.raise_speed)


func _return_speed() -> float:
	return maxf(0.05, _presentation.return_speed)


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
	var view: Variant = _flank_view()
	if view == null:
		return
	_load_streams()
	if _streams.is_empty():
		_restore_sound()
		return
	var index := _next_stream(_streams.size())
	_sound_installed = view.install_sound(_streams[index], SMACK_AUDIO.VOLUME_DB,
		randf_range(SMACK_AUDIO.PITCH_MIN, SMACK_AUDIO.PITCH_MAX))


func _restore_sound() -> void:
	if not _sound_installed:
		return
	_sound_installed = false
	var view: Variant = _flank_view()
	if view != null:
		view.restore_sound()
