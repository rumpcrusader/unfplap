extends "res://mods/unfplap/shared/service.gd"
## MARES -- world service. The one read view over live mares and how close each is to an act, plus
## the per-mare nodes: MareInitiator where she is act-ready, Heat wherever she is a live adult and
## Anatomy where the anatomy targets her.
##
## Readiness splits in two. The durable half is her identity and the relationship row, safe to ask
## again at any time; the transient half is whether she is awake and unheld this frame, so the row
## array is reused and read-only.
##
## It also owns the permanent identity gate: one cached record per body, the provider's `eligible`
## assertion, the participation veto, a shape's identity for a body with no live node, and the
## witness age. The rules stay private; a caller asks for a capability and reads no age or sex.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const SCENE := preload("res://mods/unfplap/mares/scene.gd")
const POLICY := preload("res://mods/unfplap/mares/policy.gd")
const FACTS := preload("res://mods/unfplap/mares/facts.gd")
const IDENTITY_RECORD := preload("res://mods/unfplap/mares/identity_record.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/mare/node.gd")
const AnatomyCore := preload("res://mods/unfplap/anatomy/core.gd")
const Heat := preload("res://mods/unfplap/heat/node.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const SCAN_SECONDS := 1.0
## Every walked mare counts against this, so a steady pass never lands the whole roster in one
## physics tick.
const SCAN_MARES_PER_TICK := 2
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

## Capability targets: a consumer names its own target and never reads identity.
enum Target { ACT, ANATOMY, CHARACTER }
## Witness age categories.
enum Age { NONE, YOUNG, ADULT }

## Target -> the `profile.participation` veto it respects. An empty key means identity only.
const _TARGET_KEYS := {
	Target.ACT: "acts",
	Target.ANATOMY: "anatomy",
	Target.CHARACTER: "",
}

var _rows: Array[Types.ActReady] = []
var _bodies: Dictionary[String, Node3D] = {}
## The active pass. Its roster snapshot is the index the cursor walks; the rows it builds wait
## here until the whole roster is done, so the published snapshot never turns partial mid-second.
var _scan_ponies: Array[Node3D] = []
var _scan_cursor := 0
var _scan_rows: Array[Types.ActReady] = []
var _scan_seen: Dictionary[String, bool] = {}
var _scanning := false
## Nodes the pass decided to remove. They stay valid until the new snapshot publishes, because a
## still-published row may carry one of them.
var _stale_nodes: Array[Node] = []
## The entry's initiator factory: called with (pony, mares, heat), returns the node.
var _initiator_factory: Callable
var _anatomy_core: AnatomyCore
## The audio service that owns the outside-act pack smack; null until `wire()`.
var _audio: AUDIO = null
var _scan_left := 0.0
## False once the entry shuts the service down: every capability read answers no.
var _live := true
## Pony instance -> its typed identity record. Cleared with the world.
var _identity_records: Dictionary = {}
## The one scene boundary, and the shape identities it caches for this world.
var _scene := SCENE.new()


func _init(initiator_factory: Callable, anatomy_core: AnatomyCore) -> void:
	_initiator_factory = initiator_factory
	_anatomy_core = anatomy_core


## Injects the peer that owns the outside-act pack smack; only the composition root calls this,
## and an unwired roster hands over nothing.
func wire(audio: AUDIO) -> void:
	_audio = audio


func _ready() -> void:
	CHANGE.on_changed(Callable(self, "_on_config_changed"))


func _physics_process(dt: float) -> void:
	PERF.begin("mares_physics")
	if not WORLD.ready():
		_clear()
	elif _scanning:
		_slice()
	else:
		_scan_left -= dt
		if _scan_left <= 0.0:
			_start_pass()
			_slice()
	PERF.end("mares_physics")


## Begin one roster pass: pin the list the cursor walks, not a fresh copy each tick.
func _start_pass() -> void:
	PERF.begin("mares_scan_bodies")
	_scan_ponies = WORLD.mares()
	PERF.end("mares_scan_bodies")
	_scan_cursor = 0
	_scan_rows.clear()
	_scan_seen.clear()
	_scanning = true


## Walk a bounded slice of the roster. Every walked mare counts, so the whole roster never lands
## in one tick. The pass always starts at index zero; reaching it again is the whole roster seen.
func _slice() -> void:
	if _scan_ponies.is_empty():
		_finish_pass()
		return
	var walked := 0
	var complete := false
	while true:
		var pony := _scan_ponies[_scan_cursor]
		_scan_cursor = (_scan_cursor + 1) % _scan_ponies.size()
		walked += 1
		if is_instance_valid(pony):
			var id := PONY_ID.of(pony)
			# A swap can leave a staging body beside the real one for the same id. The identity
			# handle is the authority; skip any body it does not present so a prop cannot replace
			# her row. The presented body is taken when the pass reaches it; if it is absent, the
			# id is dropped for this pass rather than answered with the prop.
			var handle := Body.of(pony)
			var presented := handle == null or not handle.live() or handle.presented_is(pony)
			if not id.is_empty() and presented and not _scan_seen.has(id):
				_scan_seen[id] = true
				_bodies[id] = pony
				PERF.begin("mares_scan_ready")
				var ready := act_ready(id)
				PERF.end("mares_scan_ready")
				PERF.begin("mares_scan_sync")
				_sync_nodes(pony, ready)
				PERF.end("mares_scan_sync")
				if ready:
					_scan_rows.append(_row(pony, id))
		if _scan_cursor == 0:
			complete = true
			break
		if walked == SCAN_MARES_PER_TICK:
			break
	if complete:
		_finish_pass()


## Publish the pass in one go, drop the mares it lost, and only then free the nodes it removed.
func _finish_pass() -> void:
	_rows.assign(_scan_rows)
	_scan_rows.clear()
	for id: String in _bodies.keys():
		if not _scan_seen.has(id):
			_bodies.erase(id)
	_free_stale()
	_scan_left = SCAN_SECONDS
	_scanning = false


## A node the pass removed stays pending until a pass publishes: a still-published row may carry
## it, and a cancelled pass may re-want it.
func _free_stale() -> void:
	for node: Node in _stale_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node.queue_free()
	_stale_nodes.clear()


## Drop an unfinished pass; the published snapshot stays until the next one completes.
func _cancel_pass() -> void:
	_scan_ponies.clear()
	_scan_cursor = 0
	_scan_rows.clear()
	_scan_seen.clear()
	_scanning = false


## A settings or provider edit: the next scan re-asks the gate, so a veto takes effect on the next
## frame instead of the next second.
func _on_config_changed() -> void:
	_cancel_pass()
	_scan_left = 0.0


## A world enter: every capability read answers again and the last world's records are gone.
func on_world(_host: Node) -> void:
	_live = true
	_identity_records.clear()
	_scene.clear()
	_clear()


## The world closed: the records belonged to the bodies that are gone, but the gate still answers.
func on_world_closed() -> void:
	_clear()
	_identity_records.clear()
	_scene.clear()


## The process exit: every capability read answers no.
func shutdown() -> void:
	set_physics_process(false)
	CHANGE.off_changed(Callable(self, "_on_config_changed"))
	_live = false
	_clear()
	_identity_records.clear()
	_scene.clear()


## One capability answer for a consumer, called in per-frame discovery loops.
## Cheap: the cached identity record, provider assertion, stable id and the veto.
func eligible(pony: Node, target: Target) -> bool:
	if not _live or not is_instance_valid(pony):
		return false
	if not _TARGET_KEYS.has(target):
		return false
	var record := _identity_record(pony)
	if record.id.is_empty():
		return false
	return POLICY.participates_identity(record, str(_TARGET_KEYS[target]))


## The character answer for a body that is not live, from a named shape's scene identity.
func eligible_id(id: String) -> bool:
	var mare_id := id.strip_edges()
	if mare_id.is_empty() or not _live:
		return false
	var pony := _scene.live_pony(mare_id)
	if is_instance_valid(pony):
		return eligible(pony, Target.CHARACTER)
	var identity := _scene.shape_identity(mare_id)
	if identity == null:
		return false
	var profile: Dictionary = C.char(mare_id).identity
	var facts := FACTS.empty()
	facts["id"] = mare_id
	facts["has_identity"] = true
	var filly: Variant = identity.get("filly")
	var stallion: Variant = identity.get("stallion")
	facts["is_filly"] = filly is bool and filly
	facts["is_stallion"] = stallion is bool and stallion
	facts["eligible"] = profile.get("eligible", null)
	facts["participation"] = profile.get("participation", {})
	return POLICY.participates(facts, "")


## The witness age category. This is the only place a consumer needs the age instead of a
## capability.
func witness_age(pony: Node) -> Age:
	if not _live or not is_instance_valid(pony):
		return Age.NONE
	var record := _identity_record(pony)
	match FACTS.age_kind(record.has_identity, record.is_player_pony, record.is_filly,
			record.eligible_assertion()):
		FACTS.AgeKind.ADULT:
			return Age.ADULT
		FACTS.AgeKind.YOUNG:
			return Age.YOUNG
		_:
			return Age.NONE


## One pony's cached identity record; a moved era rebuilds it.
func _identity_record(pony: Node) -> IDENTITY_RECORD.IdentityRecord:
	var key := int(pony.get_instance_id())
	var identity: Variant = pony.get("identity")
	var era := _identity_era(pony, identity)
	var cached: Variant = _identity_records.get(key)
	if cached is IDENTITY_RECORD.IdentityRecord:
		var known := cached as IDENTITY_RECORD.IdentityRecord
		if known.era == era:
			return known
	var record := IDENTITY_RECORD.IdentityRecord.new()
	record.era = era
	record.has_identity = identity != null
	record.is_player_pony = _is_player_pony(pony)
	record.is_filly = identity != null and identity.get("filly") == true
	record.is_stallion = identity != null and identity.get("stallion") == true
	record.id = PONY_ID.from(str(pony.get_meta("relationship_id", "")), identity)
	var profile: Dictionary = C.char(record.id).identity
	var assertion: Variant = profile.get("eligible", null)
	record.has_eligible_assertion = assertion is bool
	record.eligible = assertion is bool and bool(assertion)
	var participation: Variant = profile.get("participation", {})
	record.participation = participation if participation is Dictionary else {}
	_identity_records[key] = record
	return record


## The era of one record: four integers mixed without an allocation.
func _identity_era(pony: Node, identity: Variant) -> int:
	var identity_id := 0
	if identity is Object and is_instance_valid(identity):
		identity_id = int((identity as Object).get_instance_id())
	var era := C.generation
	era = era * 31 + C.provider_revision
	era = era * 31 + identity_id
	return era * 31 + hash(str(pony.get_meta("relationship_id", "")))


func _is_player_pony(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	return pony.name == "PlayerPony" or is_instance_valid(pony.get("rig"))


## The durable predicate only: identity through the gate, the relationship row read here.
func act_ready(id: String) -> bool:
	var pony := body(id)
	if not is_instance_valid(pony):
		return false
	if not eligible(pony, Target.ACT):
		return false
	return _relationship_ok(pony, id)


## The handle form, so the Act never unwraps her node; the initiators keep the node form because
## they run outside it.
func available_body(body: Body) -> bool:
	if body == null or not body.live() or body.sleeping():
		return false
	return not body.is_held()


## Every act-ready mare. The same array every call; iterate it, never write it.
func all_act_ready() -> Array[Types.ActReady]:
	return _rows


## The live body for an id, or null.
func body(id: String) -> Node3D:
	var value: Variant = _bodies.get(id)
	if not is_instance_valid(value) or not value is Node3D:
		return null
	return value as Node3D


## Reconcile the per-mare nodes: Heat for every adult mare, Anatomy for an anatomy target, the
## initiator for an act-ready mare. A node that should not exist is collected for the publish.
func _sync_nodes(pony: Node3D, ready: bool) -> void:
	var adult := eligible(pony, Target.CHARACTER)
	var anatomy_ok := eligible(pony, Target.ANATOMY)
	var heat := _sync(pony, Heat.NODE_NAME, adult, _make_heat.bind(pony)) as Heat
	_sync(pony, Anatomy.NODE_NAME, anatomy_ok, _make_anatomy.bind(pony, heat))
	_sync(pony, INITIATOR_NAME, ready, _make_initiator.bind(pony, heat))
	# The outside-act pack smack is an adult-mare layer; `pony_ready()` is idempotent, so the
	# scan repeats it safely and a mare who arrives after the layer enabled still joins.
	if adult and is_instance_valid(_audio):
		_audio.pony_ready(pony)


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
		if existing != null and not _stale_nodes.has(existing):
			_stale_nodes.append(existing)
		return null
	if existing != null:
		_stale_nodes.erase(existing)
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
	_cancel_pass()
	_free_stale()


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
