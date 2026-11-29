extends RefCounted
## The act's consent part: the tolerance warning, its one line, the stop facts and the physical
## refusal. One per act. The Act polls `tick()` from the live phases and applies `STOP` through
## Finish; the meter's own math stays in `act/readiness/tolerance.gd`.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const FACE := preload("res://mods/unfplap/act/face/face.gd")
const BEAT := preload("res://mods/unfplap/shared/face_beat.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const LOG := preload("res://mods/unfplap/shared/log.gd")

## One frame's verdict. Only `STOP` is a verb for the Act; `WARN` presented itself.
const NONE := 0
const WARN := 1
const STOP := 2


## The facts a stop route needs. `null` from `begin_stop()` means this is not a live stop or she
## already stopped.
class Stop extends RefCounted:
	var strict := false
	var distress := 0.0
	var tolerance := "normal"


## The body and the act's collaborators; the Act re-binds the body after a swap.
var mare: Node3D = null
var host: Node = null
var mare_id := ""
var event_id := ""
var face: FACE = null
## The Progress state's meter. It owns the part; it hands the same handle here when it starts.
var readiness: READINESS = null
var dialogue: DIALOGUE = null
var history: HISTORY = null
## The Act is in a live phase. The afterglow and the restore set this false.
var live := false
var stopped_by_her := false
## The reason text of the last stop decision (`smack`, `debug`, ...).
var stop_kind := ""
## The queued warning line, so a later warning or a stop can cancel it. Consent owns its one line.
var warning_key := ""
## The warning stage already presented, so a polled meter cannot present the same warning twice.
var warning_stage := 0
var tolerance := "normal"
var first_time := false
## A paused Debug-panel request, consumed on the next tick.
var _debug := ""
## A stop the meter reported; the Act's next frame applies it.
var _pending_stop := false
var _pending_kind := ""


func _init(mare_in: Node3D, host_in: Node, mare_id_in: String, event_id_in: String,
		face_in: FACE, dialogue_in: DIALOGUE, history_in: HISTORY) -> void:
	mare = mare_in
	host = host_in
	mare_id = mare_id_in
	event_id = event_id_in
	face = face_in
	dialogue = dialogue_in
	history = history_in


## The Progress state owns the readiness part; it hands the same handle here when it enters.
## Consent reads the meter and never scores it.
func bind_readiness(value: READINESS) -> void:
	readiness = value


## A body swap re-points the same part at the new body; the stop state is unchanged.
func rebind(mare_in: Node3D) -> void:
	mare = mare_in


## A new act: no line from the last one can still be owned, and the live phase begins.
func start(tolerance_in: String, first_time_in: bool) -> void:
	tolerance = tolerance_in
	first_time = first_time_in
	live = true
	reset()


## The afterglow or the restore has begun; no stop can still be applied.
func end_act() -> void:
	live = false


## The live phases are over for this tick but the act is not ended (a body swap suspension).
func set_live(value: bool) -> void:
	live = value


## A new act: no line from the last one can still be owned.
func reset() -> void:
	warning_key = ""
	stop_kind = ""
	warning_stage = 0
	stopped_by_her = false
	_debug = ""
	_pending_stop = false
	_pending_kind = ""


## One decision from the meter: a warning presents itself now, two in one frame are two
## presentations, and a stop waits for the Act's next frame where Finish runs.
func on_tolerance(warning: int, stop: bool, distress: float, kind: String) -> void:
	if not live or stopped_by_her:
		return
	if warning > 0:
		warn(warning, distress)
	elif stop:
		_pending_stop = true
		_pending_kind = kind


## One consent tick in a live phase. A forced debug warning or stop is consumed here so it lands
## on the next frame after the Debug panel closes. A polled meter warning is presented once.
func tick(_delta: float) -> int:
	if not live:
		return NONE
	if not _debug.is_empty():
		var action := _debug
		_debug = ""
		if action == "warning":
			# A debug warning is not the meter's stage, so it cannot spend the real warning.
			_present_warning(1, false)
			queue_warning(1)
			return WARN
		stop_kind = "debug"
		return STOP
	if _pending_stop and not stopped_by_her:
		_pending_stop = false
		stop_kind = _pending_kind
		return STOP
	if stopped_by_her:
		return NONE
	if readiness == null:
		return NONE
	if readiness.stopped():
		stop_kind = "readiness"
		return STOP
	var stage := readiness.tolerance_warning()
	if stage > warning_stage:
		warn(stage, readiness.distress())
		return WARN
	return NONE


## Present one warning: the cue, the face beat, one generated line and the log.
func warn(level: int, distress: float) -> void:
	_present_warning(level, true)
	queue_warning(level)
	LOG.debug("neglect warning=%d tier=%s distress=%.1f kind=%s", [
		level, tolerance, distress, _last_dislike()])


## Present the cue and the face beat once; the line is queued by the public `warn()`.
func _present_warning(level: int, track: bool) -> void:
	if track:
		warning_stage = maxi(warning_stage, level)
	var cue := "She doesn't like that." if level <= 1 else "She is warning you."
	if readiness != null:
		readiness.cue(cue, 4.0)
	if is_instance_valid(face) and is_instance_valid(mare):
		face.ensure_bound(mare, host)
		face.act_beat("warning", face_context(), C.face_debug)


## The consent beat's act values: the same two the face table reads at every act moment.
func face_context() -> BEAT:
	var values := BEAT.new()
	values.first_time = first_time
	values.tolerance = tolerance
	return values


## Queue the warning line. A previous one is cancelled first, so one warning owns one line.
func queue_warning(level: int) -> void:
	if not is_instance_valid(WORLD.world_root()) or not is_instance_valid(dialogue):
		return
	if not warning_key.is_empty() and is_instance_valid(history):
		history.cancel_line(warning_key)
	var act_id := event_id
	var line_event := "%s:tolerance_warning:%d" % [event_id, Time.get_ticks_usec()]
	var valid := DIALOGUE.Validity.of(func() -> bool:
		return is_instance_valid(mare) and live and event_id == act_id)
	var fallback := ("Don't do that." if level <= 1 else "I said stop that.") \
		+ " Begin with [annoyed] or [calm]."
	warning_key = dialogue.reaction_line(
		HISTORY.Reaction.TOLERANCE_WARNING, line_event, fallback, valid)


## The line a stop supersedes must not speak after it.
func cancel_warning() -> void:
	if not warning_key.is_empty() and is_instance_valid(WORLD.world_root()) and is_instance_valid(history):
		history.cancel_line(warning_key)
	warning_key = ""


## Open a real consent stop. Returns null when this is not a live act or she already stopped;
## otherwise the preference facts the Act's stop route applies.
func begin_stop(reason: String, distress := -1.0) -> Stop:
	if stopped_by_her or not live:
		return null
	stopped_by_her = true
	stop_kind = reason
	cancel_warning()
	var out := Stop.new()
	out.strict = tolerance == "strict"
	out.distress = _distress() if distress < 0.0 else distress
	out.tolerance = tolerance
	return out


## The stop's presentation after Finish has run: only Strict asks for space and bucks, and the
## summary owns the impression while the post-act face carries it.
func finish_stop(strict: bool, upset: bool) -> void:
	if strict:
		request_space()
		buck_or_push()
	if upset and is_instance_valid(face) and is_instance_valid(mare):
		face.start_upset("angry" if strict else "annoyed")
	queue_stop_line(strict)


## Strict only: withdraw the bond's standing invitation. A body without the relationship runtime
## is a quiet no-op.
func request_space() -> void:
	if is_instance_valid(mare):
		WORLD.relationship().request_space(mare, mare_id)


## One post-act line, presented once the act is ended. The summary already says why she stopped.
func queue_stop_line(strict: bool) -> void:
	if not is_instance_valid(WORLD.world_root()) or not is_instance_valid(dialogue):
		return
	var fallback := "Stop. I don't want to continue. Not now. Begin with [angry] or [sad]."
	if strict:
		fallback = "I told you to stop. Get off me and give me space. Begin with [angry] or [sad]."
	var line_event := "tolerance_stop_%s_%d" % [mare_id, Time.get_ticks_usec()]
	var valid := DIALOGUE.Validity.of(func() -> bool:
		return is_instance_valid(mare) and not live)
	dialogue.reaction_line(HISTORY.Reaction.TOLERANCE_STOP, line_event, fallback, valid)


## The physical refusal: the game's own buck, or the knockdown when the affection cannot.
func buck_or_push() -> bool:
	if not is_instance_valid(mare) or not is_instance_valid(WORLD.world_root()):
		return false
	var affection: Node = mare.get_node_or_null("Affection")
	if affection != null:
		if WORLD.affection().buck(affection, WORLD.player_body()):
			return true
	var body: Node3D = WORLD.player_rig()
	if not is_instance_valid(body):
		return false
	var anon := WORLD.anon()
	var knockdown: Object = anon.knockdown()
	if knockdown == null:
		return false
	var direction: Vector3 = mare.global_position - body.global_position
	direction.y = 0.25
	if direction.length_squared() < 0.0001:
		direction = -body.global_basis.z
	return anon.start_knockdown(direction.normalized() * 3.0)


## The per-mare action consent this act's pose reads: `public`, `anal` or `oral`.
func allowed(action: String) -> bool:
	if mare_id.is_empty():
		return false
	var values := C.char(mare_id).consent
	match action:
		"public":
			return bool(values.get("public", false))
		"anal":
			return bool(values.get("anal", false))
		"oral":
			return bool(values.get("oral", false))
	return false


## Debug actions run from the paused settings page; the request is consumed on the next tick.
func force(kind: String) -> bool:
	if not live or stopped_by_her:
		return false
	_debug = kind
	return true


func _distress() -> float:
	return readiness.distress() if readiness != null else 0.0


func _last_dislike() -> String:
	return readiness.last_dislike() if readiness != null else ""
