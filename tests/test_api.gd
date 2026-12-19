extends "res://mods/unfplap/tests/support/suite.gd"
## Cross-mod API: the public surface, the contract, provider registration and resolution.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_api.gd

const API := preload("res://mods/unfplap/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_SPECS := preload("res://mods/unfplap/poses/definitions.gd")
const ACT_EVENTS := preload("res://mods/unfplap/shared/act_events.gd")
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/api.gd")
const ANON_NODE := preload("res://mods/unfplap/anatomy/anon/node.gd")
const MARE_NODE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")

## The public v1 surface. An addition or rename must update this list and docs/api.md together.
const METHODS := ["contract", "describe_mare", "describe_mare_anatomy", "describe_member",
	"hold_depth", "play_climax_face", "read_act_live", "register_mare", "release_depth",
	"set_mare_clench", "set_mare_wink", "set_member_throb", "supports", "toggle_member",
	"unregister_mare"]
const SIGNALS := ["act_progress", "act_result"]
const DESCRIPTOR_KEYS := [
	"schema", "id", "source", "name",
	"preferences", "consent", "eligible", "profile", "placement", "poses",
	"cue_gap", "aftercare_min", "smack_zone_radius",
]
const DESCRIPTION_KEYS := [
	"schema", "id", "name", "known", "registered", "sources",
	"preferences", "consent", "eligible", "profile", "placement", "poses",
	"cue_gap", "aftercare_min", "smack_zone_radius",
]

var api: Node
var owner: Node
var _ext: EXT
var _stub: StubAnatomy


## The Act's two signals without an act behind them, for the entry's connection lifetime.
class StandInAct extends Node:
	signal progress(report: ACT_EVENTS.Progress)
	signal result(report: ACT_EVENTS.Result)


## A player anatomy node with the reads the member description consumes.
class FakeAnon extends ANON_NODE:
	var available_now := true
	var showing_now := true
	var tip := Vector3(1.0, 2.0, 3.0)
	var base := Vector3(4.0, 5.0, 6.0)
	var world := Transform3D(Basis.IDENTITY, Vector3(7.0, 8.0, 9.0))

	func _init() -> void:
		pass

	func available() -> bool:
		return available_now

	func showing() -> bool:
		return available_now and showing_now

	func tip_world() -> Vector3:
		return tip if showing() else Vector3.INF

	func root_now() -> Vector3:
		return base if showing() else Vector3.INF

	func transform_world() -> Transform3D:
		return world if showing() else Transform3D.IDENTITY


## A mare anatomy node with the applied amounts the anatomy description reads.
class FakeMare extends MARE_NODE:
	var available_now := true
	var wink_now := 0.25
	var clench_now := 0.75

	func _init() -> void:
		pass

	func anatomy_available() -> bool:
		return available_now

	func applied_wink() -> float:
		return wink_now if available_now else 0.0

	func applied_clench() -> float:
		return clench_now if available_now else 0.0


## A live act stand-in with the serial and plain-data record the facade reads.
class FakeLiveAct extends ACT:
	func _init() -> void:
		pass

	func serial() -> int:
		return 21

	func api_live_record() -> Dictionary:
		return {
			"act_id": 21,
			"openings": {"in_use": "vulva", "vulva": Vector3(1.0, 2.0, 3.0),
				"anus": Vector3(4.0, 5.0, 6.0), "mouth": Vector3.INF},
			"member": {"shown": true, "base": Vector3(7.0, 8.0, 9.0),
				"tip": Vector3(10.0, 11.0, 12.0), "depth_m": 0.12,
				"min_depth_m": -0.025, "max_depth_m": 0.18},
		}


## The anatomy locator, handing the scripted nodes to the API.
class StubAnatomy extends ANATOMY:
	var anon := FakeAnon.new()
	var mare_node := FakeMare.new()

	func _init() -> void:
		pass

	func player(_player: PLAYER_BODY) -> ANON_NODE:
		return anon

	func mare(_body: BODY_HANDLE) -> MARE_NODE:
		return mare_node


func run() -> void:
	C.reset_providers()
	_ext = EXT.new()
	root.add_child(_ext)
	_stub = StubAnatomy.new()
	api = API.new(_ext, _stub)
	api.name = "UnfplapApi"
	root.add_child(api)
	owner = Node.new()
	owner.name = "TestProvider"
	root.add_child(owner)
	_check_surface()
	_check_contract()
	_check_docs()
	_check_new_api()
	_check_base_description()
	_check_custom_mare()
	_check_base_provider()
	_check_validation()
	_check_deep_copies()
	await _check_relay()
	await _check_act_connections()
	await _check_owner_cleanup()
	WRITE.reset_preferences("fluttershy")
	api.call("_shutdown")
	root.remove_child(api)
	api.free()
	_stub.anon.free()
	_stub.mare_node.free()
	_stub.free()
	_ext.shutdown()
	root.remove_child(_ext)
	_ext.free()
	root.remove_child(owner)
	owner.free()
	C.reset_providers()
	if failures == 0:
		print("API_PASS")
	finish()


func _check_surface() -> void:
	check(api.is_in_group("unfplap_api"), "current API group")
	check(api.is_in_group("unfplap_api_v1"), "pinned major group")
	var script: Script = api.get_script()
	var methods: Array[String] = []
	for row: Dictionary in script.get_script_method_list():
		var name := str(row.get("name", ""))
		if not name.begins_with("_"):
			methods.append(name)
	methods.sort()
	check(methods == METHODS, "public method surface: %s" % str(methods))
	var signals: Array[String] = []
	for row: Dictionary in script.get_script_signal_list():
		signals.append(str(row.get("name", "")))
	signals.sort()
	check(signals == SIGNALS, "public signal surface: %s" % str(signals))
	var descriptor_keys: Array = PROVIDERS.TOP_KEYS.duplicate()
	descriptor_keys.sort()
	var expected_keys: Array = DESCRIPTOR_KEYS.duplicate()
	expected_keys.sort()
	check(descriptor_keys == expected_keys, "descriptor key surface")


func _check_contract() -> void:
	var contract: Dictionary = api.contract()
	check(str(contract.get("provider", "")) == "unfplap", "provider id")
	check(int(contract.get("api_major", 0)) == 1, "api major")
	check(int(contract.get("api_minor", -1)) == 5, "api minor")
	check(str(contract.get("api_version", "")) == "1.5", "api version")
	var schemas: Dictionary = contract.get("schemas", {})
	check(int(schemas.get("mare", 0)) == 1, "mare schema")
	check(int(schemas.get("act_progress", 0)) == 1, "progress schema")
	check(int(schemas.get("act_result", 0)) == 1, "result schema")
	check(int(schemas.get("act_live", 0)) == 1, "live act schema")
	check(int(schemas.get("member", 0)) == 1, "member schema")
	check(int(schemas.get("anatomy", 0)) == 1, "anatomy schema")
	check(schemas.size() == 6, "one schema per payload")
	var capabilities: Dictionary = contract.get("capabilities", {})
	check(int(capabilities.get("registry.mare", 0)) == 1, "registry capability")
	check(int(capabilities.get("mare.read", 0)) == 1, "read capability")
	check(int(capabilities.get("profile.mare", 0)) == 1, "profile capability")
	check(int(capabilities.get("act.progress", 0)) == 1, "progress capability")
	check(int(capabilities.get("act.result", 0)) == 1, "result capability")
	check(int(capabilities.get("act.live", 0)) == 1, "live act capability")
	check(int(capabilities.get("act.control", 0)) == 1, "act control capability")
	check(int(capabilities.get("player.member", 0)) == 1, "player member capability")
	check(int(capabilities.get("anatomy.shape", 0)) == 1, "anatomy shape capability")
	check(capabilities.size() == 9, "one version per capability")
	check((contract.get("deprecations", []) as Array).is_empty(), "no v1 deprecations")
	check(api.supports("registry.mare"), "supports a known capability")
	check(api.supports("act.progress") and api.supports("act.result"), "supports the act signals")
	check(api.supports("act.live") and api.supports("act.control")
		and api.supports("player.member") and api.supports("anatomy.shape"),
		"supports the v1.5 capabilities")
	check(not api.supports("registry.mare", 2), "capability version check")
	check(not api.supports("act.progress", 2), "signal capability version check")
	check(not api.supports("not.a.capability"), "unknown capability")


func _check_docs() -> void:
	var text := FileAccess.get_file_as_string("res://mods/unfplap/docs/api.md")
	check(not text.is_empty(), "docs/api.md exists")
	for name: String in METHODS:
		check(text.contains(name), "docs mention " + name)
	for name: String in SIGNALS:
		check(text.contains(name), "docs mention signal " + name)
	for name: String in ["registry.mare", "mare.read", "profile.mare", "act.progress", "act.result",
			"act.live", "act.control", "player.member", "anatomy.shape"]:
		check(text.contains(name), "docs mention capability " + name)
	for key: String in DESCRIPTOR_KEYS:
		check(text.contains(key), "docs mention descriptor " + key)
	for key: String in DESCRIPTION_KEYS:
		check(text.contains(key), "docs mention description " + key)
	for key: String in ["act_id", "stop_reasons", "forms", "outcome"]:
		check(text.contains(key), "docs mention signal field " + key)
	check(text.contains("1.5"), "docs carry the current API version")
	check(text.contains('"id": "fluttershy"'), "the provider example uses the stable id")
	check(text.contains('"source": "softer_fluttershy"'),
		"the provider example uses the stable source")
	check(not text.contains("flustershy"), "the provider example carries no game spelling")


## The v1.5 surface: the neutral live act record, member and anatomy reads, member/anatomy
## mutations, owner-only results and the no-live-act control errors.
func _check_new_api() -> void:
	var empty_act: Dictionary = api.read_act_live()
	check(int(empty_act.get("schema", 0)) == 1 and not bool(empty_act.get("live", true))
		and int(empty_act.get("act_id", -1)) == 0, "no live act answers a neutral record")
	var openings: Dictionary = empty_act.get("openings", {})
	var member: Dictionary = empty_act.get("member", {})
	check_eq(str(openings.get("in_use", "")), "none", "the neutral record uses no opening")
	check((openings.get("vulva", Vector3.ZERO) as Vector3) == Vector3.INF
		and (openings.get("anus", Vector3.ZERO) as Vector3) == Vector3.INF
		and (openings.get("mouth", Vector3.ZERO) as Vector3) == Vector3.INF,
		"the neutral record sends INF points")
	check(not bool(member.get("shown", true)) and (member.get("tip", Vector3.ZERO) as Vector3)
		== Vector3.INF and (member.get("base", Vector3.ZERO) as Vector3) == Vector3.INF,
		"the neutral member is absent")
	check(near(float(member.get("depth_m", -1.0)), 0.0)
		and near(float(member.get("min_depth_m", -1.0)), 0.0)
		and near(float(member.get("max_depth_m", -1.0)), 0.0),
		"the neutral member depths are zero")
	check(int(api.read_act_live(9).get("act_id", 0)) == 9, "the queried act id is echoed")
	var actor := Node.new()
	root.add_child(actor)
	var result: Dictionary = api.toggle_member(actor, true)
	check(bool(result.get("ok", false)) and result.keys().size() == 2,
		"toggle_member returns only ok and errors")
	check(bool(api.set_member_throb(actor, 2.0).get("ok", false)),
		"set_member_throb forwards to the extension registry")
	check(not bool(api.toggle_member(null, true).get("ok", true)),
		"an invalid owner is refused")
	var member_now: Dictionary = api.describe_member()
	check(bool(member_now.get("available", false)) and bool(member_now.get("shown", false)),
		"describe_member reads the live player node")
	check(int(member_now.get("schema", 0)) == 1, "the member record carries its schema")
	check((member_now.get("tip", Vector3.ZERO) as Vector3).is_equal_approx(
		_stub.anon.tip), "the member tip is the node's live world tip")
	check((member_now.get("base", Vector3.ZERO) as Vector3).is_equal_approx(
		_stub.anon.base), "the member base is the node's live root")
	check((member_now.get("transform", Transform3D.IDENTITY) as Transform3D).origin.is_equal_approx(
		_stub.anon.world.origin), "the member transform is the node's live transform")
	_stub.anon.showing_now = false
	var hidden_member: Dictionary = api.describe_member()
	check(bool(hidden_member.get("available", false)) and not bool(hidden_member.get("shown", true)),
		"a hidden member stays available but is not shown")
	check((hidden_member.get("tip", Vector3.ZERO) as Vector3) == Vector3.INF
		and (hidden_member.get("base", Vector3.ZERO) as Vector3) == Vector3.INF,
		"a hidden member sends INF points")
	check(hidden_member.get("transform", null) == Transform3D.IDENTITY,
		"a hidden member sends an identity transform")
	_stub.anon.showing_now = true

	check(bool(api.set_mare_wink(actor, "flustershy", 0.5).get("ok", false)),
		"set_mare_wink normalizes the game id")
	check(near(_ext.wink_override("fluttershy"), 0.5), "the wink override reaches the stable id")
	check(bool(api.set_mare_clench(actor, "fluttershy", 0.3).get("ok", false)),
		"set_mare_clench forwards")
	check(not bool(api.set_mare_wink(actor, "fluttershy", 1.5).get("ok", true)),
		"an out-of-range wink is refused")
	check(not bool(api.set_mare_wink(actor, "", 0.5).get("ok", true)),
		"an empty mare id is refused")
	var anatomy: Dictionary = api.describe_mare_anatomy("flustershy")
	check(int(anatomy.get("schema", 0)) == 1 and str(anatomy.get("id", "")) == "fluttershy",
		"describe_mare_anatomy normalizes and carries the schema")
	check(bool(anatomy.get("available", false)), "an attached mare anatomy is available")
	check(near(float(anatomy.get("wink", -1.0)), 0.25)
		and near(float(anatomy.get("clench", -1.0)), 0.75),
		"describe_mare_anatomy reads the applied amounts")
	_stub.mare_node.available_now = false
	var absent: Dictionary = api.describe_mare_anatomy("fluttershy")
	check(not bool(absent.get("available", true)) and near(float(absent.get("wink", -1.0)), 0.0)
		and near(float(absent.get("clench", -1.0)), 0.0),
		"an absent mare anatomy sends false and zeros")
	_stub.mare_node.available_now = true

	result = api.hold_depth(actor, 4, 0.1)
	check(not bool(result.get("ok", true)) and result.keys().size() == 2,
		"hold_depth without a live act returns ok and errors only")
	result = api.release_depth(actor, 4)
	check(not bool(result.get("ok", true)) and result.keys().size() == 2,
		"release_depth without a live act returns ok and errors only")
	result = api.play_climax_face(4, 1.0)
	check(not bool(result.get("ok", true)) and result.keys().size() == 2,
		"play_climax_face without a live act returns ok and errors only")

	var act := FakeLiveAct.new()
	api._bind_act(act)
	var live: Dictionary = api.read_act_live()
	check(bool(live.get("live", false)) and int(live.get("act_id", 0)) == 21,
		"a bound live act is read by id")
	check((live.get("openings", {}) as Dictionary).get("vulva", Vector3.ZERO)
		== Vector3(1.0, 2.0, 3.0), "read_act_live carries the live openings")
	var live_member: Dictionary = live.get("member", {})
	check(bool(live_member.get("shown", false))
		and (live_member.get("tip", Vector3.ZERO) as Vector3) == Vector3(10.0, 11.0, 12.0)
		and near(float(live_member.get("depth_m", -1.0)), 0.12),
		"read_act_live carries the live member and depth")
	check(bool(api.read_act_live(21).get("live", false)), "a matching id reads the live act")
	check(not bool(api.read_act_live(22).get("live", true))
		and int(api.read_act_live(22).get("act_id", 0)) == 22,
		"a mismatched id answers the neutral record")
	check(not bool(api.hold_depth(actor, 22, 0.1).get("ok", true)),
		"control methods refuse a mismatched act id")
	result = api.hold_depth(actor, 21, -0.02)
	check(bool(result.get("ok", false)) and result.keys().size() == 2,
		"hold_depth accepts the live act and returns ok and errors only")
	check(near(_ext.held_depth(21), -0.02), "the hold reaches the extension registry")
	result = api.release_depth(actor, 21)
	check(bool(result.get("ok", false)) and result.keys().size() == 2,
		"release_depth releases the live act hold")
	check(not bool(api.play_climax_face(21, 0.0).get("ok", true)),
		"play_climax_face refuses a non-positive hold")
	result = api.play_climax_face(21, 1.5)
	check(bool(result.get("ok", false)) and result.keys().size() == 2,
		"play_climax_face queues for the live act")
	check(near(_ext.take_climax_face(21), 1.5), "the face request reaches the extension registry")
	api._unbind_act(act)
	check(not bool(api.read_act_live(21).get("live", true)),
		"unbinding ends the live act read")
	_ext.clear_act(21)
	act.free()

	root.remove_child(actor)
	actor.free()


func _check_base_description() -> void:
	var data: Dictionary = api.describe_mare("fluttershy")
	var live := C.char("fluttershy")
	var description_keys: Array = data.keys()
	description_keys.sort()
	var expected_keys: Array = DESCRIPTION_KEYS.duplicate()
	expected_keys.sort()
	check(description_keys == expected_keys, "description key surface")
	check(int(data.get("schema", 0)) == 1, "description schema")
	check(str(data.get("name", "")) == PROFILE.pony_display_name("fluttershy"),
		"built-in display name")
	check(bool(data.get("known", false)) and not bool(data.get("registered", true)),
		"a base mare is known and unregistered")
	check((data.get("sources", []) as Array).is_empty(), "no provider sources")
	check(str((data.get("preferences", {}) as Dictionary).get("intensity", ""))
		== str(live.preferences.get("intensity", "")), "built-in preference resolves")
	check((data.get("consent", {}) as Dictionary).has("public"), "consent resolves")
	check(data.get("eligible") == null, "a base mare has no eligible assertion")
	check(bool((data.get("profile", {}) as Dictionary).get("participation", {}).get("acts", false)),
		"base participation resolves to all allowed")
	var public_poses := data.get("poses", {}) as Dictionary
	var pose_keys: Array = public_poses.keys()
	pose_keys.sort()
	var expected_poses: Array = ["missionary", "standing"]
	expected_poses.sort()
	check(pose_keys == expected_poses, "the API's poses block is the public snapshot")
	check(pose_keys == CATALOG.all(), "the API's poses block is exactly CATALOG.all()")
	for internal_id: String in [CATALOG.STANDING_ORAL,
			CATALOG.BED_FACESIT]:
		check(not public_poses.has(internal_id),
			"the API never exposes the internal pose " + internal_id)
		check(not POSE_SPECS.is_public(internal_id),
			"the internal pose stays out of the public spec table: " + internal_id)
	check((data.get("placement", {}) as Dictionary).size() == PLACEMENT.KEYS.size(),
		"placement has every key")
	check(near(float((data.get("placement", {}) as Dictionary).get("tail_tilt_deg", -1.0)),
		float(live.placement.get("tail_tilt_deg", 0.0))), "placement keeps tail_tilt_deg")
	check((data.get("poses", {}) as Dictionary).has("missionary"), "pose defaults resolve")
	check(near(float(data.get("cue_gap", 0.0)), float(live.cue_gap)), "cue gap resolves")
	check(int(data.get("aftercare_min", 0)) == int(live.aftercare_min),
		"aftercare minimum resolves")
	check(near(float(data.get("smack_zone_radius", 0.0)), float(live.smack_zone_radius)),
		"smack radius resolves")


func _check_custom_mare() -> void:
	var descriptor := {
		"schema": 1,
		"id": "test_mare",
		"source": "test_pack",
		"name": "Test Mare",
		"preferences": {
			"intensity": "soft",
			"pattern": "quick",
			"touch": ["kiss"],
			"dislikes": ["smack"],
			"talk": ["praise"],
			"warmth": "slow",
			"tolerance": "strict",
			"teat_size": "large",
			"notes": "A test provider mare.",
		},
		"consent": {"public": true, "anal": true, "oral": false},
		"eligible": true,
		"profile": {"participation": {"acts": false, "anatomy": false}},
		"placement": {"tail_tilt_deg": 4.0, "dock_scale": 0.9},
		"poses": {"missionary": {"nuzzle_scale": 0.5}},
		"act_prompts": {"cue": "Custom cue {seed}"},
		"event_prompts": {"climax": "Custom climax"},
		"cue_gap": 15.0,
		"aftercare_min": 12,
		"smack_zone_radius": 0.04,
	}
	var result: Dictionary = api.register_mare(owner, descriptor)
	check(bool(result.get("ok", false)), "custom mare registers")
	check(not bool(result.get("replaced", true)), "first registration is not a replacement")
	var warnings: Array = result.get("warnings", [])
	check(warnings.size() == 2, "the retired prompt keys warn once each: %s" % str(warnings))
	check(str(warnings).contains("act_prompts: unknown key"),
		"act_prompts is an unknown key")
	check(str(warnings).contains("event_prompts: unknown key"),
		"event_prompts is an unknown key")
	check((result.get("errors", []) as Array).is_empty(), "clean descriptor has no errors")

	var data: Dictionary = api.describe_mare("test_mare")
	check(bool(data.get("known", false)) and bool(data.get("registered", false)),
		"a provider mare is known and registered")
	check(str(data.get("name", "")) == "Test Mare", "provider display name")
	check((data.get("sources", []) as Array) == ["test_pack"], "provider source")
	var preferences: Dictionary = data.get("preferences", {})
	check(str(preferences.get("intensity", "")) == "soft", "provider intensity")
	check(str(preferences.get("pattern", "")) == "quick", "provider pattern")
	check(str(preferences.get("tolerance", "")) == "strict", "provider tolerance")
	check(str(preferences.get("teat_size", "")) == "large", "provider teat size")
	check((preferences.get("touch", []) as Array).has("kiss"), "provider touch")
	check(not (preferences.get("touch", []) as Array).has("smack"), "provider touch list is exact")
	var consent: Dictionary = data.get("consent", {})
	check(bool(consent.get("public", false)), "provider public consent")
	check(bool(consent.get("anal", false)), "provider anal consent")
	check(not bool(consent.get("oral", true)), "provider oral consent")
	check(data.get("eligible") == true, "provider eligible assertion")
	var profile: Dictionary = data.get("profile", {})
	var participation: Dictionary = profile.get("participation", {})
	check(not bool(participation.get("acts", true)), "provider participation acts")
	check(not bool(participation.get("anatomy", true)), "provider participation anatomy")
	check(bool(participation.get("tail", false)), "provider participation tail defaults")
	var placement: Dictionary = data.get("placement", {})
	check(near(float(placement.get("tail_tilt_deg", 0.0)), 4.0), "provider tail tilt")
	check(near(float(placement.get("dock_scale", 1.0)), 0.9), "provider dock scale")
	check(near(float(((data.get("poses", {}) as Dictionary).get("missionary", {})
		as Dictionary).get("nuzzle_scale", 0.0)), 0.5), "provider pose value")
	check(near(float(data.get("cue_gap", 0.0)), 15.0), "provider cue gap")
	check(int(data.get("aftercare_min", 0)) == 12, "provider aftercare")
	check(near(float(data.get("smack_zone_radius", 0.0)), 0.04), "provider smack radius")

	# Re-registering the same owner replaces in place.
	descriptor["preferences"] = {"intensity": "rough"}
	var replaced: Dictionary = api.register_mare(owner, descriptor)
	check(bool(replaced.get("ok", false)) and bool(replaced.get("replaced", false)),
		"same owner re-registers")
	check(str((api.describe_mare("test_mare").get("preferences", {}) as Dictionary)
		.get("intensity", "")) == "rough", "replacement wins")
	check((api.describe_mare("test_mare").get("sources", []) as Array) == ["test_pack"],
		"replacement does not duplicate the source")

	# The player's saved difference still wins over the provider template.
	WRITE.save_preferences("test_mare", {"intensity": "firm"})
	var overridden: Dictionary = api.describe_mare("test_mare")
	check(str((overridden.get("preferences", {}) as Dictionary).get("intensity", "")) == "firm",
		"player preference wins over the provider")
	check(str(PROFILE.default_preferences("test_mare", C._read()).get("intensity", "")) == "rough",
		"the provider remains the reset default")
	WRITE.reset_preferences("test_mare")
	check(str((api.describe_mare("test_mare").get("preferences", {}) as Dictionary)
		.get("intensity", "")) == "rough", "reset returns to the provider template")

	var second: Node = Node.new()
	root.add_child(second)
	api.register_mare(second, {"id": "test_mare", "source": "second_pack",
		"preferences": {"intensity": "firm"}})
	var stacked: Dictionary = api.describe_mare("test_mare")
	check((stacked.get("sources", []) as Array) == ["test_pack", "second_pack"],
		"provider layers stack in registration order")
	check(str((stacked.get("preferences", {}) as Dictionary).get("intensity", "")) == "firm",
		"the later provider wins")
	api.unregister_mare(second, "test_mare")
	second.free()
	check((api.describe_mare("test_mare").get("sources", []) as Array) == ["test_pack"],
		"unregistering a layer reveals the one beneath")
	check(str((api.describe_mare("test_mare").get("preferences", {}) as Dictionary)
		.get("intensity", "")) == "rough", "the earlier provider returns")

	check(bool(api.unregister_mare(owner, "test_mare").get("removed", false)), "unregister removes")
	check(not bool(api.describe_mare("test_mare").get("registered", true)),
		"unregistered mare is gone")
	check(str((api.describe_mare("test_mare").get("preferences", {}) as Dictionary)
		.get("intensity", "")) == "firm", "unregistered mare falls back to the global default")


func _check_base_provider() -> void:
	# A player difference saved before the provider exists must not pin the provider's other
	# fields; only the edited key is stored.
	WRITE.save_preferences("fluttershy", {"intensity": "rough"})
	var result: Dictionary = api.register_mare(owner, {
		"id": "fluttershy",
		"source": "base_pack",
		"preferences": {"intensity": "soft", "notes": "Base pack note."},
		"placement": {"tail_tilt_deg": 3.0},
		"cue_gap": 14.0,
	})
	check(bool(result.get("ok", false)), "a base-roster provider registers")
	check(str(result.get("id", "")) == "fluttershy", "the registration reports the stable id")
	var data: Dictionary = api.describe_mare("fluttershy")
	check(str(data.get("name", "")) == PROFILE.pony_display_name("fluttershy"),
		"a provider cannot rename a base mare")
	check(bool(data.get("registered", false)), "base mare reports the provider")
	check(str((data.get("preferences", {}) as Dictionary).get("intensity", "")) == "rough",
		"an existing player edit still wins over a base provider")
	check(str((data.get("preferences", {}) as Dictionary).get("notes", "")) == "Base pack note.",
		"an unedited field takes the provider value")
	check(near(float((data.get("placement", {}) as Dictionary).get("tail_tilt_deg", 0.0)), 3.0),
		"provider overrides the shipped placement")
	check(near(float(data.get("cue_gap", 0.0)), 14.0), "provider overrides a timing value")

	WRITE.reset_preferences("fluttershy")
	check(str((api.describe_mare("fluttershy").get("preferences", {}) as Dictionary)
		.get("intensity", "")) == "soft", "reset returns to the base provider")

	# A provider may send the game's spelling; the registry stores and reports the stable id.
	var canonical: Dictionary = api.register_mare(owner, {
		"id": "flustershy",
		"source": "base_pack",
		"preferences": {"intensity": "soft", "notes": "Base pack note."},
		"placement": {"tail_tilt_deg": 3.0},
		"cue_gap": 14.0,
	})
	check(bool(canonical.get("ok", false)), "a game spelling registers")
	check(str(canonical.get("id", "")) == "fluttershy", "the registry normalizes the id")
	check(str((api.describe_mare("flustershy").get("id", ""))) == "fluttershy",
		"a read under the game spelling reports the stable id")
	check(bool(api.describe_mare("flustershy").get("registered", false)),
		"the game spelling finds the base provider")

	check(bool(api.unregister_mare(owner, "flustershy").get("removed", false)),
		"base provider unregisters under the game spelling")
	data = api.describe_mare("fluttershy")
	check(not bool(data.get("registered", true)), "base mare is unregistered")
	check(str((data.get("preferences", {}) as Dictionary).get("intensity", "")) == "firm",
		"base provider removal restores the built-in profile")
	check(near(float((data.get("placement", {}) as Dictionary).get("tail_tilt_deg", 0.0)), 0.0),
		"base provider removal restores the shipped placement")


func _check_validation() -> void:
	var bad: Dictionary = api.register_mare(owner, {"id": "bad", "source": "test",
		"preferences": {"intensity": "wrong"}})
	check(not bool(bad.get("ok", true)), "an invalid enum is rejected")
	check(not (bad.get("errors", []) as Array).is_empty(), "an invalid enum reports an error")

	bad = api.register_mare(owner, {"id": "bad_teat", "source": "test",
		"preferences": {"teat_size": "enormous"}})
	check(not bool(bad.get("ok", true)), "an invalid teat size is rejected")

	bad = api.register_mare(owner, {"id": "default", "source": "test"})
	check(not bool(bad.get("ok", true)), "a reserved id is rejected")

	var dotted: Dictionary = api.register_mare(owner, {"id": "dotted.id", "source": "test"})
	check(bool(dotted.get("ok", false)), "a dotted id registers")
	check(bool(api.describe_mare("dotted.id").get("known", false)), "a dotted id resolves")
	api.unregister_mare(owner, "dotted.id")

	bad = api.register_mare(owner, {"id": "bad_owner", "source": "test", "placement": {"scale": 0.0}})
	check(not bool(bad.get("ok", true)), "a non-positive placement scale is rejected")

	bad = api.register_mare(owner, {"id": "missing_source"})
	check(not bool(bad.get("ok", true)), "a missing source is rejected")

	bad = api.register_mare(owner, {"schema": 2, "id": "future_mare", "source": "test"})
	check(not bool(bad.get("ok", true)), "a newer descriptor schema is rejected")

	bad = api.register_mare(owner, {"id": 5, "source": "test"})
	check(not bool(bad.get("ok", true)), "a non-string id is rejected")
	bad = api.register_mare(owner, {"id": "typed_source", "source": 5})
	check(not bool(bad.get("ok", true)), "a non-string source is rejected")

	bad = api.register_mare(null, {"id": "no_owner", "source": "test"})
	check(not bool(bad.get("ok", true)), "a null owner is rejected")

	bad = api.register_mare(owner, {"id": "bad_eligible", "source": "test", "eligible": "yes"})
	check(not bool(bad.get("ok", true)), "a non-boolean eligible assertion is rejected")
	bad = api.register_mare(owner, {"id": "bad_profile", "source": "test",
		"profile": {"participation": {"acts": "yes"}}})
	check(not bool(bad.get("ok", true)), "a non-boolean participation is rejected")
	var warned_profile: Dictionary = api.register_mare(owner, {"id": "warned_profile",
		"source": "test", "profile": {"participation": {"unknown": true}}})
	check(bool(warned_profile.get("ok", false)), "an unknown participation key is a warning")
	check(not (warned_profile.get("warnings", []) as Array).is_empty(),
		"the unknown participation key is reported")
	api.unregister_mare(owner, "warned_profile")

	var warned: Dictionary = api.register_mare(owner, {"id": "warned_mare", "source": "test",
		"unknown_key": true})
	check(bool(warned.get("ok", false)), "an unknown key is a warning, not an error")
	check(not (warned.get("warnings", []) as Array).is_empty(), "the unknown key is reported")
	api.unregister_mare(owner, "warned_mare")

	# The retired prompt keys are inert: the descriptor registers, warns once per key, and the
	# mare resolves exactly as one without them.
	var prompt_mare := {"id": "inert_prompts", "source": "test"}
	var with_prompts: Dictionary = api.register_mare(owner, {
		"id": "inert_prompts", "source": "test",
		"act_prompts": {"cue": "Inert cue"}, "event_prompts": {"climax": "Inert climax"},
	})
	check(bool(with_prompts.get("ok", false)), "a descriptor with retired prompt keys registers")
	check((with_prompts.get("warnings", []) as Array).size() == 2,
		"each retired prompt key is one warning")
	var with_description: Dictionary = api.describe_mare("inert_prompts")
	check(not with_description.has("act_prompts") and not with_description.has("event_prompts"),
		"describe_mare omits the retired prompt keys")
	api.unregister_mare(owner, "inert_prompts")
	api.register_mare(owner, prompt_mare)
	check(api.describe_mare("inert_prompts") == with_description,
		"the retired prompt keys change no resolved value")
	api.unregister_mare(owner, "inert_prompts")

	# `adult` is no longer a descriptor key: it warns as unknown and never sets the assertion.
	var retired: Dictionary = api.register_mare(owner, {"id": "retired_adult", "source": "test",
		"adult": true})
	check(bool(retired.get("ok", false)), "the retired adult key is only a warning")
	check(not (retired.get("warnings", []) as Array).is_empty(),
		"the retired adult key is reported as unknown")
	check(api.describe_mare("retired_adult").get("eligible") == null,
		"the retired adult key does not set the assertion")
	api.unregister_mare(owner, "retired_adult")


func _check_deep_copies() -> void:
	var before: Dictionary = api.describe_mare("fluttershy")
	var live := C.char("fluttershy")
	before["preferences"]["intensity"] = "rough"
	before["placement"]["tail_tilt_deg"] = 9.0
	var after: Dictionary = api.describe_mare("fluttershy")
	check(str((after.get("preferences", {}) as Dictionary).get("intensity", ""))
		== str(live.preferences.get("intensity", "")),
		"a returned preference dictionary is a copy")
	check(near(float((after.get("placement", {}) as Dictionary).get("tail_tilt_deg", 0.0)),
		float(live.placement.get("tail_tilt_deg", 0.0))),
		"a returned placement dictionary is a copy")

	var unknown: Dictionary = api.describe_mare("not_a_mare")
	check(not bool(unknown.get("known", true)) and not bool(unknown.get("registered", true)),
		"an unknown id is not known")
	check((unknown.get("sources", []) as Array).is_empty(), "an unknown id has no sources")
	check((unknown.get("placement", {}) as Dictionary).size() == PLACEMENT.KEYS.size(),
		"an unknown id still gets a complete placement")


## The relays take the shared records, deliver at the end of the frame, and each callback owns an
## immutable copy.
func _check_relay() -> void:
	var progress: Array[Dictionary] = []
	var results: Array[Dictionary] = []
	var on_progress := func(data: Dictionary) -> void: progress.append(data)
	var on_result := func(data: Dictionary) -> void: results.append(data)
	api.act_progress.connect(on_progress)
	api.act_result.connect(on_result)
	var report := ACT_EVENTS.Progress.new()
	report.act_id = 7
	report.state = "Progress"
	report.climax = true
	report.climaxes = {"current": 1, "limit": 2}
	var result_report := ACT_EVENTS.Result.new()
	result_report.act_id = 7
	result_report.forms.assign(["chrysalis", "fluttershy"])
	result_report.outcome = {"romance": 2, "mood": "happy"}
	api._on_progress(report)
	api._on_result(result_report)
	check(progress.is_empty() and results.is_empty(), "the relays defer delivery")
	report.act_id = 99
	report.climaxes["current"] = 99
	result_report.forms.append("rarity")
	result_report.outcome["romance"] = -1
	await process_frame
	await process_frame
	check_size(progress, 1, "one progress delivery")
	check_size(results, 1, "one result delivery")
	var delivered: Dictionary = progress[0] if not progress.is_empty() else {}
	var delivered_result: Dictionary = results[0] if not results.is_empty() else {}
	check_eq(int(delivered.get("act_id", 0)), 7, "the progress relay keeps the emitted act id")
	check_eq(str(delivered.get("state", "")), "CLIMAX",
		"the relay exports the climax phase under its stable name")
	check(not delivered.has("climax"), "the internal climax flag stays out of the payload")
	check_eq(int((delivered.get("climaxes", {}) as Dictionary).get("current", -1)), 1,
		"the progress relay deep-copies nested data")
	check_eq((delivered_result.get("forms", []) as Array).size(), 2,
		"the result relay deep-copies its array")
	check_eq(int((delivered_result.get("outcome", {}) as Dictionary).get("romance", 0)), 2,
		"the result relay deep-copies its outcome")
	check_eq(str(api._export_state("Start", false)), "POSING_IN", "the start keeps its old name")
	check_eq(str(api._export_state("Progress", false)), "ACTIVE", "the live act keeps ACTIVE")
	check_eq(str(api._export_state("Progress", true)), "CLIMAX", "the climax keeps CLIMAX")
	check_eq(str(api._export_state("Afterglow", false)), "AFTERGLOW",
		"the afterglow keeps AFTERGLOW")
	check_eq(str(api._export_state("Finish(COMPLETED)", false)), "RESTORE",
		"the teardown keeps RESTORE")
	check_eq(str(api._export_state("IDLE", false)), "IDLE", "no act stays IDLE")
	api.act_progress.disconnect(on_progress)
	api.act_result.disconnect(on_result)


## The entry connects each act to the API and never disconnects: the engine drops both connections
## when the act is freed, so the API keeps no incoming edge to a dead node.
func _check_act_connections() -> void:
	var act := StandInAct.new()
	root.add_child(act)
	var before := api.get_incoming_connections().size()
	act.progress.connect(api._on_progress)
	act.result.connect(api._on_result)
	check_eq(api.get_incoming_connections().size(), before + 2,
		"the entry's two connections land on the API")
	root.remove_child(act)
	act.free()
	await process_frame
	await process_frame
	check(not is_instance_valid(act), "a freed act has no connection keeping it alive")
	check_eq(api.get_incoming_connections().size(), before,
		"freeing the act drops both API connections")


func _check_owner_cleanup() -> void:
	var temp: Node = Node.new()
	temp.name = "TempProvider"
	root.add_child(temp)
	var result: Dictionary = api.register_mare(temp, {"id": "temp_mare", "source": "temp"})
	check(bool(result.get("ok", false)), "temporary owner registers")
	check(bool(api.describe_mare("temp_mare").get("registered", false)),
		"temporary mare is registered")
	temp.free()
	await process_frame
	check(not bool(api.describe_mare("temp_mare").get("registered", true)),
		"freeing the owner unregisters her mare")
