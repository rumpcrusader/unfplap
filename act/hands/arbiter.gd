extends RefCounted
## One hand, one owner. A caress, a shoulder reach and a smack can all want the same hand, and a
## rule repeated in each of the three drifts; every action claims and releases a side here and asks
## this one record which claim wins. The order is smack > reach > caress, and the lean's offered
## reach hand is recorded beside the claims so the reach can let go of a hand it no longer wants.

const MODEL := preload("res://mods/unfplap/act/hands/model.gd")

## The claim words `owner` answers with; an empty answer is a free hand.
const SMACK := "smack"
const REACH := "reach"
const CARESS := "caress"

var _smack: MODEL.Side = MODEL.Side.NONE
var _reach: MODEL.Side = MODEL.Side.NONE
var _caress: Array[bool] = [false, false]
var _offer: MODEL.Side = MODEL.Side.NONE


## The lean's requested reach hand, or NONE once the lean retracted.
func set_offer(side: MODEL.Side) -> void:
	_offer = side


func offer() -> MODEL.Side:
	return _offer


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
	return not owner(side).is_empty()


## Which action holds this hand, or "" when it is free.
func owner(side: MODEL.Side) -> String:
	if smack_owns(side):
		return SMACK
	if reach_owns(side):
		return REACH
	if caress_owns(side):
		return CARESS
	return ""


func any_caress() -> bool:
	return _caress[0] or _caress[1]


## Drop every claim and the lean's offer; a fresh act, a reset and the exit call it.
func reset() -> void:
	_smack = MODEL.Side.NONE
	_reach = MODEL.Side.NONE
	_caress[0] = false
	_caress[1] = false
	_offer = MODEL.Side.NONE
