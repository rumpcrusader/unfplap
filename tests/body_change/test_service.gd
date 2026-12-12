extends "res://mods/unfplap/tests/support/suite.gd"
## The body-change service after the split: the provider registry, the one Body transition and the
## shape gateway. The form store and the fan-out belong to the body component; this suite pins the
## service's side of the chain.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body_change/test_service.gd

const SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const SOURCE := preload("res://mods/unfplap/body_change/source.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const IDENTITY := preload("res://mods/unfplap/tests/support/fakes/fake_identity.gd")

const PONY_ID := "service_mare"


class FakePony extends Node3D:
	var identity: Resource


## One provider: it handles every body, prepares the provider fit and records requests.
class FakeSource extends SOURCE:
	var change: BODY_CHANGE = null
	var requested: Array[String] = []
	var active := true

	func source_id() -> String:
		return "fake"

	func is_active() -> bool:
		return active

	func handles_pony(_pony: Node3D) -> bool:
		return active

	func claims_body(_body: Node3D) -> bool:
		return active

	func change_in_progress() -> bool:
		return change != null and (change.state == BODY_CHANGE.State.REQUESTED
			or change.state == BODY_CHANGE.State.PREPARING
			or change.state == BODY_CHANGE.State.ADOPTED)

	func active_change() -> BODY_CHANGE:
		return change

	func request_form(_body: Node3D, form_id: String, _origin: BODY_CHANGE.Origin) -> bool:
		requested.append(form_id)
		return true

	func request_own_form(_body: Node3D, _origin: BODY_CHANGE.Origin) -> bool:
		requested.append("own")
		return true

	func asks_form_change(_text: String) -> bool:
		return true

	func named_form(_text: String) -> String:
		return "shape_a"

	func prepare_body(body: Node3D, _change: BODY_CHANGE) -> BODY_FORM.BodyForm:
		var form := BODY_FORM.BodyForm.new()
		form.pony_id = PONY_ID
		form.form_id = "provider_shape" if body.name == "New" else ""
		form.fit_id = "provider_fit"
		form.rig_id = "provider_fit"
		form.revision = 1
		return form


var _pony: FakePony
var _new: FakePony
var _service: SERVICE
var _source: FakeSource


func _pony_named(name: String) -> FakePony:
	var pony := FakePony.new()
	pony.name = name
	var identity := IDENTITY.new()
	identity.id = PONY_ID
	pony.identity = identity
	pony.set_meta("relationship_id", PONY_ID)
	root.add_child(pony)
	return pony


func before() -> void:
	_pony = _pony_named("Old")
	_new = _pony_named("New")
	_service = SERVICE.new()
	root.add_child(_service)
	_service.set_process(false)
	_source = FakeSource.new()
	_service.register_source(_source)


func teardown() -> void:
	if _service != null:
		_service.unregister_source(_source)
		_service.shutdown()
		if _service.is_inside_tree():
			root.remove_child(_service)
		_service.free()
		_service = null
	if _source != null:
		_source.free()
	_source = null
	for node: Node in [_new, _pony]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_registry()
	_check_transition()
	_check_shape_gateway()
	_check_abort()
	if failures == 0:
		print("BODY_CHANGE_SERVICE_PASS")
	finish()


func _check_registry() -> void:
	check(_service.source_for(_pony) == _source, "the active provider handles the body")
	check(_service.active(), "the active provider is visible")
	check(_service.active_sources().has(_source), "the provider list names it")
	var form := _service.source_for(_pony).prepare_body(_pony, null)
	check_eq(form.fit_id, "provider_fit", "the provider builds the form")


## One request begins the old handle, the ready body commits it, and the terminal state clears the
## service's index without ending the component's handle.
func _check_transition() -> void:
	var handle := BODY.for_id(PONY_ID, _pony)
	var change := BODY_CHANGE.new()
	change.source = _source
	change.previous_body = _pony
	change.target_form_id = "provider_shape"
	change.state = BODY_CHANGE.State.REQUESTED
	change.started_s = Time.get_ticks_msec() / 1000.0
	_source.change = change
	_service.notify_source_changed(_source)
	check(handle.transforming(), "the service begins the old body")
	check(_service.active_change_for(_pony) == change, "the change is indexed by the old body")
	_service.notify_body_ready(_new)
	check(not handle.transforming(), "the service commits the new body")
	check(handle.presented_is(_new), "the one handle now presents the new body")
	check_eq(handle.form().fit_id, "provider_fit", "the handle carries the provider form")
	check(_service.active_change_for(_new) == change, "the change is indexed by the new body")
	change.state = BODY_CHANGE.State.SETTLED
	_service.notify_source_changed(_source)
	check(_service.active_change_for(_new) == null, "a settled change leaves the index")
	check(handle.presented_is(_new), "the component keeps the presented body")


## The shape gateway is the act's only provider surface: it forwards the request and answers from
## the one service.
func _check_shape_gateway() -> void:
	var handle := BODY.of(_pony)
	var shape := handle.shape()
	check_not_null(shape, "the identity handle carries the shape gateway")
	check(shape.active(), "the gateway reads the provider gate")
	check_eq(shape.presented_form_id(), "", "the own form is the empty shape")
	check(shape.asks_form_change("be someone else"), "the gateway forwards the ask")
	check(shape.request_form("shape_a", true), "the gateway forwards a named request")
	check_eq(_source.requested, ["shape_a"], "the provider saw the request")
	check(shape.request_own_form(true), "the gateway forwards the own-form request")
	check_eq(_source.requested, ["shape_a", "own"], "the provider saw the reveal")


## A change that fails before a new body aborts the transition on the old handle.
func _check_abort() -> void:
	var handle := BODY.of(_pony)
	handle.adopt(_pony, BODY_FORM.default_form(_pony))
	var change := BODY_CHANGE.new()
	change.source = _source
	change.previous_body = _pony
	change.target_form_id = "missing"
	change.state = BODY_CHANGE.State.REQUESTED
	change.started_s = Time.get_ticks_msec() / 1000.0
	_source.change = change
	_service.notify_source_changed(_source)
	check(handle.transforming(), "the failed change begins on the old body")
	change.state = BODY_CHANGE.State.FAILED
	_service.notify_source_changed(_source)
	check(not handle.transforming(), "a failed change aborts the transition")
	check(handle.presented_is(_pony), "the old body is still the handle's")
	check(_service.active_change_for(_pony) == null, "the failed change leaves the index")
