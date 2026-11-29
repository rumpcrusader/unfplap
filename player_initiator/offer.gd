extends RefCounted
## The player's own offer request: the option rows his line may choose among and the decision
## payload in the exact keys the dialogue service reads back. The dialogue owns the instruction,
## the transport and the reply; this module owns only the question's shape.
##
## An option here is a pose she may name, not a promise that the scene accepts it: the initiator
## runs the same place read on the chosen pose as the act key's press, and only it calls the lock.

const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

const MODE := "anon_offer"


## The decision's option rows for one form and view, in catalog order, each row carrying the index
## the decision replies with.
static func rows(form: String, view: String) -> Array:
	var out: Array = []
	for pose: String in CATALOG.all():
		if not POSE_SPECS.is_offerable(pose) or not POSE_SPECS.supports(pose, form, view):
			continue
		out.append({"index": out.size(), "pose": pose})
	return out


## The request. `scope` names the request's epoch, so a reply from a replaced request lands on a
## scope nothing reads again instead of forming a late offer.
static func payload(id: String, scope: String, line: String, rows: Array,
		context: Dictionary) -> Dictionary:
	return {
		"mode": MODE,
		"id": id,
		"scope": scope,
		"text": line,
		"options": rows,
		"context": context,
	}
