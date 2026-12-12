extends "res://mods/unfplap/tests/support/suite.gd"
## The player's press: the cradle, bed-side, lying and standing target pipeline, the blocked
## footstool, the one idle hint, and the typed request the lock receives.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/player_initiator/test_target.gd

const PLAYER := preload("res://mods/unfplap/player_initiator/node.gd")
const TARGET := preload("res://mods/unfplap/player_initiator/target.gd")
const SENSOR := preload("res://mods/unfplap/player_initiator/sensor.gd")
const PLACE := preload("res://mods/unfplap/player_initiator/place.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CRADLE_RULES := preload("res://mods/unfplap/shared/cradle_rules.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const INTERACTOR := preload("res://player/interactor.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MARE_ID := "target_mare"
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


class FakeCouch extends Node:
	var partner_node: Node3D = null

	func partner(_seat: Node) -> Node:
		return partner_node


class FakeForm extends Node:
	var form: Dictionary = {"kind": "pony"}


class FakeWorld extends Node:
	var world_context: Node = null


class FakeContext extends Node:
	var state: Dictionary = {}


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


## The entry's factory stand-in: it records the request or refuses it.
class Harness extends RefCounted:
	var last: Variant = null
	var fail := false

	func make(request: Types.ActStartRequest) -> Node:
		last = request
		return null if fail else Node.new()


class FakeAnatomy extends Node:
	func entrance_point() -> Vector3:
		return Vector3(0.0, 0.5, 0.0)


class FakeAnonBody extends RefCounted:
	func prepare() -> bool:
		return true

	func root_now() -> Vector3:
		return Vector3(0.0, 0.2, 0.0)


class FakeAnonAnatomy extends Node:
	var body: RefCounted = FakeAnonBody.new()

	func handle() -> RefCounted:
		return body


## Her carry rest: the doze the game tracks while Anon holds her.
class FakeCradleRest extends Node:
	var drowse := 0.0


## The per-mare node the row carries; the player read asks it for her body handle.
class FakeInitiator extends Node:
	var handle: BODY = null

	func body() -> BODY:
		return handle


var _world: FakeWorld
var _context: FakeContext
var _player: FakePlayer
var _mare: FakeMare
var _body: BODY
var _initiator_node: FakeInitiator
var _bed: Node3D
var _seat: Node
var _couch: FakeCouch
var _form: FakeForm
var _mares: StubMares
var _hud: StubHud
var _harness: Harness
var _lock: LOCK
var _initiator: PLAYER
var _mouse := Input.MOUSE_MODE_VISIBLE


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_bed = _make_bed()
	root.add_child(_bed)
	_player = FakePlayer.new()
	root.add_child(_player)
	_couch = FakeCouch.new()
	root.add_child(_couch)
	_seat = Node3D.new()
	_seat.name = "FakeSeat"
	_seat.set_meta("couch", _couch)
	_bed.add_child(_seat)
	_mare = FakeMare.new()
	root.add_child(_mare)
	_body = BODY.new(_mare, MARE_ID)
	_initiator_node = FakeInitiator.new()
	_initiator_node.handle = _body
	root.add_child(_initiator_node)
	_mare.set_meta("relationship_id", MARE_ID)
	_couch.partner_node = _mare
	var camera := Camera3D.new()
	_player.add_child(camera)
	camera.position = Vector3(0.0, 1.4, 1.5)
	_player.camera = camera
	_form = FakeForm.new()
	_form.add_to_group(FORM_GROUP)
	_mares = StubMares.new()
	_hud = StubHud.new()
	_harness = Harness.new()
	_lock = LOCK.new(_harness.make)
	_initiator = PLAYER.new(_lock, _mares, _hud)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	_mouse = Input.mouse_mode
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	Input.mouse_mode = _mouse
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	_initiator.free()
	for node: Node in [_form, _mare, _couch, _player, _world, _bed, _mares, _hud]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_rows()
	_check_standing()
	await physics_frame
	await physics_frame
	_check_bed_side()
	_check_cradle()
	_check_lying()
	_check_blocked_stool()
	_check_hint()
	_check_request()
	_check_press()
	if failures == 0:
		print("PLAYER_TARGET_PASS")
	finish()


## A mattress a probe can hit, with a seat that names the couch it belongs to.
func _make_bed() -> Node3D:
	var bed := Node3D.new()
	bed.name = "FakeBed"
	bed.set_meta("mattress_top", 0.6)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6.0, 0.2, 6.0)
	shape.shape = box
	body.add_child(shape)
	bed.add_child(body)
	bed.position = Vector3(0.0, 0.5, 0.0)
	return bed


## The row the whole pipeline walks: one act-ready mare.
func _rows() -> void:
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


## The form the player presents: human by default, pony with the form driver in the group.
func _player_form(pony: bool) -> void:
	if pony:
		if _form.get_parent() == null:
			root.add_child(_form)
	else:
		if _form.get_parent() != null:
			root.remove_child(_form)


## A body on the seat: human Anon's couch partner.
func _seated(beside: bool) -> void:
	_player.seat = _seat if beside else null


func _standing_setup() -> void:
	_player_form(false)
	_seated(false)
	_mare.posture = "stand"
	_mare.position = Vector3(0.0, 0.6, 0.0)
	_pose_skeleton(CATALOG.STANDING)


## `row_for` answers the row that carries the live body and nothing else.
func _check_rows() -> void:
	_rows()
	check_same(TARGET.row_for(_mares, _mare), _mares.rows[0], "row_for finds her row")
	check_null(TARGET.row_for(_mares, _player), "row_for refuses a body with no row")
	check_null(TARGET.row_for(_mares, null), "row_for refuses a missing body")


## A standing pony in her rump fan is the fallback case, with no bed and no source.
func _check_standing() -> void:
	_standing_setup()
	var proposal := TARGET.find(_mares)
	check_not_null(proposal, "the standing case finds her")
	check_eq(proposal.pose, CATALOG.STANDING, "the standing case picks the standing pose")
	check_eq(proposal.source, "", "a standing start has no source row")
	check_null(proposal.bed, "a standing start names no bed")
	check(proposal.playable(), "a clear standing offer is playable")
	check_eq(proposal.id, MARE_ID, "the proposal names her id")
	check_same(proposal.mare, _mare, "the proposal carries her live body")


## A seated human Anon with her on the same couch: missionary, bed-side, on the bed under her.
func _check_bed_side() -> void:
	_player_form(false)
	_seated(true)
	_mare.posture = "lie_down"
	_mare.position = Vector3(0.0, 0.6, 0.0)
	_pose_skeleton(CATALOG.MISSIONARY)
	var bed := PLACE.resolve_bed(_mare)
	check_not_null(bed, "the probe finds the mattress under her")
	if bed == null:
		return
	var proposal := TARGET.find(_mares)
	check_not_null(proposal, "the bed-side case finds her")
	check_eq(proposal.pose, CATALOG.MISSIONARY, "the bed-side case picks missionary")
	check_eq(proposal.source, TARGET.BED_SIDE, "the bed-side case names its source")
	check_same(proposal.bed, bed, "the proposal carries the bed under her")
	check(proposal.playable(), "a clear bed-side offer is playable")


## The cradle: Anon's own carry is the source, it wins over the seat beside him, her sleep rows
## refuse it, and the offer's missionary read names the same source.
func _check_cradle() -> void:
	_player_form(false)
	_seated(false)
	_mare.posture = "stand"
	_mare.sleeping = false
	_mare.position = Vector3(0.0, 0.6, 0.0)
	_pose_skeleton(CATALOG.MISSIONARY)
	var reach: Node = INTERACTOR.new()
	reach.set_physics_process(false)
	_player.add_child(reach)
	check(SENSOR.carried() == null, "an empty reach carries nobody")
	check(not PLACE.carried_ok(_mare, _body), "a pony he does not carry is no cradle")
	var plain := TARGET.find(_mares)
	check(plain == null or plain.source != TARGET.CRADLE, "no carry offers no cradle")
	reach.set("held", _mare)
	reach.set("cradled", true)
	check(SENSOR.carried() == _mare, "the carried pony is the sensor's own")
	check(PLACE.carried_ok(_mare, _body), "his carry is the cradle's own hold")
	var proposal := TARGET.find(_mares)
	check_not_null(proposal, "the cradle case finds her")
	if proposal != null:
		check_eq(proposal.pose, CATALOG.MISSIONARY, "the cradle case picks missionary")
		check_eq(proposal.source, TARGET.CRADLE, "the cradle case names its source")
		check_same(proposal.bed, _bed, "the cradle bed is the one under her")
		check(proposal.playable(), "a clear cradle offer is playable")
	# She lies on the couch beside him too, and the carry still wins the order.
	_seated(true)
	_mare.posture = "lie_down"
	var both := TARGET.find(_mares)
	check_not_null(both, "a carried pony beside him is still a proposal")
	if both != null:
		check_eq(both.source, TARGET.CRADLE, "the cradle wins over the seat beside him")
	_seated(false)
	_mare.posture = "stand"
	var offered := TARGET.for_pose(_mares, _mare, CATALOG.MISSIONARY)
	check_not_null(offered, "the conversation offer finds the cradle")
	if offered != null:
		check_eq(offered.source, TARGET.CRADLE, "the offer's missionary read names the cradle")
		check_same(offered.bed, _bed, "the offer's cradle bed is the one under her")
	# Her own sleep rows close it: the carry's asleep state and the doze before it.
	_mare.sleeping = true
	check(not PLACE.carried_ok(_mare, _body), "a pony asleep in his arms is no cradle")
	var asleep := TARGET.find(_mares)
	check(asleep == null or asleep.source != TARGET.CRADLE, "a sleeping pony gets no cradle offer")
	_mare.sleeping = false
	var rest := FakeCradleRest.new()
	rest.name = "CradleRest"
	rest.drowse = CRADLE_RULES.DROWSE_MAX
	_mare.add_child(rest)
	check(not PLACE.carried_ok(_mare, _body), "a dozing pony is no cradle")
	var dozing := TARGET.find(_mares)
	check(dozing == null or dozing.source != TARGET.CRADLE, "a dozing pony gets no cradle offer")
	rest.drowse = CRADLE_RULES.DROWSE_MAX - 0.1
	check(PLACE.carried_ok(_mare, _body), "a barely dozing pony is still a cradle")
	_mare.remove_child(rest)
	rest.free()
	reach.set("held", null)
	reach.set("cradled", false)
	check(not PLACE.carried_ok(_mare, _body), "empty arms close the cradle again")
	_player.remove_child(reach)
	reach.free()


## AnonPony in front of a pony already lying on the bed. The lying sensor sees her and the
## missionary row accepts the pony form, so the lying case answers with missionary.
func _check_lying() -> void:
	_player_form(true)
	_seated(false)
	_mare.posture = "lie_down"
	_mare.position = Vector3(0.0, 0.6, 0.0)
	_pose_skeleton(CATALOG.MISSIONARY)
	var view := SENSOR.view()
	check_not_null(SENSOR.new().lying(_mares, view), "the lying sensor sees her in front of the eye")
	check(PLACE.pose_ok(CATALOG.MISSIONARY, TARGET.ALREADY_LYING),
		"the missionary row accepts the pony form")
	var lying := TARGET.find(_mares)
	check_not_null(lying, "the AnonPony lying case answers")
	if lying != null:
		check_eq(lying.pose, CATALOG.MISSIONARY, "the AnonPony lying case picks missionary")
		check_eq(lying.source, TARGET.ALREADY_LYING, "the AnonPony lying case names its source")
	_player_form(false)


## The footstool shortfall is a blocked proposal, not a refusal: the hint names the one missing
## piece and the press finds it in the house.
func _check_blocked_stool() -> void:
	_standing_setup()
	var mode := C.anatomy_mode
	var stool := C.standing_stool
	C._set_value("anatomy_mode", "act")
	C._set_value("standing_stool", true)
	var anatomy := FakeAnatomy.new()
	anatomy.name = ANATOMY.NODE_NAME
	_mare.add_child(anatomy)
	var anon_anatomy := FakeAnonAnatomy.new()
	anon_anatomy.name = ANON_ANATOMY.NODE_NAME
	_player.add_child(anon_anatomy)
	var pair := PLACE.stool_pair(_mare)
	check(pair.x > 0, "the reach under the anatomy asks for a footstool")
	check_eq(pair.y, 0, "an empty case supplies none")
	var proposal := TARGET.find(_mares)
	check_not_null(proposal, "a candidate blocked only by the stool is still a proposal")
	check(not proposal.playable(), "the blocked proposal is not playable")
	check_eq(proposal.blocked_need, pair.x, "the proposal carries the stool shortfall")
	check_eq(_initiator._hint_text_for(proposal),
		PLAYER.NEEDS_STOOL_HINT if pair.x <= 1 else "Needs %d footstools" % pair.x,
		"the hint names the missing footstools")
	check_eq(_initiator._hint_key_for(proposal), "", "a blocked hint carries no key cap")
	_mare.remove_child(anatomy)
	anatomy.free()
	_player.remove_child(anon_anatomy)
	anon_anatomy.free()
	C._set_value("anatomy_mode", mode)
	C._set_value("standing_stool", stool)


## One idle-hint writer: the same line is written once, and the words and the cap come from the one
## proposal read.
func _check_hint() -> void:
	_standing_setup()
	var proposal := TARGET.find(_mares)
	_hud.hints.clear()
	_initiator._write_hint(_initiator._hint_text_for(proposal),
		_initiator._hint_key_for(proposal))
	_initiator._write_hint(_initiator._hint_text_for(proposal),
		_initiator._hint_key_for(proposal))
	check_eq(_hud.hints, [PLAYER.OFFER_HINT], "the same hint is written once")
	check_eq(_initiator._hint_text_for(null), "", "no proposal writes no words")
	check_eq(_initiator._hint_key_for(null), "", "no proposal writes no key cap")
	check_eq(_initiator._hint_text_for(proposal), PLAYER.OFFER_HINT,
		"a playable proposal offers the act")
	check(not _initiator._hint_key_for(proposal).is_empty(), "a playable proposal shows its key")


## The press builds the typed request the lock receives, and a refused lock is a failed press.
func _check_request() -> void:
	_standing_setup()
	var proposal := TARGET.find(_mares)
	check_not_null(proposal, "the request check has a proposal")
	_harness.fail = false
	check(_initiator._start(proposal.row, proposal.pose, proposal.source, proposal.bed, true),
		"an accepted lock answers the start")
	var request: Variant = _harness.last
	check_not_null(request, "the lock received the request")
	if request == null:
		return
	check_eq(request.initiator, Types.Initiator.PLAYER, "the press is the player's start")
	check_same(request.mare, _mare, "the request carries her live body")
	check_eq(request.mare_id, MARE_ID, "the request carries her id")
	check_eq(request.pose, CATALOG.STANDING, "the request carries the chosen pose")
	check_eq(request.source, "", "the request carries the source row")
	check(request.is_private, "the request carries the privacy read")
	var made: Node = _lock.active()
	_lock.release(made)
	made.free()
	_harness.fail = true
	check(not _initiator._start(proposal.row, proposal.pose, proposal.source, proposal.bed, false),
		"a lock that refuses fails the press")
	_harness.fail = false


## A live act refuses the press before the target is read. The idle press itself reads the game
## cursor, which a headless suite never captures, so the entry's `try_start()` body cannot be driven
## here (reported: the press gate has no injected seam). Its one builder is `_start`, covered above.
func _check_press() -> void:
	_standing_setup()
	var act: Node = _lock.acquire(_request())
	check_not_null(act, "the press check holds a live act")
	check(not _initiator._press_allowed(), "a live act refuses every press")
	_hud.toasts.clear()
	check(not _initiator.try_start(), "a press while an act is live starts nothing")
	check_empty(_hud.toasts, "a refused press says nothing")
	_lock.release(act)
	act.free()


func _request() -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.mare = _mare
	request.mare_id = MARE_ID
	request.pose = CATALOG.STANDING
	return request
