extends "res://mods/unfplap/tests/support/suite.gd"
## The two anatomy nodes: their names, the mare node's ownership of its controller, act edges and
## surface view, and the player node's ownership of its part. A recording controller stands in for
## the rig-backed one.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/anatomy/test_nodes.gd

const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const ACT := preload("res://mods/unfplap/anatomy/mare/shell/response.gd")
const PLAYER := preload("res://mods/unfplap/anatomy/anon/part.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MARE_ID := "nodes_mare"


## The controller the node would own, with every call recorded instead of built.
class StubController extends CONTROLLER:
	var begins := 0
	var rests: Array[float] = []
	var winks: Array[int] = []
	var thrusts: Array = []
	var params: Array = []
	var clears := 0
	var openings: Array[Vector3] = []
	var axes: Array[Vector3] = []
	var bursts := 0
	var refreshed := 0
	var endings := 0

	func setup(_pony: Node3D, _handle: BODY_HANDLE, _extensions: EXT = null) -> void:
		pass

	func refresh_handle(_value: BODY_HANDLE) -> void:
		pass

	func refresh() -> void:
		refreshed += 1

	func begin_act() -> void:
		begins += 1
		act_presented = true

	func end_act() -> void:
		endings += 1
		act_presented = false

	func thrust(opening: int, depth: float, shaft_radius: float) -> void:
		thrusts.append([opening, depth, shaft_radius])

	func set_penetration_params(pivot: Vector3, axis: Vector3, length: float,
			radii: PackedFloat32Array) -> void:
		params.append([pivot, axis, length, radii])

	func clear_penetration_params() -> void:
		clears += 1

	func opening_point() -> Vector3:
		return Vector3(3.0, 2.0, 1.0)

	func hole_point(mix := 0.0) -> Vector3:
		return Vector3(0.25, 0.5, 0.75) if mix >= 1.0 else Vector3(0.5, 0.25, 0.125)

	func opening_axis() -> Vector3:
		return Vector3.BACK

	func fluid_burst(point: Vector3, direction: Vector3) -> void:
		bursts += 1
		openings.append(point)
		axes.append(direction)

	func wink(beats: int) -> void:
		winks.append(beats)

	func rest(open: float) -> void:
		if act_presented:
			return
		rests.append(open)

	func set_pose_frame(family: String, _bed: Variant = null, _trim := "") -> void:
		refreshed += 1 if not family.is_empty() else 0

	func is_attached() -> bool:
		return true

	func entrance_point() -> Vector3:
		return Vector3(1.0, 2.0, 3.0)

	func apply_live() -> void:
		refreshed += 1

	func body_coat_targets() -> Array:
		return []


class FakeMare extends Node3D:
	pass


class FakePlayer extends Node3D:
	pass


var _mare: FakeMare
var _player: FakePlayer


func before() -> void:
	_mare = FakeMare.new()
	_mare.set_meta("relationship_id", MARE_ID)
	_player = FakePlayer.new()
	root.add_child(_mare)
	root.add_child(_player)


func teardown() -> void:
	for node: Node in [_mare, _player]:
		if is_instance_valid(node):
			node.free()


func run() -> void:
	_check_names()
	await _check_presentation()
	_check_act()
	_check_no_controller()
	_check_player_node()
	_check_config_palette()
	if failures == 0:
		print("ANATOMY_NODES_PASS")
	finish()


## The roster parents each node under its own name; the Act finds it by the same constant.
func _check_names() -> void:
	check_ne(MARE.NODE_NAME, ANON.NODE_NAME, "the two anatomy nodes cannot collide")


## Present creates the one controller as the node's child; a revised handle keeps it and adopts the
## new form. The node's life releases both.
func _check_presentation() -> void:
	var node := MARE.new(_mare)
	node.name = MARE.NODE_NAME
	_mare.add_child(node)
	check(is_instance_valid(node._controller), "a presented node creates its controller")
	check(node._controller.get_parent() == node, "the controller is the node's child")
	check_same(node._handle, BODY_HANDLE.of(_mare), "the node holds the body's shared handle")
	check(node._handle.form().is_own() and node._handle.id() == MARE_ID,
		"a null handle presents the body's own default")
	var first := node._controller
	var revised := BODY_FORM.default_form(_mare)
	revised.revision = 2
	var handle := BODY_HANDLE.for_id(MARE_ID, _mare, revised)
	node._present(handle)
	check_same(node._controller, first, "a revised form keeps the same controller")
	check_same(node._handle.form(), revised, "the revised form is stored")
	check(first.surface()._surface_body == null, "a revised form drops the cached surface body")
	check_same(node.surface(), node.surface(), "the surface handle is cached per node")
	var line := node.surface().coat_line()
	check(line != null, "a presented pony publishes a coat line")
	check(not line.active, "a line with no drawn coat stays inactive")
	var controller := node._controller
	_mare.remove_child(node)
	check(node._controller == null, "the node's exit drops its controller")
	check(controller.is_queued_for_deletion(), "the node's exit frees the controller")
	node.free()
	await process_frame
	check(not is_instance_valid(controller), "the controller dies with the node")


## The node's act verbs are purpose-neutral delegates: begin/end open and close the controller's
## shell, and thrust, params, opening, wink, fluid and rest land there with no act type crossing.
func _check_act() -> void:
	var stub := StubController.new()
	var node := _stub_node(stub)
	node.begin_act()
	check_eq(stub.begins, 1, "begin_act begins the act once")
	node.set_pose_frame("standing")
	check_eq(stub.refreshed, 1, "the pose family reaches the placement")
	node.thrust(MARE.Opening.ANUS, 0.4, 0.02)
	check_eq(stub.thrusts.size(), 1, "a thrust reaches the controller once")
	check_eq(int(stub.thrusts[0][0]), MARE.Opening.ANUS, "the opening is the node's own enum")
	node.set_penetration_params(Vector3.ONE, Vector3.BACK, 0.2, PackedFloat32Array([0.02]))
	check_eq(stub.params.size(), 1, "the shaft mask reaches the controller once")
	node.clear_penetration_params()
	check_eq(stub.clears, 1, "clearing the mask reaches the controller once")
	node.wink(3)
	check_eq(stub.winks, [3], "a wink train reaches the controller")
	node.fluid_burst(Vector3(1.0, 2.0, 3.0), Vector3.BACK)
	check_eq(stub.bursts, 1, "the fluid event reaches the controller")
	check(node.opening_point().is_equal_approx(Vector3(3.0, 2.0, 1.0)),
		"the opening point is the controller's")
	check(node.anus_point().is_equal_approx(Vector3(0.25, 0.5, 0.75)),
		"the anus point asks the controller for the anal mix")
	check(node.vulva_point().is_equal_approx(Vector3(0.5, 0.25, 0.125)),
		"the vulva point asks the controller for the vulva mix")
	check(node.opening_axis().is_equal_approx(Vector3.BACK),
		"the opening axis is the controller's")
	check(node.entrance_point().is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"the entrance point is the controller's")
	node.end_act()
	check_eq(stub.endings, 1, "end_act closes the shell once")
	node.rest(0.25)
	check_eq(stub.rests, [0.25], "an idle rest reaches the controller")
	node.end_act()
	check_eq(stub.endings, 2, "a second end is still the controller's no-op")
	node.free()


## Without a controller every verb is a quiet no-op, so a half-built world never crashes.
func _check_no_controller() -> void:
	var node := MARE.new(null)
	node._present()
	node.begin_act()
	node.thrust(MARE.Opening.VULVA, 0.4, 0.02)
	node.set_penetration_params(Vector3.ONE, Vector3.BACK, 0.2, PackedFloat32Array())
	node.clear_penetration_params()
	node.wink(1)
	node.rest(0.4)
	node.fluid_burst(Vector3.ONE, Vector3.BACK)
	node.set_pose_frame("bed", Transform3D.IDENTITY)
	node.end_act()
	check(node.entrance_point() == Vector3.INF, "a missing controller's entrance is infinite")
	check(node.opening_point() == Vector3.INF, "a missing controller's opening is infinite")
	check(node.anus_point() == Vector3.INF, "a missing controller's anus is infinite")
	check(node.vulva_point() == Vector3.INF, "a missing controller's vulva is infinite")
	check(node.opening_axis() == Vector3.ZERO, "a missing controller's axis is zero")
	check(node.surface().field(8, 8, 0) == null, "a missing controller has no field")
	node.free()


## A config edit reaches the player node's live part without rebuilding it, and with the anatomy
## off it builds nothing.
func _check_config_palette() -> void:
	var mode := C.anatomy_mode
	var saved_pole := C.part_color
	var saved_tip := C.part_tip_color
	var saved_rainbow := C.part_rainbow
	C._set_value("anatomy_mode", "never")
	C._set_value("part_color", Color("336699"))
	var body := PLAYER_BODY.new(_player, _player)
	var node := ANON.new(body)
	node.name = ANON.NODE_NAME
	_player.add_child(node)
	C._set_value("part_tip_color", Color("996633"))
	check_null(node._part, "a config edit with anatomy Never builds no part")
	C._set_value("anatomy_mode", "always")
	node.refresh()
	var part := node._part
	check(part != null, "the player node creates its part for the palette check")
	if part != null:
		var host := Node3D.new()
		root.add_child(host)
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		var material := ShaderMaterial.new()
		mesh.set_surface_override_material(0, material)
		host.add_child(mesh)
		part.set("_mesh", mesh)
		C._set_value("part_color", Color("112233"))
		C._set_value("part_tip_color", Color("445566"))
		check_same(node._part, part, "a palette edit keeps the live part")
		var color: Variant = material.get_shader_parameter("color")
		check(color is Color and (color as Color).is_equal_approx(Color("112233")),
			"a live palette edit reaches the part material")
		var tip: Variant = material.get_shader_parameter("tip_color")
		check(tip is Color and (tip as Color).is_equal_approx(Color("445566")),
			"a live tip edit reaches the part material")
		var shadow: Variant = material.get_shader_parameter("shadow_color")
		check(shadow is Color
			and (shadow as Color).is_equal_approx(Color("112233").darkened(0.2)),
			"a live palette edit derives the shadow tone")
		part.set("_mesh", null)
		root.remove_child(host)
		host.free()
	_player.remove_child(node)
	node.free()
	C._set_value("part_color", saved_pole)
	C._set_value("part_tip_color", saved_tip)
	C._set_value("part_rainbow", saved_rainbow)
	C._set_value("anatomy_mode", mode)


## The player's node lives as the player body's child and owns its part; the mode decides whether
## the part exists, and a refresh follows a mode change instead of rebuilding a live one.
func _check_player_node() -> void:
	var mode := C.anatomy_mode
	C._set_value("anatomy_mode", "never")
	var body := PLAYER_BODY.new(_player, _player)
	var node := ANON.new(body)
	node.name = ANON.NODE_NAME
	_player.add_child(node)
	check_null(node._part, "a node with the feature off owns no part")
	check(not node.prepare() and not node.showing(), "an absent part prepares and shows false")
	check(node.root_now() == Vector3.INF, "an absent part has no root")
	check(is_zero_approx(node.shaft_length_m()), "an absent part has no shaft")
	node.enter_act()
	node.exit_act()
	node.refresh()
	check_null(node._part, "a refresh with the feature off keeps no part")

	C._set_value("anatomy_mode", "always")
	node.refresh()
	var part := node._part
	check(part != null, "a refresh with the feature on creates the part")
	node.refresh()
	check_same(node._part, part, "a refresh reuses the live part")
	C._set_value("anatomy_mode", "never")
	node.refresh()
	check_null(node._part, "turning the feature off drops the part")
	_player.remove_child(node)
	node.free()
	C._set_value("anatomy_mode", mode)
	var orphan := ANON.new(null)
	check_null(orphan._part, "a player node without a body owns no part")
	orphan.enter_act()
	orphan.exit_act()
	orphan.free()


## A node with a recording controller instead of the rig-backed one.
func _stub_node(stub: StubController) -> MARE:
	var node := MARE.new(_mare)
	node.name = MARE.NODE_NAME
	stub.name = "StubAnatomyController"
	node.add_child(stub)
	node._controller = stub
	return node
