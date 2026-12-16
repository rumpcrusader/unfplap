extends RefCounted
## The act's shape conversation request shared by the two form actions. The act's own handover keeps
## the act; a missing source or conversation refuses and changes nothing.

const HOST := preload("host.gd")


## Ask the live act's shape conversation for one form change; the returned line is the action's.
static func change(host: HOST, true_form: bool, shape_id: String) -> String:
	var live := host.live_act()
	if not is_instance_valid(live):
		return "Form: no live act."
	return live.debug_form_change(true_form, shape_id)
