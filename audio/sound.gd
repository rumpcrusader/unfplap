extends RefCounted
## The base-game act sounds: breath cadence, gain and climax squee, played as events on the game's
## bounded interaction-sound mixer. The service resets the clocks per act and this module owns no
## players or bus of its own.

const WORLD := preload("res://mods/unfplap/world/api.gd")

const BREATH_EVENT := "unfplap_breath"
const CLIMAX_EVENT := "unfplap_climax"
const BREATH_BASE_INTERVAL_S := 0.9
const BREATH_MIN_INTERVAL_S := 0.2
const BREATH_CLIMAX_INTERVAL_S := 0.85
const BREATH_RATE_CAP := 10.0
const BREATH_FADE_S := 2.5
const AFTERGLOW_BREATH_FADE_S := 5.0
## Full-strength breath level; the tick passes the gain's delta from it to the mixer.
const BREATH_TOP_DB := -18.0

var _breath_streams: Array[AudioStream] = []
var _climax_streams: Array[AudioStream] = []
var _breath_clock := 0.0
var _breath_gain := 0.0


## Load the base-game streams once for the catalogue. Idempotent, so the audio service builds it
## once; the per-act cost is the clock reset.
func build() -> void:
	if not _breath_streams.is_empty():
		return
	for i: int in range(1, 15):
		var path := "res://world/audio/pony/breath_%02d.wav" % i
		if ResourceLoader.exists(path):
			var stream: Resource = load(path)
			if stream is AudioStream:
				_breath_streams.append(stream)
	for path: String in ["res://world/audio/pony/squee_1.ogg",
			"res://world/audio/pony/squee_2.ogg"]:
		if ResourceLoader.exists(path):
			var stream: Resource = load(path)
			if stream is AudioStream:
				_climax_streams.append(stream)


## The breath and squee specs for the game's interaction-sound catalogue.
func event_specs() -> Dictionary:
	build()
	return {
		BREATH_EVENT: {
			"streams": _breath_streams,
			"volume_db": BREATH_TOP_DB,
			"distance": 8.0,
			"cooldown": 0.0,
			"pitch_min": 1.0,
			"pitch_max": 1.0,
			"priority": 0,
			"concurrency": 1,
			"spatial": true,
			"world_audio": true,
			"bus": "SFX",
		},
		CLIMAX_EVENT: {
			"streams": _climax_streams,
			"volume_db": 0.0,
			"distance": 10.0,
			"cooldown": 0.5,
			"pitch_min": 0.95,
			"pitch_max": 1.05,
			"priority": 2,
			"concurrency": 1,
			"spatial": true,
			"world_audio": true,
			"bus": "SFX",
		},
	}


## A new act: the breath starts quiet and its clock restarts.
func reset_act() -> void:
	_breath_clock = 0.0
	_breath_gain = 0.0


## Stop the breath cadence; an already-playing short sample finishes on the mixer.
func silence() -> void:
	_breath_clock = 0.0


## Drop the loaded streams. Only the service's shutdown calls this.
func stop() -> void:
	reset_act()
	_breath_streams.clear()
	_climax_streams.clear()


## The breath phase for one act state and its climax phase; an empty phase means no breath work.
static func phase_for_state(state: String, climax := false) -> String:
	match state:
		"Progress":
			return "climax" if climax else "active"
		"Afterglow":
			return "afterglow"
	return ""


func stop_breath() -> void:
	_breath_clock = 0.0


func play_climax(source: Node3D, at: Vector3) -> void:
	WORLD.sound().play(source, CLIMAX_EVENT, {}, at)


## Gain follows the plap rate, jumps loud at climax, and fades out over 5 s in afterglow.
func breath_tick(source: Node3D, delta: float, phase: String, rate_raw: float, at: Vector3) -> void:
	if phase.is_empty():
		return
	if _breath_streams.is_empty():
		return
	var rate := clampf(rate_raw / BREATH_RATE_CAP, 0.0, 1.0)
	var target := 0.0
	var fade := BREATH_FADE_S
	if phase == "active":
		target = rate
	elif phase == "climax":
		target = 1.0
		fade = 0.25
	else:
		target = 0.0
		fade = AFTERGLOW_BREATH_FADE_S
	_breath_gain = move_toward(_breath_gain, target, delta / fade)
	# Climax volume matches the kiss/plap level, not a shout.
	var max_db := -22.0 if phase == "climax" else -18.0
	var db := lerpf(-42.0, max_db, _breath_gain)
	_breath_clock -= delta
	if _breath_clock > 0.0:
		return
	if _breath_gain < 0.02:
		_breath_clock = 0.4
		return
	var interval := lerpf(BREATH_BASE_INTERVAL_S, BREATH_MIN_INTERVAL_S, rate)
	if phase == "climax":
		interval = BREATH_CLIMAX_INTERVAL_S
	elif phase == "afterglow":
		interval = 1.4
	_breath_clock = interval
	WORLD.sound().play(source, BREATH_EVENT, {
		"volume_db": db - BREATH_TOP_DB,
		"pitch": 1.0 + rate * 0.2,
	}, at)
