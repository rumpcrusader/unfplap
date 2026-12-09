extends "res://mods/unfplap/shared/body_binding.gd"
## Forwards the presented body's form to the anatomy API, so the controller and the tail seat
## stay in step with it. The roster's mare node is the answer: a body that does not carry it is not
## an anatomy target, so the form pipeline never presents one.

const API := preload("res://mods/unfplap/anatomy/core.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")

var anatomy: API = null


func setup(anatomy_api: Node) -> void:
	anatomy = anatomy_api as API


func binding_id() -> String:
	return "anatomy"


func bind_body(body: Node3D, handle: BODY_HANDLE, _previous: BODY_FORM.BodyForm) -> void:
	if is_instance_valid(anatomy) and _assigned(body):
		anatomy.present(body, handle)


func refresh_body(body: Node3D, handle: BODY_HANDLE, _previous: BODY_FORM.BodyForm) -> void:
	if is_instance_valid(anatomy) and _assigned(body):
		anatomy.present(body, handle)


func unbind_body(body: Node3D) -> void:
	if is_instance_valid(anatomy):
		anatomy.withdraw(body)


## The roster creates the mare node only for an anatomy target, so its presence is the answer.
func _assigned(body: Node3D) -> bool:
	return is_instance_valid(body) and body.get_node_or_null(MARE.NODE_NAME) != null
