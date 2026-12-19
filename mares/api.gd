extends "res://mods/unfplap/shared/service.gd"
## The one roster over live mares: the scan and its published act-ready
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

## One mare's cached gate and applied-node state for the current body and settings epoch.
class _MareState extends RefCounted:
	var token := 0
	var identity := 0
	var player := 0
	var facts := false
	var adult := false
	var acts := false
	var anatomy := false
	var applied := false
	var ready := false
	var relationship_checked := false
	var audio_token := 0


var _rows: Array[Types.ActReady] = []
## Her published row, by stable id; the roster's one published array is this map's values.
var _row_by_id: Dictionary[String, Types.ActReady] = {}
## The live body and its shared identity handle, by stable id.
var _bodies: Dictionary[String, Node3D] = {}
var _handles: Dictionary[String, Body] = {}
## Id -> the presented body the scan last reconciled, as the body handle's opaque token.
var _synced: Dictionary[String, int] = {}
## Id -> her cached gate, applied nodes and readiness.
var _states: Dictionary[String, _MareState] = {}
## Index into the live roster. One mare is walked per physics tick; a wrap starts the next cycle,
## which is also when lost bodies leave.
var _scan_cursor := 0
## Nodes the scan decided to remove. They stay valid until the next cycle, because a still-published
## row may carry one of them until that mare is reached.
var _stale_nodes: Array[Node] = []
## The entry's initiator factory: called with (pony, heat), returns the node.
var _initiator_factory: Callable
## The tail-seat service; null in a bare roster, which simply seats no tails.
var _tails: Tails = null
## The audio service that owns the outside-act pack smack; null until `wire()`.
var _audio: AUDIO = null
## False once the entry shuts the service down: every roster read answers no.
var _live := true
## Shape id -> its population identity, for one world. A null entry is a shape with none.
var _shape_identities: Dictionary[String, Resource] = {}
## Id -> the last love level resolved from the game's bond ladder, used while she is beyond the
## debug roster range. A fresh read always replaces it.
var _love_memo: Dictionary[String, int] = {}


func _init(initiator_factory: Callable, tails: Tails = null) -> void:
	_initiator_factory = initiator_factory
	_tails = tails


## Injects the peer that owns the outside-act pack smack; only the composition root calls this,
## and an unwired roster hands over nothing.
func wire(audio: AUDIO) -> void:
	_audio = audio
	for value: Variant in _states.values():
		var state := value as _MareState
		if state != null:
			state.audio_token = 0
			state.applied = false


func _ready() -> void:
	CHANGE.on_changed(Callable(self, "_on_config_changed"))


func _physics_process(_dt: float) -> void:
	PERF.begin("mares_physics")
	if not WORLD.ready():
		_clear()
	else:
		_scan()
	PERF.end("mares_physics")


## Walk one live mare this tick. The roster is read fresh, so a body another mod adds or removes
## joins or leaves at the next tick; a wrap starts the next cycle and releases the bodies the roster
## lost plus the nodes the cycle removed.
func _scan() -> void:
	var roster := WORLD.mares()
	if roster.is_empty():
		_scan_cursor = 0
		_prune(roster)
		return
	var index := _scan_cursor % roster.size()
	_scan_cursor = (index + 1) % roster.size()
	var pony := roster[index]
	if is_instance_valid(pony):
		_scan_one(pony, PlayerBody.bound().presented_id())
	if _scan_cursor == 0:
		_prune(roster)


## Reconcile one presented mare: her identity gate, relationship row, per-mare nodes, tail and
## audio handoff, then her published row. The same body is visited once per roster cycle.
func _scan_one(pony: Node3D, player_id: int) -> void:
	# A swap can leave a staging body beside the real one for the same id. The identity handle is
	# the authority; skip any body it does not present so a prop cannot replace her row. A handle
	# that lost its body is claimed by the live one; a handle in a change is left alone until the
	# change commits.
	var handle := Body.of(pony)
	var id := handle.id()
	if not id.is_empty() and not handle.live():
		handle = Body.for_id(id, pony)
	var presented := handle.live() and handle.presented_is(pony)
	if not id.is_empty() and presented:
		var token := handle.presented_id()
		var previous_token: Variant = _synced.get(id)
		var previous: Variant = _bodies.get(id)
		var token_changed := previous_token is int and int(previous_token) != token
		# The previous body may already have been freed by the replacing body's change; only a
		# live one can be handed back to the tail seat. Its per-mare nodes leave with it too: a
		# provider can keep that body in the tree but hidden, and a marked anatomy part must not
		# hang where the old body stood.
		if token_changed and is_instance_valid(_tails) and is_instance_valid(previous):
			_tails.withdraw(previous as Node3D)
		if token_changed and is_instance_valid(previous) and previous != pony:
			_withdraw_body_nodes(previous as Node3D)
		_bodies[id] = pony
		_handles[id] = handle
		var identity := handle.identity()
		var identity_id := identity.get_instance_id() if identity != null else 0
		var state := _state(id)
		if not state.facts or state.token != token or state.identity != identity_id \
				or state.player != player_id:
			PERF.begin("mares_profile")
			var profile := _profile(id)
			PERF.end("mares_profile")
			PERF.begin("mares_gate")
			_refresh_facts(state, token, identity, profile, player_id)
			PERF.end("mares_gate")
			state.applied = false
		var ready := false
		if state.acts:
			var near := _in_roster_range(pony)
			PERF.begin("mares_relationship")
			ready = _relationship_ok(pony, id, near or not state.relationship_checked)
			PERF.end("mares_relationship")
			state.relationship_checked = true
		var nodes_work := false
		if not state.applied:
			PERF.begin("mares_nodes")
			_sync_nodes(handle, pony, state.adult, state.anatomy, ready, token_changed)
			PERF.end("mares_nodes")
			if state.adult:
				if is_instance_valid(_tails):
					PERF.begin("mares_tail")
					_tails.present(handle, pony)
					PERF.end("mares_tail")
				if state.audio_token != token and is_instance_valid(_audio):
					PERF.begin("mares_audio")
					_audio.pony_ready(pony)
					PERF.end("mares_audio")
					state.audio_token = token
			elif is_instance_valid(_tails):
				PERF.begin("mares_tail")
				_tails.withdraw(pony)
				PERF.end("mares_tail")
			state.applied = true
			state.ready = ready
			nodes_work = true
		elif state.ready != ready:
			_sync_initiator(handle, pony, ready)
			state.ready = ready
			nodes_work = true
		_synced[id] = token
		PERF.begin("mares_row")
		if ready:
			if nodes_work or not _row_by_id.has(id):
				_row_by_id[id] = _row(handle, pony, id)
				_publish_rows()
		elif _row_by_id.erase(id):
			_publish_rows()
		PERF.end("mares_row")


## Keep the one published array in place; the id map is the authority for its members.
func _publish_rows() -> void:
	_rows.assign(_row_by_id.values())


## Drop the bodies the fresh roster no longer holds. This runs once per cycle, after every index
## was walked, so a body removed mid-cycle leaves on the next wrap.
func _prune(roster: Array[Node3D]) -> void:
	for id: String in _bodies.keys():
		var body: Variant = _bodies[id]
		if is_instance_valid(body) and roster.has(body):
			continue
		_drop(id)
	_free_stale()


## Release one id: her seat, her body-change watch, her maps and her published row.
func _drop(id: String) -> void:
	var body: Variant = _bodies.get(id)
	if is_instance_valid(body) and is_instance_valid(_tails):
		_tails.withdraw(body as Node3D)
	_unwatch(_handle(id))
	_bodies.erase(id)
	_handles.erase(id)
	_synced.erase(id)
	_states.erase(id)
	_love_memo.erase(id)
	if _row_by_id.erase(id):
		_publish_rows()


## A node the scan removed stays pending until the next cycle: a still-published row may carry it
## until the scan reaches that mare.
func _free_stale() -> void:
	for node: Node in _stale_nodes:
		if is_instance_valid(node) and not node.is_queued_for_deletion():
			node.queue_free()
	_stale_nodes.clear()


## A settings or provider edit: start a fresh cycle so every gate and node state is re-read.
func _on_config_changed() -> void:
	_invalidate_states()
	_scan_cursor = 0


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
## the old body; the replaced body's own nodes are withdrawn first.
func _sync_nodes(handle: Body, pony: Node3D, adult: bool, anatomy_ok: bool, ready: bool,
		token_changed := false) -> void:
	var heat := _sync(handle, Heat.NODE_NAME, adult, _make_heat.bind(pony),
		token_changed) as Heat
	var anatomy := _sync(handle, Anatomy.NODE_NAME, anatomy_ok,
		_make_anatomy.bind(pony), token_changed) as Anatomy
	_wire_heat(heat, anatomy)
	_sync(handle, INITIATOR_NAME, ready, _make_initiator.bind(pony, heat), token_changed)
	_watch(handle)


## A body change replaced this body: every node the roster built for it leaves with it. The
## replacement gets fresh nodes, so a heat push or a marked anatomy part cannot outlive the body
## it was built for while a provider keeps that body in the tree but hidden.
func _withdraw_body_nodes(previous: Node3D) -> void:
	for node_name: String in [Anatomy.NODE_NAME, Heat.NODE_NAME, INITIATOR_NAME]:
		var node := previous.get_node_or_null(node_name)
		if is_instance_valid(node) and not _stale_nodes.has(node):
			_stale_nodes.append(node)


## Apply only the initiator when the relationship readiness flips: the Heat/Anatomy nodes and the
## tail belong to the identity and stay as they are.
func _sync_initiator(handle: Body, pony: Node3D, ready: bool) -> void:
	var heat := handle.find_attachment(Heat.NODE_NAME) as Heat
	_sync(handle, INITIATOR_NAME, ready, _make_initiator.bind(pony, heat), false)


func _make_heat(pony: Node3D) -> Node:
	return Heat.new(pony)


func _make_anatomy(pony: Node3D) -> Node:
	return Anatomy.new(pony)


func _make_initiator(pony: Node3D, heat: Heat) -> Node:
	if not _initiator_factory.is_valid():
		return null
	var made: Variant = _initiator_factory.call(pony, heat)
	return made as Node


## Point the heat outputs at the anatomy node now attached. A repeated visit reuses both nodes, so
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
		# The replaced body's own nodes were withdrawn with it. A node still under the new body
		# was copied across by the change, and its owner is the old body, so drop it and build a
		# fresh one.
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


## Wire the body-change signals once per handle: a replacement body or a revised form must restart
## the cycle, so her nodes and tail do not wait for the walk to reach her again.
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


## A body change or a revised form: start a fresh cycle so every gate and node state is re-read.
func _on_body_transition() -> void:
	_invalidate_states()
	_scan_cursor = 0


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
	_row_by_id.clear()
	_bodies.clear()
	_handles.clear()
	_synced.clear()
	_states.clear()
	_shape_identities.clear()
	_love_memo.clear()
	_scan_cursor = 0
	_free_stale()


## Her resolved identity block; an empty id has none.
func _profile(id: String) -> Dictionary:
	if id.is_empty():
		return {}
	return C.char(id).identity


## The cached state for one id; created on first sight.
func _state(id: String) -> _MareState:
	var found: Variant = _states.get(id)
	if found is _MareState:
		return found as _MareState
	var made := _MareState.new()
	_states[id] = made
	return made


## A settings or body change: the next cycle re-reads every gate and re-applies the nodes.
func _invalidate_states() -> void:
	for value: Variant in _states.values():
		var state := value as _MareState
		if state != null:
			state.facts = false
			state.applied = false
			state.relationship_checked = false


## Read the body's identity facts and every capability once for this token, identity and player.
func _refresh_facts(state: _MareState, token: int, identity: Resource,
		profile: Dictionary, player_id: int) -> void:
	state.token = token
	state.identity = identity.get_instance_id() if identity != null else 0
	state.player = player_id
	var has_identity := identity != null
	var is_player := token != 0 and token == player_id
	var filly: bool = identity != null and identity.get("filly") == true
	var stallion: bool = identity != null and identity.get("stallion") == true
	var assertion: Variant = profile.get("eligible", null)
	state.adult = _adult_mare(has_identity, is_player, filly, stallion, assertion)
	state.acts = state.adult and _allows(profile, "acts")
	state.anatomy = state.adult and _allows(profile, "anatomy")
	state.relationship_checked = false
	state.facts = true


## The capability read over a live handle and her resolved block. A body with no stable id is
## never a target, however adult its identity.
func _participates(handle: Body, profile: Dictionary, key: String) -> bool:
	if handle.id().is_empty():
		return false
	var identity := handle.identity()
	var has_identity := identity != null
	var filly: bool = identity != null and identity.get("filly") == true
	var stallion: bool = identity != null and identity.get("stallion") == true
	return _adult_mare(has_identity, _is_player(handle), filly, stallion,
		profile.get("eligible", null)) and _allows(profile, key)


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
## history, cycle, player form and consent are the Act's rows, not readiness's. The eligibility
## pair is cheap; only the love level follows the roster range.
func _relationship_ok(pony: Node3D, id: String, fresh_love: bool = true) -> bool:
	var relations := WORLD.relationship()
	var bonds: Object = relations.bonds_of(pony)
	if bonds == null:
		return false
	if not relations.eligible_for_romance(bonds, id):
		return false
	return _level_ok(str(C.promiscuity), _love_level(id, fresh_love))


## True while the roster should re-resolve her love level: inside the debug roster range of the
## player rig, or with no rig or no configured range to measure against.
func _in_roster_range(pony: Node3D) -> bool:
	var range_m: float = C.roster_range_m
	if range_m <= 0.0:
		return true
	var player := WORLD.player_rig()
	if not is_instance_valid(player):
		return true
	return pony.global_position.distance_squared_to(player.global_position) <= range_m * range_m


## Her love level from the game's bond ladder. Farther than the roster range, the last resolved
## level stands; a fresh read always asks the ladder and replaces it. An absent row answers -1 and
## is remembered too, so a far scan cannot keep rebuilding a ladder that does not exist yet.
func _love_level(id: String, fresh: bool = true) -> int:
	if not fresh and _love_memo.has(id):
		return _love_memo[id]
	var ladder := WORLD.relationship().ladder(id)
	var love := -1
	if ladder.found:
		love = ladder.love_level if ladder.love_found else -1
	_love_memo[id] = love
	return love


## True when the love level meets the selected Promiscuity floor.
func _level_ok(required: String, love_level: int) -> bool:
	var need: int = int(LEVELS.get(required, int(LEVELS["marefriend"])))
	return need < 0 or love_level >= need
