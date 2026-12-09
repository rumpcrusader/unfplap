extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy roster: the presented form, the one controller per body, the revised form and the
## withdrawal of both the controller and the tail. The roster's mare node is the membership, so the
## core presents whoever it is told to.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_attach.gd

const API := preload("res://mods/unfplap/anatomy/core.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/handle.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass


class FakePony extends Node3D:
	var identity: Resource


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	root.add_child(pony)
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
	api.present(pony, handle)
	check(api._parts.controller(pony) == controller, "a revised form keeps the same controller")
	check_same(api._parts.handle_for(pony).form(), revised, "the revised form is stored")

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

	api.shutdown()
	root.remove_child(api)
	api.free()
	for node: Node in [pony, body]:
		root.remove_child(node)
		node.free()
	finish()
