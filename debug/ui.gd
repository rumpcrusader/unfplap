extends RefCounted
## Draws the Debug block's action buttons and the Anatomy placement-target pill. The settings panel
## supplies this builder and owns where the block goes; the buttons run on the debug executor and
## their action table stays in `debug/table.gd`.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TABLE := preload("res://mods/unfplap/debug/table.gd")
const MENU_STYLE := preload("res://world/ui/menu_style.gd")


## The settings page's Debug action builder. Shared rows keep their buttons on one line; a tab
## with no panel button draws nothing, so the World tab never gets an empty ACTIONS block; the
## Anatomy pill still draws because it is a control, not an action.
static func build_actions(list: VBoxContainer, font_size: int, target: Node, tab := "general") -> void:
	var has_action := false
	for name: String in TABLE.ACTIONS:
		var entry: Dictionary = TABLE.ACTIONS[name]
		if not bool(entry.get("panel", true)):
			continue
		if str(entry.get("tab", "general")) != tab:
			continue
		if TABLE.action_available(name, target):
			has_action = true
			break
	if not has_action and tab != "anatomy":
		return
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	box.add_child(HSeparator.new())
	var heading := MENU_STYLE.label("ACTIONS", "Faint", maxi(12, font_size - 7))
	heading.add_theme_constant_override("line_spacing", 0)
	box.add_child(heading)
	if tab == "general":
		var hint := MENU_STYLE.label("Hold middle in play: mare and act actions", "Faint",
			maxi(11, font_size - 8))
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(hint)
	if tab == "anatomy":
		box.add_child(_placement_target_row(font_size))
	var status := MENU_STYLE.label("", "Faint", font_size - 6)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var row_name := ""
	var row_box: HBoxContainer = null
	for name: String in TABLE.ACTIONS:
		var action: Dictionary = TABLE.ACTIONS[name]
		if not bool(action.get("panel", true)):
			continue
		if str(action.get("tab", "general")) != tab:
			continue
		if not TABLE.action_available(name, target):
			continue
		var row := str(action.get("row", ""))
		if row.is_empty():
			row_name = ""
			row_box = null
			box.add_child(_action_button(name, action, font_size, target, status, false))
			continue
		if row != row_name or row_box == null:
			row_name = row
			row_box = HBoxContainer.new()
			row_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row_box.add_theme_constant_override("separation", 6)
			var caption := MENU_STYLE.label(row, "Faint", maxi(12, font_size - 8))
			caption.custom_minimum_size = Vector2(112, 0)
			caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row_box.add_child(caption)
			box.add_child(row_box)
		row_box.add_child(_action_button(name, action, font_size, target, status, true))
	box.add_child(status)
	list.add_child(box)


## The placement target pill sits above the Anatomy place actions. The backing setting is hidden
## from the declaration rows; this hand-built control is its one widget.
static func _placement_target_row(font_size: int) -> Control:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 6)
	var caption := MENU_STYLE.label("Placement target", "Faint", maxi(12, font_size - 8))
	caption.custom_minimum_size = Vector2(112, 0)
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	var track := PanelContainer.new()
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.add_theme_stylebox_override("panel", MENU_STYLE.rounded(MENU_STYLE.box(
		Color(0.05, 0.02, 0.09, 0.4), Color(1, 1, 1, 0.1), 1, 99, 4, 4)))
	row.add_child(track)
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 4)
	track.add_child(pills)
	var buttons: Array = []
	for value: String in ["default", "mare"]:
		var pill := Button.new()
		pill.text = "Default" if value == "default" else "Pointed mare"
		pill.theme_type_variation = "Segment"
		pill.toggle_mode = true
		pill.custom_minimum_size = Vector2(0, font_size * 1.75)
		pill.add_theme_font_size_override("font_size", font_size - 3)
		pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pill.button_pressed = C.edit_target == value
		pill.set_meta("value", value)
		pill.pressed.connect(_select_placement_target.bind(value, buttons))
		buttons.append(pill)
		pills.add_child(pill)
	return row


static func _select_placement_target(value: String, buttons: Array) -> void:
	C.select_placement_target(value)
	for other: Variant in buttons:
		if other is Button:
			(other as Button).set_pressed_no_signal(str(other.get_meta("value")) == value)


static func _action_button(name: String, action: Dictionary, font_size: int, target: Node,
		status: Label, compact: bool) -> Button:
	var button := Button.new()
	button.text = TABLE.action_short(name, target) if compact \
		else TABLE.action_label(name, target)
	button.tooltip_text = str(action.get("help", ""))
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER if compact else HORIZONTAL_ALIGNMENT_LEFT
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", font_size - 2)
	button.pressed.connect(func() -> void:
		var result := TABLE.run(name, target)
		status.text = result
		# The cycle slots change between Force and Clear after their own click.
		button.text = TABLE.action_short(name, target) if compact \
			else TABLE.action_label(name, target))
	return button


