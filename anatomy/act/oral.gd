extends RefCounted
## The standing oral mouth/contact provider: her mouth point, the base opening, the D viseme and
## the clear action. It owns no turn, no mix, no facing and no pose keys; the pose service's oral
## turn drives the frame and the contact anchor.

const CONTROLLER := preload("res://mods/unfplap/anatomy/controller.gd")
const Body := preload("res://mods/unfplap/body/body.gd")

const ORAL_MOUTH := "D"
const ORAL_BELOW_NOSE_M := 0.03


var pony: Node3D = null
var anatomy: CONTROLLER = null
## The player's size scale, written by the act each tick from its typed facts.
var size_scale := 1.0

var _viseme := ""


func setup(pony_node: Node3D, anatomy_node: CONTROLLER) -> void:
	pony = pony_node
	anatomy = anatomy_node
	reset()


func reset() -> void:
	size_scale = 1.0
	_viseme = ""


func teardown() -> void:
	_viseme = ""


func set_scale(value: float) -> void:
	size_scale = value


func _body() -> Body:
	return anatomy.handle() if is_instance_valid(anatomy) else null


## The mouth anchor the pose turn aims the player part at once the turn has settled: just below
## her nose, in world space.
func mouth_point() -> Vector3:
	var ends := _head_ends()
	if ends.is_empty():
		return opening()
	return (ends[1] as Vector3) + Vector3.DOWN * ORAL_BELOW_NOSE_M * size_scale


## The base vulva opening, independent of the live hole mix. The pose turn captures it as the
## opening the turn starts from.
func opening() -> Vector3:
	if is_instance_valid(anatomy):
		var point := anatomy.hole_point(0.0)
		if point.is_finite():
			return point
	return Vector3.ZERO


func set_viseme(letter: String) -> void:
	_viseme = letter
	var body := _body()
	if body != null:
		body.set_viseme(letter)


## Re-apply the current mouth shape after a speech stop. The base game restores its rest viseme
## and the oral segment owns the open mouth only while the edge holds it.
func hold_viseme() -> void:
	if _viseme.is_empty():
		return
	var body := _body()
	if body != null:
		body.set_viseme(_viseme)


func clear() -> void:
	_viseme = ""
	var body := _body()
	if body != null:
		body.clear_viseme()


func _head_ends() -> Array:
	if not is_instance_valid(pony):
		return []
	var body := _body()
	if body == null:
		return []
	var skeleton := body.head_skeleton()
	if skeleton == null:
		return []
	var bone := skeleton.find_bone("mHead")
	if bone < 0:
		return []
	return [skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin,
		body.nose_world()]
