extends RefCounted
## Draws the Unfplap settings tabs from the declarations and injects the tab into the game's page.
##
## The only file allowed to create a declaration-drawn setting widget: a row that needs one is
## declared, never hand-built. The Characters form, the preset swatches and the Integrations tab
## have their own builders. The page never preloads the facade: it reads the context the service
## builds.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WIDGETS := preload("res://mods/unfplap/config/ui/widgets.gd")
const KEY_CAPTURE := preload("res://mods/unfplap/config/ui/key_capture.gd")
const CHARACTERS_UI := preload("res://mods/unfplap/config/ui/characters.gd")
const INTEGRATIONS_UI := preload("res://mods/unfplap/config/ui/integrations.gd")
const PRESETS_UI := preload("res://mods/unfplap/config/ui/presets.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const ACT_KEYS := preload("res://mods/unfplap/shared/act_keys.gd")
const STYLE := preload("res://world/ui/menu_style.gd")

## The note a tab shows while the anatomy visibility pill is Never and its rows are dimmed.
const ANATOMY_GATE_NOTE := "Choose During act only or Always to configure the anatomy."

## General's last player row: Enable debug governs the Debug blocks and is drawn after the tab's
## sections.
const GENERAL_TAIL := ["debug_mode"]

## Native pages the injected tab hides and watches, including the Names page and the Mods warning
## card outside the scroll; any native tab can show one without a sidebar press reaching the mod.
const NATIVE_PAGES := [
	"_scroll", "provider", "prompts", "names_page", "feedback_notes", "controls_map",
	"lorebooks", "_mods_warning",
]

## The group custom mod pages share so opening one hides the others; another mod uses the
## same name, so the two tabs cannot draw over each other.
const MOD_TAB_GROUP := "mod_settings_tab"

## The page's builder requires a live callback; the caller connects the handler it switches with.
static var _unbound := func() -> void: pass

## Injected pages, the Debug block of each tab, and the guard that keeps the game's own sidebar
## buttons from fighting the injected tab.
static var _injected: Array = []
static var _debug_sections: Array = []
## Anatomy tab content that depends on the visibility pill, so Never can grey it out live.
static var _anatomy_gates: Array = []
static var _switch_guard := false
## The context the bound page reads; the change listener needs it to re-read Enable debug.
static var _context: Dictionary = {}
## The settings change listener. A static module has no instance, so the callable is a closure
## over this file's own `refresh_debug_visibility()`.
static var _listener := func() -> void: refresh_debug_visibility()




## Fill `list` with one tab's settings: the player sections, then the tab's debug rows and actions
## in one block. The block is drawn once at build time and only its visibility follows debug mode,
## so toggling debug mode needs no rebuild; a tab with no debug rows and no debug action draws none.
static func build(list: VBoxContainer, tab: String, font_size: int, page: Node,
		ctx: Dictionary, actions_builder := Callable(), debug_only := false) -> Control:
	_context = ctx
	var player: Array[TYPES.Declaration] = []
	var debug: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in decls_for(ctx, tab):
		if setting.hidden:
			continue
		(debug if setting.debug else player).append(setting)
	if debug_only:
		player.clear()
	var gate: VBoxContainer = null
	if tab == TYPES.ANATOMY:
		# The visibility pill stays interactive; everything it governs sits in one container.
		for index: int in range(player.size() - 1, -1, -1):
			var setting := player[index]
			if setting != null and setting.name == "anatomy_mode":
				player.remove_at(index)
				WIDGETS.add_row(list, setting, font_size, page, ctx)
				break
		gate = anatomy_gate(list, font_size, ANATOMY_GATE_NOTE)
	_build_sections(gate if gate != null else list, tab, "", player, font_size, page, ctx)
	var host: VBoxContainer = gate if gate != null else list
	# Build the debug body first: a tab can carry no debug rows and only actions, and a tab with
	# neither must not draw an empty heading.
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 6)
	_build_sections(body, tab, "Debug/", debug, font_size, page, ctx)
	if actions_builder.is_valid():
		actions_builder.call(body, font_size, tab)
	if body.get_child_count() == 0:
		body.free()
		if gate != null:
			arm_anatomy_gate(gate)
		return null
	if host.get_child_count() > 0:
		host.add_child(HSeparator.new())
	var debug_section := VBoxContainer.new()
	debug_section.name = "DebugSection"
	debug_section.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	debug_section.add_theme_constant_override("separation", 6)
	debug_section.visible = _debug_enabled()
	var open := bool(ctx.section_open.call(tab, "Debug"))
	var header := WIDGETS.heading("Debug", font_size, false, open)
	body.visible = open
	header.toggled.connect(func(on: bool) -> void:
		ctx.set_section_open.call(tab, "Debug", on)
		body.visible = on)
	debug_section.add_child(header)
	debug_section.add_child(body)
	host.add_child(debug_section)
	if gate != null:
		arm_anatomy_gate(gate)
	return debug_section


## Create the dimmed content container and its Never note for a tab the anatomy pill governs.
## The caller arms it with `arm_anatomy_gate` once the content exists, so Never disables every
## row that was built underneath.
static func anatomy_gate(list: VBoxContainer, font_size: int, note_text: String) -> VBoxContainer:
	var note := STYLE.label(note_text, "Faint", font_size - 5)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.visible = _anatomy_enabled() == false
	list.add_child(note)
	var gate := VBoxContainer.new()
	gate.name = "AnatomyGateContent"
	gate.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gate.add_theme_constant_override("separation", 6)
	list.add_child(gate)
	gate.set_meta("unfplap_gate_note", note)
	return gate


## Register an anatomy-gated content container after its rows exist, and apply the current state.
static func arm_anatomy_gate(gate: VBoxContainer) -> void:
	if gate == null:
		return
	var stored: Variant = gate.get_meta("unfplap_gate_note", null)
	var note: Label = null
	if stored is Label:
		note = stored as Label
	_register_anatomy_gate(gate, note)


## The declarations of one tab, in page order.
static func decls_for(ctx: Dictionary, tab: String) -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in ctx.declarations:
		if setting.tab == tab:
			out.append(setting)
	return out


## The declaration behind a name; null when the name is not in the catalogue.
static func decl(ctx: Dictionary, name: String) -> TYPES.Declaration:
	if ctx == null:
		return null
	for setting: TYPES.Declaration in ctx.declarations:
		if setting.name == name:
			return setting
	return null


## The declaration behind a dotted path; null when the path is not in the catalogue.
static func decl_by_path(ctx: Dictionary, path: String) -> TYPES.Declaration:
	if ctx == null:
		return null
	for setting: TYPES.Declaration in ctx.declarations:
		if setting.path == path:
			return setting
	return null


static func _anatomy_enabled() -> bool:
	var setting := decl(_context, "anatomy_mode")
	return setting != null and setting.get_choice() != "never"


static func _debug_enabled() -> bool:
	var setting := decl(_context, "debug_mode")
	return setting != null and setting.get_bool()


static func _register_anatomy_gate(content: VBoxContainer, note: Label) -> void:
	_anatomy_gates.append({"content": content, "note": note})
	_set_enabled_deep(content, _anatomy_enabled())


## Grey out and disable the Anatomy content while the visibility pill is Never. The stored
## mouse filter and disabled state are restored when the pill moves to Act or Always.
static func _refresh_anatomy_gates() -> void:
	var enabled := _anatomy_enabled()
	var live: Array = []
	for entry: Dictionary in _anatomy_gates:
		var content: Variant = entry.get("content")
		var note: Variant = entry.get("note")
		if not is_instance_valid(content):
			continue
		live.append(entry)
		_set_enabled_deep(content as Node, enabled)
		if is_instance_valid(note):
			(note as CanvasItem).visible = not enabled
	_anatomy_gates = live


static func _set_enabled_deep(root: Node, enabled: bool) -> void:
	if root is CanvasItem:
		(root as CanvasItem).modulate = Color.WHITE if enabled else Color(1, 1, 1, 0.75)
	for child: Node in root.get_children():
		if child is Control:
			var control := child as Control
			if not control.has_meta("unfplap_mouse_filter"):
				control.set_meta("unfplap_mouse_filter", control.mouse_filter)
			control.mouse_filter = int(control.get_meta("unfplap_mouse_filter")) \
				if enabled else Control.MOUSE_FILTER_IGNORE
			if control is BaseButton:
				var button := control as BaseButton
				if not button.has_meta("unfplap_disabled"):
					button.set_meta("unfplap_disabled", button.disabled)
				button.disabled = bool(button.get_meta("unfplap_disabled")) \
					if enabled else true
			elif control is SpinBox:
				var spin := control as SpinBox
				if not spin.has_meta("unfplap_editable"):
					spin.set_meta("unfplap_editable", spin.editable)
				spin.editable = bool(spin.get_meta("unfplap_editable")) if enabled else false
			elif control is Slider:
				var slider := control as Slider
				if not slider.has_meta("unfplap_editable"):
					slider.set_meta("unfplap_editable", slider.editable)
				slider.editable = bool(slider.get_meta("unfplap_editable")) if enabled else false
		_set_enabled_deep(child, enabled)
## One section pass. `prefix` separates the Debug block's section state from the player sections.
static func _build_sections(list: VBoxContainer, tab: String, prefix: String,
		settings: Array[TYPES.Declaration], font_size: int, page: Node,
		ctx: Dictionary) -> void:
	# The act key is a hidden number because no declaration widget captures a key; it stays the first
	# row of General, with no section heading.
	if tab == TYPES.GENERAL and prefix.is_empty():
		_build_act_key_row(list, font_size, page, ctx)
	# An ungrouped setting sits at the top of the tab (or Debug block) with no heading; a group too
	# small for its own heading merges into the parent.
	var loose: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in settings:
		if setting != null and setting.group.is_empty():
			loose.append(setting)
	# Enable debug is the last player row of General: it governs the Debug block every section
	# ends with. Hold it out of the top run and draw it after the sections below.
	var tail: Array[TYPES.Declaration] = []
	if tab == TYPES.GENERAL and prefix.is_empty():
		for name: String in GENERAL_TAIL:
			for index: int in range(loose.size() - 1, -1, -1):
				if loose[index].name == name:
					tail.append(loose[index])
					loose.remove_at(index)
	if not loose.is_empty():
		var loose_rows := VBoxContainer.new()
		loose_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		loose_rows.add_theme_constant_override("separation", 6)
		list.add_child(loose_rows)
		for setting: TYPES.Declaration in loose:
			WIDGETS.add_row(loose_rows, setting, font_size, page, ctx)
	# One heading per section name. A section whose declarations are interleaved with another
	# group folds its rows back into the first heading instead of drawing a duplicate.
	var sections: Dictionary = {}
	for group: String in _groups_of(settings):
		var split := group.split("›", true, 1)
		var section_name := split[0].strip_edges()
		var section_key := prefix + section_name
		var section_rows: Array
		if sections.has(section_name):
			section_rows = sections[section_name]
		else:
			section_rows = []
			sections[section_name] = section_rows
			if list.get_child_count() > 0:
				list.add_child(HSeparator.new())
			var open := bool(ctx.section_open.call(tab, section_key))
			var header := WIDGETS.heading(section_name, font_size, false, open)
			header.toggled.connect(func(on: bool) -> void:
				ctx.set_section_open.call(tab, section_key, on)
				for box: Variant in section_rows:
					if is_instance_valid(box):
						(box as CanvasItem).visible = on)
			list.add_child(header)
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 6)
		rows.visible = bool(ctx.section_open.call(tab, section_key))
		section_rows.append(rows)
		if split.size() > 1:
			var sub_key := prefix + group
			var sub_open := bool(ctx.section_open.call(tab, sub_key))
			var sub_header := WIDGETS.heading(split[1].strip_edges(), font_size, true, sub_open)
			sub_header.toggled.connect(func(on: bool) -> void:
				ctx.set_section_open.call(tab, sub_key, on)
				rows.visible = on)
			list.add_child(sub_header)
		list.add_child(rows)
		if group == TYPES.MISSIONARY_SIZE_GROUP:
			_build_missionary_size(rows, font_size, page, ctx)
		elif tab == TYPES.ANATOMY and prefix.is_empty() and group == "You":
			_build_anon_rows(rows, settings, group, font_size, page, ctx)
		else:
			for setting: TYPES.Declaration in _settings_in(settings, group):
				WIDGETS.add_row(rows, setting, font_size, page, ctx)
	for index: int in tail.size():
		if index == 0 and list.get_child_count() > 0:
			list.add_child(HSeparator.new())
		WIDGETS.add_row(list, tail[index], font_size, page, ctx)


## The Anatomy player rows draw as the generic widgets; the colour rows also clear Rainbow when
## edited and hand the colour pickers to the preset swatches beneath them.
static func _build_anon_rows(parent: VBoxContainer, settings: Array[TYPES.Declaration],
		group: String, font_size: int, page: Node, ctx: Dictionary) -> void:
	var pole_setting := decl(ctx, "part_color")
	var tip_setting := decl(ctx, "part_tip_color")
	var rainbow_setting := decl(ctx, "part_rainbow")
	var pole_picker: ColorPickerButton = null
	var tip_picker: ColorPickerButton = null
	for setting: TYPES.Declaration in _settings_in(settings, group):
		var control := WIDGETS.add_row(parent, setting, font_size, page, ctx)
		if setting.name == "part_color" and control is ColorPickerButton:
			pole_picker = control as ColorPickerButton
			pole_picker.color_changed.connect(_clear_rainbow.bind(rainbow_setting, ctx, page))
		elif setting.name == "part_tip_color" and control is ColorPickerButton:
			tip_picker = control as ColorPickerButton
			tip_picker.color_changed.connect(_clear_rainbow.bind(rainbow_setting, ctx, page))
	if pole_picker != null and tip_picker != null:
		PRESETS_UI.build(parent, font_size, page, ctx, pole_setting, tip_setting,
			rainbow_setting, pole_picker, tip_picker)


static func _clear_rainbow(_color: Color, rainbow_setting: TYPES.Declaration,
		ctx: Dictionary, page: Node) -> void:
	if rainbow_setting != null and rainbow_setting.get_bool():
		WIDGETS.store(ctx, rainbow_setting, false, page)


## One dropdown picks which pony size's preset the geometry rows below edit; the act itself always
## reads the game's current preset, so this only chooses the edit target.
static func _build_missionary_size(parent: VBoxContainer, font_size: int, page: Node,
		ctx: Dictionary) -> void:
	var values := VBoxContainer.new()
	values.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	values.add_theme_constant_override("separation", 6)
	var rebuild := func() -> void:
		for child: Node in values.get_children():
			values.remove_child(child)
			child.queue_free()
		var size: String = decl(ctx, "size_group").get_choice()
		for base: String in TYPES.MISSIONARY_SIZE_BASES:
			var setting := decl_by_path(ctx,
				"presentation.missionary.size.%s.%s" % [size, base])
			if setting != null:
				WIDGETS.add_row(values, setting, font_size, page, ctx)
	var on_size := func() -> void:
		rebuild.call()
	_size_selector(parent, decl(ctx, "size_group"), font_size, page, ctx, on_size)
	parent.add_child(values)
	rebuild.call()


## The Act Key row: the hidden `act_key` declaration is a physical keycode, so the generic number
## widget is skipped and this hand-built capture takes its place.
static func _build_act_key_row(list: VBoxContainer, font_size: int, page: Node,
		ctx: Dictionary) -> void:
	var setting := decl(ctx, "act_key")
	if setting == null:
		return
	var card := PanelContainer.new()
	var idle := WIDGETS.row_box(page, false)
	var hover := WIDGETS.row_box(page, true)
	card.add_theme_stylebox_override("panel", idle)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", hover)
		WIDGETS.redraw(page))
	card.mouse_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", idle)
		WIDGETS.redraw(page))
	list.add_child(card)
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 4)
	card.add_child(block)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	block.add_child(row)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 1)
	row.add_child(texts)
	var label := STYLE.label(setting.label, "", font_size)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(label)
	var help := STYLE.label(setting.help, "Faint", font_size - 5)
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	texts.add_child(help)
	var button := KEY_CAPTURE.KeyCaptureButton.new()
	button.add_theme_font_size_override("font_size", font_size - 2)
	button.custom_minimum_size = Vector2(font_size * 7.0, font_size * 2.0)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.set_key_text(_act_key_label(setting))
	if is_instance_valid(page) and bool(page.get("xr")):
		button.disabled = true
	button.captured.connect(func(code: int) -> void:
		WIDGETS.store(ctx, setting, float(code), page)
		button.set_key_text(_act_key_label(setting))
		WIDGETS.redraw(page))
	button.pressed.connect(func() -> void:
		button.start_capture()
		WIDGETS.redraw(page))
	row.add_child(button)


static func _act_key_label(setting: TYPES.Declaration) -> String:
	return ACT_KEYS.label(int(setting.get_num()))


## The dropdown above the per-size rows, drawn in the page's row card. It always uses a dropdown,
## never the Segment pills the generic choice row would pick.
static func _size_selector(parent: VBoxContainer, setting: TYPES.Declaration,
		font_size: int, page: Node, ctx: Dictionary, changed: Callable) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", WIDGETS.row_box(page, false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var label := STYLE.label(setting.label, "", font_size)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var option := OptionButton.new()
	for index: int in setting.options.size():
		option.add_item(setting.labels[index] if index < setting.labels.size()
			else setting.options[index])
		option.set_item_metadata(index, setting.options[index])
	var current := setting.get_choice()
	for index: int in option.item_count:
		if str(option.get_item_metadata(index)) == current:
			option.select(index)
			break
	option.add_theme_font_size_override("font_size", font_size - 2)
	option.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	option.item_selected.connect(func(index: int) -> void:
		WIDGETS.store(ctx, setting, str(option.get_item_metadata(index)), page)
		if changed.is_valid():
			changed.call())
	row.add_child(option)
	parent.add_child(card)


## The settings-page injection entry point. The title and pause hosts add the page to the tree
## before calling `setup()`, so the actual injection is deferred and retries for a few frames.
static func inject(page: Node, ctx: Dictionary) -> void:
	_context = ctx
	if not is_instance_valid(page) or page.has_meta("unfplap_tab") \
			or page.has_meta("unfplap_pending"):
		return
	page.set_meta("unfplap_pending", true)
	_inject_after_layout.call_deferred(page, ctx)


static func _inject_after_layout(page: Node, ctx: Dictionary) -> void:
	var loop := Engine.get_main_loop() as SceneTree
	for attempt: int in 10:
		if not is_instance_valid(page) or not page.is_inside_tree():
			if is_instance_valid(page):
				page.remove_meta("unfplap_pending")
			return
		if page.has_meta("unfplap_tab"):
			page.remove_meta("unfplap_pending")
			return
		if _page_ready(page):
			page.remove_meta("unfplap_pending")
			_inject_now(page, ctx)
			return
		if loop == null:
			break
		await loop.process_frame
	if is_instance_valid(page):
		page.remove_meta("unfplap_pending")
	_debug(ctx, "settings tab: page internals unavailable; skipped")


static func _page_ready(page: Node) -> bool:
	if not is_instance_valid(page):
		return false
	var side_scroll: Variant = page.get("_side_scroll")
	var content: Variant = page.get("_content")
	var tabs: Variant = page.get("_tabs")
	var scroll: Variant = page.get("_scroll")
	var title: Variant = page.get("_tab_title")
	var icon: Variant = page.get("_tab_icon")
	return side_scroll is ScrollContainer and content is VBoxContainer and tabs is Array \
		and scroll is ScrollContainer and title is Label and icon is Control


## No game-script extension is used. If the page's internals are unavailable it skips rather
## than risking a release-breaking extension.
static func _inject_now(page: Node, ctx: Dictionary) -> void:
	if not is_instance_valid(page) or page.has_meta("unfplap_tab"):
		return
	if not _page_ready(page):
		_debug(ctx, "settings tab: page internals unavailable; skipped")
		return
	if not page.has_method("_button") or not page.has_method("_redraw"):
		_debug(ctx, "settings tab: page API unavailable; skipped")
		return
	var side_scroll := page.get("_side_scroll") as ScrollContainer
	var content := page.get("_content") as VBoxContainer
	var tabs: Array = page.get("_tabs")
	var title := page.get("_tab_title") as Label
	var icon := page.get("_tab_icon") as Control
	if side_scroll.get_child_count() == 0:
		_debug(ctx, "settings tab: sidebar unavailable; skipped")
		return
	var side := side_scroll.get_child(0) as VBoxContainer
	if side == null:
		_debug(ctx, "settings tab: sidebar layout unavailable; skipped")
		return
	var font_size := int(page.get("font_size"))
	if font_size <= 0:
		font_size = 20
	# The Unfplap row goes at the foot of the sidebar, under the game's own More group, with no
	# caption of its own.
	var button: Button = _settings_page_button(page, side, "Unfplap")
	button.pressed.connect(func() -> void: _show_settings_tab(page))
	button.theme_type_variation = "Tab"
	button.toggle_mode = true
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size = Vector2(0, font_size * 2.05)
	button.add_theme_font_size_override("font_size", font_size - 2)
	button.expand_icon = false
	if page.has_method("_icon_texture"):
		button.icon = _settings_page_icon(page, "heart")
	var ui := VBoxContainer.new()
	ui.name = "UnfplapSettings"
	ui.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui.add_theme_constant_override("separation", 10)
	ui.visible = false
	content.add_child(ui)
	ui.add_to_group(MOD_TAB_GROUP)
	ui.set_meta("tab_button", button)
	# The page's title row already reads "Unfplap" with its heart icon, so the panel starts with
	# the sub-tabs instead of a second heading or intro card.
	var tabs_box := TabContainer.new()
	tabs_box.name = "UnfplapTabs"
	tabs_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ui.add_child(tabs_box)
	var general_list := _settings_tab_list("General", tabs_box)
	_collect_debug_section(build(general_list, TYPES.GENERAL, font_size, page, ctx,
		ctx.debug_builder))
	var anatomy_list := _settings_tab_list("Anatomy", tabs_box)
	_collect_debug_section(build(anatomy_list, TYPES.ANATOMY, font_size, page, ctx,
		ctx.debug_builder))
	var poses_list := _settings_tab_list("Poses", tabs_box)
	_collect_debug_section(build(poses_list, TYPES.POSES, font_size, page, ctx,
		ctx.debug_builder))
	var world_list := _settings_tab_list("World", tabs_box)
	_collect_debug_section(build(world_list, TYPES.WORLD, font_size, page, ctx,
		ctx.debug_builder))
	# Character preference is a per-mare profile form, not a global setting, so it keeps its own
	# hand-built Characters tab instead of a schema section.
	var char_list := _settings_tab_list("Characters", tabs_box)
	CHARACTERS_UI.build(char_list, font_size, ctx)
	# Supported mods and their one-switch-per-integration list; always visible, even when the
	# other mod is absent.
	var integrations_list := _settings_tab_list("Integrations", tabs_box)
	_collect_debug_section(INTEGRATIONS_UI.build_integrations(integrations_list, font_size, page, ctx,
		ctx.debug_builder))
	# Style the bar after it exists with its tabs: the container re-applies its theme to the
	# internal TabBar when the tree changes, which would shadow overrides set before that.
	_style_tabs(tabs_box, font_size)
	for tab: Variant in tabs:
		if tab is Button:
			(tab as Button).pressed.connect(func() -> void: _hide_settings_tab(page))
	_watch_native_pages(page)
	page.set_meta("unfplap_tab", true)
	page.set_meta("unfplap_ui", ui)
	page.set_meta("unfplap_button", button)
	_register_tab(page, button)
	_injected.append({"page": page, "button": button, "ui": ui})
	# The Debug blocks follow `debug_mode` from now on, without asking the entry.
	CHANGE.on_changed(_listener)
	_refresh_mod_manager(page)
	_debug(ctx, "settings tab injected")


## Keep the Debug block a build returned, so `debug_mode` can show or hide it live.
static func _collect_debug_section(control: Variant) -> void:
	if control is Control:
		_debug_sections.append(control)


## Show or hide every Debug block after `debug_mode` changed.
static func refresh_debug_visibility() -> void:
	var on := _debug_enabled()
	for section: Variant in _debug_sections:
		if is_instance_valid(section):
			(section as Control).visible = on
	_refresh_anatomy_gates()


static func _settings_tab_list(title: String, tabs_box: TabContainer) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs_box.add_child(scroll)
	# Room for a hovered row card's border inside the scroll's clip, as the page does for its rows.
	var holder := MarginContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_theme_constant_override("margin_left", 6)
	holder.add_theme_constant_override("margin_top", 4)
	holder.add_theme_constant_override("margin_bottom", 4)
	holder.add_theme_constant_override("margin_right", 14)
	scroll.add_child(holder)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	holder.add_child(list)
	return list


## The sub-tabs wear the page's Segment look: the chosen one is a lit pill, the others quiet, with
## no strip behind them. The TabBar is styled directly because a TabContainer override misses it.
static func _style_tabs(tabs: TabContainer, font_size: int) -> void:
	var empty := STYLE.rounded(StyleBoxEmpty.new())
	tabs.add_theme_stylebox_override("panel", empty)
	tabs.add_theme_stylebox_override("tabbar_background", empty)
	tabs.add_theme_constant_override("side_margin", 0)
	var bar := tabs.get_tab_bar()
	bar.add_theme_stylebox_override("tabbar_background", empty)
	var quiet := STYLE.rounded(STYLE.box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 99, 14, 5))
	bar.add_theme_stylebox_override("tab_unselected", quiet)
	bar.add_theme_stylebox_override("tab_disabled", quiet)
	bar.add_theme_stylebox_override("tab_hovered", STYLE.rounded(STYLE.box(
		Color(1, 1, 1, 0.1), Color(STYLE.PINK, 0.5), 1, 99, 14, 5)))
	var lit := STYLE.box(STYLE.ROSE, Color(1, 1, 1, 0.55), 1, 99, 14, 5)
	lit.shadow_color = Color(STYLE.ROSE, 0.35)
	lit.shadow_size = 10
	lit.shadow_offset = Vector2(0, 2)
	bar.add_theme_stylebox_override("tab_selected", STYLE.rounded(lit))
	var ring := STYLE.box(Color.TRANSPARENT, Color(STYLE.PINK, 0.8), 2, 101)
	ring.set_expand_margin_all(2)
	bar.add_theme_stylebox_override("tab_focus", STYLE.rounded(ring))
	bar.add_theme_font_override("font", STYLE.BOLD)
	bar.add_theme_font_size_override("font_size", font_size - 3)
	bar.add_theme_color_override("font_selected_color", Color.WHITE)
	bar.add_theme_color_override("font_unselected_color", STYLE.MUTED)
	bar.add_theme_color_override("font_hovered_color", STYLE.CREAM)
	bar.add_theme_constant_override("tab_separation", 4)


static func _show_settings_tab(page: Node) -> void:
	if not is_instance_valid(page):
		return
	var ui: Variant = page.get_meta("unfplap_ui")
	var button: Variant = page.get_meta("unfplap_button")
	if not ui is Control or not button is Button:
		return
	_switch_guard = true
	_set_native_settings_visible(page, false)
	_hide_other_mod_tabs(page, ui as Control)
	(ui as Control).visible = true
	var title: Variant = page.get("_tab_title")
	if title is Label:
		(title as Label).text = "Unfplap"
	var icon: Variant = page.get("_tab_icon")
	if icon is Control:
		_set_menu_icon_kind(icon as Control, "heart")
	var tabs: Variant = page.get("_tabs")
	if tabs is Array:
		for tab: Variant in tabs:
			if tab is Button:
				(tab as Button).set_pressed_no_signal(false)
	(button as Button).set_pressed_no_signal(true)
	WIDGETS.redraw(page)
	_switch_guard = false


static func _hide_settings_tab(page: Node) -> void:
	if _switch_guard or not is_instance_valid(page):
		return
	var ui: Variant = page.get_meta("unfplap_ui")
	var button: Variant = page.get_meta("unfplap_button")
	if ui is Control:
		(ui as Control).visible = false
	if button is Button:
		(button as Button).set_pressed_no_signal(false)


## Watch every native page: the game can show one from its own tab handler or a direct show call,
## and the injected panel must drop whenever any of them appears.
static func _watch_native_pages(page: Node) -> void:
	for key: String in NATIVE_PAGES:
		var native_page: Variant = page.get(key)
		if native_page is CanvasItem:
			(native_page as CanvasItem).visibility_changed.connect(
				func() -> void: _native_settings_shown(page))


static func _native_settings_shown(page: Node) -> void:
	if _switch_guard or not is_instance_valid(page):
		return
	var ui: Variant = page.get_meta("unfplap_ui")
	if not ui is Control or not (ui as Control).visible:
		return
	for key: String in NATIVE_PAGES:
		var native_page: Variant = page.get(key)
		if native_page is CanvasItem and (native_page as CanvasItem).visible:
			_hide_settings_tab(page)
			return


## The page's tab order is what the mod manager scans for each mod's Settings button; keeping the
## button off the page's indexed tab and list arrays leaves the game's own tab switches alone.
static func _register_tab(page: Node, button: Button) -> void:
	var order: Variant = page.get("_tab_order")
	if order is Array and not (order as Array).has(button):
		(order as Array).append(button)


static func _unregister_tab(page: Node, button: Button) -> void:
	var order: Variant = page.get("_tab_order")
	if order is Array:
		(order as Array).erase(button)


## The mod manager builds its Installed rows before another mod injects its tab; its own rebuild
## callback is the only way to make the new Settings button appear without reopening the page.
static func _refresh_mod_manager(page: Node) -> void:
	var rebuild: Variant = page.get("mm_rebuild")
	if rebuild is Callable and rebuild.is_valid():
		rebuild.call()


## Other mod pages use the same group to hide one another; opening this one drops those panels
## and their pressed tab buttons.
static func _hide_other_mod_tabs(page: Node, ui: Control) -> void:
	var tree := page.get_tree()
	if tree == null:
		return
	for other: Node in tree.get_nodes_in_group(MOD_TAB_GROUP):
		if other == ui or not page.is_ancestor_of(other):
			continue
		if other is Control:
			(other as Control).visible = false
		var other_button: Variant = other.get_meta("tab_button", null)
		if other_button is Button and is_instance_valid(other_button):
			(other_button as Button).set_pressed_no_signal(false)


## The game's native pages, the Mods warning card included, share the injected tab's visibility
## switch so no native content can stay above it.
static func _set_native_settings_visible(page: Node, value: bool) -> void:
	for key: String in NATIVE_PAGES:
		var native_page: Variant = page.get(key)
		if native_page is CanvasItem:
			(native_page as CanvasItem).visible = value


## Remove every injected tab. Called when the mod's entry node leaves the tree.
static func clear_pages() -> void:
	CHANGE.off_changed(_listener)
	for entry: Dictionary in _injected:
		var page: Variant = entry.get("page")
		var ui: Variant = entry.get("ui")
		var button: Variant = entry.get("button")
		if is_instance_valid(page) and button is Button:
			_unregister_tab(page, button as Button)
		if is_instance_valid(ui) and (ui as Node).get_parent() != null:
			(ui as Node).queue_free()
		if is_instance_valid(button) and (button as Node).get_parent() != null:
			(button as Node).queue_free()
		if is_instance_valid(page):
			(page as Node).remove_meta("unfplap_tab")
			(page as Node).remove_meta("unfplap_ui")
			(page as Node).remove_meta("unfplap_button")
	_injected.clear()
	_debug_sections.clear()
	_anatomy_gates.clear()
	_context = {}


static func _groups_of(settings: Array[TYPES.Declaration]) -> Array[String]:
	var out: Array[String] = []
	for setting: TYPES.Declaration in settings:
		if setting == null or setting.group.is_empty():
			continue
		if not out.has(setting.group):
			out.append(setting.group)
	return out


static func _settings_in(settings: Array[TYPES.Declaration],
		group: String) -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in settings:
		if setting != null and setting.group == group:
			out.append(setting)
	return out


static func _debug(ctx: Dictionary, text: String) -> void:
	if ctx != null and ctx.debug.is_valid():
		ctx.debug.call(text)


## The game's own tab button, unconnected; the caller connects the handler it switches with.
static func _settings_page_button(page: Node, parent: Node, text: String) -> Button:
	if not is_instance_valid(page) or not page.has_method("_button"):
		return null
	var button: Variant = page.call("_button", parent, text, _unbound)
	if button is Button and is_instance_valid(button):
		return button
	return null


## One icon texture from the game's settings page; null when the page has no texture op.
static func _settings_page_icon(page: Node, kind: String) -> Texture2D:
	if not is_instance_valid(page) or not page.has_method("_icon_texture"):
		return null
	var icon: Variant = page.call("_icon_texture", kind)
	if icon is Texture2D:
		return icon
	return null


## Set the picture on one of the game's menu icons; a control without the field is left alone.
static func _set_menu_icon_kind(icon: Control, kind: String) -> void:
	if is_instance_valid(icon):
		icon.set("kind", kind)
