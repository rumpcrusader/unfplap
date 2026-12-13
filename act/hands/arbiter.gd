extends RefCounted
## One hand, one owner. A caress, a shoulder reach and a smack can all want the same hand, and a
## rule repeated in each of the three drifts; every action claims and releases a side here and asks
## this one record which claim wins. The order is smack > reach > caress.

const MODEL := preload("res://mods/unfplap/act/hands/model.gd")

var _smack: MODEL.Side = MODEL.Side.NONE
var _reach: MODEL.Side = MODEL.Side.NONE
var _caress: Array[bool] = [false, false]


func set_smack(side: MODEL.Side) -> void:
	_smack = side


func set_reach(side: MODEL.Side) -> void:
	_reach = side


## Mark one caress hand live or released; the latch belongs to the caress module.
func set_caress(side: MODEL.Side, active: bool) -> void:
	var index := MODEL.side_index(side)
	if index >= 0:
		_caress[index] = active


func smack_owns(side: MODEL.Side) -> bool:
	return side != MODEL.Side.NONE and _smack == side


func reach_owns(side: MODEL.Side) -> bool:
	return side != MODEL.Side.NONE and _reach == side


func caress_owns(side: MODEL.Side) -> bool:
	var index := MODEL.side_index(side)
	return index >= 0 and _caress[index]


## True when a caress may take this hand; a reach or a smack outranks it.
func caress_allowed(side: MODEL.Side) -> bool:
	return side != MODEL.Side.NONE and not smack_owns(side) and not reach_owns(side)


## True when any action holds this hand, the free-hand query the smack target reads.
func busy(side: MODEL.Side) -> bool:
	return smack_owns(side) or reach_owns(side) or caress_owns(side)


## Drop every claim; a fresh act, a reset and the exit call it.
func reset() -> void:
	_smack = MODEL.Side.NONE
	_reach = MODEL.Side.NONE
	_caress[0] = false
	_caress[1] = false
