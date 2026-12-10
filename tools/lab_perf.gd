extends "res://mods/unfplap/tools/lab.gd"
## Automated perf lab: the world baseline and the act blocks, sampled every frame.
## Run on demand only: it needs display :0, is not a suite, and is never part of the test gate or
## CI. The profiler's window rows and per-frame totals are both captured, so the report can show a
## stacked per-frame chart and the chunk tree that explains each second.
##   ./lab-perf.sh
##
## The world is the game's own: population, life, needs and background AI all run; the clock is
## pinned at 09:11. The lab only prepares the act mares' durable state, teleports the pair into
## Twilight's library and starts the acts there - rarity/missionary on her bed, fluttershy/standing
## in the room, and chrysalis/standing after a shape change in and back. Every act runs the lean,
## caress, kiss and smack stages as their own reported scenarios.
## Everything is scripted; the run writes one JSON under user:// and quits.

const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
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
## The three act blocks, each with its own mare so one act's mood and aftercare never colour the
## next. `chrysalis_standing` reuses the standing pose for the changeling check.
const ACT_MARES := {"missionary": "rarity", "standing": "fluttershy", "chrysalis_standing": "chrysalis"}
## Twilight's bed is the missionary venue; both acts play inside her library.
const BED_ID := "twilight_sparkle"
## The shape Chrysalis wears for her act; she is herself again after it.
const TRANSFORM_ID := "twilight_sparkle"
## The game's pony size preset: JRHNBR (`mounting`, scale 1.35), pinned for the run.
const PONY_SIZE := "mounting"
## The four command stages every act runs, as hold(seconds) or tap(seconds).
const STAGES := [
	["lean", KEY_E, 2.0, false],
	["caress", KEY_A, 2.5, false],
	["kiss", KEY_F, 2.5, false],
	["smack", KEY_G, 1.5, true],
]
## The act's callback roots are split one level for the per-frame chart: the act node, its state
## step, its presentation callback, and the state's present step. Their direct children become
## stack rows, so a frame shows the act's functional parts instead of one opaque block.
const STACK_EXPAND := ["act_physics", "act_state", "act_render", "act_present",
	"anatomy_process", "anatomy_coat_line"]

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
var _bed: Node3D = null
var _act: Node = null
var _api_state := ""
var _last_result: Dictionary = {}
var _api_connected := false
var _start_ms := 0
var _deadline_ms := 0
var _scenarios: Array = []
var _errors: Array[String] = []
var _reported := false
var _old_pony_size := ""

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
	normal_world = true
	super._ready()
	process_priority = 200
	_start_ms = Time.get_ticks_msec()
	_deadline_ms = _start_ms + ACT_DEADLINE_MS
	_head = FrameHead.new()
	_head.name = "PerfLabHead"
	_head.process_priority = 99
	add_child(_head)


func run() -> void:
	_pin_pony_size()
	await super.run()
	if not is_instance_valid(game) or not _done:
		_errors.append("world setup failed")
		_finish_lab()
		return
	_entry = get_node_or_null("/root/Mods/unfplap")
	if _entry == null:
		_errors.append("mod entry is missing")
		_finish_lab()
		return
	_api = _entry.get("api")
	_connect_api()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_pin_clock()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _run_world()
	await _run_pose(CATALOG.MISSIONARY, "rarity", "rarity_missionary", "rarity/missionary")
	await _run_pose(CATALOG.STANDING, "fluttershy", "fluttershy_standing", "fluttershy/standing")
	await _run_pose(CATALOG.STANDING, "chrysalis", "chrysalis_standing", "chrysalis/standing")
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


## The world baseline twice: with the profiler off (a clean frame trace) and on (the chunk
## attribution and the entry's own per-frame cost).
func _run_world() -> void:
	_perf_off()
	# The first minute is the settling trace: the zone stream, the first skeleton writes and the
	# hair/mesh assembly still run. Measure the world only after they are done.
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
## state, teleports the pair into Twilight's library and starts there. The start capture opens
## before the request so the pose load and entrance are in it; active runs on the act's own auto
## stroke; the climax is forced, then the act key moves the act to the afterglow and ends it.
func _run_pose(pose: String, mare_id: String, tag: String, label: String) -> void:
	var mare := await _act_mare(mare_id)
	if not is_instance_valid(mare):
		_errors.append("%s: mare %s is not live" % [tag, mare_id])
		return
	if tag == "chrysalis_standing":
		_perf_on()
		await _sleep(WARMUP_S)
		var changed := await _transform_chrysalis(tag, label, true)
		if not is_instance_valid(changed):
			_errors.append("%s: the transform in failed" % tag)
			return
		mare = changed
	_prepare_act_mare(mare)
	_aside_twilight(mare)
	var slot := 1 if tag == "chrysalis_standing" else 0
	var bed: Node3D = null
	if pose == CATALOG.MISSIONARY:
		bed = _teleport_to_bed(mare)
		if not is_instance_valid(bed):
			_errors.append("%s: Twilight's bed is missing" % tag)
			return
	else:
		_teleport_to_room(mare, slot)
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
	_api_state = ""
	_last_result = {}
	_begin_capture(tag + "_start", label + " · start", true)
	var lock: Variant = _entry.get("act_lock")
	if lock == null:
		_end_capture(false, "the act lock is missing")
		_errors.append("%s: the act lock is missing" % tag)
		return
	var started: Variant = null
	for attempt in 3:
		_make_idle(mare, true)
		started = lock.call("acquire", request)
		if started is Node:
			break
		await _sleep(0.5)
		_teleport_for(pose, mare, bed, slot)
	if not started is Node:
		_end_capture(false, "the start was refused")
		_errors.append("%s: the act start was refused" % tag)
		return
	_act = started as Node
	if not await _wait_state(["POSING_IN", "ACTIVE"], STATE_WAIT_S):
		_end_capture(false, "the start never reached the live state")
		_errors.append("%s: the start never reached the live state" % tag)
		_cleanup_act()
		return
	await _sleep(START_S)
	_end_capture(true, "state=%s" % _state_now())
	if not is_instance_valid(_act) or not await _wait_state(["ACTIVE"], STATE_WAIT_S):
		_errors.append("%s: the act left the active state before the active capture" % tag)
		_cleanup_act()
		return
	_auto_on()
	await _sleep(WARMUP_S)
	await _capture(tag + "_active", label + " · active", ACTIVE_S, true)
	for stage: Array in STAGES:
		await _stage(tag, label, str(stage[0]), int(stage[1]), float(stage[2]), bool(stage[3]))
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
	if tag == "chrysalis_standing":
		var herself := await _transform_chrysalis(tag, label, false)
		if is_instance_valid(herself):
			mare = herself
	_leave_venue(mare)


## One command stage inside a live act: the key is held (or tapped, for the smack) for the span,
## and the span is its own scenario in the report.
func _stage(tag: String, label: String, name: String, key: int, seconds: float, tap: bool) -> void:
	_begin_capture(tag + "_" + name, label + " · " + name, true)
	if tap:
		_key_event(key, true)
		await _sleep(0.08)
		_key_event(key, false)
	else:
		_key_event(key, true)
	await _sleep(seconds)
	if not tap:
		_key_event(key, false)
	_end_capture(true, "state=%s" % _state_now())


func _key_event(key: int, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = pressed
	Input.parse_input_event(event)


## The changelings pack's flame change, captured as its own scenario: into a borrowed shape before
## her act and back to herself after it.
func _transform_chrysalis(tag: String, label: String, into: bool) -> Node3D:
	var mod := _changelings()
	if mod == null:
		return null
	var want := TRANSFORM_ID if into else ""
	_begin_capture(tag + ("_transform_in" if into else "_transform_out"),
		label + (" · transform in" if into else " · transform out"), true)
	if into:
		if str(mod.get("disguised_as")) != want:
			mod.call("disguise", want)
	else:
		if str(mod.get("disguised_as")) != "":
			mod.call("reveal")
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		await _sleep(0.1)
		if str(mod.get("disguised_as")) == want and not bool(mod.get("busy")):
			break
	_end_capture(true, "form=%s" % str(mod.get("disguised_as")))
	return _pony("chrysalis")


## Twilight lives in the library and the acts need the room; she waits on the path outside.
func _aside_twilight(mare: Node3D) -> void:
	var twilight := _pony("twilight_sparkle")
	if not is_instance_valid(twilight) or twilight == mare:
		return
	var home := _library_home()
	if not is_instance_valid(home) or not home.has_method("outside"):
		return
	var outside_value: Variant = home.call("outside")
	if not outside_value is Vector3 or not (outside_value as Vector3).is_finite():
		return
	var at := (outside_value as Vector3) + home.global_basis.x.normalized() * 2.0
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


func _capture(id: String, label: String, seconds: float, profiled: bool) -> void:
	_begin_capture(id, label, profiled)
	await _sleep(seconds)
	_end_capture(true, "state=%s" % _state_now())


func _begin_capture(id: String, label: String, profiled: bool) -> void:
	_scenario = {
		"id": id,
		"label": label,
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
	var children: Dictionary = {}
	for key: Variant in deltas:
		var parent := str(parents.get(key, ""))
		if parent.is_empty():
			continue
		var list: Array = children.get(parent, [])
		list.append(str(key))
		children[parent] = list
	var roots: Dictionary = {}
	for key: Variant in deltas:
		var parent := str(parents.get(key, ""))
		if parent.is_empty() or not totals.has(parent):
			_add_stack(str(key), deltas, children, roots)
	return roots


## One stack row: an expanded parent becomes its direct children plus its own residual, so the
## rows partition the parent's time instead of adding a whole subtree on top of its parts.
func _add_stack(key: String, deltas: Dictionary, children: Dictionary, out: Dictionary) -> void:
	if not STACK_EXPAND.has(key):
		out[key] = float(out.get(key, 0.0)) + float(deltas.get(key, 0)) / 1000.0
		return
	var child_total := 0
	for child: String in children.get(key, []):
		child_total += int(deltas.get(child, 0))
	var residual := int(deltas.get(key, 0)) - child_total
	if residual > 0:
		out[key + " · self"] = float(residual) / 1000.0
	for child: String in children.get(key, []):
		_add_stack(child, deltas, children, out)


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


## The window's outer chunks: a row is a root when no earlier row owns it at a shallower depth.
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


## The act's own state, mapped to the public API vocabulary the report uses.
func _state_now() -> String:
	if not is_instance_valid(_act):
		return _api_state
	var ctx: Variant = _act.call("context")
	if ctx == null:
		return _api_state
	var live: Variant = ctx.get("live")
	var name := str(live.get("state")) if live != null else ""
	if name == "Start":
		return "POSING_IN"
	if name == "Progress":
		return "CLIMAX" if bool(ctx.get("climax")) else "ACTIVE"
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
	var ctx: Variant = _act.call("context")
	if ctx != null and ctx.get("input") != null:
		ctx.get("input").call("toggle_auto")


func _force_climax() -> bool:
	if not is_instance_valid(_act):
		return false
	var ctx: Variant = _act.call("context")
	if ctx == null or ctx.get("readiness") == null:
		return false
	return bool(ctx.get("readiness").call("force_climax"))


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
		var row: Dictionary = xp.get(id, impressions.call("xp_for", id))
		row["friendship"] = maxi(int(row.get("friendship", 0)), 500)
		if not _is_young(pony):
			row["romance"] = 900
		xp[id] = row
		impressions.set("xp", xp)
	if not _is_young(pony):
		_set_dating_record(pony)
	var history: Dictionary = WORLD.mods().state(ACT_HISTORY.MOD_ID).rows
	if ACT_HISTORY.reset(history, id):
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
		_teleport_to_room(mare, slot)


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


## Standing on the library's ground floor, where the floor is solid: the doorway point moved a
## couple of metres into the room, with the two slots apart so the second act never lands on the
## first mare's spot.
func _teleport_to_room(mare: Node3D, slot: int) -> void:
	var home := _library_home()
	var spot := _room_spot(home, slot, mare)
	var inward := _toward_room(home, spot)
	var player_at := spot + inward * 1.3
	_place_pony(mare, spot, _yaw_toward(spot, player_at))
	_place_player(player_at, spot - player_at)


## The ground-floor room point for one act slot, dropped onto the floor by a ray.
func _room_spot(home: Node3D, slot: int, mare: Node3D) -> Vector3:
	var at := Vector3.ZERO
	var found := false
	if is_instance_valid(home) and home.has_method("inside"):
		var inside_value: Variant = home.call("inside")
		if inside_value is Vector3 and (inside_value as Vector3).is_finite():
			var inside := inside_value as Vector3
			var inward := _toward_room(home, inside)
			var right := inward.cross(Vector3.UP).normalized()
			at = inside + inward * 2.4 + right * (float(slot) * 1.8 - 0.9)
			found = true
	if not found:
		var body := game.get("player") as Node3D
		at = body.global_position if is_instance_valid(body) else Vector3.ZERO
	return _on_floor(at, _exclude_for(mare))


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


## Clear the venue for the next block: the mare who just finished walks back out to the library
## path, so a later teleport cannot stack two bodies on one spot.
func _leave_venue(mare: Node3D) -> void:
	if not is_instance_valid(mare):
		return
	var home := _library_home()
	var at := Vector3.ZERO
	if is_instance_valid(home) and home.has_method("outside"):
		var outside_value: Variant = home.call("outside")
		if outside_value is Vector3 and (outside_value as Vector3).is_finite():
			at = outside_value as Vector3
	if at == Vector3.ZERO:
		var body := game.get("player") as Node3D
		if not is_instance_valid(body):
			return
		at = body.global_position + Vector3(0, 0, 2.0)
	_place_pony(mare, _on_floor(at, _exclude_for(mare)), 0.0)
	_make_idle(mare, true)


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


func _place_player(at: Vector3, facing: Vector3) -> void:
	var body := game.get("player") as Node3D
	if not is_instance_valid(body) or not body.is_inside_tree():
		return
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
	if _api.has_signal("act_result"):
		_api.act_result.connect(_on_result)
	_api_connected = true


func _on_progress(data: Dictionary) -> void:
	_api_state = str(data.get("state", ""))


func _on_result(data: Dictionary) -> void:
	_last_result = data


func _perf_on() -> void:
	L.set_debug(true)
	PERF.perf_enabled(false)
	PERF.perf_view_enabled(true)


func _perf_off() -> void:
	PERF.perf_enabled(false)
	PERF.perf_view_enabled(false)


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
		if _api.has_signal("act_result") and _api.act_result.is_connected(_on_result):
			_api.act_result.disconnect(_on_result)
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
		get_tree().quit(1)
		return
	file.store_string(JSON.stringify(report))
	file.close()
	var absolute := ProjectSettings.globalize_path(path)
	print("[unfplap perf] wrote %s" % absolute)
	print("[unfplap perf] PERF_REPORT %s" % absolute)
	print("[unfplap perf] PERF_%s scenarios=%d errors=%d" % [
		"PASS" if _errors.is_empty() else "PARTIAL", _scenarios.size(), _errors.size()])
	_restore_pony_size()
	await _sleep(0.2)
	get_tree().quit(0 if _errors.is_empty() else 1)


func _report() -> Dictionary:
	var quality: Variant = get_node_or_null("/root/Quality")
	var memory: Dictionary = OS.get_memory_info()
	var ram_gb := snappedf(float(memory.get("physical", 0)) / 1073741824.0, 0.1)
	return {
		"schema": 1,
		"run": {
			"when": Time.get_datetime_string_from_system(true),
			"engine": Engine.get_version_info(),
			"gpu": RenderingServer.get_video_adapter_name(),
			"processor": OS.get_processor_name(),
			"cores": OS.get_processor_count(),
			"ram_gb": ram_gb,
			"os": OS.get_name(),
			"os_version": OS.get_version(),
			"display": DisplayServer.get_name(),
			"window": [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y],
			"vsync": "disabled",
			"max_fps": 0,
			"mod_version": _mod_version(),
			"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
			"world_id": _arg("--world-id"),
			"quality_preset": int(quality.get("preset")) if quality != null and quality.get("preset") != null else -1,
			"settings": {
				"anatomy_mode": C.anatomy_mode,
				"estrus_cycle": C.estrus_cycle,
				"anatomy_oral": C.anatomy_oral,
				"anatomy_holes": C.anatomy_holes,
				"anatomy_fluid": C.anatomy_fluid,
				"pantyhose_undress": C.pantyhose_undress,
				"pantyhose_bulge": C.pantyhose_bulge,
				"kissing_reactions": C.kissing_reactions,
				"max_pony_climaxes": C.max_pony_climaxes,
				"perf_mode": C.perf_mode,
				"debug_mode": C.debug_mode,
			},
			"population": _live_ponies().size(),
			"test_population": _test_ponies().size(),
			"test_mare": ACT_MARES,
			"world_setup": "normal world: population, life, needs and background AI run; pony size JRHNBR; the lab teleports the pair to Twilight's library",
			"profiler": "panel on (Show) so the window rows exist without the console print",
		},
		"scenarios": _scenarios,
		"errors": _errors,
	}


static func _arg(key: String) -> String:
	var args := OS.get_cmdline_user_args()
	var at := args.find(key)
	return args[at + 1] if at >= 0 and at + 1 < args.size() else ""


static func _mod_version() -> String:
	for row: Dictionary in WORLD.mods().list():
		if str(row.get("id", "")) == "unfplap":
			return str(row.get("version", ""))
	return ""
