extends "res://mods/unfplap/tests/support/suite.gd"
## The heat node: her phase, the switch gate, the debug override, and the idle wink and rest it
## pushes as signals for the roster to wire.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/heat/test_heat.gd

const HEAT := preload("res://mods/unfplap/heat/node.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CYCLE_STATE := preload("res://mods/unfplap/heat/cycle_state.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const ID := "heat_test_mare"


## A bond store whose calendar sits in her heat week, so the switch and the snapshot have a phase
## to change.
class FakeBonds extends RefCounted:
	func day() -> float:
		return -CYCLE.offset(ID)


class FakeRuntime extends Node:
	var bonds: Object = FakeBonds.new()


## A body with the identity and runtime metadata the phase derivation reads.
class FakeMare extends Node3D:
	var identity: Dictionary = {"id": ID}


var _pony: FakeMare
var _heat: HEAT
var _winks: Array[int] = []
var _rests: Array[float] = []


func before() -> void:
	_pony = FakeMare.new()
	_pony.set_meta("relationship_id", ID)
	var runtime := FakeRuntime.new()
	_pony.add_child(runtime)
	_pony.set_meta("relationship_runtime", runtime)
	root.add_child(_pony)
	_heat = HEAT.new(_pony)
	root.add_child(_heat)
	_heat.wink_ready.connect(func(beats: int) -> void: _winks.append(beats))
	_heat.rest_changed.connect(func(open: float) -> void: _rests.append(open))


func teardown() -> void:
	CYCLE.debug_set_override(ID, "")
	for node: Node in [_heat, _pony]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_phase_derivation()
	_check_switch()
	_check_override()
	_check_rest()
	_check_wink()
	_check_no_body()
	if failures == 0:
		print("HEAT_PASS")
	finish()


## A bond day in her heat week is heat when the feature is on, normal when it is off.
func _check_phase_derivation() -> void:
	var day := -CYCLE.offset(ID)
	check_eq(CYCLE.phase(day, ID), CYCLE.HEAT, "the chosen day is her heat week")
	check_eq(CYCLE_STATE.phase(_pony, true, day), CYCLE.HEAT, "an enabled cycle reads heat")
	check_eq(CYCLE_STATE.phase(_pony, false, day), CYCLE.NORMAL,
		"a disabled cycle reads normal on the same day")
	check_eq(CYCLE_STATE.phase(_pony, true, NAN), CYCLE.NORMAL,
		"a world without a bond clock reads normal")


## The switch gates the node: off leaves her out of heat whatever the calendar says.
func _check_switch() -> void:
	var before := C.estrus_cycle
	C._set_value("estrus_cycle", false)
	check_eq(_heat.phase(), CYCLE.NORMAL, "the node reads the off switch")
	C._set_value("estrus_cycle", before)


## The debug override outranks the switch and the calendar, and clearing it gives them back.
func _check_override() -> void:
	CYCLE.debug_set_override(ID, CYCLE.HEAT)
	check_eq(_heat.phase(), CYCLE.HEAT, "the heat override is the node's phase")
	CYCLE.debug_set_override(ID, CYCLE.DIESTRUS)
	check_eq(_heat.phase(), CYCLE.DIESTRUS, "the diestrus override is the node's phase")
	CYCLE.debug_set_override(ID, CYCLE.NORMAL)
	check_eq(_heat.phase(), CYCLE.NORMAL, "the normal override is the node's phase")
	CYCLE.debug_set_override(ID, "bogus")
	check_eq(CYCLE.override_for(ID), CYCLE.NORMAL, "an unknown override name is ignored")
	CYCLE.debug_set_override(ID, "")
	check_empty(CYCLE.override_for(ID), "an empty override clears it")


## The idle rest is pushed when a phase change alters it; a steady phase pushes nothing. The
## calendar heat and the switch give the snapshot a rest value to change.
func _check_rest() -> void:
	CYCLE.debug_set_override(ID, CYCLE.NORMAL)
	_heat._process(HEAT.PHASE_POLL_S)
	_rests.clear()
	CYCLE.debug_set_override(ID, CYCLE.HEAT)
	_heat._process(HEAT.PHASE_POLL_S)
	check_size(_rests, 1, "entering heat pushes one rest")
	check_approx(_rests[0], HEAT.REST_OPEN, "the heat rest is the fixed opening")
	_heat._process(HEAT.PHASE_POLL_S)
	check_size(_rests, 1, "a steady heat phase pushes no rest")
	CYCLE.debug_set_override(ID, CYCLE.DIESTRUS)
	_heat._process(HEAT.PHASE_POLL_S)
	check_size(_rests, 2, "leaving heat pushes the closed rest")
	check_approx(_rests[1], 0.0, "a diestrus rest is closed")
	CYCLE.debug_set_override(ID, CYCLE.NORMAL)
	_heat._process(HEAT.PHASE_POLL_S)
	check_size(_rests, 2, "a normal phase keeps the closed rest it already had")
	CYCLE.debug_set_override(ID, "")
	_heat._process(HEAT.PHASE_POLL_S)
	check_approx(_rests[_rests.size() - 1], HEAT.REST_OPEN,
		"the calendar heat opens the rest once the override clears")
	var opened := _rests.size()
	C._set_value("estrus_cycle", false)
	check_size(_rests, opened + 1, "the config snapshot pushes the rest")
	check_approx(_rests[opened], 0.0, "the off switch closes the rest")
	C._set_value("estrus_cycle", true)
	check_approx(_rests[_rests.size() - 1], HEAT.REST_OPEN, "the on switch opens it again")


## A heat-phase burst is one to three nonzero beats, pushed once when it is scheduled; a normal
## phase schedules none.
func _check_wink() -> void:
	CYCLE.debug_set_override(ID, CYCLE.HEAT)
	_heat._process(HEAT.PHASE_POLL_S)
	_winks.clear()
	for _i in 240:
		_heat._process(HEAT.PHASE_POLL_S)
	check(_winks.size() > 0, "a heat phase pushes a scheduled burst")
	for beats: int in _winks:
		check(beats >= 1 and beats <= 3, "a pushed heat burst is one to three beats")
	CYCLE.debug_set_override(ID, CYCLE.NORMAL)
	_winks.clear()
	for _i in 24:
		_heat._process(HEAT.PHASE_POLL_S)
	check_size(_winks, 0, "a normal phase schedules no wink")


## A node whose body is gone reads the off phase instead of a crash, and pushes nothing.
func _check_no_body() -> void:
	var orphan := HEAT.new(null)
	var pushed := [0]
	orphan.wink_ready.connect(func(_beats: int) -> void: pushed[0] += 1)
	check_eq(orphan.phase(), HEAT.OFF, "a bodiless heat node is off")
	for _i in 24:
		orphan._process(HEAT.PHASE_POLL_S)
	check_eq(pushed[0], 0, "a bodiless heat node schedules no wink")
	orphan.free()
