extends "res://mods/unfplap/tests/support/suite.gd"
## The optional-pack gate and its pins: each bridge runs only while its pack is active at a
## readable version no older than the one it was built against, and a newer pack keeps working.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/integrations/test_gate.gd

const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
const PANTYHOSE := preload("res://mods/unfplap/integrations/pantyhose.gd")
const LIVELY_MANES_AND_TAILS := preload("res://mods/unfplap/integrations/lively_manes_and_tails.gd")
const CHANGELINGS := preload("res://mods/unfplap/integrations/changelings.gd")
const IDLE_STRETCH := preload("res://mods/unfplap/debug/idle_stretch.gd")
const INTEGRATIONS_CATALOG := preload("res://mods/unfplap/config/catalog/integrations.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")


## The game's registry autoload: one installed pack, its version and its active switch.
class FakeModsHost extends Node:
	var id := ""
	var version := ""
	var active := false

	func pack_rows() -> Array[Dictionary]:
		if version.is_empty():
			return []
		return [{"ids": [id], "version": version, "mounted": true,
			"declared": {id: {"version": version}}}]

	func is_active(query: String) -> bool:
		return active and query == id

	func api_of(query: String) -> int:
		return 1 if query == id else 0


var _host: FakeModsHost
var _real_mods: Node


func before() -> void:
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = FakeModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)


func teardown() -> void:
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"


func run() -> void:
	_check_pins()
	_check_kissing()
	_check_pantyhose()
	_check_lively_manes_and_tails()
	_check_changelings()
	_check_idle_life()
	if failures == 0:
		print("INTEGRATIONS_GATE_PASS")
	finish()


func _install(id: String, version: String, active := true) -> void:
	_host.id = id
	_host.version = version
	_host.active = active


## The catalog pins and the bridge constants are one decision; a drift must fail here.
func _check_pins() -> void:
	var versions: Dictionary = {}
	for entry: Dictionary in INTEGRATIONS_CATALOG.all():
		versions[str(entry.get("mod_id", ""))] = str(entry.get("verified_version", ""))
	check_eq(str(versions.get("kissing", "")), KISSING.VERIFIED_VERSION,
		"the Kissing catalog pin matches the bridge")
	check_eq(str(versions.get("pantyhose", "")), PANTYHOSE.VERIFIED_VERSION,
		"the Pantyhose catalog pin matches the adapter")
	check_eq(str(versions.get("lively_manes_and_tails", "")),
		LIVELY_MANES_AND_TAILS.VERIFIED_VERSION,
		"the Lively Manes and Tails catalog pin matches the bridge")
	check_eq(KISSING.VERIFIED_VERSION, "1.2.18", "the Kissing pin is the verified build")
	check_eq(PANTYHOSE.VERIFIED_VERSION, "0.1.2", "the Pantyhose pin is the verified build")
	check_eq(LIVELY_MANES_AND_TAILS.VERIFIED_VERSION, "2.0.0",
		"the Lively Manes and Tails pin is the verified build")
	check_eq(CHANGELINGS.VERIFIED_VERSION, "0.2.12",
		"the body-change provider names its verified build")
	check_eq(IDLE_STRETCH.VERIFIED_VERSION, "1.5.1", "the Idle Life pin is the verified build")


func _check_kissing() -> void:
	_install("kissing", "1.2.17")
	check(not KISSING.compatible(), "an older Kissing pack stays off")
	_install("kissing", "1.2.18")
	check(KISSING.compatible(), "the verified Kissing pack runs")
	_install("kissing", "1.2.19")
	check(KISSING.compatible(), "a newer Kissing pack keeps running")
	_install("kissing", "1.2.18", false)
	check(not KISSING.compatible(), "a switched-off Kissing pack stays off")
	_install("kissing", "")
	check(not KISSING.compatible(), "a Kissing pack with no readable version stays off")
	_install("kissing", "dev")
	check(not KISSING.compatible(), "a Kissing pack with an unreadable version stays off")


func _check_pantyhose() -> void:
	check_eq(_pantyhose_gate("0.1.1"), false, "an older Pantyhose pack stays off")
	check_eq(_pantyhose_gate("0.1.2"), true, "the verified Pantyhose pack runs")
	check_eq(_pantyhose_gate("0.1.3"), true, "a newer Pantyhose pack keeps running")
	check_eq(_pantyhose_gate("0.1.2", false), false, "a switched-off Pantyhose pack stays off")
	check_eq(_pantyhose_gate(""), false, "a Pantyhose pack with no readable version stays off")
	check_eq(_pantyhose_gate("dev"), false, "a Pantyhose pack with an unreadable version stays off")


## One adapter instance per case: the readable version is cached once while the pack is active.
func _pantyhose_gate(version: String, active := true) -> bool:
	_install("pantyhose", version, active)
	var adapter := PANTYHOSE.new()
	adapter.setup()
	var open := adapter.compatible()
	adapter.shutdown()
	adapter.free()
	return open


func _check_lively_manes_and_tails() -> void:
	_install("lively_manes_and_tails", "1.9.9")
	check(not LIVELY_MANES_AND_TAILS.compatible(), "an older Lively pack stays off")
	_install("lively_manes_and_tails", "2.0.0")
	check(LIVELY_MANES_AND_TAILS.compatible(), "the verified Lively pack runs")
	_install("lively_manes_and_tails", "2.0.1")
	check(LIVELY_MANES_AND_TAILS.compatible(), "a newer Lively pack keeps running")
	_install("lively_manes_and_tails", "2.0.0", false)
	check(not LIVELY_MANES_AND_TAILS.compatible(), "a switched-off Lively pack stays off")
	_install("lively_manes_and_tails", "")
	check(not LIVELY_MANES_AND_TAILS.compatible(),
		"a Lively pack with no readable version stays off")
	_install("lively_manes_and_tails", "dev")
	check(not LIVELY_MANES_AND_TAILS.compatible(),
		"a Lively pack with an unreadable version stays off")


func _check_changelings() -> void:
	check_eq(_changelings_gate("0.2.11"), false, "an older changelings pack stays off")
	check_eq(_changelings_gate("0.2.12"), true, "the verified changelings pack runs")
	check_eq(_changelings_gate("0.2.13"), true, "a newer changelings pack keeps running")
	check_eq(_changelings_gate("0.2.12", false), false,
		"a switched-off changelings pack stays off")
	check_eq(_changelings_gate(""), false,
		"a changelings pack with no readable version stays off")
	check_eq(_changelings_gate("dev"), false,
		"a changelings pack with an unreadable version stays off")


func _changelings_gate(version: String, active := true) -> bool:
	_install("changelings", version, active)
	var adapter := CHANGELINGS.new()
	adapter.setup()
	var open := adapter.active()
	adapter.shutdown()
	adapter.free()
	return open


func _check_idle_life() -> void:
	_install("idle_life", "1.4.2")
	check(not IDLE_STRETCH.compatible(), "an older Idle Life pack stays unbound")
	_install("idle_life", "1.5.1")
	check(IDLE_STRETCH.compatible(), "the verified Idle Life pack binds")
	_install("idle_life", "1.5.2")
	check(IDLE_STRETCH.compatible(), "a newer Idle Life pack binds")
	_install("idle_life", "1.5.1", false)
	check(not IDLE_STRETCH.compatible(), "a switched-off Idle Life pack stays unbound")
	_install("idle_life", "")
	check(not IDLE_STRETCH.compatible(),
		"an Idle Life pack with no readable version stays unbound")
	_install("idle_life", "dev")
	check(not IDLE_STRETCH.compatible(),
		"an Idle Life pack with an unreadable version stays unbound")
