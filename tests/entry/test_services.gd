extends "res://mods/unfplap/tests/support/suite.gd"
## The entry's own surface: the ordered broadcasts around the scene bind, the world group, the two
## factories, the player's two attached nodes and the one release.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/entry/test_services.gd
##
## The broadcast checks replace the service list with stand-ins, so only the entry's loops run; the
## build check boots the real entry, the way the debug suite proves its wiring.

const MAIN := preload("res://mods/unfplap/main.gd")
const SERVICE := preload("res://mods/unfplap/shared/service.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const BODY_CHANGE_RECORD := preload("res://mods/unfplap/shared/body_change.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const PLAYER_INITIATOR := preload("res://mods/unfplap/player_initiator/node.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const IDENTITY := preload("res://mods/unfplap/tests/support/fakes/fake_identity.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")

## The attached services, in `_build` order; the broadcast order is the same list.
const SERVICE_NAMES: Array[String] = [
	"UnfplapHUD", "UnfplapDialogue", "UnfplapAudio", "UnfplapHistory",
	"UnfplapAnatomyCore", "UnfplapMares", "UnfplapBodyChange",
	"UnfplapIntegrations", "UnfplapStool", "UnfplapDebug",
]

## Every hook call, in the order the entry made it: `<id>.<hook>`.
var order: Array = []


## A provider that claims every body and prepares a fit distinct from the body's own default.
class FakeSource extends "res://mods/unfplap/body_change/source.gd":
	func is_active() -> bool:
		return true

	func handles_pony(_pony: Node3D) -> bool:
		return true

	func claims_body(_pony: Node3D) -> bool:
		return true

	func prepare_body(body: Node3D, _change: BODY_CHANGE_RECORD) -> BODY_FORM.BodyForm:
		var form := BODY_FORM.default_form(body)
		form.fit_id = "provider_fit"
		return form


class FakePony extends Node3D:
	var identity: Resource


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := IDENTITY.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	root.add_child(pony)
	return pony


## A base service with all four hooks. It records the hook, and the world root and player the scene
## facade held at that moment, so a broadcast that runs outside the bind or the unbind shows.
class StandIn extends "res://mods/unfplap/shared/service.gd":
	var id: String
	var sink: Array
	var seen_world: Array = []
	var seen_player: Array = []

	func on_world(_host: Node) -> void:
		sink.append("%s.on_world" % id)
		seen_world.append(WORLD.world_root())
		seen_player.append(WORLD.player_rig())

	func on_world_closed() -> void:
		sink.append("%s.on_world_closed" % id)
		seen_world.append(WORLD.world_root())
		seen_player.append(WORLD.player_rig())

	func on_player(_body: Node) -> void:
		sink.append("%s.on_player" % id)
		seen_world.append(WORLD.world_root())
		seen_player.append(WORLD.player_rig())

	func shutdown() -> void:
		sink.append("%s.shutdown" % id)
		seen_world.append(WORLD.world_root())
		seen_player.append(WORLD.player_rig())


func _stand_in(id: String) -> StandIn:
	var service := StandIn.new()
	service.id = id
	service.sink = order
	return service


func run() -> void:
	var entry: Variant = MAIN.new()
	entry.name = "Unfplap"
	# The entry never enters the tree here: `_ready()` would build the real services. The list is
	# the only entry state the broadcasts read, so stand-ins drive it directly.
	var first := _stand_in("first")
	var middle := _stand_in("middle")
	var last := _stand_in("last")
	var services: Array[Node] = [first, middle, last]
	entry.set("_services", services)

	var host := Node.new()
	host.name = "FakeWorld"
	var body := Node3D.new()
	body.name = "FakePlayer"

	_check_world(entry, first, last, host)
	_check_player(entry, first, last, body)
	_check_close(entry, first, last, host)
	_check_exit(entry, first, last)
	_check_attach()
	_check_api_node()
	await _check_player_nodes()
	_check_build()
	_check_build_stamp()
	_check_body_prepare()

	body.free()
	host.free()
	entry.free()
	WORLD.unbind()
	finish()


## `_on_world`: every `on_world` in list order, each one with the scene facade already bound.
func _check_world(entry: Variant, first: StandIn, last: StandIn, host: Node) -> void:
	order.clear()
	entry.call("_on_world", host)
	check(order == ["first.on_world", "middle.on_world", "last.on_world"],
		"the entry broadcasts on_world in list order")
	check(first.seen_world == [host] and last.seen_world == [host],
		"the scene facade is bound before the first service's on_world")
	check(first.seen_player == [null], "the first world enter has no player yet")
	check(bool(entry.get("_in_world")), "a world enter marks the entry in-world only at the end")
	entry.call("_on_world", host)
	check(order.size() == 6, "a second world enter broadcasts again")


## `_on_player`: every `on_player` in list order, each one with the player already bound.
func _check_player(entry: Variant, first: StandIn, last: StandIn, body: Node3D) -> void:
	order.clear()
	entry.call("_on_player", body)
	check(order == ["first.on_player", "middle.on_player", "last.on_player"],
		"the entry broadcasts on_player in list order")
	check(first.seen_player.back() == body and last.seen_player.back() == body,
		"the scene facade holds the player before the first service's on_player")


## `_on_world_closed`: every `on_world_closed` in list order while the facade is still bound, and
## the unbind after the last one.
func _check_close(entry: Variant, first: StandIn, last: StandIn, host: Node) -> void:
	order.clear()
	entry.call("_on_world_closed", host)
	check(order == ["first.on_world_closed", "middle.on_world_closed", "last.on_world_closed"],
		"the entry broadcasts on_world_closed in list order")
	check(first.seen_world.back() == host and last.seen_world.back() == host,
		"the scene facade stays bound until the last service has closed")
	check(WORLD.world_root() == null, "the unbind follows the whole list")
	check(not bool(entry.get("_in_world")), "a world close clears the in-world mark")


## `_exit_tree`: the same release sequence a world close runs, then every `shutdown()` in reverse
## list order. The live act is freed by that one release.
func _check_exit(entry: Variant, first: StandIn, last: StandIn) -> void:
	var host := Node.new()
	WORLD.bind_world(host)
	var live := _stand_in("live")
	entry.set("_live_act", live)
	order.clear()
	var mark: int = first.seen_world.size()
	var last_mark: int = last.seen_world.size()
	entry.call("_exit_tree")
	check(order == [
		"first.on_world_closed", "middle.on_world_closed", "last.on_world_closed",
		"last.shutdown", "middle.shutdown", "first.shutdown",
	], "the process exit runs the world-close sequence, then shutdown in reverse list order")
	check(first.seen_world[mark] != null and last.seen_world[last_mark] != null,
		"the process exit releases the services with the scene facade still bound")
	check(first.seen_world.back() == null, "the process exit unbinds the scene facade")
	check(not is_instance_valid(live), "the one release frees the live act")
	check((entry.get("_services") as Array).is_empty(), "the process exit empties the list")
	host.free()


## `_attach`: a service is named, parented under the entry, joined to the world group and appended
## to the one ordered list in attach order, which is the broadcast order.
func _check_attach() -> void:
	var builder: Variant = MAIN.new()
	var first := StandIn.new()
	first.id = "first"
	builder.call("_attach", first, "UnfplapFake")
	check(first.name == "UnfplapFake", "_attach names the service")
	check(first.get_parent() == builder, "_attach parents the service under the entry")
	check(first.is_in_group("unfplap_world"), "_attach joins the service to the world group")
	var services: Array = builder.get("_services")
	check(services.size() == 1 and services[0] == first,
		"_attach appends the service to the one ordered list")
	var second := StandIn.new()
	second.id = "second"
	builder.call("_attach", second, "UnfplapSecond")
	var ordered: Array = builder.get("_services")
	check(ordered.size() == 2 and ordered[1] == second,
		"_attach appends in attach order, which is the broadcast order")
	builder.free()


## `_add_node`: the API node is named and parented like a service but is not a broadcast member and
## never joins the world group.
func _check_api_node() -> void:
	var builder: Variant = MAIN.new()
	var node := Node.new()
	var returned: Variant = builder.call("_add_node", node, "UnfplapApi")
	check(returned == node, "_add_node returns the node it attached")
	check(node.name == "UnfplapApi" and node.get_parent() == builder,
		"_add_node names and parents the API node")
	check(not node.is_in_group("unfplap_world"), "the API node is not a world service")
	check(not (builder.get("_services") as Array).has(node),
		"the API node is not in the broadcast list")
	builder.free()


## The two nodes the entry puts on the player body, and their removal on the next bind.
func _check_player_nodes() -> void:
	var entry: Variant = MAIN.new()
	var core := ANATOMY_CORE.new()
	var hud := HUD.new()
	var mares := MARES.new(_no_initiator, core)
	entry.add_child(core)
	entry.add_child(hud)
	entry.add_child(mares)
	entry.set("anatomy_core", core)
	entry.set("hud", hud)
	entry.set("mares", mares)
	entry.set("act_lock", ACT_LOCK.new(_no_act))

	var body := Node3D.new()
	body.name = "FakePlayer"
	# Out of the tree, so the attached nodes never run their `_ready` or per-frame work.
	entry.call("_on_player", body)
	check(WORLD.player_rig() == body, "_on_player binds the player rig")
	var anon := body.get_node_or_null(ANON_ANATOMY.NODE_NAME)
	var player := body.get_node_or_null(PLAYER_INITIATOR.NODE_NAME)
	check(anon is ANON_ANATOMY, "the player body carries the anon anatomy node")
	check(player is PLAYER_INITIATOR, "the player body carries the initiator node")
	check(anon != null and anon.get_parent() == body and player != null and player.get_parent() == body,
		"both player nodes are parented under the body")

	entry.call("_on_player", null)
	check(entry.get("_player_body") == null, "a player leave clears the entry's player")
	check(WORLD.player_rig() == null, "a player leave unbinds the rig")
	check(anon.is_queued_for_deletion() and player.is_queued_for_deletion(),
		"a player leave queues both old nodes for deletion")
	await process_frame
	await process_frame
	check(not is_instance_valid(anon) and not is_instance_valid(player),
		"the old player nodes are freed")
	body.free()
	entry.free()


## The real build: the ordered service list, the world group, the API node and both factories.
func _check_build() -> void:
	var entry: Variant = MAIN.new()
	entry.name = "Unfplap"
	root.add_child(entry)
	var services: Array = entry.get("_services")
	var names: Array[String] = []
	for service: Node in services:
		names.append(str(service.name))
		check(service.is_in_group(MAIN.WORLD_GROUP),
			"%s joins the world group" % service.name)
		check(service.get_parent() == entry, "%s is attached to the entry" % service.name)
	check(names == SERVICE_NAMES, "the service list is the entry's broadcast order")
	check(not services.has(entry.act_lock), "the act lock is not a broadcast service")
	check(not (entry.act_lock is Node), "the act lock is a plain object")
	check(entry.act_lock is ACT_LOCK, "the entry owns the act lock")
	var act_factory: Callable = entry.act_lock.get("_act_factory")
	check(act_factory.get_object() == entry and act_factory.get_method() == "_make_act",
		"the lock builds acts through the entry's factory")
	var initiator_factory: Callable = entry.mares.get("_initiator_factory")
	check(initiator_factory.get_object() == entry
		and initiator_factory.get_method() == "_make_initiator",
		"the roster builds initiators through the entry's factory")
	check(entry.mares.get("_audio") == entry.audio,
		"the roster is wired to the audio service that owns the outside-act smack")
	# The body-change chain's stock smack binding is the act and body-swap handoff for the same
	# audio service; without it a bind can only reach the roster's once-a-second scan.
	var smack: Variant = null
	for binding: Variant in entry.body_change.get("_bindings"):
		if binding is Object and binding.has_method("binding_id") \
				and binding.binding_id() == "stock_smack":
			smack = binding
	check(smack != null, "the body-change chain registers the stock smack binding")
	check(smack != null and smack.get("adapter") == entry.audio,
		"the stock smack binding hands bodies to the audio service")
	check(entry.api != null and entry.api.get_parent() == entry, "the entry attaches its API node")
	check(not entry.api.is_in_group(MAIN.WORLD_GROUP), "the API node is not a world service")
	check(not services.has(entry.api), "the API node is not in the broadcast list")
	# The act's successful start is the world integrations' act-start hook (the worn-garment
	# undress rides it), so the entry must forward it on the factory's act.
	var request := Types.ActStartRequest.new()
	request.mare_id = "entry_mare"
	var act: Node = entry.call("_make_act", request)
	check(act.started.is_connected(Callable(entry.get("integrations"), "act_started")),
		"the entry forwards the act's successful start to the integrations service")
	act.free()
	root.remove_child(entry)
	entry.free()


## A provider's form can be stored before the roster gives the body its anatomy node. The entry's
## node hook presents that stored form, so the anatomy never falls back to the body's default fit.
func _check_body_prepare() -> void:
	var entry: Variant = MAIN.new()
	var core := ANATOMY_CORE.new()
	var change := BODY_CHANGE_SERVICE.new()
	var source := FakeSource.new()
	root.add_child(core)
	root.add_child(change)
	entry.set("anatomy_core", core)
	entry.set("body_change", change)
	change.register_source(source)
	var pony := _pony("provider_mare")
	entry.call("_on_pony", pony)
	var prepared: BODY_FORM.BodyForm = change.form_for(pony)
	check(prepared != null and prepared.fit_id == "provider_fit",
		"a spawned body stores its provider form")
	var node := ANATOMY.new(pony, null, core)
	node.name = ANATOMY.NODE_NAME
	pony.add_child(node)
	entry.call("_on_mare_node", node)
	var stored: BODY_FORM.BodyForm = core._parts.form_for(pony)
	check(stored != null and stored.fit_id == "provider_fit",
		"the anatomy node presents the provider form, not the body's default")
	change.unbind_body(pony)
	root.remove_child(node)
	node.free()
	root.remove_child(pony)
	pony.free()
	source.free()
	change.shutdown()
	root.remove_child(change)
	change.free()
	core.shutdown()
	root.remove_child(core)
	core.free()
	entry.free()


## The ready line's source scan: the pure max, the non-negative file scan and a non-empty list.
func _check_build_stamp() -> void:
	check(MAIN.newest([0, 0, 0]) == 0, "an empty build has no stamp")
	check(MAIN.newest([1, 7, 3]) == 7, "the newest mtime wins")
	check(MAIN.newest([9, 9, 9]) == 9, "equal mtimes keep the stamp")
	check(MAIN.newest([]) == 0, "no files means no stamp")
	check(MAIN.source_mtime() >= 0, "the source scan returns a non-negative mtime")
	check(MAIN.PATHS.size() > 0, "the stamp scans at least one source file")


## The bare entry's factories are never called by this suite; they only have to be valid.
func _no_act(_request: Types.ActStartRequest) -> Node:
	return null


func _no_initiator(_pony: Node3D, _mares: MARES, _heat: Node) -> Node:
	return null
