extends Node
## The stable cross-mod API facade, and the only script of this mod another mod calls. It returns
## plain data and act snapshots, never internal Nodes, runtimes, settings paths or handles.
##
## Discovery is by group, `unfplap_api` and the pinned `unfplap_api_v1`; the human contract is
## `docs/api.md`.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("api")
const ACT_EVENTS := preload("res://mods/unfplap/shared/act_events.gd")

## The major version; a breaking change bumps it.
const API_MAJOR := 1
## The minor version; an additive change bumps it.
const API_MINOR := 4
## The dotted version string the contract reports.
const API_VERSION := "1.4"
## The descriptor schema version a consumer checks.
const SCHEMA := 1
## The schema version per named payload.
const SCHEMAS := {"mare": 1, "act_progress": 1, "act_result": 1}
## The capability name -> version map a consumer checks.
const CAPABILITIES := {"registry.mare": 1, "mare.read": 1, "profile.mare": 1,
	"act.progress": 1, "act.result": 1}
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
		L.debug("registered %s from %s", [result.id, result.source])
	else:
		L.warning("register failed: %s", [", ".join(result.errors)])
	return result.to_dict()


## Remove one provider layer owned by `owner`. Returns {ok, id, removed}; an invalid owner adds
## `errors`.
func unregister_mare(owner: Node, id: String) -> Dictionary:
	var mare_id := id.strip_edges()
	if not is_instance_valid(owner):
		return {"ok": false, "id": mare_id, "removed": false,
			"errors": ["owner: must be a valid Node"]}
	var removed := C.unregister_provider(owner.get_instance_id(), mare_id)
	if removed:
		L.debug("unregistered %s", [mare_id])
	return {"ok": true, "id": mare_id, "removed": removed}


## Everything static unfplap resolves for a mare, never live act, history, relationship or anatomy
## state. Always complete; an unknown id gets global defaults with `known: false`.
func describe_mare(id: String) -> Dictionary:
	var mare_id := id.strip_edges()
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


## Internal teardown, also called by the entry before it frees this node.
func _shutdown() -> void:
	_owners.clear()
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
	for mod: Dictionary in WORLD.mods().list():
		if str(mod.get("id", "")) == "unfplap":
			return str(mod.get("version", ""))
	return ""
