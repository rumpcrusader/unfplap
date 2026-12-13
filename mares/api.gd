extends "res://mods/unfplap/shared/service.gd"
## MARES -- world service. The one roster over live mares: the scan and its published act-ready
## rows, the durable readiness predicate, the per-mare nodes MareInitiator, Heat and Anatomy, the
## identity gate they share, and the heat-to-anatomy wiring that keeps those two unaware of each
## other.
##
## Readiness splits in two. The durable half is her identity and the relationship row, safe to ask
## again at any time; the transient half is whether she is awake and unheld, which the body handle
## answers. The gate reads the body's identity facts at use and the provider overlay from config.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PARTICIPATION := preload("res://mods/unfplap/shared/participation.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/mare/node.gd")
const Heat := preload("res://mods/unfplap/heat/node.gd")
const Tails := preload("res://mods/unfplap/tails/api.gd")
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
## The live body and its shared identity handle, by stable id.
var _bodies: Dictionary[String, Node3D] = {}
var _handles: Dictionary[String, Body] = {}
## Id -> the presented body the pass last reconciled, as the body handle's opaque token.
var _synced: Dictionary[String, int] = {}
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
## The entry's initiator factory: called with (pony, heat), returns the node.
var _initiator_factory: Callable
## The tail-seat service; null in a bare roster, which simply seats no tails.
var _tails: Tails = null
## The audio service that owns the outside-act pack smack; null until `wire()`.
var _audio: AUDIO = null
var _scan_left := 0.0
## False once the entry shuts the service down: every roster read answers no.
var _live := true
## Shape id -> its population identity, for one world. A null entry is a shape with none.
var _shape_identities: Dictionary[String, Resource] = {}


func _init(initiator_factory: Callable, tails: Tails = null) -> void:
	_initiator_factory = initiator_factory
	_tails = tails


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
	_scan_ponies = WORLD.mares()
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
			# A swap can leave a staging body beside the real one for the same id. The identity
			# handle is the authority; skip any body it does not present so a prop cannot replace
			# her row. A handle that lost its body is claimed by the live one; a handle in a
			# change is left alone until the change commits.
			var handle := Body.of(pony)
			var id := handle.id()
			if not id.is_empty() and not handle.live():
				handle = Body.for_id(id, pony)
			var presented := handle.live() and handle.presented_is(pony)
			if not id.is_empty() and presented and not _scan_seen.has(id):
				_scan_seen[id] = true
				var token := handle.presented_id()
				var previous_token: Variant = _synced.get(id)
				var previous: Variant = _bodies.get(id)
				var token_changed := previous_token is int and int(previous_token) != token
				# The previous body may already have been freed by the replacing body's change;
				# only a live one can be handed back to the tail seat.
				if token_changed and is_instance_valid(_tails) and is_instance_valid(previous):
					_tails.withdraw(previous as Node3D)
				_bodies[id] = pony
				_handles[id] = handle
				var profile := _profile(id)
				var ready := _participates(handle, profile, "acts") \
						and _relationship_ok(pony, id)
				_watch(handle)
				_sync_nodes(handle, pony, profile, ready, token_changed)
				_synced[id] = token
				if ready:
					_scan_rows.append(_row(handle, pony, id))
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
		if _scan_seen.has(id):
			continue
		var body: Variant = _bodies[id]
		if is_instance_valid(body) and is_instance_valid(_tails):
			_tails.withdraw(body as Node3D)
		_unwatch(_handle(id))
		_bodies.erase(id)
		_handles.erase(id)
		_synced.erase(id)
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


## A world enter: every roster read answers again and the last world's bodies are gone.
func on_world(_host: Node) -> void:
	_live = true
	_clear()


## The world closed: the bodies belonged to it, so the roster is empty.
func on_world_closed() -> void:
	_clear()


## The process exit: every roster read answers no.
func shutdown() -> void:
	set_physics_process(false)
	CHANGE.off_changed(Callable(self, "_on_config_changed"))
	_live = false
	_clear()


## One capability answer for a consumer, called in per-frame discovery loops.
func eligible(pony: Node, target: Target) -> bool:
	if not _live or not is_instance_valid(pony):
		return false
	if not _TARGET_KEYS.has(target):
		return false
	var handle := Body.of(pony)
	return _participates(handle, _profile(handle.id()), str(_TARGET_KEYS[target]))


## The character answer for a body that is not live, from a named shape's scene identity.
func eligible_id(id: String) -> bool:
	var mare_id := id.strip_edges()
	if mare_id.is_empty() or not _live:
		return false
	var identity := _shape_identity(mare_id)
	if identity == null:
		return false
	var profile := _profile(mare_id)
	var filly: Variant = identity.get("filly")
	var stallion: Variant = identity.get("stallion")
	return _adult_mare(true, false, filly is bool and filly, stallion is bool and stallion,
		profile.get("eligible", null))


## A witness needs the category rather than a capability, so this is the one age-shaped read.
func witness_age(pony: Node) -> Age:
	if not _live or not is_instance_valid(pony):
		return Age.NONE
	var handle := Body.of(pony)
	var profile := _profile(handle.id())
	return _age_kind(handle.has_identity(), _is_player(handle), handle.is_filly(),
		profile.get("eligible", null))


## The durable predicate only: identity through the gate, the relationship row read here.
func act_ready(id: String) -> bool:
	if not _live:
		return false
	var pony := _body(id)
	var handle := _handle(id)
	if handle == null or not is_instance_valid(pony):
		return false
	return _participates(handle, _profile(id), "acts") and _relationship_ok(pony, id)


## True when the roster has reconciled the body this handle presents, or when it knows no body for
## her id. The Act waits on this after a body change instead of resolving her node.
func reconciled(handle: Body) -> bool:
	if handle == null or not _live:
		return true
	var id := handle.id()
	if id.is_empty() or not _synced.has(id):
		return true
	var token: Variant = _synced.get(id)
	return token is int and int(token) == handle.presented_id()


## Every act-ready mare. The same array every call; iterate it, never write it.
func all_act_ready() -> Array[Types.ActReady]:
	return _rows


func _body(id: String) -> Node3D:
	var value: Variant = _bodies.get(id)
	if value is Node3D and is_instance_valid(value):
		return value as Node3D
	return null


func _handle(id: String) -> Body:
	var value: Variant = _handles.get(id)
	if value is Body and is_instance_valid(value):
		return value as Body
	return null


## Reconcile the per-mare nodes: Heat for every adult mare, Anatomy for an anatomy target, the
## initiator for an act-ready mare. A node that should not exist is collected for the publish. The
## heat outputs are wired to the anatomy node here because this is the one place that knows both.
## `token_changed` rebuilds every node under the replacement body, since a copied one still owns
## the old body.
func _sync_nodes(handle: Body, pony: Node3D, profile: Dictionary, ready: bool,
		token_changed := false) -> void:
	var adult := _participates(handle, profile, "")
	var anatomy_ok := _participates(handle, profile, "anatomy")
	var heat := _sync(handle, Heat.NODE_NAME, adult, _make_heat.bind(pony),
		token_changed) as Heat
	var anatomy := _sync(handle, Anatomy.NODE_NAME, anatomy_ok,
		_make_anatomy.bind(pony), token_changed) as Anatomy
	_wire_heat(heat, anatomy)
	_sync(handle, INITIATOR_NAME, ready, _make_initiator.bind(pony, heat), token_changed)
	# The tail seat follows adulthood alone, so it stays independent of the anatomy node. Repeating
	# it every pass is what keeps a revised form's fit current; a withdrawn adult gives the game's
	# tail and dock back.
	if adult:
		if is_instance_valid(_tails):
			_tails.present(handle, pony)
	elif is_instance_valid(_tails):
		_tails.withdraw(pony)
	# The outside-act pack smack is an adult-mare layer; `pony_ready()` is idempotent, so the
	# scan repeats it safely and a mare who arrives after the layer enabled still joins.
	if adult and is_instance_valid(_audio):
		_audio.pony_ready(pony)


func _make_heat(pony: Node3D) -> Node:
	return Heat.new(pony)


func _make_anatomy(pony: Node3D) -> Node:
	return Anatomy.new(pony)


func _make_initiator(pony: Node3D, heat: Heat) -> Node:
	if not _initiator_factory.is_valid():
		return null
	var made: Variant = _initiator_factory.call(pony, heat)
	return made as Node


## Point the heat outputs at the anatomy node now attached. A repeated pass reuses both nodes, so
## neither connection is made twice; a rebuilt anatomy node is a new target and gets the new pair.
func _wire_heat(heat: Heat, anatomy: Anatomy) -> void:
	if not is_instance_valid(heat) or not is_instance_valid(anatomy):
		return
	if not heat.wink_ready.is_connected(anatomy.wink):
		heat.wink_ready.connect(anatomy.wink)
	if not heat.rest_changed.is_connected(anatomy.rest):
		heat.rest_changed.connect(anatomy.rest)


func _sync(handle: Body, node_name: String, wanted: bool, maker: Callable,
		token_changed := false) -> Node:
	var existing: Node = null
	if token_changed:
		# The old body took its own nodes. A node still under the new body was copied across by
		# the change, and its owner is the old body, so drop it and build a fresh one.
		var copied := handle.find_attachment(node_name)
		if is_instance_valid(copied):
			_stale_nodes.erase(copied)
			var parent := copied.get_parent()
			if is_instance_valid(parent):
				parent.remove_child(copied)
			copied.queue_free()
	else:
		existing = handle.find_attachment(node_name)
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
	if not handle.attach_node(node, node_name):
		node.free()
		return null
	return node


## Wire the body-change signals once per handle: a replacement body or a revised form must run the
## next pass at once, not wait out the scan interval while her nodes and tail are still missing.
func _watch(handle: Body) -> void:
	if not is_instance_valid(handle):
		return
	if not handle.transformed.is_connected(_on_body_transition):
		handle.transformed.connect(_on_body_transition)
	if not handle.form_revised.is_connected(_on_body_transition):
		handle.form_revised.connect(_on_body_transition)


## Drop this service's body-change watch from one handle, guarding the connection so a repeated
## clear never asks for a disconnect Godot has already made.
func _unwatch(handle: Body) -> void:
	if not is_instance_valid(handle):
		return
	if handle.transformed.is_connected(_on_body_transition):
		handle.transformed.disconnect(_on_body_transition)
	if handle.form_revised.is_connected(_on_body_transition):
		handle.form_revised.disconnect(_on_body_transition)


## A body change or a revised form: cancel the unfinished pass and make the next physics tick start
## a fresh one, because the replacement's nodes and tail cannot wait for the scan interval.
func _on_body_transition() -> void:
	_cancel_pass()
	_scan_left = 0.0


func _row(handle: Body, pony: Node3D, id: String) -> Types.ActReady:
	var row := Types.ActReady.new()
	row.id = id
	row.body = pony
	row.initiator = handle.find_attachment(INITIATOR_NAME)
	row.anatomy = handle.find_attachment(Anatomy.NODE_NAME)
	row.heat = handle.find_attachment(Heat.NODE_NAME)
	return row


func _clear() -> void:
	if is_instance_valid(_tails):
		for value: Variant in _bodies.values():
			var pony := value as Node3D
			if is_instance_valid(pony):
				_tails.withdraw(pony)
	for value: Variant in _handles.values():
		_unwatch(value as Body)
	_rows.clear()
	_bodies.clear()
	_handles.clear()
	_synced.clear()
	_shape_identities.clear()
	_cancel_pass()
	_free_stale()


## Her resolved identity block; an empty id has none.
func _profile(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	return C.char(id).identity


## The capability read over a live handle and her resolved block. A body with no stable id is
## never a target, however adult its identity.
func _participates(handle: Body, profile: Dictionary, key: String) -> bool:
	if handle.id().is_empty():
		return false
	return _adult_mare(handle.has_identity(), _is_player(handle), handle.is_filly(),
		handle.is_stallion(), profile.get("eligible", null)) and _allows(profile, key)


func _allows(profile: Dictionary, key: String) -> bool:
	if key.is_empty():
		return true
	var block: Variant = profile.get("participation", {})
	if not block is Dictionary:
		return true
	return PARTICIPATION.allows(block, key)


## The player's own body is never a target, whatever identity her form carries. The two handles
## compare opaque presented tokens, so neither side needs the node.
func _is_player(handle: Body) -> bool:
	return PlayerBody.is_presented(handle.presented_id())


## An adult: an identified body that is no filly or colt, and not the player's own. A provider's
## assertion overrides the age flag; stallions still count as adults.
func _adult_pony(has_identity: bool, is_player: bool, is_filly: bool,
		assertion: Variant) -> bool:
	if not has_identity or is_player:
		return false
	if assertion is bool:
		return bool(assertion)
	return not is_filly


## An adult mare is an adult pony that is not a stallion. The `eligible` override changes age,
## not sex.
func _adult_mare(has_identity: bool, is_player: bool, is_filly: bool, is_stallion: bool,
		assertion: Variant) -> bool:
	return _adult_pony(has_identity, is_player, is_filly, assertion) and not is_stallion


## None when she is neither a witness adult nor a young one. A stallion is an adult for this
## answer alone: he may witness, while every capability target asks for a mare.
func _age_kind(has_identity: bool, is_player: bool, is_filly: bool, assertion: Variant) -> Age:
	if not has_identity or is_player:
		return Age.NONE
	if assertion is bool and bool(assertion):
		return Age.ADULT
	if is_filly:
		return Age.YOUNG
	if assertion is bool:
		return Age.NONE
	return Age.ADULT


## The population scene's identity resource, cached for one world because the character form asks
## for the same ids many times.
func _shape_identity(id: String) -> Resource:
	if _shape_identities.has(id):
		return _shape_identities[id] as Resource
	var identity: Resource = null
	var scene := WORLD.shape_scene(id)
	if scene != null:
		var state := scene.get_state()
		if state.get_node_count() > 0:
			for index: int in state.get_node_property_count(0):
				if state.get_node_property_name(0, index) == &"identity":
					identity = state.get_node_property_value(0, index) as Resource
					break
	_shape_identities[id] = identity
	return identity


## The live relationship runtime, romance eligibility and the Promiscuity floor. Willingness,
## history, cycle, player form and consent are the Act's rows, not readiness's.
func _relationship_ok(pony: Node3D, id: String) -> bool:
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
