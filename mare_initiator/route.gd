extends RefCounted
## One mare's live route: walk, arrive, the bed front, the ask and the handoff to the lock. The
## node owns the pacing and decides whether a route begins; this file owns its steps and its one
## navigator claim.
##
## One route is live at a time. The route releases the navigator on every exit path, including a
## failed ask, so a recreated initiator never inherits a stale lease.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const ActLock := preload("res://mods/unfplap/act_lock/api.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")
const VENUE := preload("venue.gd")
const Body := preload("../body/body.gd")
const PLACE := preload("place.gd")
const POLICY := preload("policy.gd")

const KEY_PREFIX := "unfplap:request"
const BED_ARRIVE_M := 1.2
const BED_DONE_M := 1.4
const ARRIVE_SLACK_M := 0.75
## The old offer's answer window; a silent Anon lets the route go rather than pin her forever.
const ANSWER_TIMEOUT_S := 120.0
## One decision call's retry cadence. The dialogue returns null while its bounded call runs.
const DECIDE_POLL_S := 0.5


enum Phase { NONE, WALK, ARRIVE, BED, ASK, SPOKEN, DECIDE }


## One step's answer. `done` closes the route; `started` and `asked_no` pick the node's pacing.
class Outcome extends RefCounted:
	var done := false
	var started := false
	var asked_no := false
	var asked := false
	var reason := ""


var _pony: Node3D
var _body: Body
var _lock: ActLock
var _dialogue: Dialogue
var _venue: VENUE

var _phase := Phase.NONE
var _option: POSE_OPTIONS.Option
var _id := ""
var _line := ""
var _private := false
var _token := ""
var _nav: Node
var _prev_owner := ""
var _prev_wander := true
var _prev_limit := NAN
var _prev_pace := NAN
var _player_start := Vector3.ZERO
var _region := ""
var _bed_front := Vector3.INF
var _started_at := 0.0
var _arrive_until := 0.0
var _answer_until := 0.0
var _decision_text := ""
var _decision_scope := ""
var _decision_next := 0.0
var _now := 0.0


func _init(pony: Node3D, body: Body, lock: ActLock, dialogue: Dialogue, venue: VENUE) -> void:
	_pony = pony
	_body = body
	_lock = lock
	_dialogue = dialogue
	_venue = venue


func active() -> bool:
	return _phase != Phase.NONE


## Start the route for one option. `""` means it is live; a non-empty answer is the close reason.
func begin(option: POSE_OPTIONS.Option, id: String, line: String) -> String:
	close()
	if option == null or not is_instance_valid(_pony):
		return "no option"
	_option = option
	_id = id
	_line = line
	_token = KEY_PREFIX + ":" + id
	_now = _clock()
	_started_at = _now
	_private = WORLD.is_private(_pony, option.cuddle)
	if option.cuddle:
		# The cuddle session owns her body; there is nothing to walk to or claim.
		_phase = Phase.ASK
		return ""
	if option.pose == CATALOG.MISSIONARY:
		return _lead_to_bed()
	var player := WORLD.player_rig()
	if not is_instance_valid(player):
		return _fail("route lost")
	if player.global_position.distance_to(_pony.global_position) <= POLICY.ARRIVE_RANGE_M:
		_phase = Phase.ASK
		return ""
	return _walk_to_player(player)


func step() -> Outcome:
	var out := Outcome.new()
	_now = _clock()
	match _phase:
		Phase.WALK:
			_tick_walk(out)
		Phase.ARRIVE:
			_tick_arrive(out)
		Phase.BED:
			_tick_bed(out)
		Phase.ASK:
			_ask(out)
		Phase.SPOKEN:
			_tick_spoken(out)
		Phase.DECIDE:
			_tick_decide(out)
		_:
			out.done = true
			out.reason = "no phase"
			close()
	return out


## Release the claim and forget the option. Safe on an idle route.
func close() -> void:
	if _phase != Phase.NONE and is_instance_valid(_nav):
		_venue.release_nav(_pony, _token, _prev_owner, _prev_wander, _prev_limit, _prev_pace)
	_phase = Phase.NONE
	_option = null
	_nav = null
	_token = ""
	_bed_front = Vector3.INF
	_decision_text = ""
	_decision_scope = ""
	_decision_next = 0.0


# --------------------------------------------------------------------------- walk and arrive

func _walk_to_player(player: Node3D) -> String:
	_phase = Phase.WALK
	_player_start = player.global_position
	_region = _venue.region_of(player.global_position)
	var reason := _claim("approach nav claim")
	if not reason.is_empty():
		return reason
	_venue.ensure_stand(_body)
	if player.global_position.distance_to(_pony.global_position) <= POLICY.ARRIVE_RANGE_M:
		_arrive()
		return ""
	var forward := _venue.camera_forward()
	var goal := WORLD.navigator(_pony).support(
		player.global_position + forward * POLICY.APPROACH_GOAL_M)
	if goal.is_finite() and absf(goal.y - _pony.global_position.y) <= 3.0:
		if not WORLD.navigator(_pony).walk_to(goal, "trot"):
			return _fail("approach destination")
		return ""
	return _fail("approach goal")


func _tick_walk(out: Outcome) -> void:
	if not is_instance_valid(_pony) or not is_instance_valid(_nav):
		_fail_into(out, "approach lost")
		return
	if not _dialogue.quiet(POLICY.QUIET_CHAT_GAP_S):
		_fail_into(out, "approach quiet")
		return
	var player := WORLD.player_rig()
	if not is_instance_valid(player):
		_fail_into(out, "approach player lost")
		return
	if _venue.region_of(player.global_position) != _region \
			or player.global_position.distance_to(_player_start) > POLICY.PLAYER_MOVE_CANCEL_M:
		_fail_into(out, "approach player moved")
		return
	if not _venue.nav_owned(_pony, _token):
		_fail_into(out, "approach owner")
		return
	if _now > _started_at + POLICY.APPROACH_TIMEOUT_S:
		_fail_into(out, "approach timeout")
		return
	if player.global_position.distance_to(_pony.global_position) > POLICY.ARRIVE_RANGE_M:
		return
	_arrive()


func _arrive() -> void:
	_venue.stay(_pony)
	_phase = Phase.ARRIVE
	_arrive_until = _now + POLICY.ARRIVE_WAIT_S


func _tick_arrive(out: Outcome) -> void:
	if not is_instance_valid(_pony):
		_fail_into(out, "arrive pony lost")
		return
	var player := WORLD.player_rig()
	if not is_instance_valid(player) \
			or player.global_position.distance_to(_pony.global_position) \
			> POLICY.ARRIVE_RANGE_M + ARRIVE_SLACK_M:
		if _now >= _arrive_until:
			_fail_into(out, "arrive target moved")
		return
	if _now < _arrive_until:
		return
	_ask(out)


# --------------------------------------------------------------------------- bed approach

## A bed offer walks to the bed front, not to Anon: asking from the bed avoids a blocked approach
## spot when he is already lying down.
func _lead_to_bed() -> String:
	_phase = Phase.BED
	var found := _venue.find_bed_for(_pony)
	if found.is_empty() or found.get("bed") != _option.bed:
		return _fail("bed approach")
	var front: Variant = found.get("front")
	if not front is Vector3 or not (front as Vector3).is_finite():
		return _fail("bed approach")
	_bed_front = front
	var reason := _claim("bed approach nav claim")
	if not reason.is_empty():
		return reason
	_venue.ensure_stand(_body)
	if _pony.global_position.distance_to(_bed_front) <= BED_ARRIVE_M:
		_venue.stay(_pony)
		_phase = Phase.ASK
		return ""
	if not WORLD.navigator(_pony).walk_to(_bed_front, "trot"):
		return _fail("bed approach destination")
	return ""


func _tick_bed(out: Outcome) -> void:
	if not is_instance_valid(_pony) or not is_instance_valid(_nav) \
			or not _bed_front.is_finite():
		_fail_into(out, "bed approach lost")
		return
	if not _venue.nav_owned(_pony, _token):
		_fail_into(out, "bed approach owner")
		return
	if _now - _started_at > POLICY.BED_LEAD_TIMEOUT_S:
		_fail_into(out, "bed approach timeout")
		return
	if _pony.global_position.distance_to(_bed_front) <= BED_DONE_M \
			or not _venue.nav_has_target(_pony):
		_venue.stay(_pony)
		_phase = Phase.ASK


# --------------------------------------------------------------------------- ask and handoff

## Claim the navigator here when no walk did, then ask her to stand for a standing offer.
func _ask(out: Outcome) -> void:
	if _option == null or not is_instance_valid(_pony):
		_fail_into(out, "ask lost")
		return
	if not _option.cuddle and not is_instance_valid(_nav):
		var reason := _claim("ask nav claim")
		if not reason.is_empty():
			_fail_into(out, reason)
			return
		if _option.pose == CATALOG.STANDING:
			_venue.ensure_stand(_body)
	# The place can have changed on the walk; only a hard row closes the ask. The player's
	# position and the bed's live condition are the Act's, not the formation's.
	if not PLACE.ok(_body, _pony, _option):
		_fail_into(out, "ask scene")
		return
	if _option.pose == CATALOG.STANDING and not _standing_player_free():
		_fail_into(out, "ask player")
		return
	_private = WORLD.is_private(_pony, _option.cuddle)
	out.asked = true
	if not _dialogue.ask(_pony, _line):
		# The line could not be spoken or watched. That is not Anon's refusal.
		_fail_into(out, "ask unavailable")
		return
	_phase = Phase.SPOKEN
	_answer_until = _now + ANSWER_TIMEOUT_S


## Wait for Anon's next spoken line, then classify it. The answer window is the old offer's.
func _tick_spoken(out: Outcome) -> void:
	if _now > _answer_until:
		_fail_into(out, "answer timeout")
		return
	var text := _dialogue.answer().strip_edges()
	if text.is_empty():
		return
	_decision_text = text
	_decision_scope = "decision:%s:%d" % [_id, Time.get_ticks_usec()]
	_decision_next = _now
	_phase = Phase.DECIDE


## The bounded decision call. The dialogue answers null while its transport runs, so this polls
## at the pacing cadence instead of every physics tick.
func _tick_decide(out: Outcome) -> void:
	if _now > _answer_until:
		_fail_into(out, "answer timeout")
		return
	if _now < _decision_next:
		return
	_decision_next = _now + DECIDE_POLL_S
	var reply := _dialogue.reason(Dialogue.ReasonRequest.of(_decision_request()))
	if reply == null:
		return
	if reply.failed:
		_fail_into(out, "decision failed")
		return
	if reply.proposes:
		_handoff(out)
		return
	var answer := str(reply.answer)
	close()
	out.done = true
	out.reason = answer if not answer.is_empty() else "refused"
	# A counter-offer is an invitation to keep talking, not a spent wait.
	out.asked_no = answer != "counter_offer"


## Form the start request from the accepted option and hand it to the lock.
func _handoff(out: Outcome) -> void:
	if _option == null or not is_instance_valid(_pony):
		_fail_into(out, "ask lost")
		return
	# The place can have changed while they talked; only a hard row closes the handoff.
	if not PLACE.ok(_body, _pony, _option):
		_fail_into(out, "ask scene")
		return
	if _option.pose == CATALOG.STANDING and not _standing_player_free():
		_fail_into(out, "ask player")
		return
	_private = WORLD.is_private(_pony, _option.cuddle)
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.MARE
	request.mare = _pony
	request.mare_id = _id
	request.pose = _option.pose
	request.source = _option.source
	request.bed = _option.bed
	request.is_private = _private
	request.agreed = true
	# The act claims her next; the request's own lease must be gone before that claim, not after.
	_venue.restore_limits(_pony, _prev_limit, _prev_pace)
	close()
	if _lock.acquire(request) == null:
		out.done = true
		out.reason = "start refused"
		return
	out.done = true
	out.started = true


func _decision_request() -> Dictionary:
	return {
		"id": _id,
		"mode": "anon_decision",
		"scope": _decision_scope,
		"text": _decision_text,
		"offer": _line,
		"pose": _option.pose if _option != null else "",
		"private": _private,
	}


## A standing act needs Anon on his feet and free of carried items; a seated or flying player
## cannot take her from behind. Bed poses are placed by the Act and are not read here.
func _standing_player_free() -> bool:
	var rig := WORLD.player_rig()
	if not is_instance_valid(rig):
		return false
	if rig.get("seat") != null or rig.get("controls_locked") == true:
		return false
	if rig.get("flying") == true:
		return false
	return WORLD.inventory().held_count() <= 0


# --------------------------------------------------------------------------- claim and close

## Claim the navigator for this route. Empty answer means the claim is live.
func _claim(reason: String) -> String:
	var claim := _venue.claim_nav(_pony, _token)
	if claim.is_empty():
		return _fail(reason)
	_nav = claim.get("nav")
	_prev_owner = str(claim.get("owner", ""))
	_prev_wander = bool(claim.get("wander", true))
	_prev_limit = float(claim.get("limit", NAN))
	_prev_pace = float(claim.get("pace", NAN))
	return ""


func _fail(reason: String) -> String:
	close()
	return reason


func _fail_into(out: Outcome, reason: String) -> void:
	close()
	out.done = true
	out.reason = reason


func _clock() -> float:
	return Time.get_ticks_msec() / 1000.0
