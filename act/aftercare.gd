extends RefCounted
## The act's post-act part: the tail tuck decision and the start of the aftercare beat. Finish owns
## this part and starts its node; the node outlives the Act.

const AT := preload("aftercare/types.gd")
const BEAT := preload("aftercare/beat.gd")
const Body := preload("../body/handle.gd")


## The after-act decision. A partner stop keeps the tail tucked; otherwise the healthy summary,
## or a satisfied meter over her aftercare threshold, gives the aftercare beat its body language.
func post_act(stopped: bool, satisfied: float, aftercare_min: int,
		summary_present: bool, summary_positive: bool) -> AT.PostAct:
	var plan := AT.PostAct.new()
	plan.stopped = stopped
	plan.satisfied = satisfied
	plan.aftercare_min = float(aftercare_min)
	plan.tail_tuck = stopped
	plan.has_summary = summary_present
	var healthy := summary_positive if summary_present else satisfied >= plan.aftercare_min
	plan.body_language = not stopped and healthy and satisfied >= plan.aftercare_min
	return plan


## Parent the aftercare node to the presented body, so it survives the Act. Returns false when
## there is nothing to host: the body is gone or a node is already running.
func start_aftercare(body: Body, plan: AT.PostAct) -> bool:
	if body == null or not body.live():
		return false
	var pony := body.node()
	if pony.get_node_or_null(BEAT.NODE_NAME) != null:
		return false
	var node := BEAT.new()
	node.name = BEAT.NODE_NAME
	node.body = body
	node.body_language = plan.body_language
	pony.add_child(node)
	node.run()
	return true
