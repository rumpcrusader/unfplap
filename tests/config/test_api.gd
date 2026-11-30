extends "res://mods/unfplap/tests/support/suite.gd"
## The config facade contract: the boot load, the one write funnel and its coercion, the two live
## controls and the base-game accessors.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_api.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const GAME := preload("res://mods/unfplap/config/game.gd")

var original := {}
## The debug switch change signal's listener: the values it was handed, in order.
var debug_values: Array[bool] = []
## The two Perf output halves' listeners: the values they were handed, in order.
var perf_log_values: Array[bool] = []
var perf_view_values: Array[bool] = []


func _on_debug_mode(enabled: bool) -> void:
	debug_values.append(enabled)


func _on_perf_enabled(enabled: bool) -> void:
	perf_log_values.append(enabled)


func _on_perf_view_enabled(enabled: bool) -> void:
	perf_view_values.append(enabled)


## A settings page stand-in: the three private calls the settings tab makes and its redraw count.
class FakeSettingsPage extends Node:
	var redraws := 0
	var last_callback := Callable()

	func _button(parent: Node, text: String, callback: Callable) -> Button:
		last_callback = callback
		var button := Button.new()
		button.text = text
		if parent != null:
			parent.add_child(button)
		return button

	func _icon_texture(_kind: String) -> Texture2D:
		var image := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		image.fill(Color.WHITE)
		return ImageTexture.create_from_image(image)

	func _redraw() -> void:
		redraws += 1


## A menu icon stand-in with the one field the settings tab writes.
class FakeIcon extends Control:
	var kind := ""


## A mods host stand-in with the one folder call the settings file path makes.
class FakeMods extends Node:
	func data_folder(id: String) -> String:
		return "user://mods/data/%s" % id


## A settings autoload stand-in with the values the accessors read.
class FakeSettings extends Node:
	func get_value(key: String) -> Variant:
		match key:
			"ponies/size":
				return "mounting"
			"access/speech_text":
				return "caption"
		return null

	func anon_height_scale() -> float:
		return 1.3

	func tts_enabled() -> bool:
		return true

func run() -> void:
	_check_load()
	_check_write_round_trip()
	_check_coercion()
	_check_live_controls()
	_check_debug_signal()
	_check_perf_signals()
	_check_api_names()
	_check_base_game_access()
	if failures == 0:
		print("CONFIG_API_PASS")
	finish()


## The player file loads eagerly and reports the shipped document's health.
func _check_load() -> void:
	check(C.load(), "the shipped defaults document loads")
	check(not C._read().is_empty(), "the player file is merged at load")


## A write persists through the file, and the flat cache rebuilds with it.
func _check_write_round_trip() -> void:
	var before := C.radius
	C._set_value("radius", 0.31)
	check(near(C.radius, 0.31), "a write reads back")
	C._reload()
	check(near(C.radius, 0.31), "a write survives a reload")
	C._set_value("radius", before)
	check(near(C.radius, before), "the original value is restored")


## Bounds, choices and lists are enforced at the setter, and debug numbers are not clamped.
func _check_coercion() -> void:
	original["pixels"] = C.pixels_per_cm
	C._set_value("pixels_per_cm", 5000.0)
	check(near(C.pixels_per_cm, 400.0), "a player number clamps high")
	C._set_value("pixels_per_cm", -5.0)
	check(near(C.pixels_per_cm, 20.0), "a player number clamps low")
	C._set_value("pixels_per_cm", float(original["pixels"]))

	original["radius"] = C.radius
	C._set_value("radius", -5.0)
	check(near(C.radius, -5.0), "a debug number is never clamped")
	C._set_value("radius", float(original["radius"]))

	original["tail_y"] = C.tail_y
	C._set_value("tail_y", 500.0)
	check(near(C.tail_y, 500.0), "the default tail Y is never clamped")
	C._set_value("tail_y", -500.0)
	check(near(C.tail_y, -500.0), "a negative default tail Y is kept")
	C._set_value("tail_y", float(original["tail_y"]))

	original["orientation"] = C.orientation
	C._set_value("orientation", "sideways")
	check(C.orientation == str(original["orientation"]),
		"an unknown choice is ignored")
	C._set_value("orientation", "down")
	check(C.orientation == "down", "a known choice is stored")
	C._set_value("orientation", str(original["orientation"]))

	original["ignore"] = C.ignore
	C._set_value("ignore", ["tail", "nonsense"])
	check(C.ignore == ["tail"], "a list keeps only its options")
	C._set_value("ignore", original["ignore"] as Array)

	original["travel"] = C.travel
	C._set_value("travel", NAN)
	check(near(C.travel, float(C._decl("travel").default)),
		"a non-finite number falls back to the default")
	C._set_value("travel", float(original["travel"]))


## The two accepted live controls write through the same funnel and nothing else does.
func _check_live_controls() -> void:
	var target := C.edit_target
	C.select_placement_target("default")
	check(C.edit_target == "default", "the placement pill writes the edit target")
	C.select_placement_target(target)
	check(C.edit_target == target, "the placement pill restores the edit target")
	var curve := C.curve
	C.set_auto_shape("hold")
	check(C.curve == "hold", "the live shape control stores the waveform")
	C.set_auto_shape(curve)
	check(C.curve == curve, "the live shape control restores the waveform")


## The debug switch's own signal fires only when the stored value actually changes.
func _check_debug_signal() -> void:
	var was_debug := C.debug_mode
	debug_values.clear()
	C.debug_mode_changed.connect(_on_debug_mode)
	C._set_value("debug_mode", was_debug)
	C._set_value("debug_mode", was_debug)
	check(debug_values.is_empty(), "a write of the same value is silent")
	var changed := not was_debug
	C._set_value("debug_mode", changed)
	check_eq(debug_values, [changed], "a change emits the new value once")
	C._set_value("debug_mode", was_debug)
	check_eq(debug_values, [changed, was_debug], "the restore emits the original value")
	C.debug_mode_changed.disconnect(_on_debug_mode)
	check_eq(C.debug_mode, was_debug, "the debug switch is left as it was")


## Each Perf output half fires only when its own derived value changes.
func _check_perf_signals() -> void:
	var original_mode := C.perf_mode
	C._set_value("perf_mode", "none")
	perf_log_values.clear()
	perf_view_values.clear()
	C.perf_enabled.connect(_on_perf_enabled)
	C.perf_view_enabled.connect(_on_perf_view_enabled)
	C._set_value("perf_mode", "none")
	check(perf_log_values.is_empty() and perf_view_values.is_empty(),
		"a repeated None stays silent")
	C._set_value("perf_mode", "log")
	check_eq(perf_log_values, [true], "Log emits the console half once")
	C._set_value("perf_mode", "both")
	check_eq(perf_view_values, [true], "Both emits the panel half once")
	C._set_value("perf_mode", "show")
	check_eq(perf_log_values, [true, false], "Show turns the console half off")
	C._set_value("perf_mode", "none")
	check_eq(perf_view_values, [true, false], "None turns the panel half off")
	C.perf_enabled.disconnect(_on_perf_enabled)
	C.perf_view_enabled.disconnect(_on_perf_view_enabled)
	C._set_value("perf_mode", original_mode)
	check_eq(C.perf_mode, original_mode, "the perf output pill is left as it was")


## A script constant resolves a built-in before a same-named static function, so an API name that
## exists on Script/GDScript would silently call the built-in instead of ours.
func _check_api_names() -> void:
	var names := ["all_settings", "by_name", "by_path", "tab_settings", "groups",
		"get_value_at", "set_value_at", "default_at", "apply_live",
		"on_changed", "off_changed", "notify", "listener_count",
		"section_open", "set_section_open", "flag", "num", "choice", "list", "data", "defaults",
		"load_settings", "reload_file",
		"preferences", "pose", "template_for", "get_bool", "set_bool",
		"get_num", "set_num", "get_choice", "set_choice", "get_list", "set_list", "build",
		"build_actions", "build_integrations"]
	var clashes: Array = []
	for name: String in names:
		if ClassDB.class_has_method("GDScript", name):
			clashes.append(name)
	check(clashes.is_empty(), "no settings API name shadows a Script built-in: %s" % str(clashes))


## The base-game accessors answer the settings page and the mods host without a raw call.
func _check_base_game_access() -> void:
	var page := FakeSettingsPage.new()
	var parent := VBoxContainer.new()
	var button := GAME.settings_page_button(page, parent, "Unfplap")
	check(button != null and button.text == "Unfplap",
		"the settings page builds its tab button")
	check(page.last_callback.is_valid(), "the page's builder gets a live handler")
	var icon := GAME.settings_page_icon(page, "heart")
	check(icon != null, "the settings page answers its icon texture")
	GAME.settings_page_redraw(page)
	check(page.redraws == 1, "the settings page redraws once")
	var menu_icon := FakeIcon.new()
	GAME.set_menu_icon_kind(menu_icon, "heart")
	check(menu_icon.kind == "heart", "the menu icon takes its kind")
	var picker := GAME.menu_picker()
	check(picker is Control, "the menu's in-page dropdown is built for a page")
	if picker is Control:
		(picker as Control).free()
	check(GAME.settings_page_button(null, parent, "Unfplap") == null,
		"an absent settings page has no button")
	check(GAME.settings_page_icon(null, "heart") == null,
		"an absent settings page has no icon")
	GAME.settings_page_redraw(null)
	var plain := Node.new()
	check(GAME.settings_page_button(plain, parent, "Unfplap") == null,
		"a page without the builder has no button")
	check(GAME.settings_page_icon(plain, "heart") == null,
		"a page without the texture op has no icon")
	GAME.settings_page_redraw(plain)
	GAME.set_menu_icon_kind(null, "heart")
	var mods := FakeMods.new()
	check(GAME.mods_data_folder(mods, "unfplap") == "user://mods/data/unfplap",
		"the mods host answers its data folder")
	check(GAME.mods_data_folder(null, "unfplap") == "",
		"an absent mods host has no folder")
	check(GAME.mods_data_folder(plain, "unfplap") == "",
		"a host without the folder op has no folder")
	var settings := FakeSettings.new()
	var saved := C._game_settings
	C._game_settings = settings
	C._refresh_game()
	check(C.pony_size == "mounting",
		"the size preset reads the game setting through the accessor")
	check(C.caption_mode == "caption",
		"the caption mode reads the game setting through the accessor")
	check(is_equal_approx(C.anon_height_scale, 1.3),
		"the Anon height scale reads the game setting through the accessor")
	check(C.tts_enabled, "the TTS switch reads the game setting through the accessor")
	C._game_settings = plain
	C._refresh_game()
	check(is_equal_approx(C.anon_height_scale, 1.0),
		"a settings node without the height answers the ordinary 1.0")
	check(not C.tts_enabled, "a settings node without the switch answers TTS off")
	C._game_settings = saved
	page.free()
	parent.free()
	menu_icon.free()
	plain.free()
	mods.free()
	settings.free()
