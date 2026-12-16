extends RefCounted
## The last checks before the act starts. Start runs them; the rest of the act is its own.
## The world gate and the roster; the initiator already validated the pose and the place.
##
## One source is its own hold: a cradle is Anon's carry, which the roster reports as held, so the
## carry's own rows stand in for the roster's availability there.

const T := preload("types.gd")
const PoseSpecs := preload("res://mods/unfplap/poses/definitions.gd")
const CRADLE_RULES := preload("res://mods/unfplap/shared/cradle_rules.gd")
const World := preload("res://mods/unfplap/world/api.gd")

## The cradle source's name, as the initiator writes it into the request.
const CRADLE := "cradle"


## The world gate, the roster's durable readiness and her body's availability right now.
static func can_start(act: T.Act, parts: T.Parts) -> bool:
	if not World.ready() or not World.can_interact():
		return false
	# A young player form is a hard no for every act, the same adult gate every mare passes.
	if act.player != null and act.player.is_young():
		return false
	if act.mare == null or not act.mare.live():
		return false
	if not parts.mares.act_ready(act.mare_id):
		return false
	if str(act.request.source) != CRADLE:
		return act.mare.available()
	var carried := act.mare.carried_by(World.interactor())
	return CRADLE_RULES.ready(carried, act.mare.sleeping(), act.mare.cradle_drowse())


## The request's pose and place: a pose the part can enter, and the bed the scene row requires.
## The initiator resolved both; this is the Act's own read, not a second decision.
static func can_place(act: T.Act) -> bool:
	if not PoseSpecs.spec(act.request.pose).has("id"):
		return false
	if bool(PoseSpecs.scene(act.request.pose).get("requires_bed", false)) \
			and not is_instance_valid(act.request.bed as Node3D):
		return false
	return true
