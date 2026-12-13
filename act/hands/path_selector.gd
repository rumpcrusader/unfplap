extends RefCounted
## Picks a provider by contact kind and keeps one cached per provider, re-bound on a body change.

const T := preload("res://mods/unfplap/act/types.gd")
const PATH_BASE := preload("res://mods/unfplap/act/hands/path_base.gd")
const FLANK_PATH := preload("res://mods/unfplap/act/hands/paths/standing.gd")
const MISSIONARY_PATH := preload("res://mods/unfplap/act/hands/paths/missionary.gd")
const ORAL_PATH := preload("res://mods/unfplap/act/hands/paths/oral.gd")

var _missionary_path: MISSIONARY_PATH = null
var _flank_path: FLANK_PATH = null
var _oral_path: ORAL_PATH = null


## The one place a pose becomes a path: the contact kind and the provider the spec names pick it, so
## no module under this line looks a pose up again. Each kind keeps its provider, and a handover to
## a different body re-binds it and drops its caches.
func path(pony: Node3D, ctx: T.Context) -> PATH_BASE:
	if ctx == null or not is_instance_valid(pony):
		return null
	var view: Variant = ctx.pose_view
	if view == null:
		return null
	var kind := str(view.hands.get("path", ""))
	if kind == "missionary":
		if _missionary_path == null:
			_missionary_path = MISSIONARY_PATH.new()
		if _missionary_path.pony != pony:
			_missionary_path.setup(pony, ctx)
			_missionary_path.reset()
		return _missionary_path
	if kind not in ["standing", "oral"]:
		return null
	if str(view.contact_kind) == "mouth":
		if _oral_path == null:
			_oral_path = ORAL_PATH.new()
		if _oral_path.pony != pony:
			_oral_path.setup(pony, ctx)
			_oral_path.reset()
		return _oral_path
	if _flank_path == null:
		_flank_path = FLANK_PATH.new()
	if _flank_path.pony != pony:
		_flank_path.setup(pony, ctx)
		_flank_path.reset()
	return _flank_path


func reset() -> void:
	if _missionary_path != null:
		_missionary_path.reset()
	if _flank_path != null:
		_flank_path.reset()
	if _oral_path != null:
		_oral_path.reset()
