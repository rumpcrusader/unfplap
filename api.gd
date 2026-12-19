extends Node
## The stable cross-mod API facade, and the only script of this mod another mod calls. It returns
## plain data and act snapshots, never internal Nodes, runtimes, settings paths or handles.
##
## Discovery is by group, `unfplap_api` and the pinned `unfplap_api_v1`; the human contract is
## `docs/api.md`.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("api")
const ACT_EVENTS := preload("res://mods/unfplap/shared/act_events.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const AnonNode := preload("res://mods/unfplap/anatomy/anon/node.gd")
const MareNode := preload("res://mods/unfplap/anatomy/mare/node.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const EXTENSIONS := preload("res://mods/unfplap/extensions/api.gd")

## The major version; a breaking change bumps it.
const API_MAJOR := 1
## The minor version; an additive change bumps it.
const API_MINOR := 5
## The dotted version string the contract reports.
const API_VERSION := "1.5"
## The descriptor schema version a consumer checks.
const SCHEMA := 1
## The schema version per named payload.
const SCHEMAS := {"mare": 1, "act_progress": 1, "act_result": 1,
	"act_live": 1, "member": 1, "anatomy": 1}
## The capability name -> version map a consumer checks.
const CAPABILITIES := {"registry.mare": 1, "mare.read": 1, "profile.mare": 1,
	"act.progress": 1, "act.result": 1,
	"act.live": 1, "act.control": 1, "player.member": 1, "anatomy.shape": 1}
## Methods that still work but should be replaced. The entry shape is part of the contract, so a
## deprecation is data, not a code change in every consumer.
const DEPRECATIONS := []

## A live act snapshot at each change; `act_id` joins it to the one committed result.
## Delivered deferred as a deep copy; `docs/api.md` owns the payload.
signal act_progress(data: Dictionary)

## The one committed result of an act, at the summary commit; a skipped act sends none.
signal act_result(data: Dictionary)

## owner instance id -> true, for the auto-unregister on tree exit.
var _owners: Dictionary = {}
## The cross-mod extension registry and anatomy locator, wired by the entry.
var _extensions: EXTENSIONS = null
var _anatomy: Anatomy = null
## The act node the entry bound, or null outside an act.
var _live_act: ACT = null


func _init(extensions: EXTENSIONS = null, anatomy: Anatomy = null) -> void:
	_extensions = extensions
	_anatomy = anatomy


func _enter_tree() -> void:
	add_to_group("unfplap_api")
	add_to_group("unfplap_api_v1")


func _exit_tree() -> void:
	_shutdown()


## The complete contract. Plain data; safe to cache for the process lifetime.
func contract() -> Dictionary:
	return {
		"provider": "unfplap",
		"api_version": API_VERSION,
		"api_major": API_MAJOR,
		"api_minor": API_MINOR,
		"mod_version": _mod_version(),
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
		"schemas": SCHEMAS.duplicate(true),
		"capabilities": CAPABILITIES.duplicate(true),
		"deprecations": DEPRECATIONS.duplicate(true),
	}


## True when this build has the named capability at least at `min_version`.
func supports(capability: String, min_version: int = 1) -> bool:
	return int(CAPABILITIES.get(capability, 0)) >= maxi(1, min_version)


## Register or replace one provider template for `owner`; removing that Node from the tree removes
## every layer it registered. Returns {ok, id, source, replaced, warnings, errors}.
func register_mare(owner: Node, descriptor: Dictionary) -> Dictionary:
	var result := C.register_provider(owner, descriptor)
	if result.ok:
		_watch_owner(owner)
	else:
		L.warning("register failed: %s", [", ".join(result.errors)])
	return result.to_dict()


## Remove one provider layer owned by `owner`. Returns {ok, id, removed}; an invalid owner adds
## `errors`.
func unregister_mare(owner: Node, id: String) -> Dictionary:
	var mare_id := PONY_ID.original_id(id.strip_edges())
	if not is_instance_valid(owner):
		return {"ok": false, "id": mare_id, "removed": false,
			"errors": ["owner: must be a valid Node"]}
	var removed := C.unregister_provider(owner.get_instance_id(), mare_id)
	return {"ok": true, "id": mare_id, "removed": removed}


## Everything static unfplap resolves for a mare, never live act, history, relationship or anatomy
## state. Always complete; an unknown id gets global defaults with `known: false`.
func describe_mare(id: String) -> Dictionary:
	var mare_id := PONY_ID.original_id(id.strip_edges())
	var record := C.char(mare_id)
	var poses: Dictionary = {}
	for pose_key: String in CATALOG.all():
		if record.poses.has(pose_key):
			poses[pose_key] = record.poses[pose_key]
		else:
			poses[pose_key] = {}
	return {
		"schema": SCHEMA,
		"id": mare_id,
		"name": record.name,
		"known": record.known,
		"registered": not record.sources.is_empty(),
		"sources": record.sources,
		"preferences": record.preferences,
		"consent": record.consent,
		"eligible": record.eligible if record.has_assertion else null,
		"profile": {"participation": record.participation},
		"placement": record.placement,
		"poses": poses,
		"cue_gap": record.cue_gap,
		"aftercare_min": record.aftercare_min,
		"smack_zone_radius": record.smack_zone_radius,
	}


## The live act's world-space geometry and depths, or a neutral record when no matching act is
## live. State, pose, mood, climaxes and identity stay on `act_progress`.
func read_act_live(act_id: int = 0) -> Dictionary:
	var serial := _live_serial()
	if serial == 0 or (act_id != 0 and act_id != serial):
		return _empty_act_live(act_id)
	var record := _live_act.api_live_record()
	return {
		"schema": SCHEMAS["act_live"],
		"live": true,
		"act_id": serial,
		"openings": record["openings"],
		"member": record["member"],
	}


## Hold the live act's depth at `depth_m` for `owner`; the act parks auto-thrust while held.
## Returns {ok, errors}.
func hold_depth(owner: Node, act_id: int, depth_m: float) -> Dictionary:
	var error := _act_error(act_id)
	if not error.is_empty():
		return _failure(error)
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.hold_depth(owner, act_id, depth_m))


## Release `owner`'s depth hold on the live act. Returns {ok, errors}.
func release_depth(owner: Node, act_id: int) -> Dictionary:
	var error := _act_error(act_id)
	if not error.is_empty():
		return _failure(error)
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.release_depth(owner, act_id))


## Play her climax face for `hold_s` seconds on the live act without entering its climax.
## Returns {ok, errors}.
func play_climax_face(act_id: int, hold_s: float) -> Dictionary:
	var error := _act_error(act_id)
	if not error.is_empty():
		return _failure(error)
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.request_climax_face(act_id, hold_s))


## Show or hide the player member outside acts for `owner`. The anatomy setting gates it and an
## active act always owns the member. Returns {ok, errors}.
func toggle_member(owner: Node, shown: bool) -> Dictionary:
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.toggle_member(owner, shown))


## Set `owner`'s outside-act member throb multiplier (0 still, 1 configured). Returns {ok, errors}.
func set_member_throb(owner: Node, throb: float) -> Dictionary:
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.set_member_throb(owner, throb))


## The player member's live availability, visibility and world transform; INF when not shown.
func describe_member() -> Dictionary:
	var node: AnonNode = null
	if _anatomy != null:
		node = _anatomy.player(PlayerBody.bound())
	var available := node != null and node.available()
	var shown := available and node.showing()
	var tip := Vector3.INF
	var base := Vector3.INF
	var transform := Transform3D.IDENTITY
	if shown:
		tip = node.tip_world()
		base = node.root_now()
		transform = node.transform_world()
	return {
		"schema": SCHEMAS["member"],
		"available": available,
		"shown": shown,
		"tip": tip,
		"base": base,
		"transform": transform,
	}


## Set or clear `owner`'s wink override for one mare (0..1 sets, negative clears).
## Returns {ok, errors}.
func set_mare_wink(owner: Node, mare_id: String, wink: float) -> Dictionary:
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.set_mare_wink(owner, _mare_key(mare_id), wink))


## Set or clear `owner`'s clench override for one mare (0..1 sets, negative clears).
## Returns {ok, errors}.
func set_mare_clench(owner: Node, mare_id: String, clench: float) -> Dictionary:
	if _extensions == null:
		return _failure("extensions: not wired")
	return _result(_extensions.set_mare_clench(owner, _mare_key(mare_id), clench))


## Her live anatomy's applied wink and clench amounts (0..1); unavailable answers zeros.
func describe_mare_anatomy(mare_id: String) -> Dictionary:
	var id := _mare_key(mare_id)
	var available := false
	var wink := 0.0
	var clench := 0.0
	if _anatomy != null and not id.is_empty():
		var node: MareNode = _anatomy.mare(Body.for_id(id, null))
		if node != null and node.anatomy_available():
			available = true
			wink = node.applied_wink()
			clench = node.applied_clench()
	return {
		"schema": SCHEMAS["anatomy"],
		"id": id,
		"available": available,
		"wink": wink,
		"clench": clench,
	}


## Internal teardown, also called by the entry before it frees this node.
func _shutdown() -> void:
	_owners.clear()
	_live_act = null
	C.reset_providers()


## Internal relay the entry binds to one live act; it holds no act state. The record is converted
## at this boundary, so the public payload is a deep copy of plain data.
func _on_progress(report: ACT_EVENTS.Progress) -> void:
	var data := report.to_dict()
	data["state"] = _export_state(str(data.get("state", "")), bool(data.get("climax", false)))
	# The climax flag is internal: the public payload keeps its documented keys.
	data.erase("climax")
	_deliver_progress.call_deferred(data)


## Temporary outside-export compatibility: the internal event reports the state's own name.
static func _export_state(state: String, climax: bool) -> String:
	if state == "Start":
		return "POSING_IN"
	if state == "Progress":
		return "CLIMAX" if climax else "ACTIVE"
	if state == "Afterglow":
		return "AFTERGLOW"
	if state.begins_with("Finish"):
		return "RESTORE"
	return "IDLE"


func _deliver_progress(data: Dictionary) -> void:
	if L.enabled:
		var climaxes: Dictionary = data.get("climaxes", {})
		L.debug("act_progress id=%d state=%s pony=%s form=%s pose=%s t=%.1f mood=%s climaxes=%d/%d heat=%s", [
			int(data.get("act_id", 0)), str(data.get("state", "")), str(data.get("pony_id", "")),
			str(data.get("form_id", "")), str(data.get("pose", "")),
			float(data.get("duration_s", 0.0)), str(data.get("mood", "")),
			int(climaxes.get("current", 0)), int(climaxes.get("limit", 0)),
			str(data.get("heat", false))])
	act_progress.emit(data)


## Internal relay for the one result; the copy is taken before the frame ends.
func _on_result(report: ACT_EVENTS.Result) -> void:
	_deliver_result.call_deferred(report.to_dict())


func _deliver_result(data: Dictionary) -> void:
	if L.enabled:
		var climaxes: Dictionary = data.get("climaxes", {})
		var outcome: Dictionary = data.get("outcome", {})
		L.debug("act_result id=%d pony=%s form=%s forms=%s pose=%s t=%.1f thrusts=%d climaxes=%d/%d grade=%s reasons=%s romance=%d mood=%s", [
			int(data.get("act_id", 0)), str(data.get("pony_id", "")),
			str(data.get("form_id", "")), str(data.get("forms", [])),
			str(data.get("pose", "")), float(data.get("duration_s", 0.0)),
			int(data.get("thrusts", 0)), int(climaxes.get("current", 0)),
			int(climaxes.get("limit", 0)), str(data.get("grade", "")),
			str(data.get("stop_reasons", [])), int(outcome.get("romance", 0)),
			str(outcome.get("mood", ""))])
	act_result.emit(data)


## The entry binds the live act node; these are internal hooks, not contract methods.
func _bind_act(act: Node) -> void:
	_live_act = act as ACT


func _unbind_act(act: Node) -> void:
	if _live_act == null or not is_instance_valid(_live_act) or _live_act == act:
		_live_act = null


func _live_serial() -> int:
	if _live_act == null or not is_instance_valid(_live_act):
		return 0
	return _live_act.serial()


func _act_error(act_id: int) -> String:
	var serial := _live_serial()
	if serial == 0:
		return "act: no live act"
	if act_id != serial:
		return "act: no live act with id %d" % act_id
	return ""


func _empty_act_live(act_id: int) -> Dictionary:
	return {
		"schema": SCHEMAS["act_live"],
		"live": false,
		"act_id": act_id,
		"openings": {"in_use": "none", "vulva": Vector3.INF, "anus": Vector3.INF,
			"mouth": Vector3.INF},
		"member": {"shown": false, "base": Vector3.INF, "tip": Vector3.INF,
			"depth_m": 0.0, "min_depth_m": 0.0, "max_depth_m": 0.0},
	}


static func _mare_key(id: String) -> String:
	return PONY_ID.original_id(id.strip_edges())


static func _failure(error: String) -> Dictionary:
	return {"ok": false, "errors": [error]}


static func _result(result: EXTENSIONS.Result) -> Dictionary:
	return result.to_dict()


func _watch_owner(owner: Node) -> void:
	var owner_id := owner.get_instance_id()
	if _owners.has(owner_id):
		return
	_owners[owner_id] = true
	owner.tree_exiting.connect(_on_owner_tree_exiting.bind(owner_id))


func _on_owner_tree_exiting(owner_id: int) -> void:
	_owners.erase(owner_id)
	C.unregister_owner(owner_id)


func _mod_version() -> String:
	return WORLD.mods().version_of("unfplap")
