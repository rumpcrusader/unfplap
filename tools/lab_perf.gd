extends Node
## Automated perf lab: the world baseline and the act blocks, sampled every frame.
## Run on demand only: it needs the live display, is not a suite, and is never part of the test
## gate or CI. The profiler's window rows and per-frame totals are both captured, so the report can
## show a stacked per-frame chart and the chunk tree that explains each second.
##   ./lab-perf.sh
##
## A plain script on the game's own world, not `lab.sh`'s manual lab: it runs top to bottom with
## population, life, needs and background AI as the game runs them, keeps every resident awake,
## pins the clock at 09:11 and the pony size at JRHNBR, and runs three act blocks: twilight ·
## missionary on her bed, fluttershy · standing outside her door, and chrysalis · standing there
## on her own rig, changing shape inside her act and changing back. Every act runs the caress,
## both hands, slap, lean, kiss, leaning caress and lean-back stages as their own scenarios. The
## run writes one JSON under user:// and quits; the shell records the display for its video.

const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const TEST_IDS := ["twilight_sparkle", "fluttershy", "derpy_hooves", "applejack",
	"tempest_shadow", "lily_valley", "minuette"]
static var L := preload("res://mods/unfplap/shared/log.gd").L("tools/lab_perf")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const OUT_DIR := "user://unfplap-perf"
const WARMUP_S := 2.0
const WORLD_S := 6.0
const START_S := 2.0
const ACTIVE_S := 6.0
const CLIMAX_S := 5.8
const AFTERGLOW_S := 3.5
const FINISH_S := 2.0
const STATE_WAIT_S := 12.0
const ACT_DEADLINE_MS := 13 * 60 * 1000
const WORLD_WAIT_MS := 180000
## The three act blocks, each with its own mare so one act's mood and aftercare never colour the
## next. `chrysalis_standing` reuses the standing pose for the changeling check.
## Twilight's bed is the missionary venue; the standing acts play on the path outside her door.
const BED_ID := "twilight_sparkle"
## The shape Chrysalis wears for her act; she is herself again after it.
const TRANSFORM_ID := "twilight_sparkle"
## How long the borrowed shape is held and captured before the change back.
const TRANSFORM_S := 4.0
## The game's pony size preset: JRHNBR (`mounting`, scale 1.35), pinned for the run.
const PONY_SIZE := "mounting"
## The five non-act test mares that wear a pair of panties for the world rows. The act mares
## undress at their act start, so they stay out of this set; the hosiery path is measured on a
## known five every run.
const PANTY_IDS := ["minuette", "derpy_hooves", "applejack", "tempest_shadow", "lily_valley"]
const PANTY_KIND := "panties-satin"
const PANTY_ITEM := "wear:panties-satin:0"
## The act's command stages, in the order a player runs them, each its own scenario: the keys held
## for the span, and `tap` (0 = none) for the slap. The lean keys are filled in by `_stage_plan`,
## because the two poses gate the kiss on different axes.
const STAGES := [
	["caress", [KEY_A], 0, 2.5],
	["caress both hands", [KEY_A, KEY_D], 0, 2.5],
	["slap", [KEY_A, KEY_D], KEY_G, 0.5],
	["lean", [], 0, 2.0],
	["kiss", [KEY_F], 0, 2.5],
	["caress while leaning", [KEY_A], 0, 2.5],
	["lean back", [KEY_S], 0, 1.5],
]
## The perf chunks are the mod's callback roots; their sum is the mod's frame cost.

## The frame's pre-entry snapshot, one process priority above the entry's own: the act's
## callbacks have run and the entry has not. The lab reads this copy after the entry, so the
## profiler's window reset cannot erase the frame's chunk totals.
class FrameHead extends Node:
	func _process(_dt: float) -> void:
		var lab := get_parent()
		if lab != null and lab.has_method("_snapshot_at_head"):
			lab.call("_snapshot_at_head")


var _entry: Node = null
var _api: Variant = null
var _head: FrameHead = null
var _act: Node = null
var _api_state := "IDLE"
var _api_connected := false
var _start_ms := 0
var _deadline_ms := 0
var _scenarios: Array = []
var _errors: Array[String] = []
var game: Node
var _settings: Node
var _old_opening := ""
var _opening_saved := false
var _old_nearby := -1
var _reported := false
var _focus_wait_logged := false
var _old_pony_size := ""
var _debug_was := false
var _debug_forced := false

# The block the current capture belongs to: `world` or the pose tag of the act.
var _act_block := "world"
# The test mares that actually took the panties this run.
var _panties: Array[String] = []
# One capture: the scenario record, its frames and its profiler windows.
var _capturing := false
var _scenario: Dictionary = {}
var _samples: Array = []
var _windows: Array = []
var _capture_t0 := 0
var _last_frame_usec := 0
var _window_frames := 0

# The profiler's window boundary and its live totals. The head's copy is the frame's start;
# `_prev_totals` is the baseline; `_prev_frames` detects a window close, where the entry clears
# the live totals after the head already copied them.
var _head_totals: Dictionary = {}
var _head_parents: Dictionary = {}
var _head_frames := -1
var _prev_totals: Dictionary = {}
var _prev_frames := -1
var _last_window_ms := 0
var _last_window_sig := ""
var _drop_first_window := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_settings = get_node_or_null("/root/Settings")
	if _settings != null:
		_old_opening = str(_settings.get_value("world/opening"))
		_opening_saved = true
		_settings.set_value("world/opening", "skip")
	process_priority = 200
	_start_ms = Time.get_ticks_msec()
	_deadline_ms = _start_ms + ACT_DEADLINE_MS
	_head = FrameHead.new()
	_head.name = "PerfLabHead"
	_head.process_priority = 99
	add_child(_head)
	run.call_deferred()


## The display the game is on. The shell records one scanout CRTC, and on Wayland the compositor
## decides which monitor a fullscreen window lands on. `_settle_window()` waits for the mapped,
## focused window before this query: at `_ready` the Wayland surface is not registered yet.
func _print_screen() -> void:
	var screen := DisplayServer.window_get_current_screen()
	var at := DisplayServer.screen_get_position(screen)
	var size := DisplayServer.screen_get_size(screen)
	var win := DisplayServer.window_get_position()
	var window_size := DisplayServer.window_get_size()
	print("[unfplap perf] PERF_SCREEN %d %d %d %d" % [at.x, at.y, size.x, size.y])
	print("[unfplap perf] PERF_WINDOW screen=%d position=%d,%d size=%d,%d focus=%s" % [
		screen, win.x, win.y, window_size.x, window_size.y, get_window().has_focus()])
	var areas: Array[String] = []
	for index in DisplayServer.get_screen_count():
		var pos := DisplayServer.screen_get_position(index)
		var dim := DisplayServer.screen_get_size(index)
		areas.append("%d:%d,%d %dx%d" % [index, pos.x, pos.y, dim.x, dim.y])
	print("[unfplap perf] PERF_SCREENS %s" % " ".join(areas))


## The compositor places and focuses the window asynchronously; a short wait keeps the screen
## query from reading the surface before its output is known. An unfocused window also aborts
## every act at POSING_IN, so the start and each act wait here. The bound keeps a focus-less run
## from stalling the recording; the longer first wait leaves time to click the game on Wayland.
func _settle_window() -> bool:
	get_window().grab_focus()
	DisplayServer.window_move_to_foreground()
	if not get_window().has_focus() and not _focus_wait_logged:
		_focus_wait_logged = true
		print("[unfplap perf] PERF_FOCUS waiting for the game window")
	var deadline := Time.get_ticks_msec() + 30000
	while not get_window().has_focus() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	if not get_window().has_focus():
		return false
	await _sleep(0.5)
	return true


## The act start's world gate wants the pointer captured, and focus can drop during the mare
## prep. Re-take both immediately before the lock request instead of trusting the check that
## opened the pose; a focused window with a visible pointer still refuses the start.
func _focus_for_act(tag: String) -> bool:
	var focused := await _settle_window()
	if not focused:
		print("[unfplap perf] PERF_FOCUS tag=%s %s" % [tag, _focus_note()])
		return false
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		# Wayland only grants the pointer lock while it owns the cursor; put it over the game
		# first, then give the compositor a few frames to take the request.
		Input.warp_mouse(Vector2(get_window().size) * 0.5)
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		for _frame in 30:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				break
			await get_tree().process_frame
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	print("[unfplap perf] PERF_FOCUS tag=%s %s" % [tag, _focus_note()])
	return captured


## The focus and pointer state the start gate reads, for a failed start's note and log.
func _focus_note() -> String:
	return "focus=%s mouse=%s" % [
		str(get_window().has_focus()),
		"captured" if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else "visible"]


## The player and mare state a start began with. A seated player or a sleeping mare is what turns
## a standing act into an aborted start or an inside-the-mare shot; this row names either.
func _report_start(tag: String) -> void:
	var body: Node3D = null
	if is_instance_valid(game):
		body = game.get("player") as Node3D
	var seated := false
	var eye := "?"
	if is_instance_valid(body):
		var seat_value: Variant = body.get("seat")
		seated = seat_value != null and (not seat_value is Node or is_instance_valid(seat_value))
		var eye_value: Variant = body.get("_eye_height")
		if eye_value is float or eye_value is int:
			eye = "%.2f" % float(eye_value)
	var sleeping := false
	var held := false
	if is_instance_valid(_act):
		var mare: Variant = _act.call("mare") if _act.has_method("mare") else null
		if mare != null:
			sleeping = bool(mare.call("sleeping"))
			held = bool(mare.call("is_held"))
	print("[unfplap perf] PERF_BODY tag=%s seat=%s eye=%s sleep=%s held=%s" % [
		tag, str(seated), eye, str(sleeping), str(held)])


func run() -> void:
	_pin_pony_size()
	if not await _wait_for_world():
		_errors.append("world setup failed")
		_finish_lab()
		return
	await _skip_arrival_tutorial()
	_restore_opening()
	_entry = get_node_or_null("/root/Mods/unfplap")
	if _entry == null:
		_errors.append("mod entry is missing")
		_finish_lab()
		return
	_api = _entry.get("api")
	_connect_api()
	_pin_clock()
	_keep_awake()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var focused := await _settle_window()
	_print_screen()
	if not focused:
		_errors.append("the game window did not take focus; click it and rerun")
		_finish_lab()
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_dress_for_profile()
	print("[unfplap perf] normal world: population, life, needs and background AI run")
	await _run_world()
	await _run_pose(CATALOG.MISSIONARY, "twilight_sparkle", "twilight_missionary",
		"twilight · missionary")
	await _run_pose(CATALOG.STANDING, "fluttershy", "fluttershy_standing", "fluttershy · standing")
	await _run_pose(CATALOG.STANDING, "chrysalis", "chrysalis_standing", "chrysalis · standing")
	_finish_lab()


func _process(_dt: float) -> void:
	if _deadline_ms > 0 and Time.get_ticks_msec() >= _deadline_ms and not _reported:
		_errors.append("lab watchdog")
		_finish_lab()
		return
	if not _capturing:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		return
	var now := Time.get_ticks_usec()
	if _last_frame_usec == 0:
		_last_frame_usec = now
		return
	var wall_ms := float(now - _last_frame_usec) / 1000.0
	_last_frame_usec = now
	var t := float(now - _capture_t0) / 1000000.0
	var roots := _sample_perf()
	var vp := get_viewport().get_viewport_rid()
	var sample := {
		"t": t,
		"wall": wall_ms,
		"process": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		"render_cpu": RenderingServer.viewport_get_measured_render_time_cpu(vp),
		"render_gpu": RenderingServer.viewport_get_measured_render_time_gpu(vp),
		"draws": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"prims": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"vram_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		"pairs": int(Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS)),
		"mod": _root_total(roots),
		"roots": roots,
	}
	_samples.append(sample)
	_window_frames += 1
	_poll_window(now, t, false)


## Put one pair of panties on the fixed test mares before the world rows. The wardrobe's gift is
## the path a player's gift takes, so the hosiery adapter sees the real worn nodes. The act mares
## stay out of the set and undress at their own act start.
func _dress_for_profile() -> void:
	_panties.clear()
	var mods := get_node_or_null("/root/Mods")
	if mods == null or not bool(mods.call("is_active", "pantyhose")):
		print("[unfplap perf] PERF_PANTIES skip=pantyhose off")
		return
	var wardrobe := get_tree().get_first_node_in_group("pony_wardrobe")
	if wardrobe == null:
		print("[unfplap perf] PERF_PANTIES skip=no wardrobe")
		return
	var season := str(wardrobe.call("_season"))
	var refused: Array[String] = []
	for id: String in PANTY_IDS:
		var pony := _pony(id)
		if not is_instance_valid(pony):
			continue
		# The base wardrobe keys its gifts and dressing by the game's identity spelling.
		var game_id := PONY_ID.game_id(id)
		var gifts: Dictionary = wardrobe.call("gifts")
		var list: Array = gifts.get(game_id, [])
		if not list.has(PANTY_ITEM) and not bool(wardrobe.call("give", game_id, PANTY_ITEM, pony)):
			refused.append(id)
			continue
		wardrobe.call("dress", pony, game_id, season)
		_panties.append(id)
	print("[unfplap perf] PERF_PANTIES ids=%s worn=%d refused=%s" % [
		",".join(_panties), _panties.size(), ",".join(refused)])


## The world captures: settling, profiler off, profiler on, then off again after the view closes.
func _run_world() -> void:
	_act_block = "world"
	_perf_off()
	# Twelve seconds of settling: the zone stream, the first skeleton writes and the hair/mesh
	# assembly still run. Measure the world only after they are done.
	await _sleep(12.0)
	await _capture("world_warmup", "World · settling", 2.0, false)
	await _capture("world_off", "World · profiler off", WORLD_S, false)
	_perf_on()
	await _sleep(WARMUP_S)
	await _capture("world_profiled", "World · profiler on", WORLD_S, true)
	_perf_off()
	await _sleep(WARMUP_S)
	await _capture("world_off_settled", "World · profiler off (after)", WORLD_S, false)


## One pose's full arc. The world is the game's own here, so the lab prepares the mare's durable
## state, teleports the pair to the pose's venue and starts there. The start capture opens
## before the request so the pose load and entrance are in it; active runs on the act's own auto
## stroke; the climax is forced, then the act key moves the act to the afterglow and ends it.
func _run_pose(pose: String, mare_id: String, tag: String, label: String) -> void:
	_act_block = tag
	if not await _settle_window():
		_errors.append("%s: the game window did not regain focus" % tag)
		return
	var mare := await _act_mare(mare_id)
	if not is_instance_valid(mare):
		_errors.append("%s: mare %s is not live" % [tag, mare_id])
		return
	_prepare_act_mare(mare)
	_aside_twilight(mare, pose)
	var slot := 1 if tag == "chrysalis_standing" else 0
	var bed: Node3D = null
	if pose == CATALOG.MISSIONARY:
		bed = _teleport_to_bed(mare)
		if not is_instance_valid(bed):
			_errors.append("%s: Twilight's bed is missing" % tag)
			return
	else:
		_teleport_outside(mare, slot)
	if not await _wait_act_ready(mare_id, 4.0):
		_errors.append("%s: %s is not act-ready" % [tag, mare_id])
		return
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = mare
	request.mare_id = mare_id
	request.pose = pose
	request.source = "bed_side" if pose == CATALOG.MISSIONARY else ""
	request.bed = bed
	request.is_private = WORLD.is_private(mare)
	_perf_on()
	await _sleep(WARMUP_S)
	if not await _focus_for_act(tag):
		_perf_off()
		_errors.append("%s: the game window lost focus before the start" % tag)
		return
	_api_state = "IDLE"
	_begin_capture(tag + "_start", label + " · start", true)
	var lock: Variant = _entry.get("act_lock")
	if lock == null:
		_end_capture(false, "the act lock is missing")
		_errors.append("%s: the act lock is missing" % tag)
		return
	var started: Variant = null
	var focus_lost := false
	for attempt in 3:
		_make_idle(mare, true)
		started = lock.call("acquire", request)
		if started is Node:
			break
		await _sleep(0.5)
		_teleport_for(pose, mare, bed, slot)
		if not await _focus_for_act(tag):
			focus_lost = true
			break
	if not started is Node:
		var why := "the game window lost focus" if focus_lost else "the start was refused"
		_end_capture(false, why)
		_errors.append("%s: %s" % [tag, why])
		return
	_act = started as Node
	_report_start(tag)
	if not await _wait_state(["POSING_IN", "ACTIVE"], STATE_WAIT_S):
		var state_note := "the start never reached the live state (%s)" % _focus_note()
		_end_capture(false, state_note)
		_errors.append("%s: %s" % [tag, state_note])
		_cleanup_act()
		return
	await _sleep(START_S)
	_report_start(tag + "_live")
	_end_capture(true, "state=%s" % _state_now())
	if not is_instance_valid(_act) or not await _wait_state(["ACTIVE"], STATE_WAIT_S):
		_errors.append("%s: the act left the active state before the active capture" % tag)
		_cleanup_act()
		return
	_auto_on()
	await _sleep(WARMUP_S)
	await _capture(tag + "_active", label + " · active", ACTIVE_S, true)
	# Her act runs on her own rig: the borrowed shape is taken inside the act and given back
	# before the stages, so the report measures the changeling herself and the change itself.
	if tag == "chrysalis_standing":
		var changed := await _transform_chrysalis(tag, label, true)
		if is_instance_valid(changed):
			mare = changed
			await _sleep(0.5)
			_begin_capture(tag + "_transformed", label + " · transformed", true)
			await _sleep(TRANSFORM_S)
			_end_capture(true, "form=%s" % TRANSFORM_ID)
		else:
			_errors.append("%s: the transform in failed" % tag)
		var herself := await _transform_chrysalis(tag, label, false)
		if is_instance_valid(herself):
			mare = herself
		else:
			_errors.append("%s: the transform out failed" % tag)
		await _sleep(WARMUP_S)
	var held: Array[int] = []
	for stage: Array in _stage_plan(pose):
		await _stage(tag, label, str(stage[0]), stage[1], int(stage[2]), held, float(stage[3]))
	_hold_keys([], held)
	var forced := _force_climax()
	await _capture(tag + "_climax", label + " · climax", CLIMAX_S, true)
	for attempt in 3:
		if _state_now() == "AFTERGLOW":
			break
		# A one-climax act returns to ACTIVE after the climax span; a fresh hold opens the afterglow.
		if _state_now() == "ACTIVE":
			await _hold_act_key(0.7)
		await _wait_state(["AFTERGLOW"], 2.0)
	if is_instance_valid(_act) and _state_now() == "AFTERGLOW":
		await _capture(tag + "_afterglow", label + " · afterglow", AFTERGLOW_S, true)
	else:
		_errors.append("%s: the act did not reach the afterglow (forced=%s)" % [tag, str(forced)])
	_begin_capture(tag + "_finish", label + " · finish", true)
	if is_instance_valid(_act):
		if _state_now() != "AFTERGLOW":
			await _hold_act_key(0.7)
			await _wait_state(["AFTERGLOW"], 4.0)
		await _hold_act_key(0.7)
	await _wait_gone(6.0)
	await _sleep(FINISH_S)
	_end_capture(true, "state=%s" % _api_state)
	_cleanup_act()
	_leave_venue(mare)


## One command stage inside a live act: `keys` are held for the span, `tap` (0 = none) is pressed
## and released at the start, and the span is its own scenario. `held` is carried between stages,
## so a lean or a caress survives the boundary instead of being released and re-pressed.
func _stage(tag: String, label: String, name: String, keys: Array, tap: int,
		held: Array[int], seconds: float) -> void:
	_begin_capture(tag + "_" + name, label + " · " + name, true)
	_hold_keys(keys, held)
	if tap > 0:
		_key_event(tap, true)
		await _sleep(0.08)
		_key_event(tap, false)
	await _sleep(seconds)
	_end_capture(true, "state=%s" % _state_now())


## Move the act's held keys to `want`, pressing what the stage adds and releasing what it drops.
func _hold_keys(want: Array, held: Array[int]) -> void:
	for key: int in held.duplicate():
		if not want.has(key):
			_key_event(key, false)
			held.erase(key)
	for key: int in want:
		if not held.has(key):
			_key_event(key, true)
			held.append(key)


## The stage plan for one pose. The standing shot reads a side lean and keeps it through the
## kiss; the bed's kiss gate wants the forward axis with the side cleared, so the side lean is
## dropped at the kiss and the forward one carried into the leaning caress.
func _stage_plan(pose: String) -> Array:
	var standing := pose == CATALOG.STANDING
	var out: Array = []
	for stage: Array in STAGES:
		var keys: Array = (stage[1] as Array).duplicate()
		match str(stage[0]):
			"lean":
				keys = [KEY_E] if standing else [KEY_W, KEY_E]
			"kiss":
				keys += [KEY_E] if standing else [KEY_W]
			"caress while leaning":
				keys += [KEY_E] if standing else [KEY_W]
		out.append([stage[0], keys, stage[2], stage[3]])
	return out


func _key_event(key: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


## The changelings pack's flame change, captured as its own scenario: into a borrowed shape and
## back to herself, both inside her live act. The caller holds and captures the shape in between,
## so the changed body gets its own steady row instead of only the flame boundary.
func _transform_chrysalis(tag: String, label: String, into: bool) -> Node3D:
	var mod := _changelings()
	if mod == null:
		return null
	# The changelings pack exposes game-spelled shape ids in `disguised_as` and `disguise`.
	var want := PONY_ID.game_id(TRANSFORM_ID) if into else ""
	var wanted_label := TRANSFORM_ID if into else "self"
	_begin_capture(tag + ("_transform_in" if into else "_transform_out"),
		label + (" · transform in" if into else " · transform out"), true)
	if into:
		if str(mod.get("disguised_as")) != want:
			mod.call("disguise", want)
	else:
		if str(mod.get("disguised_as")) != "":
			mod.call("reveal")
	var deadline := Time.get_ticks_msec() + 12000
	var changed := false
	while Time.get_ticks_msec() < deadline:
		await _sleep(0.1)
		if str(mod.get("disguised_as")) == want and not bool(mod.get("busy")):
			changed = true
			break
	if not changed:
		_errors.append("%s did not reach form %s" % [tag, wanted_label])
		_end_capture(false, "form timeout=%s" % PONY_ID.original_id(str(mod.get("disguised_as"))))
		return null
	_end_capture(true, "form=%s" % PONY_ID.original_id(str(mod.get("disguised_as"))))
	return _pony("chrysalis")


## Twilight lives in the library, so the act's venue decides where she waits: on the path for the
## bed act, indoors while the pair stands outside her door, so she never walks through the shot.
func _aside_twilight(mare: Node3D, pose: String) -> void:
	var twilight := _pony("twilight_sparkle")
	if not is_instance_valid(twilight) or twilight == mare:
		return
	var home := _library_home()
	if not is_instance_valid(home):
		return
	var at := Vector3.ZERO
	if pose == CATALOG.MISSIONARY:
		if home.has_method("outside"):
			var outside_value: Variant = home.call("outside")
			if outside_value is Vector3 and (outside_value as Vector3).is_finite():
				at = (outside_value as Vector3) + home.global_basis.x.normalized() * 2.0
	elif home.has_method("inside"):
		var inside_value: Variant = home.call("inside")
		if inside_value is Vector3 and (inside_value as Vector3).is_finite():
			at = inside_value as Vector3
	if at == Vector3.ZERO:
		return
	_place_pony(twilight, _on_floor(at, _exclude_for(twilight)), 0.0)
	_make_idle(twilight, true)


## The lab pins the day: 09:11, clock stopped. A passing day changes lighting and the game's own
## life rhythms between the acts, which would drift the frame cost the report compares.
func _pin_clock() -> void:
	var clock: Node = get_node_or_null("/root/TimeOfDay")
	if clock == null:
		return
	clock.set("hours", 9.0 + 11.0 / 60.0)
	clock.set("paused", true)


## The pinned 09:11 catches late sleepers in their night, and the bedtime pass would put every
## resident back to sleep. Wake the live actors, clear the unloaded residents' record and stop
## the pass for the run, so the world rows and act starts measure an awake population.
func _keep_awake() -> void:
	var rest: Node = get_tree().get_first_node_in_group("night_rest")
	var population := _population()
	if is_instance_valid(population):
		var live: Variant = population.get("live")
		if live is Dictionary:
			for raw: Variant in (live as Dictionary).keys():
				var id := str(raw)
				if is_instance_valid(rest) and rest.has_method("wake_up"):
					rest.call("wake_up", id)
				var row: Variant = (live as Dictionary)[raw]
				if row is Dictionary:
					var actor: Variant = (row as Dictionary).get("actor")
					if actor is Node and (actor as Node).get("sleeping") == true:
						(actor as Node).set("sleeping", false)
		var life: Variant = population.get("life")
		if is_instance_valid(life) and "core" in life:
			var core: Variant = life.get("core")
			if core != null:
				var state: Variant = core.get("state")
				if state is Dictionary:
					var residents: Variant = (state as Dictionary).get("residents")
					if residents is Dictionary:
						for raw: Variant in (residents as Dictionary).keys():
							var record: Variant = (residents as Dictionary)[raw]
							if record is Dictionary:
								(record as Dictionary).erase("asleep")
	if is_instance_valid(rest):
		rest.set_physics_process(false)


func _capture(id: String, label: String, seconds: float, profiled: bool) -> void:
	_begin_capture(id, label, profiled)
	await _sleep(seconds)
	_end_capture(true, "state=%s" % _state_now())


func _begin_capture(id: String, label: String, profiled: bool) -> void:
	_scenario = {
		"id": id,
		"label": label,
		"act": _act_block,
		"profiled": profiled,
		"started_s": float(Time.get_ticks_msec() - _start_ms) / 1000.0,
		"state_start": _api_state,
	}
	_samples = []
	_windows = []
	_window_frames = 0
	_last_window_ms = 0
	_last_window_sig = ""
	_drop_first_window = true
	_capture_t0 = Time.get_ticks_usec()
	_last_frame_usec = 0
	_prev_totals = _head_totals.duplicate()
	_prev_frames = _head_frames if _head_frames >= 0 else int(PERF._frames)
	_capturing = true


func _end_capture(ok: bool, note: String) -> void:
	_capturing = false
	_poll_window(Time.get_ticks_usec(), 0.0, true)
	var keys: Array[String] = []
	for sample: Dictionary in _samples:
		var roots: Dictionary = sample.get("roots", {})
		for key: Variant in roots:
			if not keys.has(str(key)):
				keys.append(str(key))
	_scenario["root_keys"] = keys
	for sample: Dictionary in _samples:
		var roots: Dictionary = sample.get("roots", {})
		var row: Array[float] = []
		for key: String in keys:
			row.append(float(roots.get(key, 0.0)))
		sample["root_ms"] = row
		sample.erase("roots")
	_scenario["frames"] = _samples
	_scenario["windows"] = _windows
	_scenario["ok"] = ok
	_scenario["note"] = note
	_scenario["state_end"] = _state_now()
	_scenarios.append(_scenario)
	print("[unfplap perf] capture %s frames=%d windows=%d ok=%s note=%s" % [
		str(_scenario.get("id", "")), _samples.size(), _windows.size(), str(ok), note])


## Called from the head before the entry's own process: copy the live totals so the entry's window
## reset cannot erase them. The copy is the frame's start; the lab's read is after the entry.
func _snapshot_at_head() -> void:
	_head_totals = PERF._total.duplicate()
	_head_parents = PERF._parent.duplicate()
	_head_frames = int(PERF._frames)


## Take the head copy's delta from the previous frame and return only the outer chunks (the
## roots). The roots are disjoint callbacks, so their sum is the mod's frame cost. The entry's
## own chunk is one frame behind because it runs after the head; every act callback is exact.
func _sample_perf() -> Dictionary:
	var totals: Dictionary = _head_totals
	var parents: Dictionary = _head_parents
	var frames := _head_frames if _head_frames >= 0 else int(PERF._frames)
	var reset := frames < _prev_frames
	_prev_frames = frames
	var deltas: Dictionary = {}
	for key: Variant in totals:
		var value := int(totals[key])
		var previous := int(_prev_totals.get(key, 0))
		var delta := value - previous
		if reset or not _prev_totals.has(key) or delta < 0:
			delta = value
		if delta > 0:
			deltas[key] = delta
	_prev_totals = totals.duplicate()
	var roots: Dictionary = {}
	for key: Variant in deltas:
		var parent := str(parents.get(key, ""))
		if parent.is_empty() or not totals.has(parent):
			roots[key] = float(deltas[key]) / 1000.0
	return roots


func _poll_window(now: int, t: float, force: bool) -> void:
	if not _capturing and not force:
		return
	if not force and now - _last_window_ms < 900000:
		return
	_last_window_ms = now
	var rows := PERF.last_frame()
	if rows.is_empty():
		return
	var signature := _window_signature(rows)
	if signature == _last_window_sig:
		return
	_last_window_sig = signature
	if _drop_first_window:
		# The window that closes over the capture's first second started before it.
		_drop_first_window = false
		return
	_windows.append({
		"at": t,
		"frames": _window_frames,
		"roots": _window_roots(rows),
		"rows": rows.duplicate(true),
	})
	_window_frames = 0


static func _window_signature(rows: Array) -> String:
	var first: Dictionary = rows[0]
	var last: Dictionary = rows[rows.size() - 1]
	var total := 0.0
	for row: Dictionary in rows:
		total += float(row.get("total", 0.0))
	return "%d|%.3f|%.3f|%.3f" % [rows.size(), float(first.get("total", 0.0)),
		float(last.get("total", 0.0)), total]


## The window's roots: the profiler now records one row per callback root, so a row at depth 0 is
## a root and every row is disjoint.
static func _window_roots(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	for row: Dictionary in rows:
		if int(row.get("depth", 0)) != 0:
			continue
		out[str(row.get("key", ""))] = float(row.get("total", 0.0))
	return out


func _root_total(roots: Dictionary) -> float:
	var total := 0.0
	for key: Variant in roots:
		total += float(roots[key])
	return total


## The world's pinned season, or "?" when the season state is absent.
func _season_name() -> String:
	var state: Node = game.get_node_or_null("SeasonState") if is_instance_valid(game) else null
	return str(state.call("season")) if state != null and state.has_method("season") else "?"


## The act's own state, mapped to the public API vocabulary the report uses.
func _state_now() -> String:
	if not is_instance_valid(_act):
		return _api_state
	var name := str(_act.call("state_label")) if _act.has_method("state_label") else _api_state
	if name == "Start":
		return "POSING_IN"
	if name == "Progress":
		return "ACTIVE"
	if name == "Afterglow":
		return "AFTERGLOW"
	if name.begins_with("Finish"):
		return "RESTORE"
	return name if not name.is_empty() else _api_state


func _wait_state(states: Array, timeout_s: float) -> bool:
	var until := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < until:
		if _state_now() in states:
			return true
		await get_tree().process_frame
	return false


func _wait_gone(timeout_s: float) -> bool:
	var until := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < until:
		if not is_instance_valid(_act):
			return true
		await get_tree().process_frame
	return false


func _auto_on() -> void:
	if not is_instance_valid(_act):
		return
	var parts: Variant = _act.get("_parts")
	if parts != null and parts.get("input") != null:
		parts.get("input").call("toggle_auto")


func _force_climax() -> bool:
	if not is_instance_valid(_act) or not _act.has_method("debug_force_climax"):
		return false
	return str(_act.call("debug_force_climax")).begins_with("Climax triggered")


func _hold_act_key(seconds: float) -> void:
	if InputMap.has_action(ACT_KEYS.ACTION):
		Input.action_press(ACT_KEYS.ACTION)
	await _sleep(seconds)
	if InputMap.has_action(ACT_KEYS.ACTION):
		Input.action_release(ACT_KEYS.ACTION)


func _cleanup_act() -> void:
	if is_instance_valid(_act) and _act.get_parent() != null:
		_act.queue_free()
	_act = null


func _pony(id: String) -> Node3D:
	for node: Variant in _live_ponies():
		if _pony_id(node) == id:
			return node as Node3D
	return null


## The live body for the act, or a spawn when the normal population has not loaded her. Chrysalis
## comes through the changelings mod's own test hook; the ponies through the population streamer.
func _act_mare(id: String) -> Node3D:
	if id == "chrysalis":
		for attempt in 6:
			var herself := await _chrysalis_for_act()
			if is_instance_valid(herself):
				return herself
			await _sleep(0.5)
		return null
	var pony := _pony(id)
	if is_instance_valid(pony):
		return pony
	var spawned: Variant = await _spawn_lab_mare(id)
	return spawned as Node3D


## Her own body for the standing check. A scheduled visit can have her out in a borrowed shape,
## so the disguise is dropped first: the act is measured on her own rig. The pack's test hook
## brings her out when she is not live at all.
func _chrysalis_for_act() -> Node3D:
	var mod := _changelings()
	if mod == null:
		return null
	var pony := _pony("chrysalis")
	if not is_instance_valid(pony):
		var caught: Variant = await mod.call("bring_out_at", _room_point(), Vector3.FORWARD)
		return caught as Node3D
	if str(mod.get("disguised_as")) != "":
		mod.call("reveal")
		for attempt in 40:
			await _sleep(0.2)
			if str(mod.get("disguised_as")) == "":
				break
		pony = _pony("chrysalis")
		if is_instance_valid(pony):
			return pony
		return null
	return pony


func _changelings() -> Node:
	for node: Node in get_tree().get_nodes_in_group("changelings_mod"):
		if node.has_method("bring_out_at"):
			return node
	return null


## The durable act state only: friendship, a top romance row, the dating record and a clean act
## history. Mood, AI and position are the act start's own business.
func _prepare_act_mare(pony: Node3D) -> void:
	var id := _pony_id(pony)
	if id.is_empty():
		return
	var impressions := _impressions()
	if is_instance_valid(impressions):
		var stored: Variant = impressions.get("xp")
		var xp: Dictionary = stored if stored is Dictionary else {}
		if not stored is Dictionary:
			impressions.set("xp", xp)
		var game_id := PONY_ID.game_id(id)
		var row: Dictionary = xp.get(game_id, impressions.call("xp_for", game_id))
		row["friendship"] = maxi(int(row.get("friendship", 0)), 500)
		if not _is_young(pony):
			row["romance"] = 900
		xp[game_id] = row
		impressions.set("xp", xp)
	if not _is_young(pony):
		_set_dating_record(pony)
	var history: Dictionary = WORLD.mods().state(ACT_HISTORY.MOD_ID).rows
	if history.erase(id):
		WORLD.mods().save()
	var context: Variant = game.get("world_context")
	if is_instance_valid(context):
		context.call("_changed")


## The roster rescans once a second, so a freshly spawned or newly cleared mare becomes ready a
## beat after her state is written.
func _wait_act_ready(id: String, timeout_s: float) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_s * 1000.0)
	while Time.get_ticks_msec() < deadline:
		_make_idle(_pony(id), true)
		if _entry_act_ready(id):
			return true
		await _sleep(0.25)
	return _entry_act_ready(id)


func _teleport_for(pose: String, mare: Node3D, bed: Node3D, slot: int) -> void:
	if pose == CATALOG.MISSIONARY and is_instance_valid(bed):
		_teleport_to_bed(mare)
	else:
		_teleport_outside(mare, slot)


## Twilight's bed in her library. `bed_side` is the floor spot beside it; the player stands there
## and she stands a step into the room, so the authored pose takes them onto the mattress.
func _teleport_to_bed(mare: Node3D) -> Node3D:
	var bed := _library_bed()
	if not is_instance_valid(bed):
		return null
	var home := _library_home()
	var side := _side_of(home, bed)
	var inward := _toward_room(home, side)
	var mare_at := side + inward * 0.9
	_place_player(side, bed.global_position - side)
	_place_pony(mare, mare_at, _yaw_toward(mare_at, bed.global_position))
	return bed


## Standing happens on the path outside Twilight's door, not in her room: the pair steps out and
## faces the house, so the shot keeps the library behind her. The second slot stands further out,
## so the two standing acts never share a spot.
func _teleport_outside(mare: Node3D, slot: int) -> void:
	var home := _library_home()
	var spot := _outside_spot(home, slot, mare)
	var away := _away_from(home, spot)
	var player_at := spot + away * 1.3
	_place_pony(mare, spot, _yaw_toward(spot, player_at))
	_place_player(player_at, spot - player_at)


## The outdoor point for one act slot: the door approach carried outward from the house and
## dropped onto the ground, so a step, a root or a roof cannot pull it off the floor.
func _outside_spot(home: Node3D, slot: int, mare: Node3D) -> Vector3:
	var at := Vector3.ZERO
	if is_instance_valid(home) and home.has_method("outside"):
		var outside_value: Variant = home.call("outside")
		if outside_value is Vector3 and (outside_value as Vector3).is_finite():
			var outside := outside_value as Vector3
			at = outside + _away_from(home, outside) * (2.5 + 2.5 * float(slot))
	if at == Vector3.ZERO:
		var body := game.get("player") as Node3D
		at = body.global_position if is_instance_valid(body) else Vector3.ZERO
	return _on_floor(at, _exclude_for(mare))


## The horizontal direction away from the house at `from`; `_toward_room` points at its centre.
func _away_from(home: Node3D, from: Vector3) -> Vector3:
	return -_toward_room(home, from)


## The floor point under `at`: a short ray, so a loft or a doorway never pulls the point through a
## storey. The player and the mare are excluded so their own capsules cannot be the hit.
func _on_floor(at: Vector3, exclude: Array[RID]) -> Vector3:
	var body := game.get("player") as Node3D
	var world: World3D = body.get_world_3d() if is_instance_valid(body) else null
	if world == null:
		return at
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at - Vector3.UP * 1.2, 1)
	query.exclude = exclude
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return at
	return hit.get("position") as Vector3


func _exclude_for(pony: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	var body := game.get("player") as Node3D
	if body is CollisionObject3D:
		out.append((body as CollisionObject3D).get_rid())
	if pony is CollisionObject3D:
		out.append((pony as CollisionObject3D).get_rid())
	return out


## Clear the venue for the next block: the mare who just finished walks out past the standing
## spot, so a later teleport cannot stack two bodies on one place.
func _leave_venue(mare: Node3D) -> void:
	if not is_instance_valid(mare):
		return
	var home := _library_home()
	var at := Vector3.ZERO
	if is_instance_valid(home) and home.has_method("outside"):
		var outside_value: Variant = home.call("outside")
		if outside_value is Vector3 and (outside_value as Vector3).is_finite():
			var outside := outside_value as Vector3
			at = outside + _away_from(home, outside) * 9.0
	if at == Vector3.ZERO:
		var body := game.get("player") as Node3D
		if not is_instance_valid(body):
			return
		at = body.global_position + Vector3(0, 0, 2.0)
	_place_pony(mare, _on_floor(at, _exclude_for(mare)), 0.0)
	_make_idle(mare, true)


## `BED_ID` stays canonical: the library's `ensure_bed` picks Twilight's loft bed by its
## "twilight" substring, not by the game's identity spelling.
func _library_bed() -> Node3D:
	var home := _library_home()
	if not is_instance_valid(home) or not home.has_method("ensure_bed"):
		return null
	var bed: Variant = home.call("ensure_bed", BED_ID)
	return bed as Node3D


func _side_of(home: Node3D, bed: Node3D) -> Vector3:
	if is_instance_valid(home) and home.has_method("bed_side"):
		var side: Variant = home.call("bed_side", BED_ID)
		if side is Vector3 and (side as Vector3).is_finite():
			return side as Vector3
	return bed.global_position + Vector3(0, 0, 1.6)


func _toward_room(home: Node3D, from: Vector3) -> Vector3:
	var dir := Vector3(0, 0, 1)
	if is_instance_valid(home) and home.has_method("center"):
		var value: Variant = home.call("center")
		if value is Vector3 and (value as Vector3).is_finite():
			dir = (value as Vector3) - from
	dir.y = 0.0
	return dir.normalized() if dir.length() > 0.01 else Vector3(0, 0, 1)


func _room_point() -> Vector3:
	var home := _library_home()
	if is_instance_valid(home) and home.has_method("inside"):
		var at: Variant = home.call("inside")
		if at is Vector3 and (at as Vector3).is_finite():
			return at as Vector3
	var body := game.get("player") as Node3D
	return body.global_position if is_instance_valid(body) else Vector3.ZERO


func _yaw_toward(from: Vector3, to: Vector3) -> float:
	var delta := to - from
	return atan2(-delta.x, -delta.z)


## Adapter rather than `game.arrival.place_player()`: the public hook snaps feet to the terrain
## height, which would drop the player from the library loft to the ground floor for the bed act,
## and it does not reset physics interpolation. This keeps the supplied floor point, its 0.15 m
## lift, the facing heading, zeroed velocity and interpolation reset. It first clears a bed or
## couch rest: the aftercare rejoin can seat Anon there, and a seat keeps pulling the rig back to
## its own exit when the next pose teleports him.
func _place_player(at: Vector3, facing: Vector3) -> void:
	var body := game.get("player") as Node3D
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
	if body.has_method("force_stand_up"):
		body.call("force_stand_up")
	body.global_position = at + Vector3.UP * 0.15
	if facing.length() > 0.01:
		body.rotation.y = atan2(-facing.x, -facing.z)
	if body.get("velocity") != null:
		body.set("velocity", Vector3.ZERO)
	body.reset_physics_interpolation()


func _place_pony(pony: Node3D, at: Vector3, yaw: float) -> void:
	var scale := pony.global_basis.get_scale()
	pony.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), at)
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	_upright(pony)
	pony.reset_physics_interpolation()


## Every live mare the game spawned, not only the lab's test set. The changelings visit can add
## Chrysalis after the prune, and her anatomy controller is part of the measured cost.
func _live_ponies() -> Array:
	var out: Array = []
	if not is_instance_valid(game):
		return out
	var list: Variant = game.get("mares")
	if list is Array:
		for node: Variant in list:
			if is_instance_valid(node):
				out.append(node)
	return out


func _entry_act_ready(id: String) -> bool:
	var mares: Variant = _entry.get("mares")
	if mares == null:
		return false
	return bool(mares.call("act_ready", id))


func _connect_api() -> void:
	if _api == null or not _api.has_signal("act_progress"):
		return
	_api.act_progress.connect(_on_progress)
	_api_connected = true


func _on_progress(data: Dictionary) -> void:
	_api_state = str(data.get("state", ""))


func _perf_on() -> void:
	if not _debug_forced:
		_debug_was = L.enabled
		_debug_forced = true
	L.set_debug(true)
	PERF.perf_enabled(false)
	PERF.perf_view_enabled(true)


func _perf_off() -> void:
	PERF.perf_enabled(false)
	PERF.perf_view_enabled(false)


func _restore_opening() -> void:
	if not _opening_saved or not is_instance_valid(_settings):
		return
	_settings.set_value("world/opening", _old_opening)
	_opening_saved = false


func _restore_debug() -> void:
	if not _debug_forced:
		return
	L.set_debug(_debug_was)
	_debug_forced = false


func _cleanup() -> void:
	_perf_off()
	_restore_debug()
	_restore_pony_size()
	_restore_opening()
	_restore_nearby_cap()


func _pin_pony_size() -> void:
	var settings: Node = get_node_or_null("/root/Settings")
	if settings == null:
		return
	_old_pony_size = str(settings.get_value("ponies/size"))
	settings.set_value("ponies/size", PONY_SIZE)


## Put the player's own size back once the run is written; the spawned bodies keep theirs.
func _restore_pony_size() -> void:
	if _old_pony_size.is_empty():
		return
	var settings: Node = get_node_or_null("/root/Settings")
	if settings != null:
		settings.set_value("ponies/size", _old_pony_size)
	_old_pony_size = ""


func _wait_for_world() -> bool:
	# Do not touch the population until the game's own loading screen is gone. The loading
	# coroutine is still spawning residents behind "Waking up the ponies…"; stopping population
	# early freezes that loop and the screen waits forever at "2 out, 39 to go".
	var waiting_logged := false
	var deadline := Time.get_ticks_msec() + WORLD_WAIT_MS
	while Time.get_ticks_msec() < deadline:
		if not is_instance_valid(game):
			var scene := get_tree().current_scene
			if scene != null and scene.get("world_context") != null:
				game = scene
		if is_instance_valid(game):
			var loading: bool = game.get("title_active") == true \
				or game.get_node_or_null("LoadingCover") != null
			if loading and not waiting_logged:
				waiting_logged = true
				print("[unfplap test] waiting for the world loading screen to finish")
			if not loading and is_instance_valid(game.get("player")) \
					and is_instance_valid(game.get("world_context")):
				return true
		await get_tree().process_frame
	print("[unfplap test] world did not become ready game=%s player=%s ctx=%s" % [
		str(game), str(game.get("player")) if is_instance_valid(game) else "null",
		str(game.get("world_context")) if is_instance_valid(game) else "null"])
	return false


## An existing save can already be in the tutorial stage even with `world/opening = skip`.
## Skip that sequence explicitly before the test mares are moved.

func _skip_arrival_tutorial() -> void:
	var arrival: Variant = game.get("arrival")
	if arrival == null or not is_instance_valid(arrival) or not arrival.has_method("stage"):
		return
	var stage := str(arrival.call("stage"))
	if stage not in ["wake", "tutorial", "found"]:
		return
	print("[unfplap test] skipping arrival stage=%s" % stage)
	if arrival.has_method("skip_to_free_home"):
		await arrival.call("skip_to_free_home")
	elif arrival.has_method("end_opening"):
		arrival.call("end_opening")


## The player's "Max nearby ponies" setting caps the loading screen too, so a value of four leaves
## two test ponies unspawned. Lift it in memory for the session only; settings.cfg is not written,
## and `_restore_nearby_cap()` puts the player's value back at teardown.
func _lift_nearby_cap() -> void:
	if _old_nearby >= 0 or not is_instance_valid(_settings):
		return
	_old_nearby = int(_settings.get_value("ponies/max_nearby"))
	if _old_nearby == 0:
		return
	if _set_nearby_cap_in_memory(0):
		print("[unfplap test] nearby cap lifted from %d to unlimited for the loading screen" % _old_nearby)

func _restore_nearby_cap() -> void:
	if _old_nearby < 0 or not is_instance_valid(_settings):
		return
	_set_nearby_cap_in_memory(_old_nearby)
	_old_nearby = -1


## Adapter over Settings' private in-memory map: the public set_value persists the choice to
## settings.cfg, and the game has no public in-memory-only setter (upstream gap). The lab lifts
## and restores the cap for this session without overwriting the player's saved value.
func _set_nearby_cap_in_memory(value: int) -> bool:
	var values: Variant = _settings.get("_values")
	if not values is Dictionary:
		return false
	(values as Dictionary)["ponies/max_nearby"] = value
	return true


func _test_spawn_point() -> Vector3:
	var home := _library_home()
	if is_instance_valid(home) and home.has_method("outside"):
		return home.call("outside")
	if is_instance_valid(game) and is_instance_valid(game.get("player")):
		return (game.get("player") as Node3D).global_position
	return Vector3.INF

func _find_live_pony(id: String) -> Node3D:
	if id.is_empty() or not is_instance_valid(game):
		return null
	var list: Variant = game.get("mares")
	if list is Array:
		for node: Variant in list:
			if is_instance_valid(node) and _pony_id(node) == id:
				return node as Node3D
	return null

func _population() -> Node:
	if not is_instance_valid(game):
		return null
	var found: Variant = game.get("population")
	return found as Node if is_instance_valid(found) else null

## Adapter over the population's private blocker maps: the game exposes no public way to clear a
## failed or visiting resident before a lab spawn (upstream gap).
func _clear_population_blockers(population: Node, id: String) -> void:
	for key: String in ["visiting", "retry_at", "_startup_failures", "status"]:
		var block: Variant = population.get(key)
		if block is Dictionary:
			(block as Dictionary).erase(id)

## Adapter over the LivingWorld's private `_sync_roster`: the game exposes no public roster-sync
## hook (upstream gap).
func _sync_life_roster(population: Node) -> void:
	var life: Variant = population.get("life")
	if is_instance_valid(life) and (life as Node).has_method("_sync_roster"):
		(life as Node).call("_sync_roster")

func _test_ponies() -> Array:
	var out: Array = []
	if not is_instance_valid(game):
		return out
	var by_id := {}
	var list: Variant = game.get("mares")
	if list is Array:
		for node: Variant in list:
			if not is_instance_valid(node):
				continue
			var id := _pony_id(node)
			if TEST_IDS.has(id) and not by_id.has(id):
				by_id[id] = node
	for id: String in TEST_IDS:
		if by_id.has(id):
			out.append(by_id[id])
	return out

func _set_dating_record(pony: Node3D) -> String:
	if _is_young(pony):
		return "young; no dating record"
	var id := _pony_id(pony)
	var rel: Variant = pony.get_meta("relationship_runtime")
	if rel == null or not is_instance_valid(rel):
		return "no relationship runtime"
	var bonds: Variant = rel.get("bonds")
	if bonds == null or not is_instance_valid(bonds) or not bonds.has_method("record_for"):
		return "no bonds"
	var row: Dictionary = bonds.call("record_for", PONY_ID.game_id(id))
	var before := str(row.get("stage", "?"))
	row["stage"] = "dating"
	row["familiarity"] = maxf(float(row.get("familiarity", 0.0)), 80.0)
	row["trust"] = maxf(float(row.get("trust", 0.0)), 40.0)
	row["together_s"] = maxf(float(row.get("together_s", 0.0)), 3600.0)
	if row.get("plan") is Dictionary:
		row["plan"] = {}
	if row.get("offer") is Dictionary:
		row["offer"] = {}
	var stored: Variant = row.get("cooldowns", {})
	var cooldowns: Dictionary = stored if stored is Dictionary else {}
	cooldowns.erase("boundary")
	cooldowns.erase("dating")
	row["cooldowns"] = cooldowns
	bonds.call("_save", PONY_ID.game_id(id), row)
	if bonds.has_method("mark_met"):
		bonds.call("mark_met", PONY_ID.game_id(id))
	return "stage %s -> dating" % before


## Clear "met" knowledge so the pony reads as Stranger (friendship level 0). The lab reuses a
## saved test world, so a prior session's meeting receipt would otherwise keep her at Acquaintance.

func _upright(pony: Node3D) -> void:
	if not is_instance_valid(pony):
		return
	var t := pony.global_transform
	var euler := t.basis.get_euler()
	if absf(euler.x) < 0.01 and absf(euler.z) < 0.01:
		return
	var yaw := euler.y
	var scale := t.basis.get_scale()
	t.basis = Basis(Vector3.UP, yaw) * Basis.from_scale(scale)
	pony.global_transform = t
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	pony.reset_physics_interpolation()
	print("[unfplap test] upright %s rot=(%.2f, %.2f, %.2f) -> yaw=%.2f" % [
		str(pony.name), euler.x, euler.y, euler.z, yaw])

func _make_idle(pony: Node3D, stand: bool) -> String:
	var notes := PackedStringArray()
	var nav: Node = pony.get_node_or_null("Navigator")
	if nav != null:
		nav.call("stay")
		if str(nav.get("command_owner")) != "":
			notes.append("owner " + str(nav.get("command_owner")))
			nav.set("command_owner", "")
		nav.set("wander_enabled", false)
		if str(nav.get("reserved_by")) != "":
			notes.append("reserved " + str(nav.get("reserved_by")))
			nav.set("reserved_by", "")
	if pony.has_meta("active_follow"):
		pony.remove_meta("active_follow")
	if pony.get("motion_paused") == true:
		pony.set("motion_paused", false)
	# The pinned 09:11 can catch a scheduled nap; a sleeping body is not act-ready even after
	# the teleport, and the act start refuses it before its setup can wake her.
	if pony.get("sleeping") == true:
		pony.set("sleeping", false)
		notes.append("woke")
	var status: Dictionary = pony.call("posture_status") if pony.has_method("posture_status") else {}
	if stand and str(status.get("requested", "")) != "stand":
		if pony.has_method("request_posture"):
			pony.call("request_posture", "stand")
			notes.append("stand requested")
	if stand:
		_upright(pony)
	return "none" if notes.is_empty() else ", ".join(notes)

func _library_home() -> Node3D:
	for node: Node in get_tree().get_nodes_in_group("house_interiors"):
		if not is_instance_valid(node) or not node is Node3D:
			continue
		if node.has_method("place_id") and str(node.call("place_id")) == "house:golden_oak_library":
			return node as Node3D
	return null


## Put her back on the spot she stood on in the save (TEST_SPAWNS): stored position and yaw, with
## a floor snap only when the hit is close to the saved height so a roof above her cannot pull her
## up. Returns false when she has no snapshot row, so the caller falls back to the library row.

func _pony_id(pony: Variant) -> String:
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.from(str((pony as Node).get_meta("relationship_id", "")),
		(pony as Node).get("identity"))


## The game's young flag: true for fillies and colts alike. Young test ponies never get a
## romance tier, a dating record, a romance hotkey or a bed invite.

func _is_young(pony: Variant) -> bool:
	if not is_instance_valid(pony):
		return false
	var identity: Variant = (pony as Node).get("identity")
	return identity != null and bool(identity.get("filly"))

func _impressions() -> Node:
	if not is_instance_valid(game):
		return null
	var context: Variant = game.get("world_context")
	if not is_instance_valid(context):
		return null
	var impressions: Variant = context.get("impressions")
	return impressions as Node if is_instance_valid(impressions) else null

## Spawn one mare through the game's own streamer; the normal world is already reconciling, so
## the loop only waits for her actor. The lab writes her readiness and idles her afterwards.
## Adapter over the population config's private assignments/saved maps: the game exposes no
## public assignment or spawn-row write (upstream gap). The edit is memory only;
## population.json is not saved.
func _spawn_lab_mare(id: String) -> Node3D:
	var population := _population()
	if not is_instance_valid(population):
		return null
	var at := _test_spawn_point()
	if not at.is_finite():
		return null
	var config: Variant = population.get("config")
	var assignments: Variant = config.get("assignments") if config != null else null
	if not assignments is Dictionary:
		return null
	var game_id := PONY_ID.game_id(id)
	(assignments as Dictionary)[game_id] = "horseville"
	var saved: Variant = population.get("saved")
	if saved is Dictionary:
		(saved as Dictionary)[game_id] = {"region": "horseville", "position": at,
			"rotation": Vector3.ZERO, "resume": {}}
	_clear_population_blockers(population, game_id)
	_sync_life_roster(population)
	_lift_nearby_cap()
	var deadline := Time.get_ticks_msec() + 60000
	var pony: Node3D = null
	while Time.get_ticks_msec() < deadline and is_instance_valid(game) and is_inside_tree():
		pony = _find_live_pony(id)
		if is_instance_valid(pony):
			break
		population.call("reconcile")
		await get_tree().process_frame
	_restore_nearby_cap()
	return pony


func _sleep(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _finish_lab() -> void:
	if _reported:
		return
	_reported = true
	_capturing = false
	_perf_off()
	if _api_connected and _api != null:
		if _api.act_progress.is_connected(_on_progress):
			_api.act_progress.disconnect(_on_progress)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), false)
	var report := _report()
	var dir := DirAccess.open("user://")
	if dir != null:
		dir.make_dir_recursive("unfplap-perf")
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var path := OUT_DIR + "/live-%s.json" % stamp
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		print("[unfplap perf] could not write %s" % path)
		_cleanup()
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(report))
	file.close()
	var absolute := ProjectSettings.globalize_path(path)
	print("[unfplap perf] wrote %s" % absolute)
	print("[unfplap perf] PERF_REPORT %s" % absolute)
	print("[unfplap perf] PERF_%s scenarios=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "PARTIAL", _scenarios.size(), _errors.size()])
	_cleanup()
	await _sleep(0.2)
	get_tree().quit(0 if _errors.is_empty() else 1)


## The engine's reported V-Sync mode. The Vulkan swapchain can still fall back to enabled after
## this answers; the report reads the engine's own warning from the run log for that case.
static func _vsync_name() -> String:
	match DisplayServer.window_get_vsync_mode():
		DisplayServer.VSYNC_DISABLED:
			return "disabled"
		DisplayServer.VSYNC_ENABLED:
			return "enabled"
		DisplayServer.VSYNC_ADAPTIVE:
			return "adaptive"
		DisplayServer.VSYNC_MAILBOX:
			return "mailbox"
	return "unknown"


## The distribution, not the kernel family: `OS.get_name()` answers "Linux", which hides Debian.
static func _os_name() -> String:
	var distro := OS.get_distribution_name()
	return distro if not distro.is_empty() else OS.get_name()


func _report() -> Dictionary:
	var quality: Variant = get_node_or_null("/root/Quality")
	var memory: Dictionary = OS.get_memory_info()
	var ram_gb := snappedf(float(memory.get("physical", 0)) / 1073741824.0, 0.1)
	# On Linux the engine's version alias is the version id, not the codename.
	var os_alias := OS.get_version_alias()
	if os_alias == OS.get_version():
		os_alias = ""
	return {
		"schema": 1,
		"run": {
			"when": Time.get_datetime_string_from_system(true),
			"engine": Engine.get_version_info(),
			"gpu": RenderingServer.get_video_adapter_name(),
			"processor": OS.get_processor_name(),
			"cores": OS.get_processor_count(),
			"ram_gb": ram_gb,
			"os": _os_name(),
			"os_version": OS.get_version(),
			"os_alias": os_alias,
			"os_session": OS.get_environment("XDG_CURRENT_DESKTOP"),
			"display": DisplayServer.get_name(),
			"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
			"vsync": _vsync_name(),
			"vsync_requested": "disabled",
			"refresh_hz": DisplayServer.screen_get_refresh_rate(
				DisplayServer.window_get_current_screen()),
			"max_fps": Engine.max_fps,
			"mod_version": _mod_version(),
			"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
			"world": str(game.get("context_world_id")) if is_instance_valid(game) else "",
			"season": _season_name(),
			"pony_size": C.pony_size,
			"debug_mode": L.enabled,
			"debug_forced": _debug_forced,
			"perf_output": "view",
			"quality_preset": int(quality.get("preset")) if quality != null and quality.get("preset") != null else -1,
			"settings": {
				"anatomy_mode": C.anatomy_mode,
				"estrus_cycle": C.estrus_cycle,
				"anatomy_oral": C.anatomy_oral,
				"anatomy_holes": C.anatomy_holes,
				"anatomy_fluid": C.anatomy_fluid,
				"kissing_reactions": C.kissing_reactions,
				"max_pony_climaxes": C.max_pony_climaxes,
				"perf_mode": C.perf_mode,
				"debug_mode_saved": C.debug_mode,
			},
			"population": _live_ponies().size(),
			"test_population": _test_ponies().size(),
			"panties": _panties,
			"panty_kind": PANTY_KIND,
			# What the lab turns off for its own numbers, as opposed to a shipped setting.
			"disabled": ["time", "sleep"],
		},
		"scenarios": _scenarios,
		"errors": _errors,
	}


static func _mod_version() -> String:
	return WORLD.mods().version_of("unfplap")
