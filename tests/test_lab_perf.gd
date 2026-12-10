extends "res://mods/unfplap/tests/test_lab.gd"
## Automated perf lab: the world baseline and both offerable poses, sampled every frame.
## Run on demand only: it needs the live display, is not a suite, and is never part of the test
## gate or CI. The profiler's window rows and per-frame totals are both captured, so the report can
## show a stacked per-frame chart and the chunk tree that explains each second.
##   ./lab-perf.sh
##
## It is a lab, not a suite: it needs the live world, the real rigs and the profiler's panel.
## Everything is scripted; the run writes one JSON under user:// and quits.

const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("tests/test_lab_perf")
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
## The two poses, each with the test mare that starts it. A separate mare keeps the second act
## clear of the first act's mood and aftercare.
const ACT_MARES := {"missionary": "rarity", "standing": "fluttershy"}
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
	super._ready()
	process_priority = 200
	_start_ms = Time.get_ticks_msec()
	_deadline_ms = _start_ms + ACT_DEADLINE_MS
	_head = FrameHead.new()
	_head.name = "PerfLabHead"
	_head.process_priority = 99
	add_child(_head)


func run() -> void:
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
	_bed = _treebrary_bed()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _run_world()
	await _run_pose(CATALOG.MISSIONARY)
	await _run_pose(CATALOG.STANDING)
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


## One pose's full arc. The start capture opens before the request so the pose load and entrance
## are in it; active runs on the act's own auto stroke; the climax is forced, then the act key
## moves the act to the afterglow and ends it.
func _run_pose(pose: String) -> void:
	var mare_id := str(ACT_MARES.get(pose, ""))
	var mare := _pony(mare_id)
	if not is_instance_valid(mare):
		_errors.append("%s: mare %s is not live" % [pose, mare_id])
		return
	if pose == CATALOG.MISSIONARY and not is_instance_valid(_bed):
		_errors.append("%s: the treebrary guest bed is missing" % pose)
		return
	if pose == CATALOG.MISSIONARY and not _entry_act_ready(mare_id):
		_errors.append("%s: %s is not act-ready" % [pose, mare_id])
		return
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = mare
	request.mare_id = mare_id
	request.pose = pose
	request.source = "bed_side" if pose == CATALOG.MISSIONARY else ""
	request.bed = _bed if pose == CATALOG.MISSIONARY else null
	request.is_private = WORLD.is_private(mare)
	_perf_on()
	await _sleep(WARMUP_S)
	_api_state = ""
	_last_result = {}
	_begin_capture(pose + "_start", pose.capitalize() + " · start", true)
	var lock: Variant = _entry.get("act_lock")
	if lock == null:
		_end_capture(false, "the act lock is missing")
		_errors.append("%s: the act lock is missing" % pose)
		return
	var started: Variant = lock.call("acquire", request)
	if not started is Node:
		_end_capture(false, "the start was refused")
		_errors.append("%s: the act start was refused" % pose)
		return
	_act = started as Node
	if not await _wait_state(["POSING_IN", "ACTIVE"], STATE_WAIT_S):
		_end_capture(false, "the start never reached the live state")
		_errors.append("%s: the start never reached the live state" % pose)
		_cleanup_act()
		return
	await _sleep(START_S)
	_end_capture(true, "state=%s" % _state_now())
	if not is_instance_valid(_act) or not await _wait_state(["ACTIVE"], STATE_WAIT_S):
		_errors.append("%s: the act left the active state before the active capture" % pose)
		_cleanup_act()
		return
	_auto_on()
	await _sleep(WARMUP_S)
	await _capture(pose + "_active", pose.capitalize() + " · active", ACTIVE_S, true)
	var forced := _force_climax()
	await _capture(pose + "_climax", pose.capitalize() + " · climax", CLIMAX_S, true)
	for attempt in 3:
		if _state_now() == "AFTERGLOW":
			break
		# A one-climax act returns to ACTIVE after the climax span; a fresh hold opens the afterglow.
		if _state_now() == "ACTIVE":
			await _hold_act_key(0.7)
		await _wait_state(["AFTERGLOW"], 2.0)
	if is_instance_valid(_act) and _state_now() == "AFTERGLOW":
		await _capture(pose + "_afterglow", pose.capitalize() + " · afterglow", AFTERGLOW_S, true)
	else:
		_errors.append("%s: the act did not reach the afterglow (forced=%s)" % [pose, str(forced)])
	_begin_capture(pose + "_finish", pose.capitalize() + " · finish", true)
	if is_instance_valid(_act):
		if _state_now() != "AFTERGLOW":
			await _hold_act_key(0.7)
			await _wait_state(["AFTERGLOW"], 4.0)
		await _hold_act_key(0.7)
	await _wait_gone(6.0)
	await _sleep(FINISH_S)
	_end_capture(true, "state=%s" % _api_state)
	_cleanup_act()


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
	for node: Variant in _test_ponies():
		if _pony_id(node) == id:
			return node as Node3D
	return null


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
			"world_setup": "normal lab: population, life, needs and time paused; background AI off",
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
