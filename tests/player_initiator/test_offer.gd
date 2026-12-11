extends "res://mods/unfplap/tests/support/suite.gd"
## The player's conversation offer: the read of one targeted line, the option rows, the one decision
## request, and her proposal becoming the press's own start.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/player_initiator/test_offer.gd

const PLAYER := preload("res://mods/unfplap/player_initiator/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const TARGET := preload("res://mods/unfplap/player_initiator/target.gd")
const OFFER := preload("res://mods/unfplap/player_initiator/offer.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const MARE_ID := "offer_mare"
const FORM_GROUP := "player_pony_form"


## Her body: the navigator lease, posture, skeleton and the checks the scene rows read.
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
	var posture := "stand"
	var skeleton: Skeleton3D = null

	func is_held() -> bool:
		return false

	func grounded() -> bool:
		return true

	func posture_status() -> Dictionary:
		return {"requested": posture, "settled": true}

	func action_interruption_reason() -> String:
		return ""

	func stay() -> void:
		_has_target = false

	func command_support(point: Vector3) -> Vector3:
		return point

	func command_destination(_point: Vector3, _gait: String) -> bool:
		_has_target = true
		return true


## Anon's rig: his seat, his own eye camera and the flags the player rows read.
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


class FakeForm extends Node:
	var form: Dictionary = {"kind": "pony"}


class FakeWorld extends Node:
	var world_context: Node = null
	var mares: Array = []
	var headset_view := false


class FakeContext extends Node:
	var state: Dictionary = {}


## The per-mare node an act-ready row carries; the player read asks it for her body handle.
class FakeInitiator extends Node:
	var handle: BODY = null

	func body() -> BODY:
		return handle


## The roster's one read: the row list the target pipeline walks.
class StubMares extends MARES:
	var rows: Array[Types.ActReady] = []

	func _init() -> void:
		pass

	func all_act_ready() -> Array[Types.ActReady]:
		return rows

	func available(pony: Node) -> bool:
		return is_instance_valid(pony)

	func body(id: String) -> Node3D:
		for row: Types.ActReady in rows:
			if row.id == id:
				return row.body
		return null


## The HUD's one idle-hint writer and its toast line.
class StubHud extends HUD:
	var hints: Array[String] = []
	var toasts: Array[String] = []

	func _init() -> void:
		pass

	func hint(text: String, _key_label: String) -> void:
		hints.append(text)

	func toast(text: String, _seconds := 4.0) -> void:
		toasts.append(text)


## The entry's factory stand-in: it records every request the lock receives.
class Harness extends RefCounted:
	var last: Variant = null
	var count := 0
	var fail := false

	func make(request: Types.ActStartRequest) -> Node:
		last = request
		count += 1
		return null if fail else Node.new()


## The dialogue service's three reads and its decision call, with the reply the suite stages. The
## line is served once, as the real per-mare read is.
class StubDialogue extends DIALOGUE:
	var target: Node3D = null
	var said := ""
	var given := 0
	var read_calls := 0
	var requests: Array = []
	var replies: Array = []
	## The one scope a staged reply belongs to; empty stages a reply for any scope.
	var reply_scope := ""

	func target_mare() -> Node3D:
		return target if is_instance_valid(target) else null

	func take_player_line(pony: Node3D) -> String:
		read_calls += 1
		if not is_instance_valid(target) or pony != target or said.is_empty():
			return ""
		var text := said
		said = ""
		given += 1
		return text

	func reason(request: DIALOGUE.ReasonRequest) -> DIALOGUE.Reply:
		requests.append(request.payload)
		var scope := str(request.payload.get("scope", ""))
		if not reply_scope.is_empty() and scope != reply_scope:
			return null
		if replies.is_empty():
			return null
		var out: DIALOGUE.Reply = replies.pop_front()
		return out

	func relationship_note(pony_id: String, _event_id: String) -> String:
		return "relation:" + pony_id

	func history_note(pony_id: String) -> String:
		return "history:" + pony_id


## The initiator with its input gate under the suite's control. The headless display server never
## captures the desktop cursor, so the production gate would refuse every start; everything else is
## the production node.
class GateInitiator extends PLAYER:
	var gate := true
	var gates := 0

	func _press_allowed() -> bool:
		gates += 1
		return gate


var _world: FakeWorld
var _context: FakeContext
var _player: FakePlayer
var _mare: FakeMare
var _body: BODY
var _initiator_node: FakeInitiator
var _form: FakeForm
var _mares: StubMares
var _hud: StubHud
var _harness: Harness
var _lock: LOCK
var _dialogue: StubDialogue
var _initiator: GateInitiator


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
	camera.position = Vector3(0.0, 1.4, 1.5)
	_player.camera = camera
	_mare = FakeMare.new()
	_mare.set_meta("relationship_id", MARE_ID)
	root.add_child(_mare)
	_body = BODY.new(_mare, MARE_ID)
	_initiator_node = FakeInitiator.new()
	_initiator_node.handle = _body
	root.add_child(_initiator_node)
	_world.mares = [_mare]
	_form = FakeForm.new()
	_form.add_to_group(FORM_GROUP)
	_mares = StubMares.new()
	_hud = StubHud.new()
	_harness = Harness.new()
	_lock = LOCK.new(_harness.make)
	_dialogue = StubDialogue.new()
	_initiator = GateInitiator.new(_lock, _mares, _hud, _dialogue)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	WORLD.unbind()
	_initiator.free()
	_dialogue.free()
	for node: Node in [_form, _mare, _initiator_node, _player, _world, _mares, _hud]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_rows()
	_check_live_rows()
	_check_request()
	_check_gate()
	_check_refusals()
	_check_lock_drop()
	_check_world_close()
	_check_late_reply()
	if failures == 0:
		print("PLAYER_OFFER_PASS")
	finish()


## The option table the request reads: missionary is desktop-only, standing supports both forms.
func _check_rows() -> void:
	var desktop := OFFER.rows("human", "desktop")
	check_eq(desktop.size(), CATALOG.all().size(), "every public pose offers on desktop")
	check_eq(int(desktop[0].get("index", -1)), 0, "the first row carries index zero")
	check_eq(str(desktop[0].get("pose", "")), CATALOG.MISSIONARY, "the first row is missionary")
	check_eq(int(desktop[1].get("index", -1)), 1, "the second row carries index one")
	check_eq(str(desktop[1].get("pose", "")), CATALOG.STANDING, "the second row is standing")
	var headset := OFFER.rows("human", "vr")
	check_eq(headset.size(), 1, "a headset offers the standing pose alone")
	check_eq(str(headset[0].get("pose", "")), CATALOG.STANDING, "the headset row names standing")
	var pony_desktop := OFFER.rows("pony", "desktop")
	check_eq(pony_desktop.size(), desktop.size(), "the pony form offers every desktop pose")


## The request's rows follow the live view as well as the pure table.
func _check_live_rows() -> void:
	_stand()
	_clear_offer()
	_world.headset_view = true
	_dialogue.target = _mare
	_dialogue.said = "Come here."
	_initiator._offer_step()
	var rows: Variant = _initiator._offer_request.get("options", [])
	check_eq((rows as Array).size(), 1, "a headset request offers one pose")
	check_eq(str((rows as Array)[0].get("pose", "")), CATALOG.STANDING, "it is the standing pose")
	_world.headset_view = false
	_clear_offer()


## One new line forms one request for the target mare, in the keys the decision call reads.
func _check_request() -> void:
	_stand()
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Come to bed with me."
	_initiator._offer_step()
	check_eq(_dialogue.given, 1, "the target's line is read once")
	var request: Dictionary = _initiator._offer_request
	check_eq(str(request.get("mode", "")), OFFER.MODE, "the request asks the player's mode")
	check_eq(str(request.get("id", "")), MARE_ID, "the request names her")
	check_eq(str(request.get("text", "")), "Come to bed with me.", "the request carries his line")
	check(not str(request.get("scope", "")).is_empty(), "the request carries an epoch scope")
	var rows: Variant = request.get("options", [])
	check(rows is Array and not (rows as Array).is_empty(), "the request carries the live rows")
	var context: Variant = request.get("context", {})
	check_eq(str((context as Dictionary).get("pony", "")), MARE_ID, "the context names her")
	check_eq(str((context as Dictionary).get("relation", "")), "relation:" + MARE_ID,
		"the context carries the relationship note")
	check_eq(str((context as Dictionary).get("history", "")), "history:" + MARE_ID,
		"the context carries the history note")
	# A second frame asks again under the same scope and takes no new line.
	var scope := str(request.get("scope", ""))
	_initiator._offer_step()
	check_eq(_dialogue.given, 1, "a second frame takes no new line")
	check_eq(str(_initiator._offer_request.get("scope", "")), scope,
		"the forming request keeps its scope")
	check_eq(_dialogue.requests.size(), 2, "the forming request is asked again each frame")
	# A line nobody is being said to forms nothing.
	_clear_offer()
	_dialogue.target = null
	_dialogue.said = "Hello?"
	_initiator._offer_step()
	check_empty(_initiator._offer_request, "a line with no conversation target forms nothing")
	check_eq(_dialogue.given, 0, "a line with no target is not read")
	# Her proposal starts the press's own request.
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Come to bed with me."
	_initiator._offer_step()
	_dialogue.replies.append(_proposal(CATALOG.STANDING))
	var before := _harness.count
	_initiator._offer_step()
	check(_initiator.gates > 0, "the offer consults the press gate")
	check_eq(_harness.count, before + 1, "her proposal acquires one start request")
	check(_lock.locked(), "her proposal holds the one act")
	check_empty(_initiator._offer_request, "an answered request is dropped")
	var made: Variant = _harness.last
	if made != null:
		check_eq(made.initiator, Types.Initiator.PLAYER, "the offer is the player's own start")
		check_eq(made.mare, _mare, "the request carries her live body")
		check_eq(made.pose, CATALOG.STANDING, "the request carries her pose")
	_release_act()


## The gate decides: a closed gate acquires nothing, whatever she proposed.
func _check_gate() -> void:
	_stand()
	_clear_offer()
	_initiator.gate = false
	_dialogue.target = _mare
	_dialogue.said = "Come here."
	_initiator._offer_step()
	_dialogue.replies.append(_proposal(CATALOG.STANDING))
	var before := _harness.count
	_initiator._offer_step()
	check_eq(_harness.count, before, "a closed gate acquires nothing")
	check(not _lock.locked(), "a closed gate leaves the lock free")
	check_empty(_initiator._offer_request, "the refused request is dropped")
	_initiator.gate = true


## A refusal and a failed call both drop the forming request and say nothing.
func _check_refusals() -> void:
	_stand()
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Nice weather."
	_initiator._offer_step()
	var refused := _proposal("")
	refused.proposes = false
	_dialogue.replies.append(refused)
	var before := _harness.count
	_initiator._offer_step()
	check_eq(_harness.count, before, "a refused decision starts nothing")
	check_empty(_initiator._offer_request, "a refused decision drops the request")
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Nice weather."
	_initiator._offer_step()
	var failed := _proposal(CATALOG.STANDING)
	failed.failed = true
	_dialogue.replies.append(failed)
	before = _harness.count
	_initiator._offer_step()
	check_eq(_harness.count, before, "a failed decision starts nothing")
	check_empty(_initiator._offer_request, "a failed decision drops the request")
	check_empty(_hud.toasts, "a refused or failed decision says nothing")


## A live act drops the request that was still forming.
func _check_lock_drop() -> void:
	_stand()
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Stay with me."
	_initiator._offer_step()
	check(not _initiator._offer_request.is_empty(), "a request is forming")
	var act: Node = _lock.acquire(_request())
	_initiator._physics_process(0.1)
	check_empty(_initiator._offer_request, "a live act drops the forming request")
	_lock.release(act)
	act.free()


## A world close drops the request that was still forming.
func _check_world_close() -> void:
	_stand()
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Stay with me."
	_initiator._offer_step()
	check(not _initiator._offer_request.is_empty(), "a request is forming")
	WORLD.unbind()
	_initiator._physics_process(0.1)
	check_empty(_initiator._offer_request, "a world close drops the forming request")
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


## A line replaces the forming request, and the reply for the abandoned scope forms nothing.
func _check_late_reply() -> void:
	_stand()
	_clear_offer()
	_dialogue.target = _mare
	_dialogue.said = "Come here."
	_initiator._offer_step()
	var old_scope := str(_initiator._offer_request.get("scope", ""))
	check(not old_scope.is_empty(), "the first request carries its scope")
	_dialogue.target = _mare
	_dialogue.said = "Never mind."
	_initiator._offer_step()
	var live_scope := str(_initiator._offer_request.get("scope", ""))
	check_ne(live_scope, old_scope, "a replacement request has its own epoch")
	check_eq(_dialogue.given, 2, "the replacement takes its own line once")
	_dialogue.reply_scope = old_scope
	_dialogue.replies.append(_proposal(CATALOG.STANDING))
	var before := _harness.count
	_initiator._offer_step()
	check_eq(_harness.count, before, "a reply for the abandoned scope starts nothing")
	check(not _initiator._offer_request.is_empty(), "the live request stays forming")
	check_eq(_dialogue.given, 2, "the late reply takes no new line")


## The standing setup the scene rows accept: a still pony, no bed and no seat.
func _stand() -> void:
	_player.seat = null
	_mare.posture = "stand"
	_mare.position = Vector3(0.0, 0.6, 0.0)
	if _form.get_parent() != null:
		root.remove_child(_form)
	_pose_skeleton(CATALOG.STANDING)
	_mares.rows.clear()
	var row := Types.ActReady.new()
	row.id = MARE_ID
	row.body = _mare
	row.initiator = _initiator_node
	_mares.rows.append(row)


## Her live skeleton carries every bone the pose's authored document bakes.
func _pose_skeleton(pose: String) -> void:
	var path := str(POSE_SPECS.spec(pose).get("asset", ""))
	var asset: Variant = AUTHORED.shared(path)
	var skeleton := Skeleton3D.new()
	if asset != null:
		var bones: Dictionary = asset.active_bones()
		for key: Variant in bones:
			skeleton.add_bone(str(key))
	_mare.add_child(skeleton)
	skeleton.reset_bone_poses()
	if is_instance_valid(_mare.skeleton):
		_mare.remove_child(_mare.skeleton)
		_mare.skeleton.free()
	_mare.skeleton = skeleton


## The decision's typed reply: proposing with `pose`, or a bare one `_check_refusals` edits.
func _proposal(pose: String) -> DIALOGUE.Reply:
	var out := DIALOGUE.Reply.new()
	out.proposes = not pose.is_empty()
	out.pose = pose
	return out


func _request() -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.mare = _mare
	request.mare_id = MARE_ID
	request.pose = CATALOG.STANDING
	return request


func _release_act() -> void:
	var act: Node = _lock.active()
	if act != null:
		_lock.release(act)
		act.free()


## The stub and the node's forming request both start clean, so one case cannot leak into another.
func _clear_offer() -> void:
	_initiator._drop_offer()
	_dialogue.target = null
	_dialogue.said = ""
	_dialogue.given = 0
	_dialogue.read_calls = 0
	_dialogue.requests.clear()
	_dialogue.replies.clear()
	_dialogue.reply_scope = ""
	_hud.hints.clear()
	_hud.toasts.clear()
