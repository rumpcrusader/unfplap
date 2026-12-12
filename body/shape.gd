extends RefCounted
## The shape questions an act asks through a body: whether the body's provider handles it, what
## shape it presents, what a player line names, and the one request. `body_change` installs a live
## gateway on the identity handle; the act never sees a provider, a source or a change record.

const Change := preload("../shared/body_change.gd")
const Policy := preload("../shared/body_change_policy.gd")


## The presented body the gateway answers for; null while the handle is unbound.
func bind_body(_body: Node3D) -> void:
	pass


## The provider id behind the presented body, or "".
func source_id() -> String:
	return ""


## True while the provider's own pack or feature is available.
func active() -> bool:
	return false


## True between a request and the change's settle or failure.
func changing() -> bool:
	return false


## The form id the body presents now; empty for the identity's own form.
func presented_form_id() -> String:
	return ""


## True when the player's line asks for the identity's own form.
func asks_form_change(_text: String) -> bool:
	return false


## The form id the player's line names, or "" for none.
func named_form(_text: String) -> String:
	return ""


## A short status for a form that cannot be worn, or "" for ordinary talk.
func named_form_note(_text: String) -> String:
	return ""


## The provider's optional offer/reveal policy, or null.
func policy() -> Policy:
	return null


## The live change the body is part of, or null.
func change() -> Change:
	return null


## Ask for a borrowed or custom form id. False when the request was refused.
func request_form(_form_id: String, _by_player: bool) -> bool:
	return false


## Ask for the identity's own form. False when the request was refused.
func request_own_form(_by_player: bool) -> bool:
	return false
