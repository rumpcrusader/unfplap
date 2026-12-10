extends "res://mods/unfplap/tests/support/suite.gd"
## The config page: the hand-built rows, the Debug block, the section state and the characters
## form. The catalogue's own rules are `test_catalog.gd`. The old "Clear offer cooldown" debug
## action was removed with the initiation service; `MareInitiator` owns pacing now.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_ui.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const SETTINGS_UI := preload("res://mods/unfplap/config/ui/page.gd")
const KEY_CAPTURE := preload("res://mods/unfplap/config/ui/key_capture.gd")
const INTEGRATIONS_UI := preload("res://mods/unfplap/config/ui/integrations.gd")
const CHARACTERS_UI := preload("res://mods/unfplap/config/ui/characters.gd")
const DEBUG_UI := preload("res://mods/unfplap/debug/ui.gd")
const TABLE := preload("res://mods/unfplap/debug/table.gd")
const INTEGRATIONS_CATALOG := preload("res://mods/unfplap/config/catalog/integrations.gd")


## A debug target that reports an installed shape source, so the gated form buttons draw.
class ShapeTarget extends Node:
	func shape_source_active() -> bool:
		return true


## The native pages the injected tab hides. The Mods warning card is the one outside the scroll.
class FakeNativePage extends Node:
	var _scroll := Control.new()
	var provider := Control.new()
	var prompts := Control.new()
	var feedback_notes := Control.new()
	var controls_map := Control.new()
	var _mods_warning := Control.new()

	func _init() -> void:
		for control: Control in [_scroll, provider, prompts, feedback_notes, controls_map, _mods_warning]:
			add_child(control)


func run() -> void:
	_check_act_key()
	_check_sections()
	_check_general_tail()
	_check_panels()
	_check_pose_tab_visibility()
	_check_anatomy_gate()
	_check_form_gate()
	_check_integrations_panel()
	_check_section_folding()
	_check_characters_form()
	_check_native_pages_hidden()
	if failures == 0:
		print("CONFIG_UI_PASS")
	finish()


## The Unfplap tab hides every native page, the game's Mods warning card included; showing the
## native pages brings them all back together.
func _check_native_pages_hidden() -> void:
	var page := FakeNativePage.new()
	SETTINGS_UI._set_native_settings_visible(page, false)
	check(not page._scroll.visible and not page.provider.visible and not page.prompts.visible \
		and not page.feedback_notes.visible and not page.controls_map.visible \
		and not page._mods_warning.visible, "the unfplap tab hides every native page")
	SETTINGS_UI._set_native_settings_visible(page, true)
	check(page._scroll.visible and page._mods_warning.visible, "native pages come back together")
	page.free()


## The page context the service builds for a bound page.
func _context() -> Dictionary:
	return C._ui_context(Callable())


## The declaration behind a dotted path, for a test that names a path rather than a member.
func _decl_by_path(path: String) -> TYPES.Declaration:
	for setting: TYPES.Declaration in C._decl_order:
		if setting.path == path:
			return setting
	return null


## One tab's declarations, in page order.
func _decls_in(tab: String) -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in C._decl_order:
		if setting.tab == tab:
			out.append(setting)
	return out


## The act key is a hidden physical-key setting; the General row captures any key.
func _check_act_key() -> void:
	var before := int(C.act_key)
	check(bool(C._decl("act_key").hidden), "the act key is drawn by the hand-built capture row")
	C._set_value("act_key", float(KEY_F))
	check(int(C.act_key) == KEY_F, "a captured key is stored")
	C._reload()
	check(int(C.act_key) == KEY_F, "a captured key survives a reload")
	var list := VBoxContainer.new()
	SETTINGS_UI.build(list, TYPES.GENERAL, 16, null, _context())
	root.add_child(list)
	var capture := _find_capture(list)
	check(capture != null, "the General tab has the Act Key capture")
	if capture != null:
		capture.call("start_capture")
		var event := InputEventKey.new()
		event.physical_keycode = KEY_G
		event.pressed = true
		capture.call("_input", event)
		check(int(C.act_key) == KEY_G, "the capture stores any key")
		check(capture.text == "G", "the capture label follows the key")
	list.queue_free()
	C._set_value("act_key", float(before))
	check(int(C.act_key) == before, "the original act key is restored")


func _find_capture(node: Node) -> Button:
	for child: Node in node.find_children("*", "Button", true, false):
		if child is KEY_CAPTURE.KeyCaptureButton:
			return child as Button
	return null


## A section's open state is remembered in the file, per tab.
func _check_sections() -> void:
	var before := C._section_open(TYPES.GENERAL, "Controls")
	C._set_section_open(TYPES.GENERAL, "Controls", false)
	check(not C._section_open(TYPES.GENERAL, "Controls"), "a collapsed section stays closed")
	C._set_section_open(TYPES.GENERAL, "Controls", before)
	check(C._section_open(TYPES.GENERAL, "Controls") == before, "section state restores")


## Enable debug is the last player row of General: it governs the Debug block every section ends
## with, so it is drawn under the sections rather than at the top of the tab.
func _check_general_tail() -> void:
	var list := VBoxContainer.new()
	root.add_child(list)
	SETTINGS_UI.build(list, TYPES.GENERAL, 16, null, _context())
	var labels: Array = []
	_collect_labels(list, labels)
	var thrust := labels.find("Auto Thrust")
	var largest := labels.find("Auto max depth")
	var debug := labels.find("Enable debug")
	check(thrust >= 0 and largest >= 0, "General draws the Auto Thrust section")
	check(debug > thrust and debug > largest,
		"Enable debug is drawn after the Auto Thrust section")
	list.free()


## The panel draws every declaration in its tab, and the Debug block follows debug mode.
func _check_panels() -> void:
	var debug_before := C.debug_mode
	C._set_value("debug_mode", false)
	for tab: String in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD]:
		_check_panel_tab(tab, false)
	C._set_value("debug_mode", true)
	for tab: String in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD]:
		_check_panel_tab(tab, true)
	C._set_value("debug_mode", debug_before)


## Anatomy Never keeps the pill active while greying out and disabling everything it governs.
func _check_anatomy_gate() -> void:
	var before := C.anatomy_mode
	C._set_value("anatomy_mode", "never")
	var list := VBoxContainer.new()
	SETTINGS_UI.build(list, TYPES.ANATOMY, 16, null, _context())
	SETTINGS_UI.refresh_debug_visibility()
	var gate: Variant = _find_named(list, "AnatomyGateContent")
	check(gate is VBoxContainer, "the Anatomy tab has a gated content container")
	if gate is VBoxContainer:
		var content := gate as VBoxContainer
		check(is_equal_approx(content.modulate.a, 0.75), "Never dims the Anatomy content to 75%")
		var pill := _find_button_text(list, "Never")
		check(pill != null and not pill.disabled,
			"the Anatomy pill stays active while Never")
		var mare := _find_button_text(content, "Mare")
		check(mare != null and mare.disabled, "Never disables the Mare section")
		check(content.visible, "the gated content stays visible")
		C._set_value("anatomy_mode", "always")
		SETTINGS_UI.refresh_debug_visibility()
		check(is_equal_approx(content.modulate.a, 1.0),
			"Act or Always restores the Anatomy content")
		check(mare != null and not mare.disabled,
			"Act or Always re-enables the Mare section")
	C._set_value("anatomy_mode", before)
	SETTINGS_UI.refresh_debug_visibility()
	list.free()


## The Poses tab is always in the bar, injected after Anatomy. Only its Debug block follows debug
## mode; the two pose switches must stay reachable with debug off.
func _check_pose_tab_visibility() -> void:
	var before := C.debug_mode
	var tabs := TabContainer.new()
	root.add_child(tabs)
	SETTINGS_UI._settings_tab_list("General", tabs)
	SETTINGS_UI._settings_tab_list("Anatomy", tabs)
	var poses_list := SETTINGS_UI._settings_tab_list("Poses", tabs)
	SETTINGS_UI.build(poses_list, TYPES.POSES, 16, null, _context())
	SETTINGS_UI._settings_tab_list("World", tabs)
	var poses := poses_list.get_parent().get_parent() as ScrollContainer
	check(poses != null, "the Poses tab has its scroll page")
	if poses != null:
		var index := poses.get_index()
		check(index == 2, "the Poses tab sits after Anatomy")
		C._set_value("debug_mode", false)
		SETTINGS_UI.refresh_debug_visibility()
		check(not tabs.is_tab_hidden(index), "the Poses title stays with debug off")
		check(tabs.current_tab == 0, "the bar starts on General")
		tabs.current_tab = index
		check(tabs.current_tab == index, "the Poses tab can be selected with debug off")
		check(tabs.get_current_tab_control() == poses,
			"the Poses page is the selected page with debug off")
		var labels: Array = []
		_collect_labels(poses_list, labels)
		check(labels.has("Enable Oral") and labels.has("Enable Anal"),
			"the pose switches draw without debug mode")
		C._set_value("debug_mode", before)
		SETTINGS_UI.refresh_debug_visibility()
	tabs.free()


## A section heading is drawn once, even when its declarations interleave another group.
func _check_section_folding() -> void:
	var list := VBoxContainer.new()
	var fold: Array[TYPES.Declaration] = [
		_decl_by_path("presentation.missionary.size.canon.gaze_offset_mm"),
		_decl_by_path("presentation.missionary.anon_size_match"),
	]
	SETTINGS_UI._build_sections(list, TYPES.POSES, "", fold, 16, null, _context())
	var labels: Array = []
	_collect_labels(list, labels)
	check(labels.count("Missionary") == 1, "an interleaved section draws one heading")
	check(labels.has("Gaze height") and labels.has("Anon size match"),
		"an interleaved section keeps every row")
	check(labels.has("Size"), "the per-size section draws its dropdown")
	check(not labels.has("Bob"), "the Poses sections draw no General camera row")
	list.free()
	var general := VBoxContainer.new()
	var general_rows: Array[TYPES.Declaration] = [_decl_by_path("camera_thrust.bob")]
	SETTINGS_UI._build_sections(general, TYPES.GENERAL, "", general_rows, 16, null, _context())
	var general_labels: Array = []
	_collect_labels(general, general_labels)
	check(general_labels.has("Bob"), "the General camera row stays in General")
	check(not general_labels.has("Missionary"), "the General camera row draws no pose heading")
	general.free()


## The gated form buttons draw only while a shape-changing source answers the gate.
func _check_form_gate() -> void:
	var list := VBoxContainer.new()
	var target := ShapeTarget.new()
	root.add_child(list)
	root.add_child(target)
	DEBUG_UI.build_actions(list, 16, target, TYPES.WORLD)
	var labels: Array = []
	_collect_labels(list, labels)
	check(labels.has("Form"), "a shape source draws the form row")
	for label: String in ["True form", "Named shape", "Bring out"]:
		check(labels.has(label), "a shape source draws %s" % label)
	root.remove_child(target)
	target.free()
	list.free()


## The catalog-driven tab lists every supported mod, even one that is not installed, with the
## version this mod was verified with and every declared flag. Debug-only switches sit in the
## tab's Debug block.
func _check_integrations_panel() -> void:
	var debug_before := C.debug_mode
	C._set_value("debug_mode", false)
	var list := VBoxContainer.new()
	var debug_section: Control = INTEGRATIONS_UI.build_integrations(list, 16, null, _context())
	var labels: Array = []
	_collect_labels(list, labels)
	check(_find_named(list, "IntegrationsExperimental") == null
		and not labels.has("Experimental"),
		"the Integrations tab has no Experimental notice")
	var entries: Array[Dictionary] = INTEGRATIONS_CATALOG.all()
	check(not entries.is_empty(), "the Integrations tab has an entry")
	for entry: Dictionary in entries:
		var title := "%s by %s" % [str(entry.get("mod_name", "")),
			str(entry.get("author", ""))]
		check(labels.has(title), "the Integrations tab names %s" % title)
		var version := "Verified with version: %s" % str(entry.get("verified_version", ""))
		check(labels.has(version), "the Integrations tab shows %s" % version)
	for setting: TYPES.Declaration in _decls_in(TYPES.INTEGRATIONS):
		check(labels.has(setting.label),
			"the Integrations tab draws %s" % setting.name)
	check(debug_section is Control,
		"the Integrations tab builds its Debug block when it has debug settings")
	check(not (debug_section as Control).visible,
		"the Integrations Debug block is hidden without Enable debug")
	check(labels.has("Debug"), "the Integrations tab has one Debug heading")
	list.free()
	C._set_value("debug_mode", true)
	var debug_list := VBoxContainer.new()
	var shown: Control = INTEGRATIONS_UI.build_integrations(debug_list, 16, null, _context())
	check(shown is Control and (shown as Control).visible,
		"Enable debug shows the Integrations Debug block")
	var debug_labels: Array = []
	_collect_labels(debug_list, debug_labels)
	check(debug_labels.has("Hull width"), "the Debug block draws the hull width row")
	check(debug_labels.has("Hull height"), "the Debug block draws the hull height row")
	check(debug_labels.has("Min hull margin"), "the Debug block draws the min hull margin row")
	check(debug_labels.has("Show hull"), "the Debug block draws the Show hull row")
	debug_list.free()
	C._set_value("debug_mode", debug_before)


func _check_panel_tab(tab: String, debug_on: bool) -> void:
	var list := VBoxContainer.new()
	var owner := Node.new()
	var builder := func(body: VBoxContainer, size: int, tab_name: String) -> void:
		DEBUG_UI.build_actions(body, size, owner, tab_name)
	var debug_section: Control = SETTINGS_UI.build(list, tab, 16, null, _context(), builder)
	var labels: Array = []
	_collect_labels(list, labels)
	var missing: Array = []
	var player_headings := {}
	var debug_headings := {}
	for setting: Variant in _decls_in(tab):
		if bool(setting.hidden):
			continue
		if not labels.has(str(setting.label)):
			missing.append(setting.path)
		var heading := str(setting.group).split("›", true, 1)[0].strip_edges()
		if heading.is_empty():
			continue
		if bool(setting.debug):
			debug_headings[heading] = true
		else:
			player_headings[heading] = true
	check(missing.is_empty(), "%s tab draws every setting (%s)" % [tab, str(missing)])
	var missing_player: Array = []
	for heading: String in player_headings:
		if not labels.has(heading):
			missing_player.append(heading)
	check(missing_player.is_empty(), "%s player headings (%s)" % [tab, str(missing_player)])
	var missing_debug: Array = []
	for heading: String in debug_headings:
		if not labels.has(heading):
			missing_debug.append(heading)
	check(missing_debug.is_empty(), "%s Debug headings (%s)" % [tab, str(missing_debug)])
	if debug_section == null:
		check(_decls_in(tab).is_empty(), "%s has no Debug block without debug settings" % tab)
	else:
		check(debug_section.visible == debug_on, "%s Debug block follows debug mode" % tab)
		if debug_on:
			check(labels.has("ACTIONS"), "%s Debug block lists the actions" % tab)
			var expected: Array = []
			match tab:
				TYPES.GENERAL:
					expected = ["Reload posed base", "Give footstool"]
				TYPES.ANATOMY:
					expected = ["Pitch +", "Up", "Pointed mare"]
				TYPES.WORLD:
					expected = ["Resume auto", "Reset"]
			var missing_actions: Array = []
			for action: String in expected:
				if not labels.has(action):
					missing_actions.append(action)
			check(missing_actions.is_empty(), "%s Debug actions (%s)"
				% [tab, str(missing_actions)])
			for page: String in ["mare", "act"]:
				var unexpected: Array = []
				for name: String in TABLE.wheel_actions(page):
					var action_label := TABLE.action_label(name, null)
					var short_label := TABLE.action_short(name, null)
					if labels.has(action_label):
						unexpected.append(action_label)
					if labels.has(short_label):
						unexpected.append(short_label)
				check(unexpected.is_empty(), "%s Debug block leaves the %s wheel actions off (%s)"
					% [tab, page, str(unexpected)])
		if tab == TYPES.WORLD:
			check(not labels.has("True form") and not labels.has("Form"),
				"a bare node hides the gated form buttons")
	# An action lives in exactly one tab's block; the World guard uses its row caption "Cycle"
	# instead of the action's short label.
	if tab != TYPES.ANATOMY:
		check(not labels.has("Pitch +"), "%s does not carry the anatomy actions" % tab)
	if tab != TYPES.WORLD:
		check(not labels.has("Cycle"), "%s does not carry the world actions" % tab)
	list.free()
	if is_instance_valid(owner):
		owner.free()


## The Characters form draws the teat-size row in its approved place: after Neglect tolerance,
## before the touch rows, with Auto first and the four named sizes.
func _check_characters_form() -> void:
	var list := VBoxContainer.new()
	CHARACTERS_UI.build(list, 16, _context())
	var labels: Array = []
	_collect_labels(list, labels)
	check(labels.has("Teat size"), "the Characters form has a Teat size row")
	for option: String in ["Auto", "Small", "Medium", "Large", "Huge"]:
		check(labels.has(option), "the Teat size row offers %s" % option)
	var tolerance_index := labels.find("Neglect tolerance")
	var teat_index := labels.find("Teat size")
	var touch_index := labels.find("Smack")
	check(tolerance_index >= 0 and teat_index > tolerance_index,
		"Teat size follows Neglect tolerance")
	check(touch_index >= 0 and teat_index < touch_index,
		"Teat size comes before the touch rows")
	list.free()


func _collect_labels(node: Node, out: Array) -> void:
	var text := ""
	if node is Button:
		text = (node as Button).text.strip_edges()
	elif node is Label:
		text = (node as Label).text.strip_edges()
	if not text.is_empty() and not out.has(text):
		out.append(text)
	for child: Node in node.get_children():
		_collect_labels(child, out)


func _find_named(node: Node, target: String) -> Node:
	if str(node.name) == target:
		return node
	for child: Node in node.get_children():
		var found := _find_named(child, target)
		if found != null:
			return found
	return null


func _find_button_text(node: Node, text: String) -> Button:
	if node is Button and (node as Button).text.strip_edges() == text:
		return node as Button
	for child: Node in node.get_children():
		var found := _find_button_text(child, text)
		if found != null:
			return found
	return null
