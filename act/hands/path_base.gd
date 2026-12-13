extends RefCounted
## Base for a pose-specific caress path: ordered contacts, preferred first.

const T := preload("res://mods/unfplap/act/types.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
const PATH := preload("res://mods/unfplap/act/hands/paths/anchors.gd")
const Body := preload("res://mods/unfplap/body/body.gd")


var pony: Node3D = null
## The typed act view: a path reads the camera and the scene handles from it.
var _ctx_ref: WeakRef = null
## One built chain per hand. A build that answers null is remembered too: an area file that cannot
## fit this body costs one attempt per body, not one per frame.
var _paths: Dictionary[String, PATH] = {}
var _failed: Dictionary[String, bool] = {}
## The last skinned chain per hand, for the debug overlay.
var _last_world: Dictionary[String, Array] = {}
var _path_pony_id := 0


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null


func setup(pony_node: Node3D, ctx: T.Context = null) -> void:
	pony = pony_node
	_ctx_ref = weakref(ctx)


## The act's presented mare, or null outside an act.
func _body() -> Body:
	var ctx := _ctx()
	return ctx.mare if ctx != null else null


## The coat view of the act's presented body, or null outside an act.
func _coat() -> Coat:
	var body := _body()
	return body.coat() if body != null else null


## The cache key of one hand's chain. A provider keys by the side it asks the anchor chain for, so
## the oral head area and the flank chain of the same side never share an entry.
func _path_key(side: MODEL.Side) -> String:
	return MODEL.side_key(side)


## Build one hand's chain; null when this pose's areas cannot fit this body.
func _make_path(_side: MODEL.Side, _key: String) -> PATH:
	return null


## The cached chain for one hand, or null while its build keeps failing.
func _path_for(side: MODEL.Side) -> PATH:
	var body := _body()
	var pony_id := body.presented_id() if body != null else 0
	if pony_id != _path_pony_id:
		reset()
		_path_pony_id = pony_id
	var key := _path_key(side)
	if bool(_failed.get(key, false)):
		return null
	var path: PATH = _paths.get(key)
	if path != null and path.valid:
		return path
	path = _make_path(side, key)
	if path == null or not path.valid:
		_failed[key] = true
		return null
	_paths[key] = path
	return path


func candidates(_side: MODEL.Side, _context: MODEL.CaressContext) -> Array[MODEL.Candidate]:
	return []


func debug_world(side: MODEL.Side) -> Array[MODEL.AnchorWorld]:
	var out: Array[MODEL.AnchorWorld] = []
	var world: Variant = _last_world.get(MODEL.side_key(side))
	if world is Array:
		for anchor: Variant in (world as Array):
			if anchor is MODEL.AnchorWorld:
				out.append(anchor)
	return out


func reset() -> void:
	_paths.clear()
	_failed.clear()
	_last_world.clear()
	_path_pony_id = 0
