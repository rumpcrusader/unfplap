extends "res://mods/unfplap/tests/support/suite.gd"
## The provider layers: registration, replacement, stacking, owner teardown and the merged read.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_providers.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")

var _owner: Node


func run() -> void:
	_owner = Node.new()
	_owner.name = "ProviderOwner"
	root.add_child(_owner)
	C.reset_providers()
	_check_registration()
	_check_stacking()
	_check_owner_teardown()
	_check_validation()
	C.reset_providers()
	_owner.free()
	if failures == 0:
		print("CONFIG_PROVIDERS_PASS")
	finish()


func _check_registration() -> void:
	var before := C.provider_revision
	var result := C.register_provider(_owner, {
		"id": "layer_mare", "source": "pack_a",
		"preferences": {"intensity": "soft", "notes": "From the pack."},
		"placement": {"tail_y": 0.09},
		"cue_gap": 15.0,
	})
	check(result.ok, "a valid descriptor registers")
	check(not result.replaced, "the first layer is not a replacement")
	check(C.provider_revision > before, "a layer change bumps the provider era")
	var record := C.char("layer_mare")
	check(record.known, "a provider mare is known")
	check(record.sources == ["pack_a"], "the source is reported")
	check(record.preferences.str_value("intensity", "") == "soft", "the preference layer applies")
	check(near(record.cue_gap, 15.0), "the timing layer applies")
	check(near(record.placement.raw().get("tail_y", 0.0), 0.09), "the placement layer applies")
	# The same owner replaces its own layer in place.
	var replaced := C.register_provider(_owner, {"id": "layer_mare", "source": "pack_a",
		"preferences": {"intensity": "rough"}})
	check(replaced.ok and replaced.replaced, "the same owner replaces its layer")
	check(C.char("layer_mare").preferences.str_value("intensity", "") == "rough",
		"the replacement wins")
	check(C.char("layer_mare").sources == ["pack_a"], "the source is not duplicated")


func _check_stacking() -> void:
	var second := Node.new()
	second.name = "SecondOwner"
	root.add_child(second)
	C.register_provider(second, {"id": "layer_mare", "source": "pack_b",
		"preferences": {"intensity": "firm"}})
	var record := C.char("layer_mare")
	check(record.sources == ["pack_a", "pack_b"], "layers stack in registration order")
	check(record.preferences.str_value("intensity", "") == "firm", "the later layer wins")
	C.unregister_provider(second.get_instance_id(), "layer_mare")
	check(C.char("layer_mare").sources == ["pack_a"], "removing a layer reveals the one beneath")
	second.free()


func _check_owner_teardown() -> void:
	var temp := Node.new()
	temp.name = "TempOwner"
	root.add_child(temp)
	C.register_provider(temp, {"id": "temp_mare", "source": "temp_pack"})
	var owner_id := temp.get_instance_id()
	check(C.char("temp_mare").known, "the temporary layer registers")
	check(C.unregister_owner(owner_id) == 1, "the owner teardown removes its layers")
	check(not C.char("temp_mare").known, "the removed layer is gone")
	check(C.unregister_owner(owner_id) == 0, "a second teardown removes nothing")
	temp.free()


func _check_validation() -> void:
	var reserved := C.register_provider(_owner, {"id": "default", "source": "bad"})
	check(not reserved.ok, "a reserved id is refused")
	var missing := C.register_provider(_owner, {"id": "no_source"})
	check(not missing.ok, "a missing source is refused")
	var enum_error := C.register_provider(_owner, {"id": "bad_enum", "source": "bad",
		"preferences": {"intensity": "wrong"}})
	check(not enum_error.ok, "an invalid enum is refused")
	var unknown := C.register_provider(_owner, {"id": "warned", "source": "bad",
		"unknown_key": true})
	check(unknown.ok and not unknown.warnings.is_empty(), "an unknown key is only a warning")
	C.unregister_provider(_owner.get_instance_id(), "warned")
