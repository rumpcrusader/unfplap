extends RefCounted
## The expression writes and blush reads behind the body's face. One view is owned by the presented
## body's handle; the one-shot face is static because a caller outside an act has only the pony.
##
## It reads the stock expression controller, blush sustainer and mouth scripts as their own types. A
## body whose parts are another script answers as absent; that loss is the price of staying typed, as
## with the wing view.

const GameExpressions := preload("res://world/characters/hybrid_mare/hybrid_expressions.gd")
const GameBoop := preload("res://world/characters/hybrid_mare/hybrid_boop.gd")
const GameMouth := preload("res://world/characters/openpony/pony_mouth.gd")
const FACE_POSES := preload("res://world/characters/hybrid_mare/face_poses.gd")
const ActFace := preload("../shared/act_face.gd")
const SELF := preload("face.gd")

var _pony: Node


func _init(pony: Node) -> void:
	_pony = pony


## Her expression controller; null when the body has none or carries another script.
func _controller() -> GameExpressions:
	if not is_instance_valid(_pony):
		return null
	return _pony.get("expressions") as GameExpressions


## Add a smile and lid weight under `source`; the game sums the sources itself.
func touch(source: String, smile: float, lids: float) -> void:
	var expressions := _controller()
	if expressions != null:
		expressions.touch(source, smile, lids)


func release_touch(source: String) -> void:
	var expressions := _controller()
	if expressions != null:
		expressions.release_touch(source)


## Hold or release the stare; a NAN `lids` keeps the game's own default.
func stare(on: bool, lids: float = NAN) -> void:
	var expressions := _controller()
	if expressions == null:
		return
	if is_nan(lids):
		expressions.stare(on)
	else:
		expressions.stare(on, lids)


func fluster(seconds: float, peeks: bool = true) -> void:
	var expressions := _controller()
	if expressions != null:
		expressions.fluster(seconds, peeks)


func fluster_amount() -> float:
	var expressions := _controller()
	return expressions.fluster_amount if expressions != null else 0.0


## The face the controller is speaking through; empty when it holds none.
func dialogue_face() -> String:
	var expressions := _controller()
	return expressions.dialogue_face if expressions != null else ""


## Hold a dialogue face unless another owner already holds one. `owner` is the face this caller
## already holds; empty means only an empty controller is accepted. Returns whether it applied.
func apply_face(face: String, hold_s: float = 0.0, owner: String = "") -> bool:
	var expressions := _controller()
	if expressions == null or face.is_empty():
		return false
	var current := expressions.dialogue_face
	if not current.is_empty() and current != owner:
		return false
	expressions.set_dialogue(face)
	if hold_s > 0.0:
		expressions.finish_dialogue(hold_s)
	return true


## Clear the dialogue face only when it is still `face`; true when it cleared one.
func clear_face(face: String) -> bool:
	var expressions := _controller()
	if expressions == null or face.is_empty():
		return false
	if expressions.dialogue_face != face:
		return false
	expressions.clear_dialogue()
	return true


func sustain_blush(amount: float) -> void:
	var boop := _boop()
	if boop != null:
		boop.sustain_blush(amount)


## Fire her blush sustainer's own heart burst; false without the op.
func celebrate() -> bool:
	var boop := _boop()
	if boop == null:
		return false
	boop.celebrate()
	return true


## Fire her heart burst and move its new entries to `origin`; false without the op or a burst.
func celebrate_at(origin: Vector3) -> bool:
	var boop := _boop()
	if boop == null or not origin.is_finite():
		return false
	var stored: Variant = boop.get("_hearts")
	if not stored is Array:
		return false
	var hearts: Array = stored
	var before := hearts.size()
	if not celebrate() or hearts.size() <= before:
		return false
	var first: Dictionary = hearts[before]
	var first_origin: Vector3 = first.get("origin", origin)
	var shift := origin - first_origin
	for i: int in range(before, hearts.size()):
		var heart: Dictionary = hearts[i]
		var old: Vector3 = heart.get("origin", origin)
		var moved := old + shift
		heart["origin"] = moved
		var sprite: Variant = heart.get("sprite")
		if sprite is Node3D:
			(sprite as Node3D).global_position = moved
	return true


## One mouth expression write; the mouth is hers, so the caller names only the shape.
func set_expression(name: String, amount: float) -> void:
	var mouth := _mouth()
	if mouth != null:
		mouth.set_expression(name, amount)


## The base game's line-face table the act validates a face name against.
static func line_faces() -> Dictionary:
	return FACE_POSES.LINE_FACES


## One-shot face for a caller with no live act, such as a debug preview or a witness reaction. It
## reads the same line-face table the act's face part does and refuses when a spoken line owns the
## face.
static func react(pony: Node, face: String, seconds: float = 3.0) -> bool:
	if not is_instance_valid(pony) or not ActFace.valid_face(face, line_faces()):
		return false
	return SELF.new(pony).apply_face(face, seconds, face)


## Her blush sustainer; null when the body has none or carries another script.
func _boop() -> GameBoop:
	if not is_instance_valid(_pony):
		return null
	var boop := _pony.get("boop_node") as GameBoop
	return boop if is_instance_valid(boop) else null


## Her head node, or null when the body has none.
func _head() -> Node:
	if not is_instance_valid(_pony):
		return null
	var head := _pony.get("head") as Node
	return head if is_instance_valid(head) else null


## The head's mouth rig; null when the head has none or carries another script.
func _mouth() -> GameMouth:
	var head := _head()
	if head == null:
		return null
	var mouth := head.get("mouth") as GameMouth
	return mouth if is_instance_valid(mouth) else null
