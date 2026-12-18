extends "res://mods/unfplap/tests/support/suite.gd"
## The provider layers: registration, replacement, stacking, owner teardown and the merged read.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_providers.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const PLACEMENT_CHAIN := preload("res://mods/unfplap/config/placement.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")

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
	_check_player_precedence()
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
	check(str(record.preferences.get("intensity", "")) == "soft", "the preference layer applies")
	check(near(record.cue_gap, 15.0), "the timing layer applies")
	check(near(float(record.placement.get("tail_y", 0.0)), 0.09), "the placement layer applies")
	# The same owner replaces its own layer in place.
	var replaced := C.register_provider(_owner, {"id": "layer_mare", "source": "pack_a",
		"preferences": {"intensity": "rough"}})
	check(replaced.ok and replaced.replaced, "the same owner replaces its layer")
	check(str(C.char("layer_mare").preferences.get("intensity", "")) == "rough",
		"the replacement wins")
	check(C.char("layer_mare").sources == ["pack_a"], "the source is not duplicated")

	# A provider may name the game's spelling; the layer and its reported id are the stable id.
	var alias := C.register_provider(_owner, {"id": "charity", "source": "alias_pack",
		"preferences": {"intensity": "soft"}})
	check(alias.ok and alias.id == "rarity", "a game spelling registers under the stable id")
	check(C.char("rarity").sources == ["alias_pack"],
		"the stable id finds the alias layer")
	check(C.unregister_provider(_owner.get_instance_id(), "charity"),
		"a game spelling unregisters the stable layer")
	check(not PROVIDERS.has("rarity"), "the alias layer is gone")


func _check_stacking() -> void:
	var second := Node.new()
	second.name = "SecondOwner"
	root.add_child(second)
	C.register_provider(second, {"id": "layer_mare", "source": "pack_b",
		"preferences": {"intensity": "firm"}})
	var record := C.char("layer_mare")
	check(record.sources == ["pack_a", "pack_b"], "layers stack in registration order")
	check(str(record.preferences.get("intensity", "")) == "firm", "the later layer wins")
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


## The placement read one character record uses.
func _placement_for(id: String) -> Callable:
	return func(fit_id: String) -> Dictionary: return C.char(id).placement_for(fit_id)


## A cross-mod provider layer wins over the catalog and the global default, and the player's sparse
## override wins per field. Unregistering restores the catalog/global values.
func _check_player_precedence() -> void:
	var id := "provider_precedence_mare"
	PROVIDERS.reset()
	var base := SHIPPED_DATA.characters_block("default")
	var registered := PROVIDERS.register(1,
		PROVIDERS.Descriptor.from_dict({
			"id": id,
			"source": "precedence_test",
			"preferences": {"intensity": "rough", "notes": "Provider note."},
			"poses": {"standing": {"bow": 9.0}},
			"placement": {"tail_y": 0.09},
		}))
	check(registered.ok, "the precedence provider registers")

	var profile := PROFILE.profile_for(base, {}, id, _placement_for(id))
	check(str(profile.preferences.get("intensity", "")) == "rough",
		"the provider preference beats the global default")
	var standing: Dictionary = (PROFILE.template_for(id, C._read()).get("poses", {}) as Dictionary).get(
		"standing", {})
	check(near(float(standing.get("bow", 0.0)), 9.0),
		"the provider pose beats the catalog pose")
	check(near(float(C.char(id).placement_for("").get("tail_y", 0.0)), 0.09),
		"the provider placement beats the global default")

	# The player's edit wins for the field it changed, and only that field.
	WRITE.save_preferences(id, {"intensity": "soft", "warmth": "slow"})
	var live_characters: Dictionary = C._read().get("characters", {})
	var characters := live_characters
	var player := PROFILE.profile_for(base, characters, id, _placement_for(id))
	check(str(player.preferences.get("intensity", "")) == "soft",
		"a player preference beats the provider")
	check(str(player.preferences.get("notes", "")) == "Provider note.",
		"the provider preference survives the player's edit")

	var placed := C.char(id).placement_for("")
	placed["tail_y"] = 0.11
	PLACEMENT_CHAIN.save(C, id, placed)
	check(near(float(C.char(id).placement_for("").get("tail_y", 0.0)), 0.11),
		"a player placement beats the provider")

	PROVIDERS.unregister(1, id)
	check(near(float(C.char(id).placement_for("").get("tail_y", 0.0)), 0.11),
		"the player placement survives the provider leaving")
	PLACEMENT_CHAIN.save(C, id, PLACEMENT_CHAIN.default_for(C, id, ""))
	check(not C.char(id).has_placement_override(""),
		"removing the player placement returns to the global default")
	var restored := PROFILE.profile_for(base, characters, id, _placement_for(id))
	check(str(restored.preferences.get("intensity", "")) == "soft",
		"the player preference survives the provider leaving")
	check(str(restored.preferences.get("notes", ""))
		== str((base.get("preferences", {}) as Dictionary).get("notes", "")),
		"the provider note falls back to the global default")
	var restored_standing: Dictionary = (PROFILE.template_for(id, C._read()).get("poses", {}) as Dictionary).get(
		"standing", {})
	var base_standing: Dictionary = (base.get("poses", {}) as Dictionary).get("standing", {})
	check(near(float(restored_standing.get("bow", 0.0)), float(base_standing.get("bow", 0.0))),
		"the provider pose falls back to the catalog")

	WRITE.reset_preferences(id)
	PROVIDERS.reset()
