extends "res://mods/unfplap/tests/support/suite.gd"
## The mare node's applied anatomy reads and the controller's override sync: a stub controller
## stands in for the rig-backed one, and a real controller checks the registry revision pull.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_mare_override_reads.gd

const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MARE_ID := "override_mare"


## The controller as the node sees it: records the injected registry and answers the two reads.
class StubController extends CONTROLLER:
	var attached := true
	var wink_value := 0.25
	var clench_value := 0.75
	var received_extensions: EXT = null

	func setup(_pony: Node3D, _handle: BODY, extensions: EXT = null) -> void:
		received_extensions = extensions

	func refresh_handle(_value: BODY) -> void:
		pass

	func refresh() -> void:
		pass

	func detach() -> void:
		pass

	func is_attached() -> bool:
		return attached

	func applied_wink() -> float:
		return wink_value

	func applied_clench() -> float:
		return clench_value


func run() -> void:
	var saved_mode: String = C.anatomy_mode
	C._set_value("anatomy_mode", "never")
	var ext := EXT.new()
	root.add_child(ext)
	var owner := Node.new()
	root.add_child(owner)

	# The stub controller answers the node's applied reads only while attached.
	var pony := Node3D.new()
	root.add_child(pony)
	var node := MARE.new(pony)
	var stub := StubController.new()
	node.add_child(stub)
	node._controller = stub
	check(node.anatomy_available(), "an attached controller is available")
	check(near(node.applied_wink(), 0.25), "the applied wink comes from the controller")
	check(near(node.applied_clench(), 0.75), "the applied clench comes from the controller")
	stub.attached = false
	check(not node.anatomy_available(), "a detached controller is unavailable")
	check(near(node.applied_wink(), 0.0) and near(node.applied_clench(), 0.0),
		"an unavailable controller answers zeros")
	node.free()
	root.remove_child(pony)
	pony.free()

	var orphan := MARE.new(null)
	check(not orphan.anatomy_available(), "a node with no controller is unavailable")
	check(near(orphan.applied_wink(), 0.0) and near(orphan.applied_clench(), 0.0),
		"a node with no controller answers zeros")
	orphan.free()

	# The node stores the registry and passes it into its controller's setup.
	var mare_body := Node3D.new()
	mare_body.set_meta("relationship_id", MARE_ID)
	root.add_child(mare_body)
	var wired := MARE.new(mare_body, ext)
	wired.name = MARE.NODE_NAME
	mare_body.add_child(wired)
	check(is_instance_valid(wired._controller), "a presented node creates its controller")
	if is_instance_valid(wired._controller):
		check_same(wired._controller._extensions, ext,
			"the node passes the extension registry into its controller")
	mare_body.remove_child(wired)
	wired.free()
	await process_frame
	mare_body.free()

	# A stub setup receives the optional third argument and two-argument setup stays valid.
	var direct: CONTROLLER = CONTROLLER.new()
	direct.setup(null, null)
	check(direct._extensions == null, "a two-argument setup leaves the registry unwired")
	direct.free()
	var stub_direct := StubController.new()
	stub_direct.setup(null, null, ext)
	check_same(stub_direct.received_extensions, ext, "the optional setup argument reaches the stub")
	stub_direct.free()

	# The controller pulls overrides when the registry revision or her mare id changes.
	var body_pony := Node3D.new()
	body_pony.set_meta("relationship_id", MARE_ID)
	root.add_child(body_pony)
	var controller := CONTROLLER.new()
	controller.setup(body_pony, BODY.of(body_pony), ext)
	check(controller.is_attached() == false, "the bare controller has no attached mesh")
	controller.shapes.drive(0.4)
	check(ext.set_mare_wink(owner, MARE_ID, 0.3).ok,
		"the registry accepts a wink override")
	check(ext.set_mare_clench(owner, MARE_ID, 0.6).ok,
		"the registry accepts a clench override")
	controller._sync_shape_overrides()
	check(near(controller.applied_wink(), 0.3) and near(controller.applied_clench(), 0.6),
		"the controller applies both registry overrides")
	check(near(controller.shapes.wink_amount(), 0.3)
		and near(controller.shapes.closed_amount(), 0.6),
		"the shape writer exposes the applied values to the coat")
	ext.set_mare_wink(owner, MARE_ID, -1.0)
	controller._sync_shape_overrides()
	check(near(controller.applied_wink(), 0.0) and near(controller.applied_clench(), 0.6),
		"clearing one override returns that shape to its live base")
	ext.set_mare_clench(owner, MARE_ID, -1.0)
	controller._sync_shape_overrides()
	check(near(controller.applied_clench(), 0.4),
		"clearing the clench returns to the live drive base")
	controller.free()

	# Without a registry the controller clears any stale override once.
	var bare := CONTROLLER.new()
	bare.setup(null, null)
	bare.shapes.set_overrides(0.5, 0.5)
	bare._sync_shape_overrides()
	check(near(bare.applied_wink(), 0.0) and near(bare.applied_clench(), 1.0),
		"an unwired controller clears stale overrides")
	check_eq(bare._shape_revision, -2, "the unwired controller records the clear sentinel")
	bare.shapes.set_overrides(0.5, 0.5)
	bare._sync_shape_overrides()
	check(near(bare.applied_wink(), 0.5) and near(bare.applied_clench(), 0.5),
		"the unwired clear runs once and later calls leave the shapes alone")
	bare.free()

	# The roster wires the registry into the mare node it creates, both ways the entry may call.
	var wiring_pony := Node3D.new()
	root.add_child(wiring_pony)
	var mares: MARES = MARES.new(null, null)
	mares.wire(null, ext)
	check_same(mares._extensions, ext, "wire takes the optional registry alongside the audio peer")
	var made := mares._make_anatomy(wiring_pony) as MARE
	check(made != null and made._extensions == ext,
		"the roster creates its mare node with the wired registry")
	made.free()
	mares.free()
	var mares_alone: MARES = MARES.new(null, null)
	mares_alone.wire_extensions(ext)
	check_same(mares_alone._extensions, ext, "wire_extensions wires the registry alone")
	mares_alone.free()
	root.remove_child(wiring_pony)
	wiring_pony.free()

	root.remove_child(body_pony)
	body_pony.free()
	root.remove_child(owner)
	owner.free()
	root.remove_child(ext)
	ext.shutdown()
	ext.free()
	C._set_value("anatomy_mode", saved_mode)
	finish()
