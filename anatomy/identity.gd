extends RefCounted
## Pure anatomy helpers: the body-fit key and the off-roster id list, without a Node,
## scene or settings read.
## The adult capability is not here; the mares facade owns it.

const BODY_FORM := preload("res://mods/unfplap/body/form.gd")


## The body-fit key a placement row resolves against.
static func body_fit_id(pony: Node) -> String:
	return BODY_FORM.body_fit_id(pony)


## Off-roster ids, deduplicated; the caller owns the filter, the source and the order.
static func off_roster_ids(ids: Array[String], base_ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id: String in ids:
		if id.is_empty() or id in base_ids or out.has(id):
			continue
		out.append(id)
	return out
