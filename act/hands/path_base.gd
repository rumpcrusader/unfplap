extends RefCounted
## Base for a pose-specific caress path: ordered contacts, preferred first.

const T := preload("res://mods/unfplap/act/types.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")


var pony: Node3D = null
## The typed act view: a path reads the camera and the scene handles from it.
var _ctx_ref: WeakRef = null


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null


func setup(pony_node: Node3D, ctx: T.Context = null) -> void:
	pony = pony_node
	_ctx_ref = weakref(ctx)


## The coat view of the act's presented body, or null outside an act.
func _coat() -> Coat:
	var ctx := _ctx()
	return ctx.mare.coat() if ctx != null and ctx.mare != null else null


func candidates(_side: MODEL.Side, _context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	return []


func debug_world(_side: MODEL.Side) -> Array[MODEL.AnchorWorld]:
	return []


func reset() -> void:
	pass
