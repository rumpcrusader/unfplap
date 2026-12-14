extends Node
## MAREINITIATOR -- node, each act-ready mare. The mare's proactive path: whether to offer, the
## reasoning, the walk and the ask.
##
## One route per mare, and an act already running only bars the final step — the scan, the reasoning
## and the walk keep going. What this node keeps is her pacing, the walk and the exchange; the
## dialogue service carries the reasoning and speaks the ask, and neither an act nor the player's
## hint is ever its own.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const ActLock := preload("res://mods/unfplap/act_lock/api.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")
const Heat := preload("res://mods/unfplap/heat/node.gd")
const POLICY := preload("policy.gd")
const PACE := preload("pace.gd")
const VENUE := preload("venue.gd")
const POSE_OPTIONS := preload("pose_options.gd")
const PLACE := preload("place.gd")
const REASONING := preload("reasoning.gd")
const PROMPTS := preload("prompts.gd")
const ROUTE := preload("route.gd")

var _mare: Node3D
## Her stable relationship id; the roster builds this node only when she is act-ready, and a body
## swap rebuilds it.
var _id := ""
var _body: Body
var _lock: ActLock
var _dialogue: Dialogue
var _heat: Heat
var _pace: PACE = PACE.new()
var _venue: VENUE = VENUE.new()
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
var _cuddle := false
var _cuddle_asked := false
var _pending_cuddle := false
## The two outside edges that change the option list: a live act and the player's form. Crossing
## either orphans a reasoning reply that was asked under the old list.
var _was_locked := false
var _player_pony := false


func _init(mare: Node3D, lock: ActLock, dialogue: Dialogue, heat: Heat) -> void:
	_mare = mare
	_id = _venue.pony_id(mare)
	_body = Body.for_id(_id, mare)
	_lock = lock
	_dialogue = dialogue
	_heat = heat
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
		PERF.begin("mare_initiator_route")
		var out := _route.step()
		PERF.end("mare_initiator_route")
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
	PERF.begin("mare_initiator_scan_edges")
	if _lock.locked() != _was_locked:
		_was_locked = _lock.locked()
		_serial += 1
	var pony_form := PlayerBody.bound().is_pony()
	if pony_form != _player_pony:
		_player_pony = pony_form
		_serial += 1
	PERF.end("mare_initiator_scan_edges")
	_consider()


func _exit_tree() -> void:
	_route.close()


## Every option she may ask for now. A cuddle that already produced its ask offers nothing more
## until the cuddle ends, matching the one-ask-per-session rule.
func _offer_options() -> Array[POSE_OPTIONS.Option]:
	var out: Array[POSE_OPTIONS.Option] = []
	PERF.begin("mare_initiator_scan_placement")
	var placement := _venue.placement_for(_mare)
	PERF.end("mare_initiator_scan_placement")
	if placement.cuddle and _cuddle_asked:
		return out
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	PERF.begin("mare_initiator_scan_place")
	for option: POSE_OPTIONS.Option in POSE_OPTIONS.build(form, view, placement):
		if PLACE.ok(_body, _mare, option):
			out.append(option)
	PERF.end("mare_initiator_scan_place")
	return out


## Why a scan stops early: her id, the body's availability, the pacing, the quiet window and the
## one reasoning call's lane, all read before an option list is worth forming.
func _gated_id() -> String:
	PERF.begin("mare_initiator_scan_gates")
	var id := _gate_body()
	var keep := not id.is_empty()
	if keep:
		keep = _gate_pace_due(id)
	if keep:
		var in_heat := _gate_heat()
		keep = _gate_pace(id, in_heat)
	if keep:
		keep = _gate_quiet()
	if keep:
		keep = _gate_lane(id)
	var out: String = id if keep else ""
	PERF.end("mare_initiator_scan_gates")
	return out


## The gate's identity half: no stable id or an unavailable body stops the scan before any read
## that needs either.
func _gate_body() -> String:
	PERF.begin("mare_initiator_scan_gates_body")
	var keep := not _id.is_empty() and _body.available()
	var out: String = _id if keep else ""
	PERF.end("mare_initiator_scan_gates_body")
	return out


## The cheap half of the pacing gate: whether the shortest possible wait has passed. False skips
## the heat phase and the exact history read.
func _gate_pace_due(id: String) -> bool:
	PERF.begin("mare_initiator_scan_gates_pace_due")
	var due := _pace.due(id)
	PERF.end("mare_initiator_scan_gates_pace_due")
	return due


## Her heat phase for the pacing row; read once and handed to the pace check.
func _gate_heat() -> bool:
	PERF.begin("mare_initiator_scan_gates_heat")
	var in_heat := _in_heat()
	PERF.end("mare_initiator_scan_gates_heat")
	return in_heat


## The pacing gate: the durable offer wait and the short retry.
func _gate_pace(id: String, in_heat: bool) -> bool:
	PERF.begin("mare_initiator_scan_gates_pace")
	var keep := _pace.ready(id, in_heat) and _pace.retry_ready(id)
	PERF.end("mare_initiator_scan_gates_pace")
	return keep


## The quiet-window gate.
func _gate_quiet() -> bool:
	PERF.begin("mare_initiator_scan_gates_quiet")
	var reason := _dialogue.quiet_reason(POLICY.QUIET_CHAT_GAP_S)
	PERF.end("mare_initiator_scan_gates_quiet")
	return reason.is_empty()


## The one reasoning call's lane. The option list is thrown away if the call cannot take it now.
func _gate_lane(id: String) -> bool:
	PERF.begin("mare_initiator_scan_gates_lane")
	var open := _dialogue.reason_open(_scope(id))
	PERF.end("mare_initiator_scan_gates_lane")
	return open


## The one reasoning call, with the privacy and context reads it needs: they are part of forming
## the question, so they share its measured block.
func _reason(id: String, options: Array[POSE_OPTIONS.Option]) -> Dialogue.Reply:
	PERF.begin("mare_initiator_scan_reason")
	var private_now := WORLD.is_private(_mare)
	var reply := _dialogue.reason(Dialogue.ReasonRequest.of(
		REASONING.payload(id, _scope(id), options, _privacies(options, private_now),
			_context(id, private_now))))
	PERF.end("mare_initiator_scan_reason")
	return reply


func _consider() -> void:
	var id := _gated_id()
	if id.is_empty():
		return
	var options := _offer_options()
	if options.is_empty():
		return
	var reply := _reason(id, options)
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
		return
	# The index belongs to the list the question was asked with; the pose guards against a list
	# that changed while the reply was in flight.
	var pose := str(reply.pose)
	var option: POSE_OPTIONS.Option = null
	if reply.option_index >= 0 and reply.option_index < options.size():
		option = options[reply.option_index]
	if option == null or (not pose.is_empty() and option.pose != pose):
		option = _find_pose(options, pose)
	if option == null:
		_retry(id)
		return
	var facts := _ask_facts(option, id)
	_record_situation(facts, id)
	if not _route.begin(option, id, PROMPTS.ask_purpose(facts)):
		_retry(id)
		return
	_pending_cuddle = option.cuddle


## The option a pose names, for a reply whose list changed while the question was in flight.
func _find_pose(options: Array[POSE_OPTIONS.Option],
		pose: String) -> POSE_OPTIONS.Option:
	for option: POSE_OPTIONS.Option in options:
		if option.pose == pose:
			return option
	return null


## The scope that names this scan's epoch. A reply that outlives its epoch is filed under a scope
## this node never reads again.
func _scope(id: String) -> String:
	return "reason:%s:%d" % [id, _serial]


## The reasoning context: heat, the privacy read once for this scan, aftercare and the relationship
## and history notes the instruction reasons from.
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
	var id := _id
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
	_retry(id)


## The cuddle edge and its one-ask rule: a session clears her wait once, and the ask is spent once.
func _tick_cuddle() -> void:
	var active := _venue.cuddle_active(_mare)
	if active == _cuddle:
		return
	var id := _id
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


## Record the observed situation for the world context. The key is this route's, so a later ask at
## the same place replaces it instead of piling up.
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
	_cuddle = false
	_cuddle_asked = false
	_pending_cuddle = false
	_pace.reset()
