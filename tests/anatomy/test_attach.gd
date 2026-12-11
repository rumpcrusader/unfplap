extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy roster: the presented form, the one controller per body, the revised form and the
## withdrawal of both the controller and the tail. The roster's mare node is the membership, so the
## core presents whoever it is told to.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_attach.gd

const API := preload("res://mods/unfplap/anatomy/core.gd")
const ATTACH := preload("res://mods/unfplap/anatomy/attach.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/controller.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass


class FakePony extends Node3D:
	var identity: Resource
	var skeleton: Skeleton3D
	var _model: Node3D


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	root.add_child(pony)
	return pony


## A body with the game's real mare rig and coat, so the anatomy can attach and be measured.
func _rigged_pony(id: String) -> FakePony:
	var pony := _pony(id)
	var scene := load("res://world/characters/hybrid_mare/body.glb").instantiate() as Node3D
	pony._model = scene
	pony.add_child(scene)
	for child: Node in scene.find_children("*", "Skeleton3D", true, false):
		var found := child as Skeleton3D
		if found.find_bone("pony_hips") >= 0:
			pony.skeleton = found
			break
	return pony


func run() -> void:
	var pony := _pony("twilight_sparkle")
	check(PONY_ID.of(pony) == "twilight_sparkle", "the relationship id is the stable id")

	var api: API = API.new()
	root.add_child(api)
	api.present(pony)
	var controller := api._parts.controller(pony)
	check(is_instance_valid(controller), "present creates one controller")
	var stored: Variant = api._parts.handle_for(pony)
	check(stored != null and stored.form().is_own() and stored.id() == "twilight_sparkle",
		"a null handle presents the body's own default")
	check(api.garment(pony) == api.garment(pony), "the garment handle is cached per pony")
	var line := api.garment(pony).coat_line()
	check(line != null, "a presented pony publishes a coat line")
	check(not line.active, "a line with no drawn coat stays inactive")

	# The same body with a revised form updates the existing controller instead of adding one.
	var revised := BODY_FORM.default_form(pony)
	revised.revision = 2
	var handle := BODY_HANDLE.for_id("twilight_sparkle", pony, revised)
	controller._garment_body = pony
	api.present(pony, handle)
	check(api._parts.controller(pony) == controller, "a revised form keeps the same controller")
	check_same(api._parts.handle_for(pony).form(), revised, "the revised form is stored")
	check(controller._garment_body == null, "a revised form drops the cached garment body")

	# A settings edit refreshes the presented body in place; it never releases it.
	api._on_config_changed()
	check(api._parts.controller(pony) == controller, "a settings edit keeps the controller")

	# The deprecated tail key changes nothing for anatomy: the tail follows the anatomy capability.
	C._save_participation("twilight_sparkle", {"tail": false})
	api.present(pony)
	check(is_instance_valid(api._parts.controller(pony)),
		"a deprecated tail opt-out leaves the anatomy controller")
	C._reset_participation("twilight_sparkle")

	# The withdraw releases the controller, the tail row and the form; a frame later the deferred
	# tail retry does not resurrect the tail.
	api.withdraw(pony)
	await process_frame
	check(api._parts.controller(pony) == null, "withdraw releases the controller")
	check(api._parts.handle_for(pony) == null, "withdraw forgets the handle")
	check(api._parts.controllers.is_empty(), "no controller returns after the deferred retry")
	check(api._parts.tail_seat.row(pony) == null,
		"no tail row returns after the deferred retry")
	api.withdraw(pony)
	api.present(null)
	check(api._parts.controller(null) == null, "a null body presents nothing")

	# The core asks no identity: a body it is told to present gets a controller.
	var body := _pony("rainbow_dash")
	api.present(body)
	check(is_instance_valid(api._parts.controller(body)),
		"the core presents a body the roster assigned")

	# A provider form can arrive after the node presented the body's default: the change service
	# revises the same shared handle in place. The controller must refit from what it built, or the
	# anatomy keeps the ordinary placement.
	var anatomy_mode := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var rigged := _rigged_pony("chrysalis")
	(rigged.identity as FakeIdentity).character_id = "celestia"
	rigged.set_meta("body_fit_id", "chrysalis")
	var mare_form := BODY_FORM.BodyForm.new()
	mare_form.pony_id = "chrysalis"
	mare_form.fit_id = "chrysalis"
	var rigged_handle := BODY_HANDLE.for_id("chrysalis", rigged, mare_form)
	api.present(rigged, rigged_handle)
	var rigged_controller := api._parts.controller(rigged)
	check(is_instance_valid(rigged_controller), "a rigged body attaches its controller")
	if is_instance_valid(rigged_controller):
		check_eq(rigged_controller.placement.rig_id, "",
			"the first form builds the shared mare placement")
		var mare_scale: float = rigged_controller.placement.base_place().basis.get_scale().x
		var princess := BODY_FORM.BodyForm.new()
		princess.pony_id = "chrysalis"
		princess.fit_id = "chrysalis"
		princess.rig_id = "celestia"
		BODY_HANDLE.for_id("chrysalis", rigged, princess)
		api.present(rigged, rigged_handle)
		check(api._parts.controller(rigged) == rigged_controller,
			"an in-place revision keeps the controller")
		check_eq(rigged_controller.placement.rig_id, "celestia",
			"an in-place revision refits the princess rig")
		check_approx(rigged_controller.placement.base_place().basis.get_scale().x,
			mare_scale * BODY_RIG.size_of("celestia"),
			"the anatomy follows the princess body size")
	api.withdraw(rigged)
	C._set_value("anatomy_mode", anatomy_mode)
	root.remove_child(rigged)
	rigged.free()

	# The roster attaches together, so the poll clock starts at a spread phase: a shared one would
	# poll every controller in the same frame.
	var first := CONTROLLER.new()
	first.setup(null, null)
	var second := CONTROLLER.new()
	second.setup(null, null)
	var first_clock: float = first.get("_visibility_clock")
	var second_clock: float = second.get("_visibility_clock")
	check(first_clock > 0.0 and second_clock > 0.0 \
		and first_clock <= ATTACH.VISIBILITY_POLL_S \
		and second_clock <= ATTACH.VISIBILITY_POLL_S,
		"the poll starts inside its first interval")
	check(absf(first_clock - second_clock) >= ATTACH.VISIBILITY_POLL_S * 0.1,
		"consecutive controllers start at different poll phases")
	# The load frame is seconds long and every controller shares it: the phase has to survive it or
	# the whole roster crosses together again.
	first._process(2.9)
	second._process(2.9)
	var first_polls: Array[int] = []
	var second_polls: Array[int] = []
	for frame: int in 60:
		var before: float = first.get("_visibility_clock")
		first._process(1.0 / 60.0)
		if float(first.get("_visibility_clock")) > before:
			first_polls.append(frame)
		before = float(second.get("_visibility_clock"))
		second._process(1.0 / 60.0)
		if float(second.get("_visibility_clock")) > before:
			second_polls.append(frame)
	var shared := 0
	for frame: int in first_polls:
		if second_polls.has(frame):
			shared += 1
	check(not first_polls.is_empty() and not second_polls.is_empty(),
		"the phased controllers poll")
	check(shared == 0, "a long frame does not synchronise the poll phases")
	first.free()
	second.free()

	api.shutdown()
	root.remove_child(api)
	api.free()
	for node: Node in [pony, body]:
		root.remove_child(node)
		node.free()
	finish()
