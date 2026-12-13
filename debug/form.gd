extends RefCounted
## The act's shape conversation request shared by the two form actions. The act's own handover keeps
## the act; a missing source or conversation refuses and changes nothing.

const HOST := preload("host.gd")


## Ask the live act's shape conversation for one form change; the returned line is the action's.
static func change(host: HOST, true_form: bool, shape_id: String) -> String:
	var ctx := host.context()
	if ctx == null:
		return "Form: no live act."
	var shape_talk := ctx.shape_talk
	if shape_talk == null:
		return "Form: the act holds no shape conversation."
	var answer := shape_talk.request(true_form, shape_id, true)
	var message := str(answer.message)
	return message if not message.is_empty() else "Form change refused."
