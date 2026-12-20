extends RefCounted
## The Act's input part: raw input in, act verbs out. One part per act; the node forwards its
## engine callbacks here and the states consume the verbs.
##
## The mouse thrust, the automatic stroke and the hand's wheel all feed one depth tracker, so
## scoring, intensity, pattern and presentation stay one path. The part never reaches into the Act
## states: it queues what the player did and the state asks for it.

const T := preload("res://mods/unfplap/act/types.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const ACT_CONTROL := preload("res://mods/unfplap/shared/act_control.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const THRUST := preload("res://mods/unfplap/act/readiness/thrust.gd")
const THRUST_STATE := preload("res://mods/unfplap/act/readiness/thrust_state.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ANATOMY_STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const BODY_SESSION := preload("res://mods/unfplap/act/body/session.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## Same hold length the game uses for bridal-carry initiation (interactor KEY_HOLD_SECONDS).
const HOLD_ACT_SECONDS := 0.35
## Keys the act samples every frame: the lean, the auto layer, the caress, the kiss and the act
## key. They are consumed but keep their pressed state, or the act's own controls would die.
const RAW_KEYS := [KEY_Q, KEY_W, KEY_E, KEY_A, KEY_S, KEY_D, KEY_Z, KEY_X, KEY_F]
## Keys that stay live during an act: typing, the game's talk turn, the pause menu and the game's
## save/settings/weather/debug F-keys.
const PASS_KEYS := [KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE, KEY_T,
	KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10,
	KEY_F11, KEY_F12]
## The one start per held kiss key and the cooldown after a kiss the act ended.
const KISS_RESTART_COOLDOWN_MS := 500


## Pure auto-thrust depth generator. Emits absolute depth only; the part feeds the delta into the
## same tracker as the mouse, so scoring, intensity, pattern and presentation stay identical.
class AutoStroke extends RefCounted:
	## Wheel bounds. Keep these equal to `config/api.gd`'s `auto_thrust.*` bounds.
	const PACE_MIN := 1.0
	const PACE_MAX := 3.75
	## One mouse-wheel notch while auto owns the stroke. Fixed: it is not a setting.
	const PACE_STEP := 0.25
	## Every auto stroke after the first starts `REVERSAL_HYSTERESIS` above the bottom, so the
	## minimum peak must still clear `THRUST_MIN_TRAVEL`; a lower peak would silently stop scoring.
	const DEPTH_MIN := 0.20
	const DEPTH_MAX := 1.0
	## Low-pass on the requested peak depth. The shape already eases the ends of a stroke; this only
	## keeps a mouse depth change from stepping the current depth in one frame. Once within
	## `DEPTH_SNAP` of the target the filter lands on it, so a full-depth peak reaches the exact
	## contact depth instead of approaching it forever.
	const DEPTH_SMOOTH_S := 0.18
	const DEPTH_SNAP := 0.001
	## Phase samples used to enter a running shape at the hand's depth without a jump.
	const PHASE_SAMPLES := 64
	## Every supported stroke waveform.
	const SHAPES := ["cosine", "thrust", "tease", "saw", "hold"]
	## Minimum band: `THRUST_MIN_TRAVEL` plus the hysteresis the next stroke loses at the bottom.
	## Anything narrower silently stops scoring.
	const MIN_BAND := 0.18

	var active := false
	var pace: float
	var min_depth: float
	var max_depth: float
	var shape: String

	var _low := 0.0
	var _amplitude := 0.9
	var _phase := 0.0
	var _depth := 0.0

	## Back to the act-start defaults.
	func reset(default_pace: float, default_depth: float, default_shape: String,
			default_min: float) -> void:
		active = false
		pace = clampf(default_pace, PACE_MIN, PACE_MAX)
		shape = default_shape
		min_depth = clampf(default_min, 0.0, DEPTH_MAX - MIN_BAND)
		max_depth = clampf(maxf(default_depth, min_depth + MIN_BAND), DEPTH_MIN, DEPTH_MAX)
		min_depth = clampf(min_depth, 0.0, max_depth - MIN_BAND)
		_low = min_depth
		_amplitude = max_depth - min_depth
		_phase = 0.0
		_depth = min_depth

	## Turn auto on from the hand's current depth instead of snapping to the cycle bottom. A peak
	## shallower than his current depth would jump him backwards, so the peak is raised to match.
	func begin(current_depth: float) -> void:
		active = true
		max_depth = clampf(maxf(max_depth, current_depth), DEPTH_MIN, DEPTH_MAX)
		min_depth = clampf(min_depth, 0.0, max_depth - MIN_BAND)
		var band := maxf(max_depth - min_depth, 0.001)
		var ratio := clampf((current_depth - min_depth) / band, 0.0, 1.0)
		_low = min_depth
		_amplitude = band
		_phase = phase_for(shape, ratio)
		_depth = clampf(current_depth, min_depth, max_depth)

	## Advance one frame and return the absolute depth to feed the tracker.
	func step(delta: float) -> float:
		if not active:
			return _depth
		var alpha := 1.0 - exp(-delta / maxf(DEPTH_SMOOTH_S, 0.001))
		_low = _settle(lerpf(_low, min_depth, alpha), min_depth)
		var top := max_depth - min_depth
		_amplitude = _settle(lerpf(_amplitude, top, alpha), top)
		var from_phase := _phase
		var advanced := from_phase + pace * delta
		_phase = fposmod(advanced, 1.0)
		var factor := wave(shape, _phase)
		if _crosses_peak(shape, from_phase, advanced):
			factor = 1.0
		_depth = clampf(_low + maxf(_amplitude, 0.0) * factor, 0.0, DEPTH_MAX)
		return _depth

	func stop() -> void:
		active = false

	func nudge_pace(amount: float) -> void:
		pace = clampf(pace + amount, PACE_MIN, PACE_MAX)

	## Raise or lower the peak. The band stays at least `MIN_BAND` wide by pushing the bottom down.
	func nudge_depth(amount: float) -> void:
		max_depth = clampf(max_depth + amount, maxf(DEPTH_MIN, min_depth + MIN_BAND), DEPTH_MAX)
		min_depth = minf(min_depth, max_depth - MIN_BAND)

	## Raise or lower the bottom. The band stays at least `MIN_BAND` wide by pushing the peak up.
	func nudge_min(amount: float) -> void:
		min_depth = clampf(min_depth + amount, 0.0, DEPTH_MAX - MIN_BAND)
		max_depth = maxf(max_depth, min_depth + MIN_BAND)

	## Next shape in `SHAPES`, wrapping. Used by the hold-X `Z` key.
	static func next_shape(name: String) -> String:
		var index := SHAPES.find(name)
		return SHAPES[(index + 1) % SHAPES.size()] if index >= 0 else SHAPES[0]

	## Live `Auto shape` change; the current cycle keeps its phase and continues in the new shape.
	func set_shape(name: String) -> void:
		if SHAPES.has(name):
			shape = name

	## The stroke waveform: 0 is the bottom, 0.5 the top, 1 the bottom again. Every shape starts and
	## ends at zero and stays in 0..1, so the tracker only sees a stroke's depth delta.
	static func wave(name: String, phase: float) -> float:
		var p := fposmod(phase, 1.0)
		match name:
			"thrust":
				return _stroke(p, 0.35)
			"tease":
				return _stroke(p, 0.65)
			"saw":
				return _saw(p)
			"hold":
				return _hold(p)
		return 0.5 - 0.5 * cos(TAU * p)

	## The phase span where a waveform is at its top: a single-point apex has equal ends, while
	## `hold` keeps a plateau.
	static func _peak_span(name: String) -> Vector2:
		match name:
			"thrust":
				return Vector2(0.35, 0.35)
			"tease":
				return Vector2(0.65, 0.65)
			"hold":
				return Vector2(0.30, 0.50)
		return Vector2(0.5, 0.5)

	## True when the forward phase arc from `from_phase` to `to_phase` covers the waveform's top.
	## Sampling the top explicitly keeps a physics frame from stepping over the apex, which would
	## leave a 100% stroke just short of the full-depth contact the body slap requires.
	static func _crosses_peak(name: String, from_phase: float, to_phase: float) -> bool:
		var span := _peak_span(name)
		if to_phase - from_phase >= 1.0:
			return true
		if to_phase <= 1.0:
			return to_phase >= span.x and from_phase < span.y
		return from_phase < span.y or to_phase - 1.0 >= span.x

	static func _settle(value: float, target: float) -> float:
		return target if absf(value - target) <= DEPTH_SNAP else value

	## One eased stroke. `duty` is the share of the cycle spent going in, so `thrust` drives in fast
	## and out slow, `tease` the other way, and 0.5 is the symmetric cosine.
	static func _stroke(phase: float, duty: float) -> float:
		var d := clampf(duty, 0.05, 0.95)
		if phase < d:
			return 0.5 - 0.5 * cos(PI * phase / d)
		return 0.5 + 0.5 * cos(PI * (phase - d) / (1.0 - d))

	## Constant speed in and out, abrupt at both ends. The least natural, the easiest to feel.
	static func _saw(phase: float) -> float:
		if phase < 0.5:
			return phase / 0.5
		return 1.0 - (phase - 0.5) / 0.5

	## Quick in, a short dwell at full depth, quick out.
	static func _hold(phase: float) -> float:
		if phase < 0.30:
			return 0.5 - 0.5 * cos(PI * phase / 0.30)
		if phase < 0.50:
			return 1.0
		return 0.5 + 0.5 * cos(PI * (phase - 0.50) / 0.50)

	## The cycle phase whose depth is closest to `ratio`. Numeric, so every shape can be entered at
	## the hand's depth without a jump. The first match wins, so it enters on the inward half.
	static func phase_for(name: String, ratio: float) -> float:
		var wanted := clampf(ratio, 0.0, 1.0)
		var best_distance := INF
		var best_phase := 0.0
		for i: int in PHASE_SAMPLES:
			var p := float(i) / float(PHASE_SAMPLES)
			var distance := absf(wave(name, p) - wanted)
			if distance < best_distance:
				best_distance = distance
				best_phase = p
		return best_phase


## Pure hold-X layer: the part feeds it the key state each frame and applies the returned actions.
## The keys are positional and follow the order of the layer's rows on screen; a press steps once
## and then repeats while it stays held. A press that opened the layer is never a toggle, so a slow
## release cannot surprise the player.
class AutoPanel extends RefCounted:
	const HOLD_S := 0.28
	const GRACE_S := 0.28
	## First repeat after this delay, then one step this often while the key is held.
	const REPEAT_DELAY_S := 0.4
	const REPEAT_RATE_S := 0.08
	## One step of each adjustment. Depth is a share of the reach; pace matches the wheel notch.
	const DEPTH_STEP := 0.05
	const PACE_STEP := 0.25
	## Actions, in key order. The part maps each to its generator call.
	const ACTIONS := ["min_up", "min_down", "max_up", "max_down", "pace_up", "pace_down", "shape_next"]
	const KEY_COUNT := 7

	var open := false

	var _held_s := 0.0
	var _was_down := false
	var _opened := false
	var _grace_left := 0.0
	var _key_down: Array[bool] = []
	var _key_repeat: Array[float] = []

	func _init() -> void:
		reset()

	func reset() -> void:
		open = false
		_held_s = 0.0
		_was_down = false
		_opened = false
		_grace_left = 0.0
		_key_down = []
		_key_repeat = []
		_key_down.resize(KEY_COUNT)
		_key_repeat.resize(KEY_COUNT)
		for i: int in KEY_COUNT:
			_key_down[i] = false
			_key_repeat[i] = 0.0

	## One frame. `x_down` is the hold key, `keys` the layer keys in `ACTIONS` order. `allow_open`
	## is false while auto is off: the tap still toggles, but there is nothing to adjust.
	func tick(delta: float, x_down: bool, keys: Array[bool], allow_open: bool) -> Array[String]:
		var actions: Array[String] = []
		if x_down:
			if not _was_down:
				_held_s = 0.0
				_grace_left = 0.0
			_held_s += delta
			if allow_open and _held_s >= HOLD_S:
				open = true
				_opened = true
		elif _was_down:
			_held_s = 0.0
			if open:
				_grace_left = GRACE_S
			elif not _opened:
				actions.append("toggle")
			_opened = false
		_was_down = x_down
		if not open:
			return actions
		if not x_down:
			_grace_left = maxf(0.0, _grace_left - delta)
		for i: int in KEY_COUNT:
			var down := false
			if i < keys.size():
				down = keys[i]
			if not down:
				_key_down[i] = false
				_key_repeat[i] = 0.0
				continue
			if not _key_down[i]:
				_key_down[i] = true
				_key_repeat[i] = REPEAT_DELAY_S
				actions.append(ACTIONS[i])
				continue
			_key_repeat[i] -= delta
			while _key_repeat[i] <= 0.0:
				_key_repeat[i] += REPEAT_RATE_S
				actions.append(ACTIONS[i])
		if not x_down and _grace_left <= 0.0:
			open = false
		return actions


## The live pose read model and the typed handles the decode reads: the camera's lean and free
## look, his live shaft and the body session's kiss latch. The viewport is where a raw event is
## marked handled.
var _view: POSE_VIEW = null
var _camera: CAMERA = null
## His live anatomy, through the act's own stage: the shaft scale the depth mirror uses.
var _stage: ANATOMY_STAGE = null
## The act's body session, read for the kiss latch only; null before the body is built.
var _body: BODY_SESSION = null
## The player's stable body handle: the seated hold, the movement hold and their release.
var _player: PLAYER_BODY = null


## The body's kiss latch or its stock release; false outside an act or before the session is built.
func _kiss_shown() -> bool:
	if _body == null:
		return false
	return _body.kiss_shown() or _body.kiss_active()

var _viewport: Viewport = null
## The Act's state name, pushed by the Act node; the frame's phase word and the hold policy read it.
## The empty name means the act is already running.
var _phase := ""
var _phase_set := false
var _climaxes := 0
## The Act's last frame said the live state is in its climax phase.
var _climax := false
var _suspended := false
## The VR right primary reads as the act-key hold; the VR module pushes it.
var _vr_hold := false
## Another mod holds the live depth: the mouse and generated stroke park while the state drives it.
var _depth_hold := false

## The act clock the depth tracker reads, advanced by `poll`.
var _clock := 0.0
## The depth mirror the mouse conversion and the auto entry read. Readiness keeps the scoring
## tracker; this one is fed the same moves so the two depths stay the same sequence.
var _thrust: THRUST_STATE = THRUST_STATE.new()
## The signed depth-share move since the state last read it. The mouse and the auto stroke both
## add here, so readiness receives one kind of value from both.
var _move := 0.0
## The one-shot verbs the state consumes.
var _smack := false
var _cancel := false
var _hold := false
var _command := ""
## One Z press advances the bed pose cycle; the state reads it once.
var _pose_cycle := false
var _kiss: T.KissIntent = null
var _look := Vector2.ZERO

## The act-key hold. The latch belongs to one live act: a tap does nothing, and a held key cannot
## fire twice until it is released. A body swap drops it.
var _act_hold := 0.0
var _act_hold_ready := false
var _act_hold_fired := false
## The kiss key's one start per hold, the latched side and the cooldown after a kiss.
var _kiss_used := false
var _kiss_ready_at := 0
var _kiss_side := 0.0

## The automatic stroke: the readout, the generator and the hold-X layer.
var _auto := T.AutoReadout.new()
var _generator := AutoStroke.new()
var _panel := AutoPanel.new()
## Reused each fixed step; the layer's seven positional key states.
var _panel_keys: Array[bool] = [false, false, false, false, false, false, false]
var _started := false

## The movement hold.
var _movement_held := false


func _init(player: PLAYER_BODY = null) -> void:
	_player = player


## Bind the typed handles the decode reads and open the act's input state. Any handle may arrive
## null; a part without them still decodes the mouse and the keys, it only loses the live
## presentation reads.
func bind(view: POSE_VIEW = null, camera: CAMERA = null, stage: ANATOMY_STAGE = null) -> void:
	if view != null:
		_view = view
	if camera != null:
		_camera = camera
	if stage != null:
		_stage = stage
	if not _started:
		start_act()
	_thrust.frame(_shaft_length(), _pose_family())


## Bind the act's body session, the kiss latch's one owner. The Act builds it after the parts, so
## the handle lands here.
func bind_body(session: BODY_SESSION) -> void:
	_body = session


## One new act: the band, the pace and the shape begin from the shipped settings, off and closed.
func start_act() -> void:
	_clock = 0.0
	_thrust.reset()
	_move = 0.0
	_smack = false
	_cancel = false
	_hold = false
	_command = ""
	_pose_cycle = false
	_kiss = null
	_look = Vector2.ZERO
	_auto.on = false
	_auto.active = false
	_depth_hold = false
	_generator.reset(C.pace, C.max_depth, C.curve, C.min_depth)
	_panel.reset()
	_sync_auto()
	_reset_hold()
	_kiss_used = false
	_kiss_ready_at = 0
	_started = true


## The act is ending: stop the stroke, close the layer and give the movement back. The seated stand-up
## hold needs no teardown here: no writer owns it past the act's last poll.
func stop() -> void:
	_auto.on = false
	_auto.active = false
	_depth_hold = false
	_generator.stop()
	_panel.reset()
	_sync_auto()
	_release_movement()
	_reset_hold()
	_started = false


## The Act's state name; the hold policy and the key consumption read it.
func set_phase(name: String) -> void:
	if _phase_set and _phase == name:
		return
	_phase = name
	_phase_set = true


## Her climax count, so the act-key hold knows afterglow from cancel. It is the live count, not the
## limit, and the Act pushes it every step.
func set_climaxes(count: int) -> void:
	if _climaxes == count:
		return
	_climaxes = count


## A body swap suspends the act; the hold, the layer, the kiss and the stroke stop until resume.
func set_suspended(value: bool) -> void:
	if _suspended == value:
		return
	_suspended = value
	if value:
		_reset_hold()


## The VR module's right primary, read as the act-key hold.
func set_vr_hold(value: bool) -> void:
	_vr_hold = value


## Park the mouse and the generated stroke while another mod holds the live depth; auto stays on
## and resumes from its parked phase when the hold releases.
func set_depth_hold(value: bool) -> void:
	_depth_hold = value


## The viewport the raw decode marks handled through; without it `event()` only reports.
func bind_viewport(viewport: Viewport) -> void:
	_viewport = viewport


## The world's root viewport, when the Act did not bind one; the part still marks its own keys
## handled so the game and other mods do not see them.
func _viewport_or_root() -> Viewport:
	if _viewport != null and _viewport.is_inside_tree():
		return _viewport
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		_viewport = (loop as SceneTree).root
	return _viewport


func poll(dt: float) -> void:
	if not _started:
		start_act()
	_clock += maxf(0.0, dt)
	_hold_seated_q()
	_hold_movement()
	_keep_mouse_captured()
	if _paused():
		return
	_hold_act_tick(dt)
	if _suspended:
		return
	_auto_layer_tick(dt)
	_kiss_tick()
	_auto_advance(dt)

## The fixed step: the scene facts the verbs gate on, then the one poll that owns the act's keys.
## The caress keys, lean, mouse capture and auto freeze stay live reads for the parts that need
## them; nothing is copied into another record.
func step(dt: float, climax: bool, shaft_length: float, family: String) -> void:
	_climax = climax
	_thrust.frame(shaft_length, family)
	poll(dt)


## The raw caress keys, read by the hands on their own tick.
func caress_left() -> bool:
	return Input.is_physical_key_pressed(KEY_A)


func caress_right() -> bool:
	return Input.is_physical_key_pressed(KEY_D)


## The raw lean pair, the mouse capture and the auto layer's key freeze.
func lean() -> Vector2:
	return _lean_vector()


func mouse_captured() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED


func frozen() -> bool:
	return auto_panel_open()


## One raw input event while the act is live. Returns true when the act consumed it; the caller may
## mark it handled itself, and `bind_viewport` makes the part do it too.
func event(event_in: InputEvent) -> bool:
	if _paused() or WORLD.menu_panel_open():
		return false
	if _debug_wheel_holds():
		return false
	if event_in is InputEventMouseButton:
		var button := event_in as InputEventMouseButton
		if C.debug_mode and button.button_index == MOUSE_BUTTON_MIDDLE:
			return false
		return _mouse_button(button)
	if event_in is InputEventMouseMotion:
		return _mouse_motion(event_in as InputEventMouseMotion)
	if not event_in is InputEventKey:
		return false
	var key := event_in as InputEventKey
	if not key.pressed or key.echo:
		return false
	if _text_focus():
		return false
	return _act_key(key)


## The debug wheel's middle hold owns input while it is down: the act sees `_input` before the
## entry that opens the wheel, so it yields the gesture or the wheel never opens. Middle has no
## act meaning, and the held frame must not reach the act's thrust or free look.
func _debug_wheel_holds() -> bool:
	return C.debug_mode and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)


## The signed depth-share move since the last read: what readiness applies to its one tracker.
func take_stroke() -> float:
	var value := _move
	_move = 0.0
	return value


## One smack landed; the right mouse button and G both queue it.
func take_smack() -> bool:
	var value := _smack
	_smack = false
	return value


## The act-key hold completed. The state reads it once per frame.
func end_hold() -> bool:
	var value := _hold
	_hold = false
	return value


## The act-key hold cancelled the act: she has had no climax, or the entrance is still running.
func cancel() -> bool:
	var value := _cancel
	_cancel = false
	return value


## Queue one discrete pose/anatomy command from a caller that is not a raw key (the VR hands).
func request_command(command_id: String) -> bool:
	if command_id.is_empty():
		return false
	_command = command_id
	return true


## One discrete pose/anatomy command (`hole`, `oral`, `end`), or "" when none.
func take_command() -> String:
	var value := _command
	_command = ""
	return value


## One Z press this step asked for the next bed pose.
func take_pose_cycle() -> bool:
	var value := _pose_cycle
	_pose_cycle = false
	return value


## One kiss decision the state applies; start and stop are exclusive and one-shot. Null means the
## player is not asking for anything this frame.
func take_kiss() -> T.KissIntent:
	var value := _kiss
	_kiss = null
	return value


## The debug free look's motion since the last read, or zero.
func take_look() -> Vector2:
	var value := _look
	_look = Vector2.ZERO
	return value


## The live automatic-stroke read model, the same instance every call.
func auto_readout() -> T.AutoReadout:
	return _auto


## True while the hold-X auto settings layer is open.
func auto_panel_open() -> bool:
	return _auto.panel_open


## True while the debug free look owns the camera; the mouse thrust is off.
func free_look_active() -> bool:
	return _camera != null and _camera.free_look_active()


## The raw lean keys as (side, forward). This part is the only reader of the act's own keys, so the
## camera consumes the pair off the frame instead of sampling them itself.
static func _lean_vector() -> Vector2:
	var side := 0.0
	if Input.is_physical_key_pressed(KEY_Q):
		side -= 1.0
	if Input.is_physical_key_pressed(KEY_E):
		side += 1.0
	var forward := 0.0
	if Input.is_action_pressed("move_forward"):
		forward -= 1.0
	if Input.is_action_pressed("move_back"):
		forward += 1.0
	return Vector2(side, forward)


## Switch the automatic stroke on or off from the hand's current depth.
func toggle_auto() -> void:
	if not _active():
		return
	_auto_toggle(_thrust.depth)


## The phase helper the hold policy and the key consumption read. The empty name is a running act.
func _phase_name() -> String:
	return _phase if not _phase.is_empty() else "Progress"


## True where the act scores a stroke and accepts the continuous keys.
func _active() -> bool:
	return _phase_name() == "Progress"


## True during Progress's climax phase, as the Act's last frame reported it.
func _is_climax() -> bool:
	return _climax


func _pose_family() -> String:
	return str(_view.family) if _view != null else ""


func _mouth_contact() -> bool:
	return _view != null and str(_view.contact_kind) == "mouth"


## His visible shaft length in metres, through the act's anatomy node when it is live.
func _shaft_length() -> float:
	var anon := _stage.anon() if _stage != null else null
	return anon.shaft_length_m() if anon != null else 0.0


## The mouse's vertical travel as hip travel. Readiness owns the depth clamp at the tracker.
func _mouse_thrust(relative_y: float) -> void:
	if _depth_hold:
		return
	_thrust.frame(_shaft_length(), _pose_family())
	var before := _thrust.depth
	var metres := THRUST.pixels_to_metres(relative_y, C.pixels_per_cm, C.orientation == "up")
	_thrust.set_penetration(_thrust.penetration_m + metres, _clock)
	_thrust.sync_penetration()
	_move += _thrust.depth - before


## One auto frame: the generated movement through the same tracker as the mouse.
func _auto_advance(delta: float) -> void:
	if not _auto.on or not _active():
		return
	if _depth_hold:
		return
	var before := _thrust.depth
	var next := _generator.step(delta)
	_sync_auto()
	var movement := next - before
	if is_zero_approx(movement):
		return
	_thrust.move(movement, _clock)
	_thrust.sync_penetration()
	_move += _thrust.depth - before


## The act key is a deliberate hold, matching the game's 0.35 s bridal-carry hold. The latch is
## dropped between acts and on a body swap, so a key still down from the last act cannot fire.
func _hold_act_tick(delta: float) -> void:
	if _suspended:
		_reset_hold()
		return
	var phase := _phase_name()
	if phase not in ["Start", "Progress", "Afterglow"]:
		_reset_hold()
		return
	var held := _act_key_held() or _vr_hold
	if not held:
		_reset_hold()
		_act_hold_ready = true
		return
	if not _act_hold_ready:
		return
	_act_hold += delta
	if _act_hold < HOLD_ACT_SECONDS or _act_hold_fired:
		return
	_act_hold_fired = true
	var climaxes := _hold_climaxes()
	if phase == "Afterglow" or (phase == "Progress" and _is_climax()) or climaxes > 0:
		_hold = true
	elif _phase_set:
		_cancel = true
	else:
		# No phase was pushed: the states own the climax policy, so the hold reads as the afterglow
		# key rather than cancelling an act the part cannot see.
		_hold = true


## Her live climax count, pushed by the Act every step.
func _hold_climaxes() -> int:
	return _climaxes


func _reset_hold() -> void:
	_act_hold = 0.0
	_act_hold_ready = false
	_act_hold_fired = false


## Hold X for the auto settings layer: this samples the physical keys; the layer owns the policy
## and the actions.
func _auto_layer_tick(delta: float) -> void:
	if not _active():
		return
	_auto_layer_step(delta, Input.is_physical_key_pressed(KEY_X))


## One layer step from the sampled X state. The idle path still runs the panel so an X release
## can return its tap toggle, but it skips the seven action-key reads the layer cannot use.
func _auto_layer_step(delta: float, x_down: bool) -> void:
	var actions: Array[String] = []
	if not x_down and not _panel.open:
		actions = _panel.tick(delta, false, _panel_keys, _auto.on)
	else:
		_panel_keys[0] = Input.is_physical_key_pressed(KEY_Q)
		_panel_keys[1] = Input.is_physical_key_pressed(KEY_A)
		_panel_keys[2] = Input.is_physical_key_pressed(KEY_W)
		_panel_keys[3] = Input.is_physical_key_pressed(KEY_S)
		_panel_keys[4] = Input.is_physical_key_pressed(KEY_E)
		_panel_keys[5] = Input.is_physical_key_pressed(KEY_D)
		_panel_keys[6] = Input.is_physical_key_pressed(KEY_Z)
		actions = _panel.tick(delta, x_down, _panel_keys, _auto.on)
	for action: String in actions:
		match action:
			"toggle":
				_auto_toggle(_thrust.depth)
			"min_up", "min_down":
				_generator.nudge_min(AutoPanel.DEPTH_STEP if action == "min_up"
					else -AutoPanel.DEPTH_STEP)
			"max_up", "max_down":
				_generator.nudge_depth(AutoPanel.DEPTH_STEP if action == "max_up"
					else -AutoPanel.DEPTH_STEP)
			"pace_up", "pace_down":
				_generator.nudge_pace(AutoPanel.PACE_STEP if action == "pace_up"
					else -AutoPanel.PACE_STEP)
			"shape_next":
				_auto_cycle_shape()
	_sync_auto()


## The kiss key and the leaned view: one intent per frame. The state starts or stops the kiss module
## and writes the touch; the part only decides whether the player asked.
func _kiss_tick() -> void:
	_kiss_step(Input.is_physical_key_pressed(KEY_F))


## One kiss decision from the raw key state. The leaned view is the authority, so the kiss follows
## what the player sees rather than a key still being held; the requested side only latches which
## side the kiss takes.
func _kiss_step(key_down: bool) -> void:
	var family := _pose_family()
	var allowed := _active()
	var side := _lean_view_side()
	var forward := _shot_lean()
	var lean_locked := _camera != null \
		and _camera.lean_profile() in ["none", "forward"]
	var wanted := allowed and family in ["bed", "standing"] and not _panel.open \
		and not _mouth_contact() \
		and MOTION.kiss_wanted(family, key_down, side, forward, lean_locked)
	if not wanted:
		if _kiss_shown():
			var stop := T.KissIntent.new()
			stop.stop = true
			_kiss = stop
			_kiss_ready_at = Time.get_ticks_msec() + KISS_RESTART_COOLDOWN_MS
		_kiss_used = false
		return
	if _kiss_shown():
		return
	if _kiss_used or Time.get_ticks_msec() < _kiss_ready_at:
		return
	_kiss_used = true
	_kiss_side = _latched_side()
	var start := T.KissIntent.new()
	start.start = true
	start.side = _kiss_side
	_kiss = start


## The requested lean, never the smoothed view, so a side switch and an immediate press latch the
## new side.
func _latched_side() -> float:
	var lean := _lean_side()
	return signf(lean) if absf(lean) > 0.01 else 0.0


func _lean_side() -> float:
	return float(_camera.lean_side) if _camera != null else 0.0


## The side lean the camera is showing: the kiss trigger's authority.
func _lean_view_side() -> float:
	return float(_camera.lean_view_side) if _camera != null else 0.0


## The forward lean the camera is showing, including the idle sway.
func _shot_lean() -> float:
	return float(_camera.shot_lean) if _camera != null else 0.0


## Turn it on from the hand's current share, or off.
func _auto_toggle(share: float) -> void:
	_auto.on = not _auto.on
	_auto.active = _auto.on
	if _auto.on:
		_generator.begin(share)
	else:
		_generator.stop()
	_sync_auto()


## One wheel notch of pace while it owns the stroke.
func _auto_wheel(direction: int) -> void:
	if not _auto.on:
		return
	_generator.nudge_pace(float(direction) * AutoStroke.PACE_STEP)
	_sync_auto()


## The layer's shape key: the next waveform, kept in the settings after the act.
func _auto_cycle_shape() -> void:
	var next := AutoStroke.next_shape(_generator.shape)
	C.set_auto_shape(next)
	_generator.set_shape(next)


## Mirror the generator and the layer into the one readout the callers hold.
func _sync_auto() -> void:
	_auto.pace = _generator.pace
	_auto.min_depth = _generator.min_depth
	_auto.max_depth = _generator.max_depth
	_auto.shape = _generator.shape
	_auto.panel_open = _panel.open


func _mouse_button(mouse: InputEventMouseButton) -> bool:
	if not mouse.pressed:
		return false
	if mouse.button_index == MOUSE_BUTTON_LEFT and _keep_mouse_captured():
		return _consume_event(mouse)
	if mouse.button_index == MOUSE_BUTTON_RIGHT:
		if _phase_name() != "Afterglow":
			_smack = true
		return _consume_event(mouse)
	if mouse.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_auto_wheel(1 if mouse.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
		return _consume_event(mouse)
	return _consume_event(mouse)


## Mouse motion while an act is live: free look drives the camera, otherwise the vertical travel
## is thrust. Auto thrust owns the stroke, so the mouse does nothing while it runs.
func _mouse_motion(motion: InputEventMouseMotion) -> bool:
	if _suspended:
		return false
	if free_look_active():
		_look += motion.relative
		return _consume_event(motion)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	if _active():
		if not _auto.active:
			_mouse_thrust(motion.relative.y)
		return _consume_event(motion)
	return false


## Route one key press while an act is live. The act's own keys act here; with the shield on,
## every other key is taken from the game and from other mods.
func _act_key(key: InputEventKey) -> bool:
	if key.physical_keycode == KEY_V:
		_command = ACT_COMMANDS.HOLE
		return _consume_event(key)
	if key.physical_keycode == KEY_N:
		_command = ACT_COMMANDS.ORAL
		return _consume_event(key)
	# Z cycles Missionary -> Cowgirl -> Face-sit -> Missionary while the act is live. While the
	# hold-X auto layer is open, the same key stays its shape control instead.
	if key.physical_keycode == KEY_Z:
		if _phase_name() == "Progress" and not _is_climax() and not _panel.open:
			_pose_cycle = true
		return _consume_event(key)
	# Enter opens the act chat and then hands the keyboard to the text field. The opening press
	# itself is taken: the field is focused by now, and the GUI would hand it the same press,
	# whose empty submission closes the box again. Later presses reach the field through the
	# text-focus guard.
	if key.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and bool(WORLD.open_chat()):
		var chat_view := _viewport_or_root()
		if chat_view != null:
			chat_view.set_input_as_handled()
		return true
	# X is consumed in every act state: AnonPony uses X to lie down, and the part polls it for the
	# tap toggle and the hold-X auto settings layer.
	if key.physical_keycode == KEY_X:
		return _consume_event(key)
	# G is the keyboard smack. RMB does the same; the act owns both.
	if key.physical_keycode == KEY_G:
		if _phase_name() != "Afterglow":
			_smack = true
		return _consume_event(key)
	# Space must not jump or start a couch sleep while the act holds the player.
	if key.is_action("move_jump") or key.physical_keycode == KEY_SPACE:
		return _consume_event(key)
	# H is the game's hug/deep-kiss key. Keep it consumed for the whole act even though the mod
	# no longer binds it, or a hug release can end the act's base kiss.
	if key.physical_keycode == KEY_H:
		return _consume_event(key)
	var phase := _phase_name()
	# Afterglow: the act key, lean, caress and the standing kiss are live.
	if phase == "Afterglow":
		if _is_act_key(key) or key.is_action("stand_up") \
				or key.physical_keycode in [KEY_Q, KEY_E, KEY_A, KEY_D, KEY_F, KEY_T, KEY_C]:
			return _consume_event(key)
		return _consume_event(key) if _shield() else false
	# Climax / Finish: only the polled act actions.
	if phase.begins_with("Finish") or (phase == "Progress" and _is_climax()):
		if _is_act_key(key) or key.is_action("stand_up") \
				or key.physical_keycode in [KEY_Q, KEY_E, KEY_A, KEY_D, KEY_F, KEY_C]:
			return _consume_event(key)
		return _consume_event(key) if _shield() else false
	if key.is_action("stand_up"):
		return _consume_event(key)
	if _is_act_key(key):
		return _consume_event(key)
	# Keep native world interactions from firing during the act. With the shield on every other
	# key belongs to the act alone; Z is handled above, and C stays swallowed so neither sits,
	# lies or interacts during the act.
	if _shield():
		return _consume_event(key)
	if key.physical_keycode in [KEY_Q, KEY_E, KEY_A, KEY_D, KEY_F, KEY_G, KEY_K, KEY_C]:
		return _consume_event(key)
	return false


## Take one key from the game and from other mods. `PASS_KEYS` stay live while the shield is on;
## the act's own polled keys are consumed but keep their state (see `RAW_KEYS`). Two traps follow:
## a key still held when the act ends reads released until pressed again, and rebinding the act key
## does not clear the old key because the hold needs its state.
func _consume_event(event_in: InputEvent) -> bool:
	var key := event_in as InputEventKey
	if key != null and _shield() and key.physical_keycode in PASS_KEYS:
		return false
	var viewport := _viewport_or_root()
	if key != null and _shield() and not _is_act_key(key) \
			and not ACT_CONTROL.protected_key(key) and WORLD.mods().route_input(event_in):
		if viewport != null:
			viewport.set_input_as_handled()
		return true
	if viewport != null:
		viewport.set_input_as_handled()
	if key == null or not _shield():
		return true
	if _is_act_key(key) or key.physical_keycode in RAW_KEYS:
		return true
	# HACK: a mod polling raw key state never sees the handled flag, so feed Input a matching
	# release.
	var release := key.duplicate() as InputEventKey
	release.pressed = false
	release.echo = false
	Input.parse_input_event(release)
	return true


func _is_act_key(key: InputEventKey) -> bool:
	if InputMap.has_action(ACT_KEYS.ACTION):
		return key.is_action(ACT_KEYS.ACTION)
	return key.physical_keycode == ACT_KEYS.code(int(C.act_key))


func _act_key_held() -> bool:
	if InputMap.has_action(ACT_KEYS.ACTION):
		return Input.is_action_pressed(ACT_KEYS.ACTION)
	return Input.is_physical_key_pressed(ACT_KEYS.code(int(C.act_key)))


func _shield() -> bool:
	return C.act_input_shield


## Recapture the cursor during an act unless a menu panel owns it, since the game's own
## click-to-recapture is skipped while the act holds control.
func _keep_mouse_captured() -> bool:
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		return false
	if DisplayServer.get_name() == "headless":
		return false
	# A headset session has no usable cursor; grabbing it would only fight the desktop window.
	if WORLD.headset_view():
		return false
	if not DisplayServer.window_is_focused():
		return false
	if WORLD.menu_panel_open():
		return false
	if _text_focus():
		return false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	return true


## Keep the game's seated stand-up quiet for the act. The game rebuilds its hold flag from the
## physical key every frame, so this is the act's per-frame writer; the player initiator keeps the
## idle value and writes it back once the lock is free.
func _hold_seated_q() -> void:
	var player := _player
	if player == null or not player.live():
		return
	if player.seat() != null:
		player.set_q_held(true)


func _hold_movement() -> void:
	var player := _player
	if player == null or not player.live():
		return
	# Keep the camera free but stop walking, jumping, and couch-sleep toggles.
	player.set_kiss_hold(true)
	Input.action_release("move_jump")
	player.set_space_hold(0.0)
	player.set_rest_held(true)
	_movement_held = true


func _release_movement() -> void:
	if not _movement_held:
		return
	_movement_held = false
	var player := _player
	if player == null or not player.live():
		return
	player.set_kiss_hold(false)
	player.set_rest_held(false)


func _paused() -> bool:
	var viewport := _viewport_or_root()
	if viewport == null or not viewport.is_inside_tree():
		return false
	var tree := viewport.get_tree()
	return tree != null and tree.paused


func _text_focus() -> bool:
	var viewport := _viewport_or_root()
	if viewport == null or not viewport.is_inside_tree():
		return false
	var focus := viewport.gui_get_focus_owner()
	return focus is LineEdit or focus is TextEdit
