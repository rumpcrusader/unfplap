extends "res://mods/unfplap/tests/support/suite.gd"
## The roster: durable act readiness, transient availability, body lookup, the reused row array and
## the per-mare nodes it creates and removes. A fake world and a scripted roster subclass stand
## in for the scene.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/mares/test_roster.gd

const MARES := preload("res://mods/unfplap/mares/api.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const HEAT := preload("res://mods/unfplap/heat/node.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")

const MARE_ID := "roster_mare"
const YOUNG_ID := "roster_filly"


## The identity answer the roster asks, scripted per body instead of read from the config.
class StubMares extends MARES:
	func eligible(pony: Node, target: MARES.Target) -> bool:
		if not is_instance_valid(pony):
			return false
		var allowed: Variant = pony.get("allowed")
		if allowed is Dictionary:
			return bool((allowed as Dictionary).get(target, false))
		return true


## The audio facade the roster hands adult mares to; it records the handoff instead of playing.
class StubAudio extends AUDIO:
	var handed: Array = []

	func _ready() -> void:
		pass

	func pony_ready(pony: Node) -> void:
		handed.append(pony)


## Her bond store: every scripted body is romance-eligible, and a world day.
class FakeBonds extends RefCounted:
	func eligible_for_romance(_pony_id: String) -> bool:
		return true

	func day() -> float:
		return 30.0


class FakeRuntime extends Node:
	var bonds: Object = FakeBonds.new()


class FakeContext extends Node:
	var state: Dictionary = {}


class FakeWorld extends Node:
	var world_context: Node = null
	var mares: Array = []


class FakePony extends Node3D:
	var identity: Dictionary = {}
	var sleeping := false
	var held := false
	## The capability targets this body answers: a keyless body answers every target.
	var allowed: Dictionary = {}

	func is_held() -> bool:
		return held


var _context: FakeContext
var _world: FakeWorld
var _player: Node3D
var _core: CORE
var _mares: MARES
var _audio: StubAudio
var _made := 0


func before() -> void:
	_context = FakeContext.new()
	_context.state = {"bond_levels": {MARE_ID: {"love": 4}}}
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_player = Node3D.new()
	root.add_child(_player)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)
	_core = CORE.new()
	_mares = StubMares.new(_make_initiator, _core)
	_audio = StubAudio.new()
	_mares.wire(_audio)


func teardown() -> void:
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in [_world, _player]:
		if is_instance_valid(node):
			node.free()
	_mares.free()
	_core.free()
	_audio.free()


func run() -> void:
	_check_durable_readiness()
	_check_available_half()
	_check_scan_and_body()
	_check_row_array_reused()
	_check_nodes_created()
	_check_nodes_removed()
	_check_non_target()
	_check_scan_slicing()
	_check_duplicate_id()
	_check_smack_feed()
	if failures == 0:
		print("MARES_ROSTER_PASS")
	finish()


func _make_initiator(_pony: Node, _mares: MARES, _heat: Node) -> Node:
	_made += 1
	return Node.new()


## One adult act-ready mare with her runtime metadata; the filly is not a participant.
func _pony(id: String, ready := true) -> FakePony:
	var pony := FakePony.new()
	pony.identity = {"id": id, "filly": false}
	pony.set_meta("relationship_id", id)
	if ready:
		var runtime := FakeRuntime.new()
		pony.add_child(runtime)
		pony.set_meta("relationship_runtime", runtime)
	pony.allowed = {
		MARES.Target.ACT: ready,
		MARES.Target.ANATOMY: ready,
		MARES.Target.CHARACTER: ready,
	}
	root.add_child(pony)
	return pony


## Drive physics ticks until the active roster pass publishes. A large `dt` starts the next pass.
func _scan_roster(dt := 1.1) -> void:
	_mares._physics_process(dt)
	for _tick: int in 128:
		if not bool(_mares.get("_scanning")):
			return
		_mares._physics_process(1.0 / 60.0)
	fail("the roster pass did not finish")


## Durable readiness: identity through the gate plus the relationship row, not the live flags.
func _check_durable_readiness() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster(0.0)
	check(_mares.act_ready(MARE_ID), "an adult participant with a bond is act-ready")
	check(not _mares.act_ready("nobody"), "an unknown id is not act-ready")
	pony.sleeping = true
	check(_mares.act_ready(MARE_ID), "a sleeping mare is still durably act-ready")
	pony.sleeping = false
	var filly := _pony(YOUNG_ID, false)
	_world.mares = [pony, filly]
	_scan_roster()
	check(not _mares.act_ready(YOUNG_ID), "a non-participant is never act-ready")
	filly.free()


## The transient half: awake and not held, through the Act's handle.
func _check_available_half() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	var body := BODY.new(pony, MARE_ID)
	check(_mares.available_body(body), "an awake unheld mare is available")
	pony.sleeping = true
	check(not _mares.available_body(body), "a sleeping mare is not available through the handle")
	pony.sleeping = false
	pony.held = true
	check(not _mares.available_body(body), "a held mare is not available through the handle")
	pony.held = false
	check(not _mares.available_body(null), "a missing handle is not available")
	pony.free()


## body(id) answers the live body only while the scan lists it.
func _check_scan_and_body() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	check_same(_mares.body(MARE_ID), pony, "body(id) is the scanned body")
	_world.mares = []
	_scan_roster()
	check_null(_mares.body(MARE_ID), "a rescan that lost her has no body")
	pony.free()


## One row array per roster, emptied in place when the world closes.
func _check_row_array_reused() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	var rows := _mares.all_act_ready()
	check_eq(rows.size(), 1, "the scan lists the act-ready mare")
	var row := rows[0]
	check_eq(row.id, MARE_ID, "the row names her id")
	check_same(row.body, pony, "the row carries her live body")
	check_not_null(row.heat, "the row carries her heat node")
	check_not_null(row.anatomy, "the row carries her anatomy node")
	check_not_null(row.initiator, "the row carries her initiator")
	check_same(_mares.all_act_ready(), rows, "the roster reuses the one row array")
	_mares.on_world_closed()
	check_same(_mares.all_act_ready(), rows, "a world close keeps the same array")
	check_size(_mares.all_act_ready(), 0, "a world close empties the array")
	pony.free()


## A scan creates the three per-mare nodes once, under the names the Act finds them by.
func _check_nodes_created() -> void:
	var pony := _pony(MARE_ID)
	var made := _made
	_world.mares = [pony]
	_scan_roster()
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "an adult mare gets a heat node")
	check_not_null(pony.get_node_or_null(ANATOMY.NODE_NAME), "an anatomy target gets an anatomy node")
	check_not_null(pony.get_node_or_null(MARES.INITIATOR_NAME), "an act-ready mare gets an initiator")
	check_eq(_made, made + 1, "the initiator factory ran once")
	_scan_roster()
	check_eq(_made, made + 1, "a second scan reuses the initiator")
	pony.free()


## A body that stops answering queues its node for removal; the rest stay.
func _check_nodes_removed() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	pony.allowed[MARES.Target.ACT] = false
	_scan_roster()
	var initiator := pony.get_node_or_null(MARES.INITIATOR_NAME)
	check(initiator != null and initiator.is_queued_for_deletion(),
		"a body that stops being act-ready loses its initiator")
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "her heat node stays while she is an adult")
	pony.free()


## A target answer that is false creates no anatomy node, even for an adult act-ready mare.
func _check_non_target() -> void:
	var pony := _pony(MARE_ID)
	pony.allowed[MARES.Target.ANATOMY] = false
	_world.mares = [pony]
	_scan_roster()
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "an adult always gets a heat node")
	check_null(pony.get_node_or_null(ANATOMY.NODE_NAME), "a non-target gets no anatomy node")
	check_not_null(pony.get_node_or_null(MARES.INITIATOR_NAME), "she can still be act-ready")
	check(_audio.handed.has(pony),
		"a vetoed anatomy target is still an adult mare the smack layer may take")
	pony.free()


## The pass spans physics ticks, walks two mares a tick and keeps the previous snapshot
## published until it finishes.
func _check_scan_slicing() -> void:
	var old := _pony(MARE_ID)
	_world.mares = [old]
	_scan_roster()
	check_size(_mares.all_act_ready(), 1, "the first pass publishes its row")
	var fresh: Array[FakePony] = []
	var levels: Dictionary = _context.state["bond_levels"]
	for i: int in 6:
		var id := "slice_%d" % i
		levels[id] = {"love": 4}
		fresh.append(_pony(id))
	_world.mares = fresh
	_mares._physics_process(1.1)
	check(bool(_mares.get("_scanning")), "a six-mare pass needs more than one tick")
	check_size(_mares.get("_scan_seen") as Dictionary, 2, "one tick walks two mares")
	check_size(_mares.all_act_ready(), 1, "the previous rows stay published mid-pass")
	check_eq(str(_mares.all_act_ready()[0].id), MARE_ID, "the old row is still the published one")
	check_same(_mares.body(MARE_ID), old, "the old body stays resolvable mid-pass")
	check_same(_mares.body("slice_0"), fresh[0], "the first sliced mare joins the live map")
	check_null(_mares.body("slice_2"), "a mare the pass has not reached yet is not in the map")
	_scan_roster()
	check_size(_mares.all_act_ready(), 6, "the finished pass publishes every ready mare")
	check_null(_mares.body(MARE_ID), "a mare the new pass lost is gone after the publish")
	check_same(_mares.body("slice_5"), fresh[5], "the last sliced mare is published")
	for pony: FakePony in fresh:
		pony.free()
	old.free()


## Two live bodies can share a stable id while a body swaps; the pass lists her once. An unbound
## identity accepts the first body it meets; once the identity handle presents one of them, that
## body is the roster's answer even when the other comes first in the game array.
func _check_duplicate_id() -> void:
	var first := _pony(MARE_ID)
	var second := _pony(MARE_ID)
	_world.mares = [first, second]
	_scan_roster()
	check_size(_mares.all_act_ready(), 1, "one stable id is one published row")
	check_same(_mares.all_act_ready()[0].body, first, "the first body answers an unbound identity")
	check_same(_mares.body(MARE_ID), first, "the body lookup keeps the first body seen")
	var third := _pony(MARE_ID)
	var fourth := _pony(MARE_ID)
	BODY.for_id(MARE_ID, fourth)
	_world.mares = [third, fourth]
	_scan_roster()
	check_size(_mares.all_act_ready(), 1, "the presented identity still publishes one row")
	check_same(_mares.body(MARE_ID), fourth,
		"the identity handle's presented body outranks array order")
	first.free()
	second.free()
	third.free()
	fourth.free()


## The roster hands every live adult mare to the audio service and nobody else; a pony found on a
## later scan still joins.
func _check_smack_feed() -> void:
	_audio.handed.clear()
	var pony := _pony(MARE_ID)
	var filly := _pony(YOUNG_ID, false)
	_world.mares = [pony, filly]
	_scan_roster()
	check(_audio.handed.has(pony), "the roster hands an adult mare to the outside-act smack layer")
	check(not _audio.handed.has(filly), "a young pony is never handed to the smack layer")
	check_size(_audio.handed, 1, "one adult mare is one handoff")
	var late := _pony(MARE_ID + "_late")
	_world.mares = [pony, filly, late]
	_scan_roster()
	check(_audio.handed.has(late), "a mare found on a later scan still joins the layer")
	pony.free()
	filly.free()
	late.free()

