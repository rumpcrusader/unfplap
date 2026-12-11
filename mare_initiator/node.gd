extends Node
## MAREINITIATOR -- node, each act-ready mare. The mare's proactive path: whether to offer, the
## reasoning, the walk and the ask.
##
## One route per mare, and an act already running only bars the final step — the scan, the reasoning
## and the walk keep going. What this node keeps is her pacing, the walk and the exchange; the
## dialogue service words the reasoning and the ask, and neither an act nor the player's hint is
## ever its own.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("mare_initiator/node")
const ActLock := preload("res://mods/unfplap/act_lock/api.gd")
const Mares := preload("res://mods/unfplap/mares/api.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")
const Heat := preload("res://mods/unfplap/heat/node.gd")
const POLICY := preload("policy.gd")
const PACE := preload("pace.gd")
const VENUE := preload("venue.gd")
const OPTIONS := preload("options.gd")
const REASONING := preload("reasoning.gd")
const PROMPTS := preload("prompts.gd")
const ROUTE := preload("route.gd")

var _mare: Node3D
var _body: Body
var _lock: ActLock
var _mares: Mares
var _dialogue: Dialogue
var _heat: Heat
var _pace: PACE = PACE.new()
var _venue: VENUE = VENUE.new()
var _options: OPTIONS
var _route: ROUTE
## The creation order that feeds the scan phase.
static var _scan_phase_seq := 0
## The scan clock starts at a phase spread across the interval; the roster is created together, so
## a shared phase would scan every initiator in the same frame.
var _scan_phase := 0.0
var _scan_left := 0.0
## The route epoch: every close or begin advances it, so a reply that arrives for an old scan can
## never form an offer.
var _serial := 0
var _quiet_reason := ""
var _cuddle := false
var _cuddle_asked := false
var _pending_cuddle := false
## The two outside edges that change the option list: a live act and the player's form. Crossing
## either orphans a reasoning reply that was asked under the old list.
var _was_locked := false
var _player_pony := false


func _init(mare: Node3D, lock: ActLock, mares: Mares, dialogue: Dialogue, heat: Heat) -> void:
	_mare = mare
	_body = Body.for_id(_venue.pony_id(mare), mare)
	_lock = lock
	_mares = mares
	_dialogue = dialogue
	_heat = heat
	_options = OPTIONS.new(_venue)
	_route = ROUTE.new(_mare, _body, _lock, _dialogue, _venue)
	_scan_phase = POLICY.SCAN_INTERVAL_S * _next_scan_phase()
	_scan_left = _scan_phase


## The presented body this mare's initiator owns; the route and the place rows read it.
func body() -> Body:
	return _body


## The golden-ratio step spreads the roster's scans across the interval instead of having every
## initiator cross on the same frame.
static func _next_scan_phase() -> float:
	_scan_phase_seq += 1
	return fposmod(float(_scan_phase_seq) * 0.618033988749895, 1.0)


func _physics_process(dt: float) -> void:
	PERF.begin("mare_initiator_physics")
	if not WORLD.ready() or not is_instance_valid(_mare):
		_reset()
	elif _route.active():
		var out := _route.step()
		if out.done:
			_finish(out)
	else:
		_tick_cuddle()
		_scan_left -= dt
		if _scan_left <= 0.0:
			# The modulo keeps each initiator's phase across an oversized frame: the load frame
			# the roster shares would otherwise drive them all past zero and reset them to the
			# same phase.
			_scan_left = fposmod(_scan_left, POLICY.SCAN_INTERVAL_S)
			if _scan_left <= 0.0:
				_scan_left = POLICY.SCAN_INTERVAL_S
			PERF.begin("mare_initiator_scan")
			_scan()
			PERF.end("mare_initiator_scan")
	PERF.end("mare_initiator_physics")


## The outside edges that change the option list are read at the scan, before the reply it may
## consume; they only advance the serial, which nothing else reads before the scan.
func _scan() -> void:
	if _lock.locked() != _was_locked:
		_was_locked = _lock.locked()
		_serial += 1
	var pony_form := PlayerBody.bound().is_pony()
	if pony_form != _player_pony:
		_player_pony = pony_form
		_serial += 1
	_consider()


func _exit_tree() -> void:
	_route.close()


## The debug/lab entry: start a route without quiet, cooldown or reasoning. The placeable options
## still decide, so a forced ask cannot pass a scene row the scan would refuse.
func start_now(pose := "") -> bool:
	if _route.active() or not WORLD.ready() or not is_instance_valid(_mare):
		return false
	var id := _venue.pony_id(_mare)
	if id.is_empty():
		return false
	var chosen: Array = []
	for option: Variant in _options.build(_body, _mare, _cuddle_asked):
		if pose.is_empty() or str(option.pose) == pose:
			chosen.append(option)
	if chosen.is_empty():
		return false
	var option: Variant = chosen[0]
	var facts := _ask_facts(option, id)
	_record_situation(facts, id)
	_serial += 1
	_pending_cuddle = bool(option.cuddle)
	return _route.begin(option, id, PROMPTS.ask_purpose(facts)).is_empty()


func _consider() -> void:
	var id := _venue.pony_id(_mare)
	if id.is_empty() or not _mares.available_body(_body):
		return
	if not _pace.ready(id, _in_heat()) or not _pace.retry_ready(id):
		return
	var quiet := _dialogue.quiet_reason(POLICY.QUIET_CHAT_GAP_S)
	if not quiet.is_empty():
		if quiet != _quiet_reason:
			_quiet_reason = quiet
			L.debug("request scan quiet id=%s reason=%s", [id, quiet])
		return
	_quiet_reason = ""
	var scope := _scope(id)
	if not _dialogue.reason_open(scope):
		# The one call cannot take her question now; the option list would be thrown away.
		return
	var options := _options.build(_body, _mare, _cuddle_asked)
	if options.is_empty():
		return
	var private_now := WORLD.is_private(_mare)
	var epoch := _serial
	var reply := _dialogue.reason(Dialogue.ReasonRequest.of(
		REASONING.payload(id, scope, options, _privacies(options, private_now),
			_context(id, private_now))))
	if epoch != _serial:
		# A route or a close advanced the epoch while the reply was in flight.
		return
	if reply == null:
		# The bounded call is still running, or the transport is unavailable; the next scan asks
		# again and gets the finished decision once.
		return
	if reply.failed:
		_retry(id)
		return
	if not reply.proposes:
		# A decided no spends the full offer wait, so she does not ask again at once.
		_pace.stamp(id)
		_pace.clear_retry(id)
		L.debug("request reasoning no id=%s", [id])
		return
	# The index belongs to the list the question was asked with; the pose guards against a list
	# that changed while the reply was in flight.
	var pose := str(reply.pose)
	var option := OPTIONS.find_index(options, reply.option_index)
	if option == null or (not pose.is_empty() and option.pose != pose):
		option = OPTIONS.find_pose(options, pose)
	if option == null:
		_retry(id)
		return
	var facts := _ask_facts(option, id)
	var line := str(reply.line).strip_edges()
	if line.is_empty():
		line = PROMPTS.ask_purpose(facts)
	_record_situation(facts, id)
	_pending_cuddle = option.cuddle
	var reason := _route.begin(option, id, line)
	if reason.is_empty():
		L.debug("request ask id=%s pose=%s", [id, option.pose])
		return
	L.debug("request end id=%s reason=%s", [id, reason])
	_retry(id)


## The scope that names this scan's epoch. A reply that outlives its epoch is filed under a scope
## this node never reads again.
func _scope(id: String) -> String:
	return "reason:%s:%d" % [id, _serial]


## The reasoning context: heat, the privacy read once for this scan, aftercare and the relationship
## and history notes the instruction reasons from. The old act-gate willingness facts are gone with
## that service; the cue facts and the notes are the live reads that survive it.
func _context(id: String, private_now: bool) -> Dictionary:
	var cue := _dialogue.cue_facts(id, "")
	return {
		"heat": _in_heat(),
		"private": private_now,
		"aftercare": _mare.has_meta("sex_aftercare"),
		"relationship": cue.to_dict(),
		"mood": cue.mood,
		"relation_note": _dialogue.relationship_note(id, ""),
		"history_note": _dialogue.history_note(id),
	}


## Each option's privacy at the moment the question is formed, so the wording mode is the real
## one and the reply carries it back. The public read is shared; a cuddle read happens once.
func _privacies(options: Array, private_now: bool) -> Array[bool]:
	var out: Array[bool] = []
	var cuddle_private := private_now
	var cuddle_read := false
	for option: Variant in options:
		if not bool(option.cuddle):
			out.append(private_now)
			continue
		if not cuddle_read:
			cuddle_private = WORLD.is_private(_mare, true)
			cuddle_read = true
		out.append(cuddle_private)
	return out


## One route step failed before the ask: a short retry, not the full wait.
func _retry(id: String) -> void:
	_pace.set_retry(id, POLICY.RETRY_S)


func _finish(out: ROUTE.Outcome) -> void:
	var id := _venue.pony_id(_mare)
	_route.close()
	_serial += 1
	if out.started:
		if _pending_cuddle:
			_cuddle_asked = true
		_pending_cuddle = false
		_pace.clear_retry(id)
		return
	_pending_cuddle = false
	if out.asked_no:
		_pace.stamp(id)
		return
	if not out.reason.is_empty():
		L.debug("request end id=%s reason=%s", [id, out.reason])
	_retry(id)


## The cuddle edge and its one-ask rule: a session clears her wait once, and the ask is spent once.
func _tick_cuddle() -> void:
	var active := _venue.cuddle_active(_mare)
	if active == _cuddle:
		return
	var id := _venue.pony_id(_mare)
	if id.is_empty():
		return
	_cuddle = active
	_cuddle_asked = false
	_serial += 1
	if active:
		_pace.clear(id)


## The wording facts for one option. The ask line and the recorded situation read the same pass.
func _ask_facts(option: Variant, id: String) -> PROMPTS.Ask:
	var ask := PROMPTS.Ask.new()
	ask.pose = str(option.pose)
	ask.cuddle = bool(option.cuddle)
	ask.private = WORLD.is_private(_mare, ask.cuddle)
	ask.heat = _in_heat()
	ask.relation_note = _dialogue.relationship_note(id, "")
	ask.history_note = _dialogue.history_note(id)
	return ask


## Record the observed situation for the world context, as the old request did. The key is this
## route's, so a later ask at the same place replaces it instead of piling up.
func _record_situation(facts: PROMPTS.Ask, id: String) -> void:
	var ids: Array[String] = [id]
	_dialogue.record_situation(PROMPTS.situation_ask(facts), ids,
		"unfplap:request:%s:%d:situation" % [id, _serial])


func _in_heat() -> bool:
	return is_instance_valid(_heat) and _heat.phase() == CYCLE.HEAT


func _reset() -> void:
	_route.close()
	_serial += 1
	_scan_left = _scan_phase
	_quiet_reason = ""
	_cuddle = false
	_cuddle_asked = false
	_pending_cuddle = false
	_pace.reset()
