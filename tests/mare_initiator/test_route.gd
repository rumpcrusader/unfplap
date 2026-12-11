extends "res://mods/unfplap/tests/support/suite.gd"
## The mare's own path: her pacing (with heat shortening), the walk and the ask, the handoff to the
## lock, the retry after a refused start, and a reasoning reply that lands after its epoch.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/mare_initiator/test_route.gd

const NODE := preload("res://mods/unfplap/mare_initiator/node.gd")
const ROUTE := preload("res://mods/unfplap/mare_initiator/route.gd")
const PACE := preload("res://mods/unfplap/mare_initiator/pace.gd")
const POLICY := preload("res://mods/unfplap/mare_initiator/policy.gd")
const VENUE := preload("res://mods/unfplap/mare_initiator/venue.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")

const MARE_ID := "route_mare"


## Her body: the navigator lease, posture, skeleton and the reads the formation rows make.
class FakeMare extends Node3D:
	var identity: Dictionary = {"id": MARE_ID}
	var command_owner := ""
	var reserved_by := ""
	var wander_enabled := false
	var _has_target := false
	var command_speed_limit := NAN
	var command_pace_target := NAN
	var sleeping := false
	var motion_paused := false
	var actual_speed := 0.0
	var requested := "stand"
	var skeleton: Skeleton3D = null
	var talked_to: Node = null

	func is_held() -> bool:
		return false

	func grounded() -> bool:
		return true

	func posture_status() -> Dictionary:
		return {"requested": requested, "settled": true}

	func action_interruption_reason() -> String:
		return ""

	func request_posture(posture: String) -> void:
		requested = posture

	func stay() -> void:
		_has_target = false

	func command_support(point: Vector3) -> Vector3:
		return point

	func command_destination(_point: Vector3, _gait: String) -> bool:
		_has_target = true
		return true

	func set_conversation_target(target: Node3D, _hold: bool) -> void:
		talked_to = target


class FakePlayer extends Node3D:
	var seat: Variant = null
	var camera: Camera3D = null
	var _couch_rest: Variant = null
	var _q_held := false
	var controls_locked := false
	var flying := false
	var wing_flight: Variant = null
	var swimming: Variant = null
	var motion_paused := false


class FakeWorld extends Node:
	var world_context: Node = null


class FakeContext extends Node:
	var state: Dictionary = {}


## The roster read the node asks before it considers her.
class StubMares extends MARES:
	var can_ask := true

	func _init() -> void:
		pass

	func available_body(body: BODY) -> bool:
		return can_ask and body != null


## The dialogue service's surfaces the route and the node use, scripted per case.
class StubDialogue extends DIALOGUE:
	var quiet_now := ""
	var ask_ok := true
	var asked := 0
	var answer_text := ""
	var proposes := true
	var reply_pose := CATALOG.STANDING
	var reply_index := 0
	var reply_failed := false
	var reply_line := ""
	## The one call's lane: a busy case forms no question.
	var reason_free := true
	var reasons := 0
	## Called inside `reason()`, so a case can move the node's epoch mid-question.
	var on_reason := Callable()

	func reason_open(_scope: String) -> bool:
		return reason_free

	func _init() -> void:
		pass

	func quiet(_chat_gap_s: float) -> bool:
		return quiet_now.is_empty()

	func quiet_reason(_chat_gap_s: float) -> String:
		return quiet_now

	func ask(_pony: Node, _text: String) -> bool:
		asked += 1
		return ask_ok

	func answer() -> String:
		return answer_text

	func reason(_request: ReasonRequest) -> Reply:
		reasons += 1
		if on_reason.is_valid():
			on_reason.call()
		var reply := Reply.new()
		reply.failed = reply_failed
		reply.proposes = proposes
		reply.pose = reply_pose
		reply.option_index = reply_index
		reply.line = reply_line
		return reply

	func record_situation(_text: String, _ids: Array[String], _key: String) -> void:
		pass

	func relationship_note(_pony_id: String, _event_id: String) -> String:
		return ""

	func history_note(_pony_id: String) -> String:
		return ""

	func cue_facts(_pony_id: String, _event_id: String) -> HISTORY.CueFacts:
		return HISTORY.CueFacts.new()

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func end_act(_event_id: String, _keep_speaking := true) -> void:
		pass


## The entry's factory stand-in: it records the request or refuses it.
class Harness extends RefCounted:
	var last: Variant = null
	var fail := false
	var builds := 0

	func make(request: Types.ActStartRequest) -> Node:
		builds += 1
		last = request
		return null if fail else Node.new()


var _world: FakeWorld
var _context: FakeContext
var _player: FakePlayer
var _mare: FakeMare
var _body: BODY
var _mares: StubMares
var _dialogue: StubDialogue
var _harness: Harness
var _lock: LOCK


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_player = FakePlayer.new()
	root.add_child(_player)
	var camera := Camera3D.new()
	_player.add_child(camera)
	_player.camera = camera
	_mare = FakeMare.new()
	root.add_child(_mare)
	_mare.set_meta("relationship_id", MARE_ID)
	_body = BODY.new(_mare, MARE_ID)
	_mares = StubMares.new()
	_dialogue = StubDialogue.new()
	_harness = Harness.new()
	_lock = LOCK.new(_harness.make)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in [_mare, _player, _world, _mares, _dialogue]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_pace()
	_check_scan_phase()
	await _check_walk()
	await _check_ask_yes()
	_check_refused_start()
	_check_late_reasoning()
	_check_reason_gate()
	if failures == 0:
		print("MARE_ROUTE_PASS")
	finish()


## The mod's state section the pacing row lives in.
func _state() -> Dictionary:
	return WORLD.mods().state("unfplap").rows


## Her live skeleton carries every bone the standing document bakes.
func _pose_skeleton() -> void:
	var path := str(POSE_SPECS.spec(CATALOG.STANDING).get("asset", ""))
	var asset: Variant = AUTHORED.shared(path)
	var skeleton := Skeleton3D.new()
	if asset != null:
		for key: Variant in asset.active_bones():
			skeleton.add_bone(str(key))
	skeleton.reset_bone_poses()
	_mare.add_child(skeleton)
	if is_instance_valid(_mare.skeleton):
		_mare.remove_child(_mare.skeleton)
		_mare.skeleton.free()
	_mare.skeleton = skeleton


func _option() -> POSE_OPTIONS.Option:
	var option := POSE_OPTIONS.Option.new()
	option.pose = CATALOG.STANDING
	option.source = ""
	return option


## The durable wait is the history's offer cooldown, quartered in heat; a stamp closes it and a
## failed route's retry is a short clock.
func _check_pace() -> void:
	var pace := PACE.new()
	var wait := pace.wait_seconds(MARE_ID, false)
	check(wait > 0.0, "a mare starts with a real offer wait")
	check_approx(pace.wait_seconds(MARE_ID, true), wait * POLICY.HEAT_COOLDOWN,
		"heat quarters the offer wait")
	check(pace.ready(MARE_ID, false), "a mare who never asked is ready")
	pace.stamp(MARE_ID)
	check(not pace.ready(MARE_ID, false), "a stamp spends the offer wait")
	var times: Variant = _state().get(PACE.KEY, {})
	check(times is Dictionary and (times as Dictionary).has(MARE_ID),
		"the stamp is the durable per-mare row")
	pace.clear(MARE_ID)
	check(pace.ready(MARE_ID, false), "a cleared row is ready again")
	pace.set_retry(MARE_ID, POLICY.RETRY_S)
	check(not pace.retry_ready(MARE_ID), "a failed route waits the short retry")
	check(pace.retry_left(MARE_ID) > 0.0, "the retry has time left")
	pace.clear_retry(MARE_ID)
	check(pace.retry_ready(MARE_ID), "a cleared retry is ready")


## The roster is created together, so the scan clock starts at a spread phase and a shared long
## frame must not drive every initiator back onto the same frame.
func _check_scan_phase() -> void:
	_dialogue.quiet_now = "test"
	var first := NODE.new(_mare, _lock, _mares, _dialogue, null)
	var second := NODE.new(_mare, _lock, _mares, _dialogue, null)
	var first_clock: float = first.get("_scan_left")
	var second_clock: float = second.get("_scan_left")
	check(first_clock > 0.0 and second_clock > 0.0 \
		and first_clock <= POLICY.SCAN_INTERVAL_S \
		and second_clock <= POLICY.SCAN_INTERVAL_S,
		"the scan starts inside its first interval")
	check(absf(first_clock - second_clock) >= POLICY.SCAN_INTERVAL_S * 0.1,
		"consecutive initiators start at different scan phases")
	# The load frame is seconds long and every initiator shares it: the phase has to survive it or
	# the whole roster crosses together again.
	first._physics_process(2.9)
	second._physics_process(2.9)
	var first_scans: Array[int] = []
	var second_scans: Array[int] = []
	for frame: int in 60:
		var before: float = first.get("_scan_left")
		first._physics_process(1.0 / 60.0)
		if float(first.get("_scan_left")) > before:
			first_scans.append(frame)
		before = float(second.get("_scan_left"))
		second._physics_process(1.0 / 60.0)
		if float(second.get("_scan_left")) > before:
			second_scans.append(frame)
	var shared := 0
	for frame: int in first_scans:
		if second_scans.has(frame):
			shared += 1
	check(not first_scans.is_empty() and not second_scans.is_empty(),
		"the phased initiators scan")
	check(shared == 0, "a long frame does not synchronise the scan phases")
	first.free()
	second.free()
	_dialogue.quiet_now = ""


## The walk claims her navigator, sets a goal, and arrives when she reaches Anon.
func _check_walk() -> void:
	_pose_skeleton()
	_mare.position = Vector3(0.0, 0.0, 8.0)
	var venue := VENUE.new()
	var route := ROUTE.new(_mare, _body, _lock, _dialogue, venue)
	var reason := route.begin(_option(), MARE_ID, "come here")
	check_empty(reason, "a clear standing route begins")
	check(route.active(), "the route is live")
	check_eq(_mare.command_owner, ROUTE.KEY_PREFIX + ":" + MARE_ID,
		"the route owns her navigator")
	check(_mare._has_target, "the route set her a walking goal")
	_mare.position = Vector3(0.0, 0.0, 1.0)
	route.step()
	check(not _mare._has_target, "arriving stops her at Anon")
	var waited := false
	var deadline := Time.get_ticks_msec() + 3200
	while Time.get_ticks_msec() < deadline:
		await create_timer(0.1).timeout
		var outcome := route.step()
		if outcome.done or outcome.asked:
			waited = true
			break
	check(waited, "the route asks once the arrival window passes")
	check_eq(_dialogue.asked, 1, "the arrival asks once")
	route.close()
	check_empty(_mare.command_owner, "closing the route gives the navigator back")


## The ask's yes is Anon's line, and the decision hands the same option to the lock.
func _check_ask_yes() -> void:
	_pose_skeleton()
	_mare.position = Vector3(0.0, 0.0, 1.0)
	_dialogue.asked = 0
	_dialogue.answer_text = ""
	_dialogue.proposes = true
	_dialogue.reply_pose = CATALOG.STANDING
	var venue := VENUE.new()
	var route := ROUTE.new(_mare, _body, _lock, _dialogue, venue)
	check_empty(route.begin(_option(), MARE_ID, "come here"), "a close standing route begins")
	var outcome := route.step()
	check(outcome.asked, "the close route asks without walking")
	check_eq(_dialogue.asked, 1, "the ask is spoken once")
	check(route.active(), "the route waits for his answer")
	_dialogue.answer_text = "yes, please"
	route.step()
	outcome = route.step()
	check(outcome.done, "the decision closes the route")
	check(outcome.started, "the accepted ask starts the act")
	check_not_null(_harness.last, "the lock received the request")
	var request: Variant = _harness.last
	if request != null:
		check_eq(request.initiator, Types.Initiator.MARE, "the ask is the mare's start")
		check(request.agreed, "the ask carries her yes")
		check_eq(request.mare_id, MARE_ID, "the request carries her id")
		check_eq(request.pose, CATALOG.STANDING, "the request carries the offered pose")
		check_same(request.mare, _mare, "the request carries her live body")
	var act := _lock.active()
	check_not_null(act, "the handoff left the act live")
	_lock.release(act)
	if act != null:
		act.free()
	check(not route.active(), "the handoff closed the route")
	check_empty(_mare.command_owner, "the handoff gave the navigator back before the lock")


## A lock that refuses the handoff closes the route as a refused start, and the node retries
## instead of spending her whole offer wait.
func _check_refused_start() -> void:
	_pose_skeleton()
	_mare.position = Vector3(0.0, 0.0, 1.0)
	_dialogue.asked = 0
	_dialogue.answer_text = "yes"
	_harness.fail = true
	var venue := VENUE.new()
	var route := ROUTE.new(_mare, _body, _lock, _dialogue, venue)
	check_empty(route.begin(_option(), MARE_ID, "come here"), "the refusal route begins")
	route.step()
	route.step()
	var outcome := route.step()
	check(outcome.done, "a refused handoff still closes the route")
	check(not outcome.started, "a refused handoff did not start an act")
	check_eq(outcome.reason, "start refused", "the route names the refused start")
	_harness.fail = false

	var node := NODE.new(_mare, _lock, _mares, _dialogue, null)
	node._finish(outcome)
	check(not node._pace.retry_ready(MARE_ID), "a refused start schedules the short retry")
	node.free()


## A reasoning reply that lands after the scan's epoch cannot form an offer.
func _check_late_reasoning() -> void:
	_pose_skeleton()
	_mare.position = Vector3(0.0, 0.0, 1.0)
	_dialogue.quiet_now = ""
	_dialogue.asked = 0
	_dialogue.proposes = true
	_dialogue.reply_pose = CATALOG.STANDING
	_dialogue.reply_index = 0
	var pace := PACE.new()
	pace.clear(MARE_ID)
	var node := NODE.new(_mare, _lock, _mares, _dialogue, null)
	# The scan asks, and the epoch moves while the question is in flight; the returned yes belongs
	# to a scope the node no longer reads.
	_dialogue.on_reason = func() -> void: node._serial += 1
	node._consider()
	check(not node._route.active(), "a late reply begins no route")
	check_eq(_dialogue.asked, 0, "a late reply asks nothing")
	check_empty(_mare.command_owner, "a late reply claims no navigator")
	_dialogue.on_reason = Callable()
	node.free()


## A busy reasoning call is asked before the option list is formed; the same scan asks once the
## lane opens.
func _check_reason_gate() -> void:
	_pose_skeleton()
	_mare.position = Vector3(0.0, 0.0, 1.0)
	_dialogue.quiet_now = ""
	_dialogue.asked = 0
	_dialogue.reasons = 0
	_dialogue.reason_free = false
	_dialogue.proposes = true
	_dialogue.reply_pose = CATALOG.STANDING
	_dialogue.reply_index = 0
	var pace := PACE.new()
	pace.clear(MARE_ID)
	var node := NODE.new(_mare, _lock, _mares, _dialogue, null)
	node._consider()
	check_eq(_dialogue.reasons, 0, "a busy call forms no question")
	check(not node._route.active(), "a busy call begins no route")
	_dialogue.reason_free = true
	node._consider()
	check_eq(_dialogue.reasons, 1, "an open call asks once")
	check(node._route.active(), "an open call forms the route")
	node._route.close()
	_dialogue.reason_free = true
	node.free()
