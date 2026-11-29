extends "res://mods/unfplap/tests/support/suite.gd"
## The heat node: her phase, the debug override, the idle wink/rest and the shipped off default.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/heat/test_heat.gd

const HEAT := preload("res://mods/unfplap/heat/node.gd")
const CYCLE := preload("res://mods/unfplap/shared/cycle.gd")
const CYCLE_STATE := preload("res://mods/unfplap/shared/cycle_state.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const ID := "heat_test_mare"


## A body with the identity and runtime metadata the phase derivation reads.
class FakeMare extends Node3D:
	var identity: Dictionary = {"id": ID}


var _pony: FakeMare
var _heat: HEAT


func before() -> void:
	_pony = FakeMare.new()
	_pony.set_meta("relationship_id", ID)
	_pony.set_meta("relationship_runtime", RefCounted.new())
	root.add_child(_pony)
	_heat = HEAT.new(_pony)
	root.add_child(_heat)


func teardown() -> void:
	CYCLE.set_override(ID, "")
	for node: Node in [_heat, _pony]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_phase_derivation()
	_check_off_default()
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


## The shipped switch keeps the whole cycle off, whatever the calendar says.
func _check_off_default() -> void:
	var day := -CYCLE.offset(ID)
	check_eq(CYCLE_STATE.phase(_pony, C.estrus_cycle, day), CYCLE.NORMAL,
		"the shipped setting leaves her out of heat")
	check_eq(_heat.phase(_pony), CYCLE.NORMAL, "the node reads normal with no override")


## The debug override outranks the switch and the calendar, and clearing it gives them back.
func _check_override() -> void:
	CYCLE.set_override(ID, CYCLE.HEAT)
	check_eq(_heat.phase(_pony), CYCLE.HEAT, "the heat override is the node's phase")
	CYCLE.set_override(ID, CYCLE.DIESTRUS)
	check_eq(_heat.phase(_pony), CYCLE.DIESTRUS, "the diestrus override is the node's phase")
	CYCLE.set_override(ID, CYCLE.NORMAL)
	check_eq(_heat.phase(_pony), CYCLE.NORMAL, "the normal override is the node's phase")
	CYCLE.set_override(ID, "bogus")
	check_eq(CYCLE.override_for(ID), CYCLE.NORMAL, "an unknown override name is ignored")
	CYCLE.set_override(ID, "")
	check_empty(CYCLE.override_for(ID), "an empty override clears it")
	check_eq(PONY_ID.of(_pony), ID, "the override is keyed on her stable id")


## The idle rest is open only in heat; the node caps the configured opening.
func _check_rest() -> void:
	CYCLE.set_override(ID, CYCLE.HEAT)
	check_approx(_heat.rest_open(), clampf(C.heat_rest_open, 0.0, 1.0),
		"the heat rest opening is the configured one")
	CYCLE.set_override(ID, CYCLE.DIESTRUS)
	check_approx(_heat.rest_open(), 0.0, "a diestrus rest is closed")
	CYCLE.set_override(ID, "")
	check_approx(_heat.rest_open(), 0.0, "a normal rest is closed")


## An idle heat burst is one to three beats and is consumed once.
func _check_wink() -> void:
	CYCLE.set_override(ID, CYCLE.HEAT)
	check_eq(_heat.take_wink(), 0, "no wink is queued before a burst")
	for _i in 240:
		_heat._process(0.5)
	var beats := _heat.take_wink()
	check(beats >= 1 and beats <= 3, "a heat burst is one to three beats")
	check_eq(_heat.take_wink(), 0, "a burst is consumed once")
	CYCLE.set_override(ID, CYCLE.NORMAL)
	for _i in 24:
		_heat._process(0.5)
	check_eq(_heat.take_wink(), 0, "a normal phase schedules no wink")


## A node whose body is gone reads the off phase instead of a crash.
func _check_no_body() -> void:
	var orphan := HEAT.new(null)
	check_eq(orphan.phase(null), HEAT.OFF, "a bodiless heat node is off")
	orphan.free()
