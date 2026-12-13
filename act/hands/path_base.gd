extends RefCounted
## Base for a pose-specific caress path: ordered contacts, preferred first.

const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
const PATH := preload("res://mods/unfplap/act/hands/paths/anchors.gd")
const Body := preload("res://mods/unfplap/body/body.gd")


## The presented mare's stable handle. A retarget re-points it in place, and the presented id
## below is what drops the caches.
var _mare: Body = null
## One built chain per hand. A build that answers null is remembered too: an area file that cannot
## fit this body costs one attempt per body, not one per frame.
var _paths: Dictionary[String, PATH] = {}
var _failed: Dictionary[String, bool] = {}
## The last skinned chain per hand, for the debug overlay.
var _last_world: Dictionary[String, Array] = {}
var _path_body_id := 0


## Bind the presented body this path reads; a new body starts with no cache.
func setup(body: Body) -> void:
	_mare = body
	reset()


## The presented mare's body handle, or null while she is gone.
func _body() -> Body:
	return _mare if _mare != null and _mare.live() else null


## The coat view of the presented body, or null while she is gone.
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


## The cached chain for one hand, or null while its build keeps failing. The body's presented id
## is the cache's identity, so a handover to another body builds its own chain once.
func _path_for(side: MODEL.Side) -> PATH:
	var body := _body()
	var body_id := body.presented_id() if body != null else 0
	if body_id != _path_body_id:
		reset()
		_path_body_id = body_id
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
	_path_body_id = 0
