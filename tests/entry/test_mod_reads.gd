extends "res://mods/unfplap/tests/support/suite.gd"
## The registry's stable rows and the two version readers built on them: the cross-mod contract
## reports the row's declared version and the perf lab's report does the same.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/entry/test_mod_reads.gd

const API := preload("res://mods/unfplap/api.gd")
const LAB_PERF := preload("res://mods/unfplap/tools/lab_perf.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")


## The game's registry autoload: the stable pack rows, one API number and the active switch.
class FakeModsHost extends Node:
	var rows: Array[Dictionary] = []
	var api := 1
	var active_ids: Array = ["unfplap"]

	func pack_rows() -> Array[Dictionary]:
		return rows

	func is_active(id: String) -> bool:
		return active_ids.has(id)

	func api_of(id: String) -> int:
		return api if id == "unfplap" else 0


var _host: FakeModsHost
var _real_mods: Node
var _api: Node


func before() -> void:
	_real_mods = root.get_node_or_null("Mods")
	if _real_mods != null:
		_real_mods.name = "ModsTestHidden"
	_host = FakeModsHost.new()
	_host.name = "Mods"
	root.add_child(_host)
	_api = API.new()
	root.add_child(_api)


func teardown() -> void:
	if is_instance_valid(_api):
		root.remove_child(_api)
		_api.free()
	if is_instance_valid(_host):
		root.remove_child(_host)
		_host.free()
	if is_instance_valid(_real_mods):
		_real_mods.name = "Mods"


func run() -> void:
	_check_declared_version()
	_check_pack_version()
	_check_missing_row()
	if failures == 0:
		print("MOD_READS_PASS")
	finish()


## The mod.json version wins over the pack's own version.
func _check_declared_version() -> void:
	_host.rows = [{"ids": ["unfplap"], "version": "9.9.9", "mounted": true,
		"declared": {"unfplap": {"version": "0.8.0-test"}}}]
	check_eq(WORLD.mods().version_of("unfplap"), "0.8.0-test",
		"the view reads the declared mod version")
	check_eq(_api.contract().get("mod_version", ""), "0.8.0-test",
		"the cross-mod contract reports the declared version")
	check_eq(LAB_PERF._mod_version(), "0.8.0-test",
		"the perf lab reports the declared version")
	check(WORLD.mods().pack_rows().get_typed_builtin() == TYPE_DICTIONARY,
		"the view copies the stable rows into a typed array")


## A pack with no declared block still reports its pack version.
func _check_pack_version() -> void:
	_host.rows = [{"ids": ["unfplap"], "version": "7.0.0", "mounted": true, "declared": {}}]
	check_eq(WORLD.mods().version_of("unfplap"), "7.0.0",
		"a pack without a declared block reports its pack version")
	check_eq(_api.contract().get("mod_version", ""), "7.0.0",
		"the contract follows the pack-version fallback")
	check_eq(LAB_PERF._mod_version(), "7.0.0", "the lab follows the pack-version fallback")


## No row for the mod answers one empty string, never a stale version.
func _check_missing_row() -> void:
	_host.rows = []
	check_empty(WORLD.mods().version_of("unfplap"), "a missing row names no version")
	check_empty(str(_api.contract().get("mod_version", "")), "the contract reports no version")
	check_empty(LAB_PERF._mod_version(), "the lab reports no version")
