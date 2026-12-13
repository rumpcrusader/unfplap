extends RefCounted
## The act-part debug requests two actions share. The part owns the state and the next-tick consume;
## this file only turns its answer into the action's one line.

const HOST := preload("host.gd")


## Queue one neglect warning or stop on the live act; only a started act can take it.
static func force_tolerance(host: HOST, kind: String) -> String:
	var ctx := host.context()
	if ctx == null:
		return "No act is active."
	var consent := ctx.consent
	if consent == null:
		return "The act cannot force a neglect warning."
	if not consent.debug_force(kind):
		return "Neglect forcing is only available during a live act."
	return "Neglect %s queued." % kind
