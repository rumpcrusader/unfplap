extends "res://mods/unfplap/tests/support/suite.gd"
## The identity gate the roster owns: the pure predicates, the capability targets, the typed
## identity record, witness age, the provider assertion, the participation veto, the shape identity
## and the record era. No world file is touched; the config service uses a throwaway XDG data dir.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/mares/test_identity.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const FACTS := preload("res://mods/unfplap/mares/facts.gd")
const POLICY := preload("res://mods/unfplap/mares/policy.gd")
const IDENTITY_RECORD := preload("res://mods/unfplap/mares/identity_record.gd")
const CORE := preload("res://mods/unfplap/anatomy/core.gd")
const PARTICIPATION := preload("res://mods/unfplap/shared/participation.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeIdentity extends RefCounted:
	var id := "rarity"
	var display_name := "Rarity"
	var filly := false
	var stallion := false


class FakeRelation extends Node:
	func ladder(_id: String) -> Dictionary:
		return {"love": {"level": 2}, "friendship": {"level": 3}}


class FakePony extends Node3D:
	var identity: Variant


class FakeContext extends Node:
	var state := {}


class FakePopulation extends Node:
	var available: Dictionary = {}


class FakeGame extends Node:
	var mares: Array = []
	var world_context: Node
	var population: Node


func facts(over: Dictionary = {}) -> Dictionary:
	var out := FACTS.empty()
	out["id"] = "rarity"
	out["has_identity"] = true
	for key: Variant in over.keys():
		var name := str(key)
		if out[name] is Dictionary and over[key] is Dictionary:
			var merged: Dictionary = (out[name] as Dictionary).duplicate(true)
			for sub: Variant in (over[key] as Dictionary).keys():
				merged[str(sub)] = (over[key] as Dictionary)[sub]
			out[name] = merged
		else:
			out[name] = over[key]
	return out


func run() -> void:
	_check_predicates()
	_check_capabilities()
	_check_facade()
	if failures == 0:
		print("MARES_IDENTITY_PASS")
	finish()


## The pure predicates: adults, the capability targets and the witness age categories.
func _check_predicates() -> void:
	check(FACTS.adult_pony(true, false, false, null), "an identified adult pony")
	check(POLICY.adult_mare(facts()), "an adult mare")
	check(not POLICY.adult_mare(facts({"is_stallion": true})),
		"stallion is not an adult mare")
	check(not FACTS.adult_pony(true, false, true, null), "filly is not adult")
	check(not FACTS.adult_pony(true, true, false, null),
		"player pony is not a target")
	check(FACTS.adult_mare(true, false, false, false, null),
		"the pure predicate accepts an adult mare")
	check(not FACTS.adult_mare(true, false, false, true, null),
		"the pure predicate rejects a stallion")
	check(not FACTS.adult_pony(false, false, false, null),
		"the pure predicate needs an identity")

	# Capability targets: an adult mare plus the named participation veto. An empty key is the
	# identity-only character target, which must keep an opted-out mare editable.
	var mare := facts()
	check(POLICY.participates(mare, "acts"), "an adult mare is an act target")
	check(POLICY.participates(mare, "anatomy") and POLICY.participates(mare, "tail"),
		"an adult mare is an anatomy and tail target")
	check(POLICY.participates(mare, ""), "the character target has no participation veto")
	check(not POLICY.participates(facts({"participation": {"acts": false}}), "acts"),
		"the act target respects the participation veto")
	check(POLICY.participates(facts({"participation": {"acts": false}}), ""),
		"an opt-out keeps the character target")
	check(not POLICY.participates(facts({"is_stallion": true}), "acts"),
		"a stallion is no target")
	check(not POLICY.participates(facts({"has_identity": false}), "acts"),
		"no identity is no target")

	# The typed record answers the same predicate without a facts dictionary.
	var typed := IDENTITY_RECORD.IdentityRecord.new()
	typed.id = "rarity"
	typed.has_identity = true
	typed.participation = {"acts": true, "anatomy": true, "tail": true}
	check(POLICY.participates_identity(typed, "acts"), "the typed record is an act target")
	check(POLICY.participates_identity(typed, ""), "the typed record has a character target")
	typed.participation = {"acts": false}
	check(not POLICY.participates_identity(typed, "acts"),
		"the typed record respects the participation veto")
	check(POLICY.participates_identity(typed, ""), "an opt-out keeps the typed character target")
	typed.participation = {}
	typed.is_stallion = true
	check(not POLICY.participates_identity(typed, ""), "a stallion is no typed target")
	typed.is_stallion = false
	typed.has_eligible_assertion = true
	typed.eligible = false
	check(not POLICY.participates_identity(typed, ""), "a provider veto closes the typed record")
	check(not POLICY.participates_identity(null, ""), "no record is no target")

	# Witness age categories. A provider's `eligible` assertion wins over the identity flag.
	check(FACTS.age_kind(true, false, false, null) == FACTS.AgeKind.ADULT,
		"an adult mare witnesses as an adult")
	check(FACTS.age_kind(true, false, true, null) == FACTS.AgeKind.YOUNG,
		"a filly witnesses as young")
	check(FACTS.age_kind(true, false, true, true) == FACTS.AgeKind.ADULT,
		"a provider's eligible assertion makes a filly an adult witness")
	check(FACTS.age_kind(true, false, false, false) == FACTS.AgeKind.NONE,
		"a vetoed adult is neither an adult nor a young witness")
	check(FACTS.age_kind(true, true, false, null) == FACTS.AgeKind.NONE,
		"the player pony is not a witness")


## The target keys are participation keys, and the deprecated tail key gates nothing.
func _check_capabilities() -> void:
	for target: Variant in MARES._TARGET_KEYS:
		var key := str(MARES._TARGET_KEYS[target])
		check(key.is_empty() or key in PARTICIPATION.all_keys(),
			"every target veto is a participation key: %s" % key)
		check(key != "tail", "the deprecated tail key gates no capability")
	check(FACTS.AgeKind.NONE == MARES.Age.NONE
		and FACTS.AgeKind.YOUNG == MARES.Age.YOUNG
		and FACTS.AgeKind.ADULT == MARES.Age.ADULT,
		"the pure age kind and the public witness age stay in step")


## The facade answers a live body, a named shape, the witness age, the provider assertion and the
## participation veto; its records clear with the world and its reads stop at shutdown.
func _check_facade() -> void:
	var game := FakeGame.new()
	game.name = "FakeGame"
	WORLD.bind_world(game)
	game.world_context = FakeContext.new()
	game.population = FakePopulation.new()
	game.population.available = {
		"rarity": "res://world/characters/mane6/rarity.tscn",
		"scootaloo": "res://world/characters/background/scootaloo.tscn",
	}
	var player := Node3D.new()
	WORLD.bind_player(player)
	var owner := Node.new()
	owner.name = "IdentityOwner"
	root.add_child(game)
	root.add_child(game.world_context)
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
	var pony_relation := FakeRelation.new()
	pony.set_meta("relationship_runtime", pony_relation)
	root.add_child(pony)

	check(service.eligible(pony, MARES.Target.ACT), "an adult mare is an act target")
	check(service.witness_age(pony) == MARES.Age.ADULT,
		"an adult mare witnesses as an adult")

	# The identity record is reused until its era moves. An in-place identity edit is not re-read;
	# a new identity resource, a relationship-meta change and a settings generation do rebuild it.
	var early_identity: FakeIdentity = pony.identity
	early_identity.filly = true
	check(service.eligible(pony, MARES.Target.ACT),
		"the identity record is reused while its era holds")
	pony.identity = FakeIdentity.new()
	pony.identity.filly = true
	check(not service.eligible(pony, MARES.Target.ACT),
		"a new identity resource rebuilds the record")
	pony.identity = FakeIdentity.new()
	check(service.eligible(pony, MARES.Target.ACT),
		"the rebuilt record follows the new identity")
	pony.set_meta("relationship_id", "rarity_two")
	service.eligible(pony, MARES.Target.ACT)
	var record: IDENTITY_RECORD.IdentityRecord = \
		(service.get("_identity_records") as Dictionary).values()[0]
	check(str(record.id) == "rarity_two", "a relationship-meta change rebuilds the record's id")
	pony.set_meta("relationship_id", "rarity")
	check(service.witness_age(pony) == MARES.Age.ADULT,
		"the rebuilt record keeps the witness age")
	check(service.eligible_id("rarity"),
		"a non-live adult shape is a character target")
	check(not service.eligible_id("scootaloo"),
		"a non-live filly shape is not a character target")
	check(not service.eligible_id("not_a_pony"),
		"an unknown shape is not a character target")

	var stallion := FakePony.new()
	var stallion_identity := FakeIdentity.new()
	stallion_identity.stallion = true
	stallion.identity = stallion_identity
	root.add_child(stallion)
	check(not service.eligible(stallion, MARES.Target.ACT),
		"a stallion is not an act target")
	check(service.witness_age(stallion) == MARES.Age.ADULT,
		"a stallion is an adult witness")

	# The identity predicate is age and sex only; the capability also needs a stable id.
	var nameless := FakePony.new()
	nameless.name = "Nameless"
	var nameless_identity := FakeIdentity.new()
	nameless_identity.id = ""
	nameless.identity = nameless_identity
	root.add_child(nameless)
	check(not service.eligible(nameless, MARES.Target.ACT),
		"an adult identity with no stable id is not an act target")

	# Capability targets keep identity private: the act-side targets accept an adult mare,
	# the character target has no participation veto, and an opt-out stays editable.
	check(service.eligible(pony, MARES.Target.ACT)
		and service.eligible(pony, MARES.Target.ANATOMY),
		"the act and anatomy targets accept an adult mare")
	check(service.eligible(pony, MARES.Target.CHARACTER),
		"the character target accepts an adult mare")
	C._save_participation("rarity", {"acts": false})
	check(not service.eligible(pony, MARES.Target.ACT),
		"a participation opt-out closes the act target")
	check(service.eligible(pony, MARES.Target.CHARACTER),
		"an opt-out keeps the character target editable")
	C._reset_participation("rarity")

	# The provider layer lives in the registry: the identity half is written there and the
	# capability reads the resolved profile. The write also moves the record's era.
	var owner_id := owner.get_instance_id()
	var identity := PROVIDERS.Identity.new()
	identity.has_eligible = true
	identity.eligible = true
	identity.has_profile = true
	identity.profile = {"participation": {"anatomy": false}}
	var written: TYPES.ProviderResult = PROVIDERS.set_profile(
		owner_id, "identity_test", "rarity", identity)
	check(written is TYPES.ProviderResult, "a profile write answers the typed registry result")
	check(written.ok, "the registry stores a provider identity layer")
	var resolved: Dictionary = C.char("rarity").identity
	check(bool(resolved.get("eligible", false)),
		"the registry layer stores the eligible assertion")
	check(not bool((resolved.get("participation", {}) as Dictionary).get("anatomy", true)),
		"the registry layer stores the participation veto")
	check(not service.eligible(pony, MARES.Target.ANATOMY),
		"the provider veto closes the anatomy target")
	check(service.eligible(pony, MARES.Target.ACT),
		"the provider veto leaves the act target")
	check(service.eligible(pony, MARES.Target.CHARACTER),
		"the provider veto leaves the character target")
	var refused := PROVIDERS.set_profile(0, "identity_test", "rarity", identity)
	check(not refused.ok
		and refused.errors == ["owner: must be a valid Node inside the scene tree"],
		"the registry rejects a zero owner with its own validation string")

	# The dynamic questions belong to the act gate, not here.
	for verb: String in ["get_verdict", "relationship_ok", "consent", "cycle_note"]:
		check(not service.has_method(verb), "the roster exposes no dynamic %s" % verb)

	# A provider eligible assertion opens the identity target a base-game filly flag closed.
	var filly := FakePony.new()
	filly.name = "Scootaloo"
	var filly_identity := FakeIdentity.new()
	filly_identity.id = "scootaloo"
	filly_identity.display_name = "Scootaloo"
	filly_identity.filly = true
	filly.identity = filly_identity
	filly.set_meta("relationship_id", "scootaloo")
	var filly_relation := FakeRelation.new()
	filly.set_meta("relationship_runtime", filly_relation)
	root.add_child(filly)
	check(not service.eligible(filly, MARES.Target.ACT),
		"a filly is not an act target without an assertion")

	var filly_layer := PROVIDERS.Identity.new()
	filly_layer.has_eligible = true
	filly_layer.eligible = true
	check(PROVIDERS.set_profile(owner_id, "identity_test", "scootaloo", filly_layer).ok,
		"the registry writes the filly provider layer")
	check(service.eligible(filly, MARES.Target.ACT),
		"the provider eligible assertion opens the identity target")

	# A provider not-eligible assertion overrides a base-game adult.
	identity.eligible = false
	check(PROVIDERS.set_profile(owner_id, "identity_test", "rarity", identity).ok,
		"the registry rewrites the eligible assertion")
	check(not service.eligible(pony, MARES.Target.ACT),
		"the provider not-eligible assertion closes the identity target")
	identity.eligible = true
	PROVIDERS.set_profile(owner_id, "identity_test", "rarity", identity)

	# A world close drops the records but the gate still answers; a shutdown answers no, and a
	# later world enter answers again.
	service.on_world_closed()
	check((service.get("_identity_records") as Dictionary).is_empty(),
		"a world close drops the identity records")
	check(service.eligible(pony, MARES.Target.ACT), "a closed world still answers the gate")
	service.shutdown()
	check(not service.eligible(pony, MARES.Target.ACT), "a shut-down service rejects every pony")
	service.on_world(null)
	check(service.eligible(pony, MARES.Target.ACT), "a world enter restores the service")

	service.shutdown()
	service.free()
	core.free()
	pony_relation.free()
	filly_relation.free()
	WORLD.unbind()
	for node: Node in [pony, stallion, nameless, filly, owner, player, game.population,
			game.world_context, game]:
		root.remove_child(node)
		node.free()
