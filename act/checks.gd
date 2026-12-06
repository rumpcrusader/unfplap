extends RefCounted
## The last checks before the act starts. Start runs them; the rest of the act is its own.
## The world gate and the roster; the initiator already validated the pose and the place.
##
## One source is its own hold: a cradle is Anon's carry, which the roster reports as held, so the
## carry's own rows stand in for the roster's availability there.

const T := preload("types.gd")
const PoseSpecs := preload("res://mods/unfplap/shared/pose_specs.gd")
const CRADLE_RULES := preload("res://mods/unfplap/shared/cradle_rules.gd")
const World := preload("res://mods/unfplap/world/api.gd")

## The cradle source's name, as the initiator writes it into the request.
const CRADLE := "cradle"


## The world gate, the roster's durable readiness and her availability right now.
static func can_start(ctx: T.Context) -> bool:
	if not World.ready() or not World.can_interact():
		return false
	# A young player form is a hard no for every act, the same adult gate every mare passes.
	if ctx.player != null and ctx.player.is_young():
		return false
	if ctx.mare == null or not ctx.mare.live():
		return false
	if not ctx.mares.act_ready(ctx.mare_id):
		return false
	return _available(ctx)


## Her availability for the request's source. The cradle is the carry Anon already holds her in, so
## it answers its own rows rather than the roster's held veto.
static func _available(ctx: T.Context) -> bool:
	if str(ctx.request.source) != CRADLE:
		return ctx.mares.available(ctx.mare.node())
	var carried := World.affection().carry_ours(World.interactor(), ctx.mare.node())
	return CRADLE_RULES.ready(carried, ctx.mare.sleeping(),
		ctx.mare.pony().cradle_drowse() if ctx.mare.pony() != null else 0.0)


## The request's pose and place: a pose the part can enter, and the bed the scene row requires.
## The initiator resolved both; this is the Act's own read, not a second decision.
static func can_place(ctx: T.Context) -> bool:
	if not PoseSpecs.spec(ctx.request.pose).has("id"):
		return false
	if bool(PoseSpecs.scene(ctx.request.pose).get("requires_bed", false)) \
			and not is_instance_valid(ctx.request.bed as Node3D):
		return false
	return true
