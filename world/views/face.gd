extends RefCounted
## Her expression controller, dialogue face and blush, bound to her node.

const GAME := preload("res://mods/unfplap/world/game.gd")
const ActFace := preload("../../shared/act_face.gd")

var _pony: Node


func _init(pony: Node) -> void:
	_pony = pony


func _bound() -> Node:
	return _pony


## Her expression controller; null when the body has none.
func controller() -> Object:
	return GAME.expressions_of(_pony)


## Add a smile and lid weight under `source`; the game sums the sources itself.
func touch(source: String, smile: float, lids: float) -> void:
	GAME.touch(GAME.expressions_of(_pony), source, smile, lids)


func release_touch(source: String) -> void:
	GAME.release_touch(GAME.expressions_of(_pony), source)


## Hold or release the stare; a NAN `lids` keeps the game's own default.
func stare(on: bool, lids: float = NAN) -> void:
	GAME.stare(GAME.expressions_of(_pony), on, lids)


func fluster(seconds: float, peeks: bool = true) -> void:
	GAME.fluster(GAME.expressions_of(_pony), seconds, peeks)


func fluster_amount() -> float:
	return GAME.fluster_amount(GAME.expressions_of(_pony))


## The face the controller is speaking through; empty when it holds none.
func dialogue_face() -> String:
	return GAME.dialogue_face(GAME.expressions_of(_pony))


func set_dialogue(face: String) -> void:
	GAME.set_dialogue(GAME.expressions_of(_pony), face)


func finish_dialogue(seconds: float) -> void:
	GAME.finish_dialogue(GAME.expressions_of(_pony), seconds)


func clear_dialogue() -> void:
	GAME.clear_dialogue(GAME.expressions_of(_pony))


func sustain_blush(amount: float) -> void:
	GAME.sustain_blush(GAME.boop_of(_pony), amount)


## Fire her blush sustainer's own heart burst; false without the op.
func celebrate() -> bool:
	return GAME.celebrate(GAME.boop_of(_pony))


## One mouth expression write; the mouth is hers, so the caller names only the shape.
func set_expression(name: String, amount: float) -> void:
	GAME.set_expression(GAME.mouth_of(GAME.head_of(_pony)), name, amount)


## The base game's line-face table the act validates a face name against.
func line_faces() -> Dictionary:
	return GAME.line_faces().rows


## One-shot face for a caller with no live act, such as a debug preview or a witness reaction. It
## reads the same line-face table the act's face part does and refuses when a spoken line owns the
## face. Static because no body handle exists outside an act.
static func react(pony: Node, face: String, seconds: float = 3.0) -> bool:
	if not is_instance_valid(pony):
		return false
	var hold := ActFace.react_hold(pony, face, seconds, GAME.line_faces().rows)
	if hold < 0.0:
		return false
	GAME.set_dialogue(GAME.expressions_of(pony), face)
	if hold > 0.0:
		GAME.finish_dialogue(GAME.expressions_of(pony), hold)
	return true
