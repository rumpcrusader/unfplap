extends "res://mods/unfplap/tests/support/suite.gd"
## The debug placement editor: the pointed-mare target, the global default, the nudge/save/reset
## path and the report. The placement chain itself stays in the anatomy suite.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/debug/test_placement.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANATOMY_NODE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const DEBUG_PLACEMENT := preload("res://mods/unfplap/debug/placement.gd")
const SHIPPED := preload("res://mods/unfplap/shared/anatomy_placement.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass


class FakePony extends Node3D:
	var identity: Resource
	var rig: Node
	var skeleton: Skeleton3D
	var hair: Node
	var hair_skeleton: Skeleton3D
	var hair_link: Node
	var head_width := 1.0
	var head_width_factor := 1.0
	var _far_mesh_shown := false


class FakePlayer extends Node3D:
	var camera: Variant = null


class FakeWorld extends Node:
	var mares: Array = []


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	return pony


func run() -> void:
	var player := FakePlayer.new()
	root.add_child(player)
	player.camera = Camera3D.new()
	root.add_child(player.camera)
	WORLD.bind_player(player)
	var pony := _pony("editor_mare")
	root.add_child(pony)
	# In front of the rig camera, 2 m out and inside the aim tube.
	pony.global_position = Vector3(0.0, 0.0, -2.0)
	var world := FakeWorld.new()
	root.add_child(world)
	world.mares = [pony]
	WORLD.bind_world(world)
	var service: Anatomy = Anatomy.new()
	root.add_child(service)
	var node := ANATOMY_NODE.new(pony)
	node.name = ANATOMY_NODE.NODE_NAME
	pony.add_child(node)
	var tails: TAILS = TAILS.new()
	root.add_child(tails)
	var target_before := C.edit_target
	C._set_value("edit_target", "mare")
	var editor := DEBUG_PLACEMENT.new()
	editor.wire(service, tails, null, func() -> Array: return [pony])
	check(editor.debug(pony, "text", 0.0).begins_with("editor_mare"),
		"the editor reads the named pony and draws the placement text")

	# The Default target applies on the action itself and Reset restores the shipped block, so the
	# editor has no save step left.
	C._set_value("edit_target", "default")
	var shipped_y := float(C._decl("offset_y").default)
	var y_index := SHIPPED.KEYS.find("offset_y")
	check(str(editor.debug(pony, "y", 0.01)).begins_with("default"),
		"the editor nudges the global default")
	check(near(C.debug_placement_values("default")[y_index], shipped_y + 0.01),
		"a default nudge is applied without a save action")
	check(str(editor.debug(pony, "save", 0.0)) == "Unknown placement action.",
		"the editor has no save action")
	editor.debug(pony, "reset", 0.0)
	check(near(C.debug_placement_values("default")[y_index], shipped_y),
		"reset restores the shipped default placement")
	check(editor.report(pony).begins_with("default"),
		"the report names the selected row")
	C._set_value("edit_target", target_before)
	pony.remove_child(node)
	node.free()
	service.shutdown()
	root.remove_child(service)
	service.free()
	tails.shutdown()
	root.remove_child(tails)
	tails.free()
	root.remove_child(pony)
	pony.free()
	root.remove_child(player.camera)
	(player.camera as Camera3D).free()
	root.remove_child(player)
	player.free()
	root.remove_child(world)
	world.free()
	WORLD.unbind()
	finish()
