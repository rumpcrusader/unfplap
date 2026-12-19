extends RefCounted
## One near act-ready mare's proactive path: the scan, her pacing, the walk and the ask. The mares
## service walks the roster and owns when this object is visited; the object never runs a frame
## callback. What it keeps is her pacing, the walk and the exchange; the dialogue service carries
## the reasoning and speaks the ask, and neither an act nor the player's hint is ever its own.

const WORLD := preload("../../world/api.gd")
const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")
const CYCLE := preload("../../shared/cycle.gd")
const ActLock := preload("../../act_lock/api.gd")
const Dialogue := preload("../../dialogue/api.gd")
const Heat := preload("../../heat/node.gd")
const Stool := preload("../../stool/api.gd")
const POLICY := preload("policy.gd")
const PACE := preload("pace.gd")
const VENUE := preload("venue.gd")
const POSE_OPTIONS := preload("pose_options.gd")
const PLACE := preload("place.gd")
const REASONING := preload("reasoning.gd")
const PROMPTS := preload("prompts.gd")
const ROUTE := preload("route.gd")

var _mare: Node3D
## Her stable relationship id; the service keeps this object only while she is act-ready and near.
var _id := ""
var _body: Body
var _lock: ActLock
var _dialogue: Dialogue
var _heat: Heat
var _stool: Stool
var _pace: PACE = PACE.new()
var _venue: VENUE = VENUE.new()
var _route: ROUTE
## The route epoch: every close or begin advances it, so a reply that arrives for an old scan can
## never form an offer.
var _serial := 0
var _cuddle := false
var _cuddle_asked := false
var _pending_cuddle := false
## The one outside edge the initiative still reads itself: a player form change rewrites the option
## list, so it orphans a reasoning reply asked under the old list.
var _player_pony := false
## The next scan this mare may run; the roster walks her no faster than this.
var _next_scan := 0.0


func _init(mare: Node3D, body: Body, lock: ActLock, dialogue: Dialogue, heat: Heat,
		stool: Stool = null) -> void:
	_mare = mare
	_body = body
	_lock = lock
	_dialogue = dialogue
	_heat = heat
	_stool = stool
	_id = _venue.pony_id(mare)
	_route = ROUTE.new(_mare, _body, _lock, _dialogue, _venue, _stool)


## The service's one visit: refresh the live handles, take the cuddle edge, then scan when this
## mare's interval has passed and no other route owns the offer lane.
func visit(pony: Node3D, body: Body, heat: Heat, now: float, allowed: bool) -> void:
	_mare = pony
	_body = body
	_heat = heat
	if not is_instance_valid(_mare) or _body == null or _id.is_empty():
		return
	if _route.active():
		return
	_tick_cuddle()
	if not allowed or now < _next_scan:
		return
	_next_scan = now + POLICY.SCAN_INTERVAL_S
	_scan()


## One route step. True when the route ended and the service should drop its active reference.
func step() -> bool:
	if not _route.active():
		return true
	var out := _route.step()
	if out.done:
		_finish(out)
	return not _route.active()


func active() -> bool:
	return _route.active()


## The service's forced close: a far mare, a lost body, a live act or the world close. It never
## stamps pacing; a forced close is not an answer.
func close() -> void:
	_serial += 1
	_pending_cuddle = false
	_route.close()


## A lock edge: a reasoning reply asked before it must not form an offer.
func invalidate() -> void:
	_serial += 1
	_pending_cuddle = false
	_route.close()


## Every option she may ask for now. A cuddle that already produced its ask offers nothing more
## until the cuddle ends, matching the one-ask-per-session rule.
func _offer_options() -> Array[POSE_OPTIONS.Option]:
	var out: Array[POSE_OPTIONS.Option] = []
	var placement := _venue.placement_for(_mare)
	if placement.cuddle and _cuddle_asked:
		return out
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	for option: POSE_OPTIONS.Option in POSE_OPTIONS.build(form, view, placement):
		if PLACE.ok(_body, _mare, option, _stool):
			out.append(option)
	return out


## Why a scan stops early: her id, the body's availability, the pacing, the quiet window and the
## one reasoning call's lane, all read before an option list is worth forming.
func _gated_id() -> String:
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
	return out


## The gate's identity half: no stable id or an unavailable body stops the scan before any read
## that needs either.
func _gate_body() -> String:
	var keep := not _id.is_empty() and _body.available()
	var out: String = _id if keep else ""
	return out


## The cheap half of the pacing gate: whether the shortest possible wait has passed. False skips
## the heat phase and the exact history read.
func _gate_pace_due(id: String) -> bool:
	var due := _pace.due(id)
	return due


## Her heat phase for the pacing row; read once and handed to the pace check.
func _gate_heat() -> bool:
	var in_heat := _in_heat()
	return in_heat


## The pacing gate: the durable offer wait and the short retry.
func _gate_pace(id: String, in_heat: bool) -> bool:
	var keep := _pace.ready(id, in_heat) and _pace.retry_ready(id)
	return keep


## The quiet-window gate.
func _gate_quiet() -> bool:
	var reason := _dialogue.quiet_reason(POLICY.QUIET_CHAT_GAP_S)
	return reason.is_empty()


## The one reasoning call's lane. The option list is thrown away if the call cannot take it now.
func _gate_lane(id: String) -> bool:
	var open := _dialogue.reason_open(_scope(id))
	return open


## The one reasoning call, with the privacy and context reads it needs: they are part of forming
## the question, so they share its measured block.
func _reason(id: String, options: Array[POSE_OPTIONS.Option]) -> Dialogue.Reply:
	var private_now := WORLD.is_private(_mare)
	var reply := _dialogue.reason(Dialogue.ReasonRequest.of(
		REASONING.payload(id, _scope(id), options, _privacies(options, private_now),
			_context(id, private_now))))
	return reply


func _scan() -> void:
	var pony_form := PlayerBody.bound().is_pony()
	if pony_form != _player_pony:
		_player_pony = pony_form
		_serial += 1
	_consider()


## The option a pose names, for a reply whose list changed while the question was in flight.
func _find_pose(options: Array[POSE_OPTIONS.Option],
		pose: String) -> POSE_OPTIONS.Option:
	for option: POSE_OPTIONS.Option in options:
		if option.pose == pose:
			return option
	return null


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


## The scope that names this scan's epoch. A reply that outlives its epoch is filed under a scope
## this object never reads again.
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
	if _id.is_empty():
		return
	_cuddle = active
	_cuddle_asked = false
	_serial += 1
	if active:
		_pace.clear(_id)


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
