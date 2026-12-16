extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's last checks: the world gate and the roster for a start, the pose and the bed for a
## place. The initiator already resolved both; these are the Act's own reads.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_checks.gd

const CHECKS := preload("res://mods/unfplap/act/checks.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const CRADLE_RULES := preload("res://mods/unfplap/shared/cradle_rules.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const INTERACTOR := preload("res://player/interactor.gd")


## The roster's durable predicate, scripted per case.
class StubMares extends MARES:
	var durable := true

	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return durable


class FakeWorld extends Node:
	pass


## The live player form the world's own reader sees; the group is the game's.
class FakePonyForm extends Node:
	var form: Dictionary = {}


## Her body carries the sleep flag and her carry rest the doze the cradle reads.
class FakeCradleMare extends Node3D:
	var sleeping := false


## Her carry rest: the doze the game tracks while Anon holds her.
class FakeCradleRest extends Node:
	var drowse := 0.0


var _world: FakeWorld
var _player: Node3D
var _mare: Node3D
var _reach: Node = null
var _mares: StubMares
var _act: T.Act
var _parts: T.Parts


func before() -> void:
	_world = FakeWorld.new()
	root.add_child(_world)
	_player = Node3D.new()
	root.add_child(_player)
	_mare = Node3D.new()
	root.add_child(_mare)
	_reach = INTERACTOR.new()
	_reach.set_physics_process(false)
	_player.add_child(_reach)
	_mares = StubMares.new()
	_act = T.Act.new()
	_parts = T.Parts.new()
	_act.request = Types.ActStartRequest.new()
	_act.request.mare = _mare
	_act.request.mare_id = "check_mare"
	_act.request.pose = CATALOG.MISSIONARY
	_act.mare = BODY.new(_mare, "check_mare", null)
	_act.player = PLAYER_BODY.new(_player, _player)
	_act.mare_id = "check_mare"
	_parts.mares = _mares


func teardown() -> void:
	WORLD.unbind()
	for node: Node in [_mare, _player, _world]:
		if is_instance_valid(node):
			node.free()
	_mares.free()


func run() -> void:
	_check_world_gate()
	_check_roster_gate()
	_check_young_player_gate()
	_check_bed_place()
	_check_pose_place()
	_check_cradle_gate()
	if failures == 0:
		print("ACT_CHECKS_PASS")
	finish()


## A world the mod may act in is the first row: bound, live and interactive.
func _check_world_gate() -> void:
	check(not CHECKS.can_start(_act, _parts), "an unbound world cannot start an act")
	WORLD.bind_world(_world)
	check(not CHECKS.can_start(_act, _parts), "a world without a player cannot start an act")
	WORLD.bind_player(_player)
	check(CHECKS.can_start(_act, _parts), "a ready world with a ready mare can start")


## Her body and the roster's durable predicate close the start.
func _check_roster_gate() -> void:
	_mares.durable = false
	check(not CHECKS.can_start(_act, _parts), "a mare who is not durably ready cannot start")
	_mares.durable = true
	var sleeper := FakeCradleMare.new()
	sleeper.sleeping = true
	root.add_child(sleeper)
	_act.mare = BODY.new(sleeper, "sleeping", null)
	check(not CHECKS.can_start(_act, _parts), "a sleeping mare is not available")
	sleeper.free()
	_act.mare = BODY.new(_mare, "check_mare", null)
	var parked := Node3D.new()
	_act.mare = BODY.new(parked, "parked", null)
	check(not CHECKS.can_start(_act, _parts), "a body outside the tree cannot start")
	parked.free()
	_act.mare = null
	check(not CHECKS.can_start(_act, _parts), "a missing body cannot start")
	_act.mare = BODY.new(_mare, "check_mare", null)
	check(CHECKS.can_start(_act, _parts), "the ready pair starts")


## The player's own age is a hard gate: a young form blocks every act, and the same ready setup
## starts once the form is adult.
func _check_young_player_gate() -> void:
	check(CHECKS.can_start(_act, _parts), "the fixture starts before a form is live")
	var driver := FakePonyForm.new()
	driver.form = {"kind": "pony", "race": "earth", "sex": "mare", "age": "young", "eyes": "blue"}
	driver.add_to_group("player_pony_form")
	root.add_child(driver)
	check(PLAYER_BODY.bound().is_young(), "the young player form is live")
	check(not CHECKS.can_start(_act, _parts), "a young player cannot start an act")
	driver.form = {"kind": "pony", "race": "earth", "sex": "mare", "age": "adult", "eyes": "blue"}
	check(not PLAYER_BODY.bound().is_young(), "the adult player form is not young")
	check(CHECKS.can_start(_act, _parts), "the same ready setup starts for an adult player")
	root.remove_child(driver)
	driver.free()


## The bed pose needs a bed; the act refuses one it cannot place.
func _check_bed_place() -> void:
	_act.request.pose = CATALOG.MISSIONARY
	_act.request.bed = null
	check(not CHECKS.can_place(_act), "a bed pose without a bed cannot be placed")
	var bed := Node3D.new()
	root.add_child(bed)
	_act.request.bed = bed
	check(CHECKS.can_place(_act), "a bed pose with a bed can be placed")
	bed.free()


## A pose the part cannot enter is refused, and a free-standing pose needs no bed.
func _check_pose_place() -> void:
	_act.request.pose = "no_such_pose"
	_act.request.bed = null
	check(not CHECKS.can_place(_act), "an unknown pose cannot be placed")
	_act.request.pose = CATALOG.STANDING
	check(CHECKS.can_place(_act), "the standing pose needs no bed")


## The cradle's own hold: the source's carry is the hold, so its rows stand in — and her sleep and
## doze still refuse the act.
func _check_cradle_gate() -> void:
	var mare := FakeCradleMare.new()
	root.add_child(mare)
	_act.mare = BODY.new(mare, "check_cradle", null)
	_act.request.mare = mare
	_act.request.source = CHECKS.CRADLE
	check(not CHECKS.can_start(_act, _parts), "a cradle without his carry cannot start")
	_reach.set("held", mare)
	_reach.set("cradled", true)
	check(CHECKS.can_start(_act, _parts), "his own carry starts the cradle source")
	mare.sleeping = true
	check(not CHECKS.can_start(_act, _parts), "a pony asleep in his arms cannot start")
	mare.sleeping = false
	var rest := FakeCradleRest.new()
	rest.name = "CradleRest"
	rest.drowse = CRADLE_RULES.DROWSE_MAX
	mare.add_child(rest)
	check(not CHECKS.can_start(_act, _parts), "a dozing pony cannot start")
	rest.drowse = CRADLE_RULES.DROWSE_MAX - 0.1
	check(CHECKS.can_start(_act, _parts), "a barely dozing pony still starts")
	_reach.set("held", null)
	_reach.set("cradled", false)
	check(not CHECKS.can_start(_act, _parts), "empty arms close the cradle")
	_act.request.source = ""
	check(CHECKS.can_start(_act, _parts), "the other sources keep the roster's row")
	_act.mare = BODY.new(_mare, "check_mare", null)
	_act.request.mare = _mare
	mare.queue_free()
