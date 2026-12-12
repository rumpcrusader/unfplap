extends "res://mods/unfplap/shared/service.gd"
## Scope: world
## What a provider observes becomes one Body transition. The service owns the registry and the
## live-change index; the component owns the form and the subscriber events.

const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const BODY_CHANGE_POLICY := preload("res://mods/unfplap/shared/body_change_policy.gd")
const BODY_CHANGE_SOURCE := preload("res://mods/unfplap/body_change/source.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const SHAPE := preload("res://mods/unfplap/body_change/shape.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("body_change/api")
const WORLD := preload("res://mods/unfplap/world/api.gd")

## A provider change that has not reported a new body by this age is given up on; the old body
## stays the presented one and the service tells the Body the change failed.
const BODY_SWAP_WATCHDOG_S := 8.0
## How often the service looks for a replacement the provider did not report.
const BODY_SWAP_POLL_S := 0.1

var _sources: Array[BODY_CHANGE_SOURCE] = []
var _active_by_source: Dictionary = {}
var _active_by_body: Dictionary = {}
## The identity handle a source's live change is running on. Captured before the old body leaves.
var _handles_by_source: Dictionary = {}
## The source whose change already emitted `begin_transform`, so one change announces once.
var _begun_by_source: Dictionary = {}
## The watchdog pass, never the act clock.
var _poll := 0.0


func _ready() -> void:
	setup()
	set_process(true)


func setup() -> void:
	BODY_HANDLE.set_shape_factory(Callable(self, "_make_shape"))
	CHANGE.on_changed(Callable(self, "apply_settings"))


func _exit_tree() -> void:
	CHANGE.off_changed(Callable(self, "apply_settings"))
	BODY_HANDLE.set_shape_factory(Callable())
	set_process(false)


## Every identity handle gets this service's live shape view, so an act never names the service.
func _make_shape(_handle: BODY_HANDLE) -> SHAPE:
	var gateway: SHAPE = SHAPE.new()
	gateway.setup(self)
	return gateway


func _process(delta: float) -> void:
	_poll += delta
	if _poll < BODY_SWAP_POLL_S:
		return
	_poll = 0.0
	_watch_changes()


## A settings edit can change the re-seat toggle or a saved tail: the handling source applies its
## own wrapper once for every live body.
func apply_settings() -> void:
	for pony: Variant in WORLD.mares():
		if is_instance_valid(pony):
			apply_tail_placement(pony)
	var player := WORLD.player_body()
	if is_instance_valid(player):
		apply_tail_placement(player)


## Register one provider. The shared `BodyChange.source` handle is a narrow `Node`; this is the
## boundary that proves a registered provider actually extends the source base.
func register_source(source: Node) -> bool:
	if not is_instance_valid(source) or not source is BODY_CHANGE_SOURCE:
		return false
	var typed: BODY_CHANGE_SOURCE = source
	if _sources.has(typed):
		return true
	_sources.append(typed)
	return true


func unregister_source(source: Node) -> void:
	if not is_instance_valid(source) or not source is BODY_CHANGE_SOURCE:
		return
	var typed: BODY_CHANGE_SOURCE = source
	_end_source(typed)
	_sources.erase(typed)


## Active providers in registration order.
func active_sources() -> Array[BODY_CHANGE_SOURCE]:
	var out: Array[BODY_CHANGE_SOURCE] = []
	for source: BODY_CHANGE_SOURCE in _sources:
		if is_instance_valid(source) and source.is_active():
			out.append(source)
	return out


## True when any registered provider is active, for the debug gates.
func active() -> bool:
	for source: BODY_CHANGE_SOURCE in _sources:
		if is_instance_valid(source) and source.is_active():
			return true
	return false


## A world entered: re-read every provider's own installation state. The providers own their gates.
func on_world(_host: Node) -> void:
	for source: BODY_CHANGE_SOURCE in _sources:
		if is_instance_valid(source):
			source.refresh()


## A world closed: no provider change outlives its body.
func on_world_closed() -> void:
	for source: BODY_CHANGE_SOURCE in _sources:
		if is_instance_valid(source):
			_end_source(source)


## Every installed character id, deduplicated, in registration order.
func installed_character_ids() -> Array[String]:
	var out: Array[String] = []
	for source: BODY_CHANGE_SOURCE in _sources:
		if not is_instance_valid(source) or not source.is_active():
			continue
		for raw: String in source.installed_character_ids():
			var id := raw.strip_edges()
			if not id.is_empty() and not out.has(id):
				out.append(id)
	return out


## True when the body's handling provider owns a tail placement.
func has_tail_placement(body: Node3D) -> bool:
	var source := source_for(body)
	return source != null and source.has_tail_placement(body)


## Re-apply the handling provider's current tail placement.
func apply_tail_placement(body: Node3D) -> void:
	var source := source_for(body)
	if source != null:
		source.apply_tail_placement(body)


## Every active provider's live source-owned tail lines.
func tail_placement_report() -> String:
	var lines := PackedStringArray()
	for source: BODY_CHANGE_SOURCE in _sources:
		if not is_instance_valid(source) or not source.is_active():
			continue
		var text := source.tail_placement_report().strip_edges()
		if not text.is_empty():
			lines.append(text)
	return "\n".join(lines)


## The first active provider that handles the presented body, or null.
func source_for(body: Node3D) -> BODY_CHANGE_SOURCE:
	if not is_instance_valid(body):
		return null
	for source: BODY_CHANGE_SOURCE in _sources:
		if not is_instance_valid(source) or not source.is_active():
			continue
		if source.handles_pony(body):
			return source
	return null


## The handling provider's optional offer/reveal policy, or null.
func policy_for(body: Node3D) -> BODY_CHANGE_POLICY:
	var source := source_for(body)
	if source == null:
		return null
	return source.policy()


## The active change for one presented body, or null. The provider observes its pack and pushes;
## the service is the only reader of the index.
func active_change_for(body: Node3D) -> BODY_CHANGE:
	if not is_instance_valid(body):
		return null
	var stored: Variant = _active_by_body.get(body)
	if stored is BODY_CHANGE and _is_live_change(stored):
		return stored
	for change: BODY_CHANGE in _active_by_source.values():
		if _is_live_change(change) and (change.previous_body == body or change.next_body == body):
			return change
	return null


## Compatibility read for diagnostics and tests; the runtime owns the per-body index.
func active_change() -> BODY_CHANGE:
	for source: BODY_CHANGE_SOURCE in _sources:
		var stored: Variant = _active_by_source.get(source)
		if stored is BODY_CHANGE and _is_live_change(stored):
			return stored
	return null


## The provider reports that its own observed state changed. Only a registered source may move the
## active-change maps; an unknown source cannot inject one. A settled or failed change is cleared.
## The base service never asks a provider for this: each one watches its own pack at whatever
## cadence it chose.
func notify_source_changed(source: Node) -> void:
	if not is_instance_valid(source) or not source is BODY_CHANGE_SOURCE:
		return
	var typed: BODY_CHANGE_SOURCE = source
	if not _sources.has(typed):
		return
	_adopt_change(typed)


## The provider reports a spawned or revised body. The service asks the claiming source for the new
## form, commits the Body transition and indexes the change; a provider that has no form yet leaves
## the presented body alone.
func notify_body_ready(body: Node3D) -> void:
	if not is_instance_valid(body):
		return
	var source := _claiming_source(body)
	if source == null:
		return
	var change := source.active_change()
	if change == null:
		var stored: Variant = _active_by_source.get(source)
		if stored is BODY_CHANGE:
			change = stored
	if change != null and change.source == null:
		change.source = source
	var live := change != null and _is_live_change(change)
	var owns := false
	if live and change.next_body == null and body != change.previous_body:
		owns = true
	elif live and change.next_body == body:
		owns = true
	elif live and change.next_body == null and body == change.previous_body \
			and change.state == BODY_CHANGE.State.ADOPTED:
		owns = true
	elif change != null and change.next_body == body:
		owns = true
	elif change != null and not live:
		change = null
	if change != null and owns and change.state == BODY_CHANGE.State.REQUESTED:
		change.state = BODY_CHANGE.State.PREPARING
	var form := source.prepare_body(body, change)
	if form == null:
		return
	if change != null and owns:
		change.next_body = body
		change.form = form
		if live:
			change.state = BODY_CHANGE.State.ADOPTED
	if live and owns:
		_remember_change(source, change)
	var handle: BODY_HANDLE = null
	if change != null and owns:
		var begun: Variant = _handles_by_source.get(source)
		if begun is BODY_HANDLE and is_instance_valid(begun):
			handle = begun
	if handle != null and handle.transforming():
		handle.commit_transform(body, form)
	else:
		var target := _handle_for_node(body)
		if target == null:
			return
		target.apply_form(form)


## Forward a borrowed/custom form request to the handling provider, then adopt the change it starts.
func request_form(body: Node3D, form_id: String, origin: BODY_CHANGE.Origin) -> bool:
	var source := source_for(body)
	if source == null:
		return false
	var accepted := source.request_form(body, form_id, origin)
	if accepted:
		_adopt_change(source)
	return accepted


## Forward a return-to-own-form request to the handling provider.
func request_own_form(body: Node3D, origin: BODY_CHANGE.Origin) -> bool:
	var source := source_for(body)
	if source == null:
		return false
	var accepted := source.request_own_form(body, origin)
	if accepted:
		_adopt_change(source)
	return accepted


func _claiming_source(body: Node3D) -> BODY_CHANGE_SOURCE:
	for source: BODY_CHANGE_SOURCE in _sources:
		if not is_instance_valid(source) or not source.is_active():
			continue
		if source.claims_body(body):
			return source
	return source_for(body)


func _adopt_change(source: BODY_CHANGE_SOURCE) -> void:
	_track_change(source, source.active_change())


## Store one live change for its provider and index it by both presented bodies. A terminal change
## clears the provider's entry instead; a change that claims another source is refused.
func _track_change(source: BODY_CHANGE_SOURCE, change: BODY_CHANGE) -> void:
	if change == null or not _is_live_change(change):
		_end_source(source)
		return
	if change.source == null:
		change.source = source
	elif change.source != source:
		return
	var already: Variant = _active_by_source.get(source)
	if already is BODY_CHANGE and already == change:
		_index_change(change)
		return
	_end_source(source)
	_remember_change(source, change)


## Store the live change and make sure its identity handle is the one the transition runs on.
## A provider that reports its ready body before its own state change still begins here.
func _remember_change(source: BODY_CHANGE_SOURCE, change: BODY_CHANGE) -> void:
	var existing: Variant = _active_by_source.get(source)
	if existing is BODY_CHANGE and existing != change:
		_drop_body_index(existing)
	_active_by_source[source] = change
	_index_change(change)
	var stored: Variant = _handles_by_source.get(source)
	if stored is BODY_HANDLE and is_instance_valid(stored):
		_begun_by_source[source] = true
		return
	_handles_by_source.erase(source)
	_begun_by_source.erase(source)
	if not is_instance_valid(change.previous_body):
		return
	var handle := _handle_for_node(change.previous_body)
	if handle == null:
		return
	_handles_by_source[source] = handle
	_begun_by_source[source] = true
	handle.begin_transform()
	L.debug("body change begin source=%s target=%s origin=%d body=%s", [
		source.source_id(), change.target_form_id, int(change.origin),
		str(change.previous_body.name)])


func _end_source(source: BODY_CHANGE_SOURCE) -> void:
	var stored: Variant = _active_by_source.get(source)
	if stored is BODY_CHANGE:
		_drop_body_index(stored)
	_active_by_source.erase(source)
	_begun_by_source.erase(source)
	var handle: Variant = _handles_by_source.get(source)
	_handles_by_source.erase(source)
	if handle is BODY_HANDLE and is_instance_valid(handle) and (handle as BODY_HANDLE).transforming():
		(handle as BODY_HANDLE).abort_transform()


func _index_change(change: BODY_CHANGE) -> void:
	# The pack may free the old body before the new body's ready hook runs. `is_instance_valid`
	# must gate the typed call: a freed Node3D argument fails before the callee can test it.
	if is_instance_valid(change.previous_body):
		_index_body(change.previous_body, change)
	if is_instance_valid(change.next_body):
		_index_body(change.next_body, change)


## A body keeps the change it already has while that change is live; a second provider cannot
## overwrite an act's change with an idle one for the same body.
func _index_body(body: Node3D, change: BODY_CHANGE) -> void:
	if not is_instance_valid(body) or not _is_live_change(change):
		return
	var existing: Variant = _active_by_body.get(body)
	if existing is BODY_CHANGE and existing != change and _is_live_change(existing):
		return
	_active_by_body[body] = change


static func _is_live_change(change: BODY_CHANGE) -> bool:
	return change != null and (change.state == BODY_CHANGE.State.REQUESTED
		or change.state == BODY_CHANGE.State.PREPARING
		or change.state == BODY_CHANGE.State.ADOPTED)


func _drop_body_index(change: BODY_CHANGE) -> void:
	for body: Variant in _active_by_body.keys():
		if _active_by_body[body] == change:
			_active_by_body.erase(body)


## The identity handle for a presented node; `Body.of` resolves an existing handle without moving
## it, and a node with no handle gets one bound to it.
func _handle_for_node(body: Node3D) -> BODY_HANDLE:
	if not is_instance_valid(body):
		return null
	return BODY_HANDLE.for_id(PONY_ID.of(body), body)


## A provider that never reports a new body does not leave the old body mid-change forever: the
## service looks for the identity's current body, commits it when it can, and gives up otherwise.
func _watch_changes() -> void:
	for source: Variant in _active_by_source.keys():
		var change: BODY_CHANGE = _active_by_source[source]
		if not is_instance_valid(source) or not source is BODY_CHANGE_SOURCE:
			var dead: Variant = _handles_by_source.get(source)
			_active_by_source.erase(source)
			_begun_by_source.erase(source)
			_handles_by_source.erase(source)
			_drop_body_index(change)
			if dead is BODY_HANDLE and is_instance_valid(dead) \
					and (dead as BODY_HANDLE).transforming():
				(dead as BODY_HANDLE).abort_transform()
			continue
		var typed := source as BODY_CHANGE_SOURCE
		if not _is_live_change(change):
			_end_source(typed)
			continue
		if change.started_s <= 0.0:
			continue
		var age := Time.get_ticks_msec() / 1000.0 - change.started_s
		if age < BODY_SWAP_WATCHDOG_S:
			continue
		_commit_survivor(typed, change)


## The watchdog's one attempt: the old body still standing is a cancelled change; a different
## current body with the same identity is the replacement. No body at all is a failure.
func _commit_survivor(source: BODY_CHANGE_SOURCE, change: BODY_CHANGE) -> void:
	var id: String = PONY_ID.of(change.previous_body) \
		if is_instance_valid(change.previous_body) else ""
	if id.is_empty():
		_end_source(source)
		return
	var survivor := _identity_body(id, change.previous_body)
	if survivor == null:
		if is_instance_valid(change.previous_body):
			var old: Variant = _handles_by_source.get(source)
			if old is BODY_HANDLE and is_instance_valid(old) and (old as BODY_HANDLE).transforming():
				(old as BODY_HANDLE).abort_transform()
		_end_source(source)
		return
	var form := source.prepare_body(survivor, change)
	if form == null:
		form = BODY_FORM.default_form(survivor)
	change.next_body = survivor
	change.form = form
	change.state = BODY_CHANGE.State.ADOPTED
	var handle: Variant = _handles_by_source.get(source)
	if handle is BODY_HANDLE and is_instance_valid(handle) and (handle as BODY_HANDLE).transforming():
		(handle as BODY_HANDLE).commit_transform(survivor, form)
	else:
		var target := _handle_for_node(survivor)
		if target != null:
			target.apply_form(form)
	_end_source(source)


## The identity's current presented body in the world roster, or null.
func _identity_body(id: String, fallback: Node3D) -> Node3D:
	if is_instance_valid(fallback) and PONY_ID.of(fallback) == id:
		return fallback
	for pony: Variant in WORLD.mares():
		if is_instance_valid(pony) and PONY_ID.of(pony as Node) == id:
			return pony as Node3D
	var player := WORLD.player_body()
	if is_instance_valid(player) and PONY_ID.of(player) == id:
		return player
	return null
