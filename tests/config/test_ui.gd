extends "res://mods/unfplap/tests/support/suite.gd"
## The config page: the hand-built rows, the section state, the gated panels and the native page
## switch. The catalogue's own rules are `test_catalog.gd`; the other panels have their own suites.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_ui.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const SETTINGS_UI := preload("res://mods/unfplap/config/ui/page.gd")
const WIDGETS := preload("res://mods/unfplap/config/ui/widgets.gd")
const KEY_CAPTURE := preload("res://mods/unfplap/config/ui/key_capture.gd")
const DEBUG_UI := preload("res://mods/unfplap/debug/ui.gd")
const TABLE := preload("res://mods/unfplap/debug/table.gd")


## A stand-in for the game's menu icon, which carries a kind field.
class FakeIcon extends Control:
	var kind := ""


## The native pages the injected tab hides. The Mods warning card is the one outside the scroll;
## the title, icon, tabs and repaint stand in for the game page's own switch controls.
class FakeNativePage extends Node:
	var _scroll := Control.new()
	var provider := Control.new()
	var prompts := Control.new()
	var names_page := Control.new()
	var feedback_notes := Control.new()
	var controls_map := Control.new()
	var lorebooks := Control.new()
	var _mods_warning := Control.new()
	var _tab_title := Label.new()
	var _tab_icon := FakeIcon.new()
	var _tabs: Array = []
	var _redraws := 0

	func _init() -> void:
		for control: Control in [_scroll, provider, prompts, names_page, feedback_notes, controls_map, lorebooks, _mods_warning, _tab_title, _tab_icon]:
			add_child(control)

	func _redraw() -> void:
		_redraws += 1

	func show_native_names() -> void:
		_scroll.visible = false
		provider.visible = false
		prompts.visible = false
		feedback_notes.visible = false
		controls_map.visible = false
		lorebooks.visible = false
		_mods_warning.visible = false
		names_page.visible = true


## A settings page with the pieces injection builds on, plus the Mod Manager's rebuild callback.
class FakeSettingsPage extends Node:
	var font_size := 20
	var xr := false
	var _side_scroll := ScrollContainer.new()
	var _content := VBoxContainer.new()
	var _tabs: Array = []
	var _scroll := ScrollContainer.new()
	var _tab_title := Label.new()
	var _tab_icon := FakeIcon.new()
	var _tab_order: Array[Button] = []
	var _side := VBoxContainer.new()
	var _redraws := 0
	var _rebuilds := 0
	var mm_rebuild := Callable()

	func _init() -> void:
		_side_scroll.add_child(_side)
		for control: Control in [_side_scroll, _content, _scroll, _tab_title, _tab_icon]:
			add_child(control)
		mm_rebuild = _on_rebuild

	func _on_rebuild() -> void:
		_rebuilds += 1

	func _button(parent: Node, text: String, _pressed: Callable) -> Button:
		var button := Button.new()
		button.text = text
		parent.add_child(button)
		return button

	func _redraw() -> void:
		_redraws += 1


func run() -> void:
	_check_act_key()
	_check_general_tail()
	_check_panels()
	_check_pose_tab_visibility()
	_check_anatomy_gate()
	_check_section_folding()
	_check_native_pages_hidden()
	_check_settings_tab_switch()
	_check_injected_tab()
	_check_redraw()
	if failures == 0:
		print("CONFIG_UI_PASS")
	finish()


## The Unfplap tab hides every native page, the game's Names page and Mods warning card included;
## showing the native pages brings them all back together.
func _check_native_pages_hidden() -> void:
	var page := FakeNativePage.new()
	SETTINGS_UI._set_native_settings_visible(page, false)
	check(not page._scroll.visible and not page.provider.visible and not page.prompts.visible \
		and not page.names_page.visible and not page.feedback_notes.visible \
		and not page.controls_map.visible and not page.lorebooks.visible \
		and not page._mods_warning.visible,
		"the unfplap tab hides every native page")
	SETTINGS_UI._set_native_settings_visible(page, true)
	check(page._scroll.visible and page.provider.visible and page.prompts.visible \
		and page.names_page.visible and page.feedback_notes.visible \
		and page.controls_map.visible and page.lorebooks.visible and page._mods_warning.visible,
		"native pages come back together")
	page.free()


## The injected tab and the native Names tab hand the page over in both directions: Unfplap hides
## the Names page, and showing Names drops the injected panel instead of overlapping it.
func _check_settings_tab_switch() -> void:
	var page := FakeNativePage.new()
	root.add_child(page)
	var ui := Control.new()
	var button := Button.new()
	ui.visible = false
	button.toggle_mode = true
	page.add_child(ui)
	page.add_child(button)
	page.set_meta("unfplap_ui", ui)
	page.set_meta("unfplap_button", button)
	page.show_native_names()
	SETTINGS_UI._watch_native_pages(page)
	button.pressed.connect(func() -> void: SETTINGS_UI._show_settings_tab(page))
	button.pressed.emit()
	check(ui.visible and button.button_pressed and not page.names_page.visible,
		"the unfplap tab hides the native Names page")
	check(page._tab_title.text == "Unfplap" and page._tab_icon.kind == "heart",
		"the unfplap tab takes the page title and icon")
	check(page._redraws == 1, "switching to unfplap asks the page to repaint")
	page.names_page.visible = true
	check(not ui.visible and not button.button_pressed and page.names_page.visible,
		"showing the native Names page drops the unfplap tab")
	button.pressed.emit()
	check(ui.visible and button.button_pressed and not page.names_page.visible,
		"the unfplap tab can be opened again after Names")
	check(page._redraws == 2, "switching back to unfplap repaints again")
	page.free()


## Injection puts the Unfplap button in the page's tab order for the Mod Manager, refreshes its
## Installed list once, and keeps custom mod tabs from drawing over one another.
func _check_injected_tab() -> void:
	SETTINGS_UI.clear_pages()
	var page := FakeSettingsPage.new()
	root.add_child(page)
	SETTINGS_UI._inject_now(page, _context())
	var button: Variant = page.get_meta("unfplap_button")
	var ui: Variant = page.get_meta("unfplap_ui")
	check(button is Button and page._tab_order.has(button),
		"injection puts the button in the page tab order")
	check(page._tab_order.count(button) == 1, "the tab is listed once")
	check(page._rebuilds == 1, "injection refreshes the Mod Manager's installed list once")
	check(ui is Control and (ui as Control).is_in_group(SETTINGS_UI.MOD_TAB_GROUP),
		"the injected panel joins the custom mod tab group")
	check(ui is Control and (ui as Control).get_meta("tab_button", null) == button,
		"the injected panel carries its tab button")
	SETTINGS_UI._inject_now(page, _context())
	check(page._tab_order.count(button) == 1 and page._rebuilds == 1,
		"injecting again changes nothing")

	var other_ui := Control.new()
	var other_button := Button.new()
	other_button.toggle_mode = true
	other_button.button_pressed = true
	other_ui.set_meta("tab_button", other_button)
	other_ui.add_to_group(SETTINGS_UI.MOD_TAB_GROUP)
	other_ui.add_child(other_button)
	page.add_child(other_ui)
	SETTINGS_UI._show_settings_tab(page)
	check(ui is Control and (ui as Control).visible and not other_ui.visible
		and not other_button.button_pressed,
		"opening Unfplap hides another mod tab and its pressed button")

	SETTINGS_UI.clear_pages()
	check(not page._tab_order.has(button), "clearing pages removes the tab from the page order")
	page.queue_free()


## The shared repaint helper asks the game page's own private redraw method, which exists even
## though the page exposes its repaint callback as a property rather than a method of that name.
func _check_redraw() -> void:
	var page := FakeNativePage.new()
	WIDGETS.redraw(page)
	check(page._redraws == 1, "the shared redraw calls the page's own repaint")
	WIDGETS.redraw(null)
	check(page._redraws == 1, "the shared redraw ignores a missing page")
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
	if tab == TYPES.WORLD:
		check(debug_section == null, "the World tab has no Debug block")
	elif debug_section == null:
		var debug_rows: Array = []
		for setting: Variant in _decls_in(tab):
			if bool(setting.debug):
				debug_rows.append(setting.path)
		check(debug_rows.is_empty(),
			"%s has no Debug block without debug settings (%s)" % [tab, str(debug_rows)])
	else:
		check(debug_section.visible == debug_on, "%s Debug block follows debug mode" % tab)
		if debug_on:
			var expected: Array = []
			match tab:
				TYPES.GENERAL:
					expected = []
				TYPES.ANATOMY:
					expected = ["Pitch +", "Up", "Pointed mare", "Target",
						"Anatomy placement", "Anatomy pitch", "Tail placement", "Tail tilt",
						"Dock placement", "Print to log", "Reset"]
			if not expected.is_empty():
				check(labels.has("ACTIONS"), "%s Debug block lists the actions" % tab)
			if tab == TYPES.GENERAL:
				check(not labels.has("ACTIONS"),
					"the General Debug block lists no actions")
			if tab == TYPES.ANATOMY:
				check(labels.find("Print to log") < labels.find("Reset"),
					"the placement file row prints before it resets")
				check(not labels.has("Placement file"),
					"the placement file row draws no caption")
				check(not labels.has("Show"), "the placement report no longer shows")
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
	# An action lives in exactly one tab's block.
	if tab != TYPES.ANATOMY:
		check(not labels.has("Pitch +"), "%s does not carry the anatomy actions" % tab)
	list.free()
	if is_instance_valid(owner):
		owner.free()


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


