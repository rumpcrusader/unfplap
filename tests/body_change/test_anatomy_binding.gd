extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy binding: the body pipeline presents a body only when the roster has given it the
## mare anatomy node, and an unbind still withdraws the presentation.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body_change/test_anatomy_binding.gd

const API := preload("res://mods/unfplap/anatomy/core.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BINDING := preload("res://mods/unfplap/body_change/anatomy_binding.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/handle.gd")
const IDENTITY := preload("res://mods/unfplap/tests/support/fakes/fake_identity.gd")


class FakePony extends Node3D:
	var identity: Resource


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := IDENTITY.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	root.add_child(pony)
	return pony


func run() -> void:
	var api: API = API.new()
	root.add_child(api)
	var binding := BINDING.new()
	binding.setup(api)
	var body := _pony("twilight_sparkle")

	# A body without the roster's mare node is not an anatomy target.
	binding.bind_body(body, null, null)
	check(api._parts.controller(body) == null,
		"a body without the node is not presented")

	# The roster gave her the node; the binding presents her shared handle.
	var node := ANATOMY.new(body, null, api)
	node.name = ANATOMY.NODE_NAME
	body.add_child(node)
	var form := BODY_FORM.default_form(body)
	var handle := BODY_HANDLE.for_id("twilight_sparkle", body, form)
	binding.bind_body(body, handle, null)
	var controller := api._parts.controller(body)
	check(is_instance_valid(controller), "a body with the node is presented")
	check_same(api._parts.handle_for(body), handle, "the body pipeline presents the handle")

	# A revised form refreshes the same controller.
	var revised := BODY_FORM.default_form(body)
	revised.revision = 3
	BODY_HANDLE.for_id("twilight_sparkle", body, revised)
	binding.refresh_body(body, handle, form)
	check(api._parts.controller(body) == controller, "a refresh keeps the controller")
	check_same(api._parts.handle_for(body).form(), revised,
		"the refresh presents the revised form")

	# An unbind withdraws the presentation, and a later bind with no node presents nothing.
	binding.unbind_body(body)
	check(api._parts.controller(body) == null, "an unbind withdraws the controller")
	body.remove_child(node)
	binding.bind_body(body, handle, null)
	check(api._parts.controller(body) == null,
		"a body that lost the node is not presented again")

	node.free()
	api.shutdown()
	root.remove_child(api)
	api.free()
	root.remove_child(body)
	body.free()
