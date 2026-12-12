extends "res://mods/unfplap/tests/support/suite.gd"
## The identity gate: the pure adult and age predicates, the target vetoes, the provider
## assertion, the live body and the named-shape reads, and the body facts it reads through the
## handles. No roster pass is built.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/mares/test_identity.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const PARTICIPATION := preload("res://mods/unfplap/shared/participation.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")


class FakeIdentity extends Resource:
	var id := "rarity"
	var display_name := "Rarity"
	var filly := false
	var stallion := false


class FakePony extends Node3D:
	var identity: Variant


class FakePopulation extends Node:
	var available: Dictionary = {}


class FakeGame extends Node:
	var population: Node


func run() -> void:
	_check_predicates()
	_check_body_facts()
	_check_targets()
	_check_facade()
	if failures == 0:
		print("MARES_IDENTITY_PASS")
	finish()


## The pure predicates: adults, the mare target and the witness age categories.
func _check_predicates() -> void:
	var core := CORE.new()
	var service := MARES.new(Callable(), core)
	service.on_world(null)
	check(service._adult_pony(true, false, false, null), "an identified adult pony")
	check(service._adult_mare(true, false, false, false, null), "an adult mare")
	check(not service._adult_mare(true, false, false, true, null), "a stallion is not a mare")
	check(not service._adult_pony(true, false, true, null), "a filly is not adult")
	check(not service._adult_pony(true, true, false, null), "the player pony is not a target")
	check(not service._adult_pony(false, false, false, null), "an identity-less body is not adult")
	check(service._adult_pony(true, false, true, true),
		"a provider assertion makes a filly an adult")
	check(not service._adult_pony(true, false, false, false), "a provider veto closes the identity")
	check(service._age_kind(true, false, false, null) == MARES.Age.ADULT,
		"an adult mare witnesses as an adult")
	check(service._age_kind(true, false, true, null) == MARES.Age.YOUNG,
		"a filly witnesses as young")
	check(service._age_kind(true, false, true, true) == MARES.Age.ADULT,
		"a provider's assertion makes a filly an adult witness")
	check(service._age_kind(true, false, false, false) == MARES.Age.NONE,
		"a vetoed adult is neither an adult nor a young witness")
	check(service._age_kind(true, true, false, null) == MARES.Age.NONE,
		"the player pony is not a witness")
	service.shutdown()
	service.free()
	core.free()


## The body handle answers the identity facts the gate reads, and the player handle owns the
## player-body compare.
func _check_body_facts() -> void:
	var pony := FakePony.new()
	pony.identity = FakeIdentity.new()
	root.add_child(pony)
	var handle := BODY.of(pony)
	check(handle.has_identity(), "a body with an identity resource answers it")
	check(not handle.is_filly(), "an adult identity is no filly")
	check(not handle.is_stallion(), "an adult identity is no stallion")
	var filly_identity := FakeIdentity.new()
	filly_identity.filly = true
	pony.identity = filly_identity
	check(handle.is_filly(), "a filly identity answers through the handle")
	pony.identity = null
	check(not handle.has_identity(), "a body with no identity answers none")
	check(not handle.is_filly(), "a body with no identity is no filly")
	pony.free()

	var player := FakePony.new()
	player.identity = FakeIdentity.new()
	player.set_meta("relationship_id", "anon")
	root.add_child(player)
	WORLD.bind_player(player)
	check(PLAYER_BODY.is_presented(BODY.of(player).presented_id()),
		"the player handle recognizes its own presented token")
	check(not PLAYER_BODY.is_presented(0), "an unbound token is never the player")
	WORLD.unbind()
	player.free()


## The capability targets: an adult mare plus the named participation veto, with the character
## target taking none.
func _check_targets() -> void:
	var core := CORE.new()
	var service := MARES.new(Callable(), core)
	service.on_world(null)
	for target: Variant in MARES._TARGET_KEYS:
		var key := str(MARES._TARGET_KEYS[target])
		check(key.is_empty() or key in PARTICIPATION.all_keys(),
			"every target veto is a participation key: %s" % key)
		check(key != "tail", "the deprecated tail key gates no capability")
	service.shutdown()
	service.free()
	core.free()


## The facade answers a live body, a named shape, the witness age, the provider assertion and the
## participation veto; its shape cache clears with the world and its reads stop at shutdown.
func _check_facade() -> void:
	var game := FakeGame.new()
	game.name = "FakeGame"
	WORLD.bind_world(game)
	game.population = FakePopulation.new()
	game.population.available = {
		"rarity": "res://world/characters/mane6/rarity.tscn",
		"scootaloo": "res://world/characters/background/scootaloo.tscn",
	}
	var player := FakePony.new()
	player.identity = FakeIdentity.new()
	player.identity.id = "anon"
	player.set_meta("relationship_id", "anon")
	WORLD.bind_player(player)
	var owner := Node.new()
	owner.name = "IdentityOwner"
	root.add_child(game)
	root.add_child(game.population)
	root.add_child(player)
	root.add_child(owner)

	var core := CORE.new()
	var service := MARES.new(Callable(), core)
	service.on_world(null)

	var pony := FakePony.new()
	pony.name = "Rarity"
	pony.identity = FakeIdentity.new()
	pony.set_meta("relationship_id", "rarity")
	root.add_child(pony)

	check(service.eligible(pony, MARES.Target.ACT), "an adult mare is an act target")
	check(service.eligible(pony, MARES.Target.ANATOMY), "an adult mare is an anatomy target")
	check(service.eligible(pony, MARES.Target.CHARACTER), "an adult mare is a character target")
	check(service.witness_age(pony) == MARES.Age.ADULT, "an adult mare witnesses as an adult")

	# The gate is read at use: a new identity resource is seen by the next read.
	var filly_identity := FakeIdentity.new()
	filly_identity.filly = true
	pony.identity = filly_identity
	check(not service.eligible(pony, MARES.Target.ACT), "a new filly identity closes the target")
	check(service.witness_age(pony) == MARES.Age.YOUNG, "the new filly identity is young")
	pony.identity = FakeIdentity.new()
	check(service.eligible(pony, MARES.Target.ACT), "the rebuilt identity follows the new resource")

	var stallion := FakePony.new()
	var stallion_identity := FakeIdentity.new()
	stallion_identity.stallion = true
	stallion.identity = stallion_identity
	root.add_child(stallion)
	check(not service.eligible(stallion, MARES.Target.ACT), "a stallion is not an act target")
	check(service.witness_age(stallion) == MARES.Age.ADULT, "a stallion is an adult witness")

	# The identity predicate needs a stable id.
	var nameless := FakePony.new()
	var nameless_identity := FakeIdentity.new()
	nameless_identity.id = ""
	nameless.identity = nameless_identity
	root.add_child(nameless)
	check(not service.eligible(nameless, MARES.Target.ACT),
		"an adult identity with no stable id is not a target")

	# The player's own body is never a target.
	check(not service.eligible(player, MARES.Target.CHARACTER),
		"the player body is not a character target")

	# The character target takes no participation veto; the act target does.
	WRITE.save_participation("rarity", {"acts": false})
	check(not service.eligible(pony, MARES.Target.ACT),
		"a participation opt-out closes the act target")
	check(service.eligible(pony, MARES.Target.CHARACTER),
		"an opt-out keeps the character target editable")
	WRITE.reset_participation("rarity")

	# The provider layer writes the tri-state assertion and the participation block.
	var owner_id := owner.get_instance_id()
	var layer := PROVIDERS.Identity.new()
	layer.has_eligible = true
	layer.eligible = true
	layer.has_profile = true
	layer.profile = {"participation": {"anatomy": false}}
	var written: TYPES.ProviderResult = PROVIDERS.set_profile(
		owner_id, "identity_test", "rarity", layer)
	check(written is TYPES.ProviderResult, "a profile write answers the typed registry result")
	check(written.ok, "the registry stores a provider identity layer")
	check(service.eligible(pony, MARES.Target.ACT), "the provider assertion keeps her an adult")
	check(not service.eligible(pony, MARES.Target.ANATOMY),
		"the provider veto closes the anatomy target")
	check(service.eligible(pony, MARES.Target.CHARACTER),
		"the provider veto leaves the character target")

	# The named-shape read uses the population identity and the provider assertion.
	check(service.eligible_id("rarity"), "a non-live adult shape is a character target")
	check(not service.eligible_id("scootaloo"),
		"a non-live filly shape is no character target without an assertion")
	check(not service.eligible_id("not_a_pony"), "an unknown shape is no character target")
	check(not service.eligible_id(""), "an empty shape id is no character target")

	# A provider eligible assertion opens a filly the game never registered as an adult.
	var filly := FakePony.new()
	filly.name = "Scootaloo"
	var scootaloo := FakeIdentity.new()
	scootaloo.id = "scootaloo"
	scootaloo.display_name = "Scootaloo"
	scootaloo.filly = true
	filly.identity = scootaloo
	filly.set_meta("relationship_id", "scootaloo")
	root.add_child(filly)
	check(not service.eligible(filly, MARES.Target.ACT),
		"a filly is not an act target without an assertion")
	var filly_layer := PROVIDERS.Identity.new()
	filly_layer.has_eligible = true
	filly_layer.eligible = true
	check(PROVIDERS.set_profile(owner_id, "identity_test", "scootaloo", filly_layer).ok,
		"the registry writes the filly provider layer")
	check(service.eligible(filly, MARES.Target.ACT),
		"the provider eligible assertion opens the filly")
	check(service.eligible_id("scootaloo"),
		"the named shape reads the same provider assertion")

	# A provider not-eligible assertion overrides a base-game adult.
	layer.eligible = false
	check(PROVIDERS.set_profile(owner_id, "identity_test", "rarity", layer).ok,
		"the registry rewrites the eligible assertion")
	check(not service.eligible(pony, MARES.Target.ACT),
		"the provider not-eligible assertion closes the identity target")
	layer.eligible = true
	PROVIDERS.set_profile(owner_id, "identity_test", "rarity", layer)

	# A world close drops the shape identities but the gate still answers a live body; a shutdown
	# answers no, and a later world enter answers again.
	WORLD.unbind()
	service.on_world_closed()
	check(service.eligible(pony, MARES.Target.ACT), "a closed world still answers a live body")
	check(not service.eligible_id("rarity"), "a closed world has no shape identity")
	service.shutdown()
	check(not service.eligible(pony, MARES.Target.ACT), "a shut-down service rejects every pony")
	service.on_world(null)
	check(service.eligible(pony, MARES.Target.ACT), "a world enter restores the service")

	service.shutdown()
	service.free()
	core.free()
	PROVIDERS.unregister_owner(owner_id)
	pony.free()
	stallion.free()
	nameless.free()
	filly.free()
	root.remove_child(player)
	player.free()
	root.remove_child(game.population)
	game.population.free()
	root.remove_child(game)
	game.free()
	root.remove_child(owner)
	owner.free()
	WORLD.unbind()
