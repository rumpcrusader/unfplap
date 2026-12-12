extends "res://mods/unfplap/body/shape.gd"
## The live shape gateway body_change installs on every identity handle. It forwards the act's
## business questions to the handling provider without exposing the provider or the change record.

const BODY_CHANGE_SOURCE := preload("res://mods/unfplap/body_change/source.gd")
const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const BODY_CHANGE_POLICY := preload("res://mods/unfplap/shared/body_change_policy.gd")

## The body-change service; untyped so the service facade can preload this file without a cycle.
var service: Node = null
## The presented node the component bound last; the service reads the body through this.
var _body_ref: Node3D = null


func setup(service_in: Node) -> void:
	service = service_in


func bind_body(body: Node3D) -> void:
	_body_ref = body if is_instance_valid(body) else null


func source_id() -> String:
	var source := _source()
	return source.source_id() if source != null else ""


func active() -> bool:
	var source := _source()
	return source != null and source.is_active()


func changing() -> bool:
	var source := _source()
	return source != null and source.change_in_progress()


func presented_form_id() -> String:
	var source := _source()
	var body := _body()
	if source == null or body == null:
		return ""
	return source.presented_form_id(body).strip_edges()


func asks_form_change(text: String) -> bool:
	var source := _source()
	return source != null and source.asks_form_change(text)


func named_form(text: String) -> String:
	var source := _source()
	return source.named_form(text).strip_edges() if source != null else ""


func named_form_note(text: String) -> String:
	var source := _source()
	return source.named_form_note(text) if source != null else ""


func policy() -> BODY_CHANGE_POLICY:
	if service == null:
		return null
	var found: BODY_CHANGE_POLICY = service.policy_for(_body())
	if found != null:
		return found
	var live: BODY_CHANGE = change()
	if live == null or not is_instance_valid(live.source) or not live.source is BODY_CHANGE_SOURCE:
		return null
	return (live.source as BODY_CHANGE_SOURCE).policy()


func change() -> BODY_CHANGE:
	return service.active_change_for(_body()) if service != null else null


func request_form(form_id: String, by_player: bool) -> bool:
	if service == null or _body() == null:
		return false
	var origin := BODY_CHANGE.Origin.PLAYER if by_player else BODY_CHANGE.Origin.PROVIDER
	return service.request_form(_body(), form_id, origin)


func request_own_form(by_player: bool) -> bool:
	if service == null or _body() == null:
		return false
	var origin := BODY_CHANGE.Origin.PLAYER if by_player else BODY_CHANGE.Origin.PROVIDER
	return service.request_own_form(_body(), origin)


func _source() -> BODY_CHANGE_SOURCE:
	if service == null or _body() == null:
		return null
	return service.source_for(_body())


func _body() -> Node3D:
	return _body_ref if is_instance_valid(_body_ref) else null
