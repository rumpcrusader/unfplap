extends "res://mods/unfplap/tests/support/suite.gd"
## The roster: durable act readiness, the near gate, the reconciled body, the reused row array, the
## per-mare nodes it creates and removes, and the heat outputs it wires to her anatomy node. A fake
## world stands in for the scene; the identity gate reads the real config defaults.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/mares/test_roster.gd

const MARES := preload("res://mods/unfplap/mares/api.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const HEAT := preload("res://mods/unfplap/heat/node.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MARE_ID := "roster_mare"
const YOUNG_ID := "roster_filly"
const OTHER_ID := "roster_other"


## The lock's one read for the initiative edge.
class StubLock extends LOCK:
	var held := false

	func _init() -> void:
		pass

	func locked() -> bool:
		return held


## The dialogue's quiet gate; non-empty holds every scan before an option list.
class StubDialogue extends DIALOGUE:
	func _init() -> void:
		pass

	func quiet_reason(_chat_gap_s: float) -> String:
		return "quiet"



## The audio facade the roster hands adult mares to; it records the handoff instead of playing.
class StubAudio extends AUDIO:
	var handed: Array = []

	func _ready() -> void:
		pass

	func pony_ready(pony: Node) -> void:
		handed.append(pony)


## Her bond store: every scripted body is romance-eligible unless the test chooses friendship only,
## and a world day.
class FakeBonds extends RefCounted:
	var only_friends := false

	func eligible_for_romance(_pony_id: String) -> bool:
		return true

	func friends_only(_pony_id: String) -> bool:
		return only_friends

	func day() -> float:
		return 30.0


class FakeRuntime extends Node:
	var bonds: Object = FakeBonds.new()
	var ladders: Dictionary = {}
	var states: Dictionary = {}
	var ladder_total := 0
	var bond_total := 0

	func ladder(id: String) -> Dictionary:
		ladder_total += 1
		return ladders.get(id, {})

	func bond_state(id: String) -> Dictionary:
		bond_total += 1
		return states.get(id, {})


class FakeContext extends Node:
	var state: Dictionary = {}


class FakeWorld extends Node:
	var world_context: Node = null
	var relationship_runtime: Node = null
	var mares: Array = []


class FakeIdentity extends Resource:
	var id := ""
	var filly := false


class FakePony extends Node3D:
	var identity: Resource = null
	var sleeping := false
	var held := false

	func is_held() -> bool:
		return held


## The tails facade the roster hands adult mares to; it records the handoffs instead of seating.
class StubTails extends TAILS:
	var presented: Array[Node3D] = []
	var withdrawn: Array[Node] = []

	func _ready() -> void:
		pass

	func present(_body: BODY, pony: Node3D) -> void:
		presented.append(pony)

	func withdraw(pony: Node) -> void:
		withdrawn.append(pony)


## The mare node the roster creates, recording the heat pushes instead of building a controller.
class FakeAnatomy extends ANATOMY:
	var winks: Array[int] = []
	var rests: Array[float] = []

	func _ready() -> void:
		pass

	func wink(beats: int) -> void:
		winks.append(beats)

	func rest(open: float) -> void:
		rests.append(open)


## The roster with its anatomy nodes swapped for recorders, so a cycle can be observed without a rig.
class FakeAnatomyRoster extends MARES:
	var made: Array[FakeAnatomy] = []

	func _make_anatomy(pony: Node3D) -> Node:
		var fresh := FakeAnatomy.new(pony)
		made.append(fresh)
		return fresh


var _context: FakeContext
var _world: FakeWorld
var _runtime: FakeRuntime
var _player: Node3D
var _mares: MARES
var _audio: StubAudio


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	_runtime = FakeRuntime.new()
	_runtime.ladders[MARE_ID] = {"friendship": {}, "love": {"level": 4}}
	_world.relationship_runtime = _runtime
	_world.add_child(_runtime)
	root.add_child(_world)
	_player = Node3D.new()
	root.add_child(_player)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)
	_mares = MARES.new(null, null)
	_audio = StubAudio.new()
	root.add_child(_mares)
	_mares.wire(_audio)


func teardown() -> void:
	WRITE.reset_participation(MARE_ID)
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in [_world, _player]:
		if is_instance_valid(node):
			node.free()
	_mares.free()
	_audio.free()


func run() -> void:
	_check_durable_readiness()
	_check_love_ladder()
	_check_near_gate()
	_check_initiative_lifecycle()
	_check_reconciled()
	_check_row_array_reused()
	_check_nodes_created()
	_check_nodes_removed()
	_check_non_target()
	_check_one_mare_per_tick()
	_check_duplicate_id()
	_check_smack_feed()
	_check_heat_wiring()
	_check_freed_body_dropped()
	_check_body_swap_rebuild()
	_check_body_swap_without_copy()
	_check_transform_forces_pass()
	if failures == 0:
		print("MARES_ROSTER_PASS")
	finish()


## One adult act-ready mare with her runtime metadata; a young pony carries no runtime.
func _pony(id: String, young := false) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	identity.filly = young
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	if not young:
		pony.set_meta("relationship_runtime", _runtime)
	root.add_child(pony)
	return pony


## Drive ticks until the scan cursor wraps: one mare per tick, then the wrap that prunes lost
## bodies. `dt` is accepted so the body-change callers keep their shape; the scan no longer uses it.
func _scan_roster(_dt := 0.0, roster: MARES = null) -> void:
	var service: MARES = _mares if roster == null else roster
	var bound := maxi(_world.mares.size() * 2, 2)
	for _tick: int in bound:
		service._physics_process(1.0 / 60.0)
		if int(service.get("_scan_cursor")) == 0:
			return
	fail("the roster cycle did not wrap")


## Durable readiness: identity through the gate plus the relationship row, not the live flags.
func _check_durable_readiness() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster(0.0)
	check(_mares.act_ready(MARE_ID), "an adult participant with a bond is act-ready")
	var bonds := _runtime.bonds as FakeBonds
	bonds.only_friends = true
	check(not _mares.act_ready(MARE_ID), "a friendship-only bond is not act-ready")
	bonds.only_friends = false
	check(not _mares.act_ready("nobody"), "an unknown id is not act-ready")
	pony.sleeping = true
	check(_mares.act_ready(MARE_ID), "a sleeping mare is still durably act-ready")
	pony.sleeping = false
	var filly := _pony(YOUNG_ID, true)
	_world.mares = [pony, filly]
	_scan_roster()
	check(not _mares.act_ready(YOUNG_ID), "a young pony is never act-ready")
	filly.free()
	pony.free()


## The game's bond ladder is the roster's only love source: every evaluation reads it fresh. The
## full bond state is never built for readiness.
func _check_love_ladder() -> void:
	var calls := _runtime.ladder_total
	var bonds := _runtime.bond_total
	check_eq(int(_mares.call("_love_level", MARE_ID)), 4, "the bond ladder answers the love level")
	check_eq(_runtime.ladder_total, calls + 1, "a read asks the ladder")
	check_eq(_runtime.bond_total, bonds, "readiness never builds the full bond state")
	check_eq(int(_mares.call("_love_level", MARE_ID)), 4, "a second read asks again")
	check_eq(_runtime.ladder_total, calls + 2, "there is no love memo")
	_runtime.ladders[MARE_ID] = {"friendship": {}, "love": {"level": 0}}
	check_eq(int(_mares.call("_love_level", MARE_ID)), 0, "a read picks up the new level")
	var empty_calls := _runtime.ladder_total
	check_eq(int(_mares.call("_love_level", "empty_ladder_mare")), -1,
		"an empty ladder is not a level")
	check_eq(_runtime.ladder_total, empty_calls + 1, "an empty ladder asks once")
	_runtime.ladders[MARE_ID] = {"friendship": {}, "love": {"level": 4}}


## The roster addresses readiness and offers only inside the debug roster range: a far mare keeps
## her body and nodes but loses her row, and the durable `act_ready` read stays fresh at any range.
func _check_near_gate() -> void:
	var saved := C.roster_range_m
	C._set_value("roster_range_m", 30.0)
	_runtime.ladders[MARE_ID] = {"friendship": {}, "love": {"level": 4}}
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	check_eq(_mares.all_act_ready().size(), 1, "a near act-ready mare is published")
	var calls := _runtime.ladder_total
	pony.global_position = Vector3(100.0, 0.0, 0.0)
	_scan_roster()
	check_eq(_runtime.ladder_total, calls, "a far cycle does not read the ladder")
	check(_mares.all_act_ready().is_empty(), "a far mare loses her published row")
	check(_mares.act_ready(MARE_ID), "act_ready still reads the current level on demand")
	calls = _runtime.ladder_total
	pony.global_position = Vector3.ZERO
	_scan_roster()
	check_eq(_runtime.ladder_total, calls + 1, "a near cycle reads the ladder fresh")
	check_eq(_mares.all_act_ready().size(), 1, "a near cycle republishes the row")
	pony.global_position = Vector3(100.0, 0.0, 0.0)
	calls = _runtime.ladder_total
	C._set_value("roster_range_m", 0.0)
	_scan_roster()
	check_eq(_runtime.ladder_total, calls + 1, "a zero range evaluates a far mare")
	check_eq(_mares.all_act_ready().size(), 1, "a zero-range far mare is published")
	C._set_value("roster_range_m", saved)
	_world.mares = []
	pony.free()
	_mares.on_world_closed()


## The service owns the initiative: a near act-ready mare gets one, a blocked visit waits for the
## live route, a far cycle drops it, and the act lock edge invalidates every offer.
func _check_initiative_lifecycle() -> void:
	var lock := StubLock.new()
	var dialogue := StubDialogue.new()
	var roster := MARES.new(lock, dialogue)
	_runtime.ladders[OTHER_ID] = {"friendship": {}, "love": {"level": 4}}
	var first := _pony(MARE_ID)
	var second := _pony(OTHER_ID)
	_world.mares = [first, second]
	_scan_roster(0.0, roster)
	var initiatives: Dictionary = roster.get("_initiatives")
	check(initiatives.has(MARE_ID) and initiatives.has(OTHER_ID),
		"each near act-ready mare gets an initiative")
	var first_initiative: Variant = initiatives.get(MARE_ID)
	var second_initiative: Variant = initiatives.get(OTHER_ID)
	check(float(first_initiative.get("_next_scan")) > 0.0,
		"her visit spends one scan interval")
	check(roster.get("_active") == null, "a quiet scan starts no route")
	roster.set("_active", first_initiative)
	second_initiative.set("_next_scan", 0.0)
	roster.call("_tick_initiative", BODY.of(second), second, OTHER_ID)
	check_approx(float(second_initiative.get("_next_scan")), 0.0,
		"a second mare cannot start while a route is live")
	roster.set("_active", null)
	roster.call("_tick_initiative", BODY.of(second), second, OTHER_ID)
	check(float(second_initiative.get("_next_scan")) > 0.0, "the freed lane scans again")
	first.global_position = Vector3(100.0, 0.0, 0.0)
	second.global_position = Vector3(100.0, 0.0, 0.0)
	_scan_roster(0.0, roster)
	check_empty(roster.get("_initiatives") as Dictionary, "a far cycle drops every initiative")
	first.global_position = Vector3.ZERO
	second.global_position = Vector3.ZERO
	_scan_roster(0.0, roster)
	lock.held = true
	_scan_roster(0.0, roster)
	check(bool(roster.get("_was_locked")), "the act lock edge is observed")
	check(roster.get("_active") == null, "no route survives a live act")
	lock.held = false
	_scan_roster(0.0, roster)
	check(not bool(roster.get("_was_locked")), "the lock edge clears when the act ends")
	_world.mares = []
	roster.free()
	first.free()
	second.free()
	dialogue.free()


## The reconciled read: a new presented body is not the roster's answer until the scan reaches it.
func _check_reconciled() -> void:
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	var handle := BODY.of(pony)
	check(_mares.reconciled(handle), "a scanned body is reconciled")
	var swap := _pony(MARE_ID)
	handle.commit_transform(swap, BODY_FORM.default_form(swap))
	check(not _mares.reconciled(handle), "a presented body the scan has not reached is not reconciled")
	_world.mares = [swap]
	_scan_roster()
	check(_mares.reconciled(handle), "the scan reconciles the presented body")
	_world.mares = []
	_scan_roster()
	check(_mares.reconciled(handle), "a lost body has no roster answer")
	pony.free()
	swap.free()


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
	check_same(_mares.all_act_ready(), rows, "the roster reuses the one row array")
	_scan_roster()
	check_same(_mares.all_act_ready()[0], row, "a stable cycle reuses the row object")
	_mares.on_world_closed()
	check_same(_mares.all_act_ready(), rows, "a world close keeps the same array")
	check_size(_mares.all_act_ready(), 0, "a world close empties the array")
	pony.free()


## A scan creates Heat for every adult mare and Anatomy only while the anatomy mode is on. No
## per-mare initiator node exists any more.
func _check_nodes_created() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "never")
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "an adult mare gets a heat node")
	check_null(pony.get_node_or_null(ANATOMY.NODE_NAME),
		"the default Never mode creates no anatomy node")
	check_null(pony.get_node_or_null("UnfplapMareInitiator"), "no initiator node is created")
	C._set_value("anatomy_mode", "always")
	_mares.call("_on_config_changed")
	_scan_roster()
	var anatomy := pony.get_node_or_null(ANATOMY.NODE_NAME)
	check_not_null(anatomy, "an enabled anatomy target gets an anatomy node")
	_scan_roster()
	check_same(pony.get_node_or_null(ANATOMY.NODE_NAME), anatomy, "a second scan reuses the node")
	C._set_value("anatomy_mode", saved)
	_mares.call("_on_config_changed")
	_scan_roster()
	check(anatomy == null or anatomy.is_queued_for_deletion(),
		"switching the mode off removes her anatomy node")
	pony.free()


## A body that stops answering readiness loses its row; Heat and Anatomy belong to adulthood and
## stay, and no initiator node exists to remove.
func _check_nodes_removed() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster()
	check_eq(_mares.all_act_ready().size(), 1, "the act-ready mare is published")
	WRITE.save_participation(MARE_ID, {"acts": false})
	_scan_roster()
	check(_mares.all_act_ready().is_empty(), "a body that stops being act-ready loses its row")
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "her heat node stays while she is an adult")
	check_not_null(pony.get_node_or_null(ANATOMY.NODE_NAME),
		"her anatomy node stays while she is an anatomy target")
	WRITE.reset_participation(MARE_ID)
	C._set_value("anatomy_mode", saved)
	pony.free()


## A target answer that is false creates no anatomy node, even for an adult act-ready mare.
func _check_non_target() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var pony := _pony(MARE_ID)
	WRITE.save_participation(MARE_ID, {"anatomy": false})
	_world.mares = [pony]
	_scan_roster()
	check_not_null(pony.get_node_or_null(HEAT.NODE_NAME), "an adult always gets a heat node")
	check_null(pony.get_node_or_null(ANATOMY.NODE_NAME), "a non-target gets no anatomy node")
	check(_audio.handed.has(pony),
		"a vetoed anatomy target is still an adult mare the smack layer may take")
	WRITE.reset_participation(MARE_ID)
	C._set_value("anatomy_mode", saved)
	pony.free()


## One mare is walked per physics tick and a row is published as soon as she is reached. A cycle
## wrap is the only purge: a body the fresh roster lost leaves then, not on the first tick.
func _check_one_mare_per_tick() -> void:
	var old := _pony(MARE_ID)
	_world.mares = [old]
	_scan_roster(0.0)
	check_size(_mares.all_act_ready(), 1, "the first cycle publishes her row")
	var fresh: Array[FakePony] = []
	for i: int in 6:
		var id := "slice_%d" % i
		_runtime.ladders[id] = {"friendship": {}, "love": {"level": 4}}
		fresh.append(_pony(id))
	_world.mares = fresh
	_mares._physics_process(1.0 / 60.0)
	check_eq(int(_mares.get("_scan_cursor")), 1, "one tick advances the cursor by one mare")
	check_size(_mares.all_act_ready(), 2, "the reached mare's row is published at once")
	var handles: Dictionary = _mares.get("_handles")
	check(handles.has(MARE_ID), "the old body stays in the live map until the wrap")
	check(handles.has("slice_0"), "the first mare joins the live map")
	check(not handles.has("slice_1"), "a mare the scan has not reached is not in the map")
	_scan_roster(0.0)
	check_size(_mares.all_act_ready(), 6, "the completed cycle lists every ready mare")
	check(not (_mares.get("_handles") as Dictionary).has(MARE_ID),
		"a mare the new cycle lost is gone after the wrap")
	check((_mares.get("_handles") as Dictionary).has("slice_5"), "the last mare is in the map")
	for pony: FakePony in fresh:
		pony.free()
	old.free()


## Two live bodies can share a stable id while a body swaps; the scan lists her once. An unbound
## identity accepts the first body it meets; once the identity handle presents one of them, that
## body is the roster's answer even when the other comes first in the game array.
func _check_duplicate_id() -> void:
	var first := _pony(MARE_ID)
	var second := _pony(MARE_ID)
	_world.mares = [first, second]
	_scan_roster()
	check_size(_mares.all_act_ready(), 1, "one stable id is one published row")
	check_same(_mares.all_act_ready()[0].body, first, "the first body answers an unbound identity")
	check_same((_mares.get("_bodies") as Dictionary).get(MARE_ID), first,
		"the live map keeps the first body seen")
	var third := _pony(MARE_ID)
	var fourth := _pony(MARE_ID)
	BODY.for_id(MARE_ID, fourth)
	_world.mares = [third, fourth]
	_scan_roster()
	check_size(_mares.all_act_ready(), 1, "the presented identity still publishes one row")
	check_same((_mares.get("_bodies") as Dictionary).get(MARE_ID), fourth,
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
	var filly := _pony(YOUNG_ID, true)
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


## The roster is the one place that knows both nodes, so it wires the heat schedule to the anatomy
## node: once per pair on every full sync, and again for a rebuilt anatomy node.
func _check_heat_wiring() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var roster := FakeAnatomyRoster.new(null, null)
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster(0.0, roster)
	var heat := pony.get_node_or_null(HEAT.NODE_NAME) as HEAT
	var anatomy := pony.get_node_or_null(ANATOMY.NODE_NAME) as FakeAnatomy
	check_not_null(heat, "an adult mare has a heat node to wire")
	check_not_null(anatomy, "an anatomy target has an anatomy node to wire")
	check_same(anatomy, roster.made[0], "the roster made the anatomy node it wired")
	check(heat.wink_ready.is_connected(anatomy.wink), "a heat wink reaches the anatomy node")
	check(heat.rest_changed.is_connected(anatomy.rest), "a heat rest reaches the anatomy node")
	heat.wink_ready.emit(2)
	check_eq(anatomy.winks, [2], "one wink push arrives once")
	heat.rest_changed.emit(HEAT.REST_OPEN)
	check_eq(anatomy.rests, [HEAT.REST_OPEN], "one rest push arrives once")
	_scan_roster(1.1, roster)
	check_same(pony.get_node_or_null(ANATOMY.NODE_NAME), anatomy, "a repeated cycle reuses the node")
	check_size(heat.wink_ready.get_connections(), 1, "a repeated cycle connects no second wink")
	check_size(heat.rest_changed.get_connections(), 1, "a repeated cycle connects no second rest")
	heat.wink_ready.emit(1)
	check_eq(anatomy.winks, [2, 1], "a push after a repeated cycle still arrives once")
	# A rebuilt anatomy node is a new target, so the next full sync wires the new pair and only that
	# one. A settings edit is the supported way to ask the roster to re-apply its nodes.
	pony.remove_child(anatomy)
	anatomy.free()
	roster.call("_on_config_changed")
	_scan_roster(1.1, roster)
	var fresh := pony.get_node_or_null(ANATOMY.NODE_NAME) as FakeAnatomy
	check_not_null(fresh, "the next full sync builds a new anatomy node")
	check_same(fresh, roster.made[1], "the roster made the rebuilt anatomy node")
	check_size(heat.wink_ready.get_connections(), 1, "the rebuilt node replaces the old connection")
	heat.wink_ready.emit(3)
	check_eq(fresh.winks, [3], "the rebuilt anatomy node receives the wink")
	roster.free()
	pony.free()
	C._set_value("anatomy_mode", saved)


## A body the scan lost before its seat was withdrawn is erased from the live map without a typed
## call on the freed node, and the wrap still publishes.
func _check_freed_body_dropped() -> void:
	var tails := StubTails.new()
	var roster := MARES.new(null, null, tails)
	var pony := _pony(MARE_ID)
	_world.mares = [pony]
	_scan_roster(0.0, roster)
	check(tails.presented.has(pony), "the scan presents a live adult mare's tail")
	_world.mares = []
	pony.free()
	_scan_roster(0.0, roster)
	check_eq(int(roster.get("_scan_cursor")), 0, "the wrap leaves the cursor ready for the next cycle")
	check_empty(roster.get("_bodies") as Dictionary, "the freed body leaves the live map")
	check_empty(roster.get("_rows") as Array, "the freed body leaves the published rows")
	check_empty(tails.withdrawn, "a freed body is not handed to withdraw")
	roster.free()
	tails.free()


## A body swap under one handle rebuilds every per-mare node: the game can copy the old body's
## children onto the replacement, and a node still owned by the old body must not survive.
func _check_body_swap_rebuild() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var tails := StubTails.new()
	var roster := MARES.new(null, null, tails)
	var first := _pony(MARE_ID)
	_world.mares = [first]
	_scan_roster(0.0, roster)
	var heat := first.get_node_or_null(HEAT.NODE_NAME)
	var anatomy := first.get_node_or_null(ANATOMY.NODE_NAME)
	check_not_null(heat, "the first body gets a heat node")
	check_not_null(anatomy, "the first body gets an anatomy node")
	check(tails.presented.has(first), "the first body's tail is presented")
	var swap := _pony(MARE_ID)
	for node: Node in [heat, anatomy]:
		first.remove_child(node)
		swap.add_child(node)
	var handle := BODY.of(first)
	handle.commit_transform(swap, BODY_FORM.default_form(swap))
	_world.mares = [swap]
	_scan_roster(1.1, roster)
	check_ne(swap.get_node_or_null(HEAT.NODE_NAME), heat, "the swapped body gets a fresh heat node")
	check_ne(swap.get_node_or_null(ANATOMY.NODE_NAME), anatomy,
		"the swapped body gets a fresh anatomy node")
	check(heat.is_queued_for_deletion(), "the copied heat node is queued for removal")
	check(tails.withdrawn.has(first), "the old body's tail is withdrawn")
	check(tails.presented.has(swap), "the replacement's tail is presented")
	roster.free()
	tails.free()
	first.free()
	swap.free()
	C._set_value("anatomy_mode", saved)


## A body change replaces the body without moving its nodes across. The nodes the roster built
## stay on the body they were built for, so that body's heat and anatomy must be withdrawn with it,
## and the replacement gets fresh ones.
func _check_body_swap_without_copy() -> void:
	var saved := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var roster := MARES.new(null, null)
	var first := _pony(MARE_ID)
	_world.mares = [first]
	_scan_roster(0.0, roster)
	var heat := first.get_node_or_null(HEAT.NODE_NAME)
	var anatomy := first.get_node_or_null(ANATOMY.NODE_NAME)
	check_not_null(heat, "the replaced body starts with a heat node")
	check_not_null(anatomy, "the replaced body starts with an anatomy node")
	var swap := _pony(MARE_ID)
	var handle := BODY.of(first)
	handle.commit_transform(swap, BODY_FORM.default_form(swap))
	_world.mares = [swap]
	_scan_roster(1.1, roster)
	check(heat.is_queued_for_deletion(), "the replaced body's heat node is withdrawn")
	check(anatomy.is_queued_for_deletion(), "the replaced body's anatomy node is withdrawn")
	check_not_null(swap.get_node_or_null(HEAT.NODE_NAME), "the replacement gets a fresh heat node")
	check_not_null(swap.get_node_or_null(ANATOMY.NODE_NAME),
		"the replacement gets a fresh anatomy node")
	roster.free()
	first.free()
	swap.free()
	C._set_value("anatomy_mode", saved)


## A body-change signal forces the next physics tick to re-run the cycle instead of waiting for the
## cursor to reach her, so the replacement's nodes land inside the Act's resume grace.
func _check_transform_forces_pass() -> void:
	var tails := StubTails.new()
	var roster := MARES.new(null, null, tails)
	var first := _pony(MARE_ID)
	_world.mares = [first]
	_scan_roster(0.0, roster)
	var handle := BODY.of(first)
	var swap := _pony(MARE_ID)
	handle.commit_transform(swap, BODY_FORM.default_form(swap))
	_world.mares = [swap]
	check_eq(int(roster.get("_scan_cursor")), 0, "a body change resets the scan cursor")
	roster._physics_process(1.0 / 60.0)
	check_not_null(swap.get_node_or_null(HEAT.NODE_NAME), "the replacement gets its heat node now")
	check(tails.presented.has(swap), "the replacement's tail is presented now")
	roster.free()
	tails.free()
	first.free()
	swap.free()
