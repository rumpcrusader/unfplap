extends "res://mods/unfplap/shared/service.gd"
## MARES -- world service. The one read view over live mares and how close each is to an act, plus
## the per-mare nodes: MareInitiator where she is act-ready, Heat wherever she is a live adult and
## Anatomy where the anatomy targets her.
##
## Readiness splits in two. The durable half is her identity and the relationship row, safe to ask
## again at any time; the transient half is whether she is awake and unheld this frame, so the row
## array is reused and read-only.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const ELIGIBILITY := preload("res://mods/unfplap/eligibility/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/mare/node.gd")
const AnatomyCore := preload("res://mods/unfplap/anatomy/core.gd")
const Heat := preload("res://mods/unfplap/heat/node.gd")

const SCAN_SECONDS := 1.0
## The act-ready mare's initiator node, created through the entry's factory.
const INITIATOR_NAME := "UnfplapMareInitiator"
## The Promiscuity setting, pickiest first. `any` skips the love-level check entirely.
const LEVELS := {
	"soulmates": 4,
	"head_over_hooves": 3,
	"marefriend": 2,
	"new_couple": 1,
	"crush": 0,
	"any": -1,
}

static var C := preload("res://mods/unfplap/config/api.gd").CFG

var _rows: Array[Types.ActReady] = []
var _bodies: Dictionary[String, Node3D] = {}
## The entry's initiator factory: called with (pony, mares, heat), returns the node.
var _initiator_factory: Callable
## The eligibility service the entry wires; identity is its answer.
var _eligibility: ELIGIBILITY
var _anatomy_core: AnatomyCore
var _scan_left := 0.0


func _init(initiator_factory: Callable, eligibility: ELIGIBILITY,
		anatomy_core: AnatomyCore) -> void:
	_initiator_factory = initiator_factory
	_eligibility = eligibility
	_anatomy_core = anatomy_core


func _physics_process(dt: float) -> void:
	if not WORLD.ready():
		_clear()
		return
	_scan_left -= dt
	if _scan_left > 0.0:
		return
	_scan_left = SCAN_SECONDS
	_clear()
	for pony: Node3D in WORLD.mares():
		if not is_instance_valid(pony):
			continue
		var id := PONY_ID.of(pony)
		if id.is_empty():
			continue
		_bodies[id] = pony
	for id: String in _bodies:
		var pony: Node3D = _bodies[id]
		var ready := act_ready(id)
		_sync_nodes(pony, ready)
		if ready:
			_rows.append(_row(pony, id))


func on_world_closed() -> void:
	_clear()


func shutdown() -> void:
	set_physics_process(false)
	_clear()


## The durable predicate only: identity through eligibility, the relationship row read here.
func act_ready(id: String) -> bool:
	var pony := body(id)
	if not is_instance_valid(pony) or not is_instance_valid(_eligibility):
		return false
	if not _eligibility.eligible(pony, ELIGIBILITY.Target.ACT):
		return false
	return _relationship_ok(pony, id)


## The transient half: awake and not held. The world gate is world's; "an act is live" is
## act_lock's.
func available(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	if bool(pony.get("sleeping")):
		return false
	return not WORLD.pony(pony).is_held()


## Every act-ready mare. The same array every call; iterate it, never write it.
func all_act_ready() -> Array[Types.ActReady]:
	return _rows


## The live body for an id, or null.
func body(id: String) -> Node3D:
	var value: Variant = _bodies.get(id)
	if not value is Node3D or not is_instance_valid(value):
		return null
	return value as Node3D


## Reconcile the per-mare nodes: Heat for every adult mare, Anatomy for an anatomy target, the
## initiator for an act-ready mare. A node that should not exist is queued for freeing.
func _sync_nodes(pony: Node3D, ready: bool) -> void:
	var adult := _eligible(pony, ELIGIBILITY.Target.CHARACTER)
	var anatomy_ok := _eligible(pony, ELIGIBILITY.Target.ANATOMY)
	var heat := _sync(pony, Heat.NODE_NAME, adult, _make_heat.bind(pony)) as Heat
	_sync(pony, Anatomy.NODE_NAME, anatomy_ok, _make_anatomy.bind(pony, heat))
	_sync(pony, INITIATOR_NAME, ready, _make_initiator.bind(pony, heat))


func _make_heat(pony: Node3D) -> Node:
	return Heat.new(pony)


func _make_anatomy(pony: Node3D, heat: Heat) -> Node:
	return Anatomy.new(pony, heat, _anatomy_core)


func _make_initiator(pony: Node3D, heat: Heat) -> Node:
	if not _initiator_factory.is_valid():
		return null
	var made: Variant = _initiator_factory.call(pony, self, heat)
	return made as Node


func _sync(pony: Node3D, node_name: String, wanted: bool, maker: Callable) -> Node:
	var existing := pony.get_node_or_null(node_name)
	if not wanted:
		if existing != null:
			existing.queue_free()
		return null
	if existing != null:
		return existing
	var made: Variant = maker.call()
	if not made is Node:
		return null
	var node := made as Node
	node.name = node_name
	pony.add_child(node)
	return node


func _row(pony: Node3D, id: String) -> Types.ActReady:
	var row := Types.ActReady.new()
	row.id = id
	row.body = pony
	row.initiator = pony.get_node_or_null(INITIATOR_NAME)
	row.anatomy = pony.get_node_or_null(Anatomy.NODE_NAME)
	row.heat = pony.get_node_or_null(Heat.NODE_NAME)
	return row


func _clear() -> void:
	_rows.clear()
	_bodies.clear()


## One eligibility answer, false without the wired service.
func _eligible(pony: Node, target: int) -> bool:
	if not is_instance_valid(_eligibility):
		return false
	return _eligibility.eligible(pony, target)


## The live relationship runtime, romance eligibility and the Promiscuity floor. Willingness,
## history, cycle, player form and consent are the Act's rows, not readiness's.
func _relationship_ok(pony: Node3D, id: String) -> bool:
	if not pony.has_meta("relationship_runtime"):
		return false
	var runtime: Variant = pony.get_meta("relationship_runtime")
	if not runtime is Node or not is_instance_valid(runtime):
		return false
	var relations := WORLD.relationship()
	var bonds: Object = relations.bonds_of(pony)
	if bonds == null:
		return false
	if not relations.eligible_for_romance(bonds, id):
		return false
	return _level_ok(str(C.promiscuity), _love_level(id))


## Her love level from the level cache the game keeps current, then the ladder.
func _love_level(id: String) -> int:
	var cached := WORLD.bond_level(id)
	if cached.found:
		return cached.love
	var ladder := WORLD.relationship().ladder(id)
	return ladder.love_level if ladder.love_found else -1


## True when the love level meets the selected Promiscuity floor.
func _level_ok(required: String, love_level: int) -> bool:
	var need: int = int(LEVELS.get(required, int(LEVELS["marefriend"])))
	return need < 0 or love_level >= need
