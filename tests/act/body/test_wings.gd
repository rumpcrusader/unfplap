extends "res://mods/unfplap/tests/support/suite.gd"
## The body's wings module: the host clock, the retargeted body, the act's hold, the afterglow fold
## and the game wing node's own allowlisted process switch.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/body/test_wings.gd

const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const BODY := preload("res://mods/unfplap/act/body/handle.gd")

const PONY_ID := "wings_mare"


class FakeIdentity extends Resource:
	func has_wings() -> bool:
		return true


## The excitement Beat the wing node hangs off, with the two ops the module calls.
class FakeBeat extends Node:
	var wing_node: Variant = null
	var flutters := 0
	var spreads := 0

	func _wings() -> Node:
		return wing_node

	func flutter() -> void:
		flutters += 1

	func spread(_seconds: float) -> void:
		spreads += 1


## The game's wing node; `hold_at` is the half-open hold and `set_process` the fold's parking switch.
class FakeWingNode extends Node:
	var opened := true
	var tuck := 0.0
	var half := 1.0
	var holds: Array[String] = []
	var hold_value := 0.0
	var releases: Array[String] = []

	func hold_at(owner: String, value: float) -> bool:
		holds.append(owner)
		hold_value = value
		return true

	func release_hold(owner: String) -> void:
		releases.append(owner)

	func set_open(_open: bool) -> void:
		pass


class FakePony extends Node3D:
	var identity: Variant = null
	var excitement: Variant = null


var _pony: FakePony
var _beat: FakeBeat
var _wing_node: FakeWingNode
var _clock_value := 5.0


func before() -> void:
	_pony = FakePony.new()
	_pony.name = "WingsMare"
	root.add_child(_pony)
	_pony.identity = FakeIdentity.new()
	_beat = FakeBeat.new()
	_beat.name = "Excitement"
	_pony.add_child(_beat)
	_pony.excitement = _beat
	_wing_node = FakeWingNode.new()
	_wing_node.name = "Wings"
	_beat.add_child(_wing_node)
	_beat.wing_node = _wing_node


func teardown() -> void:
	if is_instance_valid(_pony):
		_pony.free()


func run() -> void:
	_check_clock()
	_check_reset()
	_check_thrust_flutter()
	_check_afterglow_fold()
	_check_afterglow_rearm()
	_check_inert()
	if failures == 0:
		print("ACT_BODY_WINGS_PASS")
	finish()


func _clock() -> float:
	return _clock_value


func _wings() -> WINGS:
	return WINGS.new(BODY.new(_pony, PONY_ID, null), Callable(self, "_clock"))


## The act's processed time keeps the flutter cooldown; an unbound clock reads as zero.
func _check_clock() -> void:
	var wings := _wings()
	check(wings.clock.is_valid(), "the wings read the act's processed clock")
	check_approx(wings._now(), 5.0, "the wings read the act clock's value")
	var bare := WINGS.new()
	check_approx(bare._now(), 0.0, "an unbound wing clock reads as zero")


## A reset re-arms the wings on the current body and takes the stock half-open hold.
func _check_reset() -> void:
	var wings := _wings()
	wings.reset()
	check(bool(wings.get("_winged")), "the reset finds the body's wings")
	wings.tick(0.1, "standing", 0.0, 0.0)
	check(_wing_node.holds.has("unfplap"), "the act takes the wing hold")
	check(bool(wings.get("_wing_hold")), "the hold is latched")
	wings.release()
	check(_wing_node.releases.has("unfplap"), "the release gives the wing hold back")
	check(not bool(wings.get("_wing_hold")), "the release clears the hold latch")


## A thrust flicks the wings and flutters them once per cooldown, keyed on the host clock.
func _check_thrust_flutter() -> void:
	var wings := _wings()
	wings.reset()
	wings.on_thrust(0.5)
	check_eq(_beat.flutters, 1, "a thrust flutters the wings")
	_clock_value = 6.0
	wings.on_thrust(0.5)
	check_eq(_beat.flutters, 1, "a second thrust inside the cooldown stays still")
	_clock_value = 8.0
	wings.on_thrust(1.0)
	check_eq(_beat.flutters, 2, "a thrust after the cooldown flutters again")


## The afterglow fold drives the wing node's tuck blend and parks its own process for the return.
func _check_afterglow_fold() -> void:
	var wings := _wings()
	wings.reset()
	wings.tick(0.1, "standing", 0.0, 0.0)
	_wing_node.tuck = 0.2
	_wing_node.half = 0.8
	wings.begin_afterglow()
	check(bool(wings.get("_wing_returning")), "the afterglow starts the return fold")
	check(_wing_node.releases.has("unfplap"), "the fold releases the act's hold first")
	check(not _wing_node.is_processing(), "the fold parks the game wing process")
	wings.afterglow_tick(3.0)
	check(_wing_node.tuck > 0.2 and _wing_node.half < 0.8, "the fold advances the tuck blend")
	wings.afterglow_tick(3.0)
	check_approx(_wing_node.tuck, 1.0, "the fold ends fully tucked")
	check_approx(_wing_node.half, 0.0, "the fold ends with no half-open blend")
	check(_wing_node.is_processing(), "the wing node's own process finalizes the fold")


## A resume resets the wings and the Afterglow then begins the fold without a prior tick.
func _check_afterglow_rearm() -> void:
	var wings := _wings()
	wings.reset()
	wings.tick(0.1, "standing", 0.0, 0.0)
	wings.reset()
	wings.begin_afterglow()
	check(bool(wings.get("_wing_returning")), "the afterglow re-arms after a reset")


## A module with no body and no clock is inert, and an idle wing return tick does nothing.
func _check_inert() -> void:
	var bare := WINGS.new()
	bare.reset()
	bare.tick(0.1, "bed", 0.0, 0.0)
	bare.afterglow_tick(0.1)
	bare.on_thrust(1.0)
	bare.release()
	check(not bool(bare.get("_winged")), "an unbound wing part has no wings")
	var wings := _wings()
	wings.reset()
	wings.afterglow_tick(0.1)
	check(not bool(wings.get("_wing_returning")), "an idle wing return does not start")
