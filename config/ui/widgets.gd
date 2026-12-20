extends RefCounted
## The generic setting rows: a flag, a number as a spin box or slider, a choice as pills or a
## dropdown, a colour swatch and a multi-select. Every row writes through the page context.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const STYLE := preload("res://world/ui/menu_style.gd")

## Choices at most in a pill track, and the longest label one may hold: past either, the row keeps
## a dropdown, which cannot overflow the card.
const MOST_PILLS := 4
const PILL_LABEL_CHARS := 18


## A collapsible section heading in the menu's open-row look: the `Tab` variation accents it while
## open. A subheading is smaller and indented.
static func heading(text: String, font_size: int, sub: bool, open := true) -> Button:
	var button := Button.new()
	button.text = ("        " + text) if sub else text
	button.toggle_mode = true
	button.button_pressed = open
	button.theme_type_variation = "Tab"
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.clip_text = true
	button.add_theme_font_size_override("font_size", maxi(12, font_size - (5 if sub else 2)))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return button


static func add_row(parent: VBoxContainer, setting: TYPES.Declaration, font_size: int,
		page: Node, ctx: Dictionary) -> Control:
	if setting == null:
		return null
	var card := PanelContainer.new()
	var idle := row_box(page, false)
	var hover := row_box(page, true)
	card.add_theme_stylebox_override("panel", idle)
	card.mouse_filter = Control.MOUSE_FILTER_PASS
	card.mouse_entered.connect(func() -> void:
		card.add_theme_stylebox_override("panel", hover)
		redraw(page))
	card.mouse_exited.connect(func() -> void:
		card.add_theme_stylebox_override("panel", idle)
		redraw(page))
	parent.add_child(card)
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
	if not setting.help.is_empty():
		var help := STYLE.label(setting.help, "Faint", font_size - 5)
		help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		texts.add_child(help)
	var control: Control = null
	match setting.kind:
		TYPES.KIND_FLAG:
			control = check(setting, font_size, page, ctx)
		TYPES.KIND_NUM:
			control = slider(setting, font_size, page, ctx) if setting.slider \
				else spin(setting, font_size, page, ctx)
		TYPES.KIND_CHOICE:
			control = choice(setting, font_size, page, ctx)
		TYPES.KIND_COLOR:
			control = color(setting, font_size, page, ctx)
		TYPES.KIND_LIST:
			add_list(block, setting, font_size, page, ctx)
	if control != null:
		row.add_child(control)
	return control


## A row's card: the page's own idle/hover box when it exposes them (it stores both at setup),
## else the same box built from the menu style.
static func row_box(page: Node, hover: bool) -> StyleBox:
	var stored: Variant = null
	if is_instance_valid(page):
		stored = page.get("_row_hover" if hover else "_row_idle")
	if stored is StyleBox:
		return stored as StyleBox
	if hover:
		return STYLE.rounded(STYLE.box(Color(1, 1, 1, 0.085), Color(STYLE.PINK, 0.45), 1, 16, 16, 9))
	return STYLE.rounded(STYLE.box(Color(1, 1, 1, 0.045), Color(1, 1, 1, 0.07), 1, 16, 16, 9))


## A switch and its Off/On state, as the page's boolean rows show them.
static func check(setting: TYPES.Declaration, font_size: int, page: Node,
		ctx: Dictionary) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var state := STYLE.label("", "Muted", font_size - 2)
	state.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(state)
	var check := CheckButton.new()
	check.button_pressed = setting.get_bool()
	check.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	check.set_meta("no_lift", true)
	check.toggled.connect(func(on: bool) -> void:
		state.text = "On" if on else "Off"
		store(ctx, setting, on, page))
	state.text = "On" if check.button_pressed else "Off"
	box.add_child(check)
	return box


## A colour swatch; its popup is Godot's ColorPicker with HSV/RGB sliders and the hex field.
static func color(setting: TYPES.Declaration, font_size: int, page: Node,
		ctx: Dictionary) -> ColorPickerButton:
	var button := ColorPickerButton.new()
	button.custom_minimum_size = Vector2(float(font_size) * 5.0, float(font_size) * 1.6)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.edit_alpha = false
	button.color = setting.get_color()
	button.color_changed.connect(func(color: Color) -> void:
		store(ctx, setting, color, page))
	return button


static func spin(setting: TYPES.Declaration, font_size: int, page: Node,
		ctx: Dictionary) -> SpinBox:
	var scale := setting.scale
	if is_zero_approx(scale):
		scale = 1.0
	var spin := SpinBox.new()
	spin.min_value = setting.low * scale
	spin.max_value = setting.high * scale
	spin.step = setting.step if setting.step > 0.0 else 0.01 * scale
	spin.suffix = setting.unit
	spin.add_theme_font_size_override("font_size", font_size - 2)
	spin.custom_minimum_size.x = float(font_size) * 10.0
	spin.value = setting.get_num() * scale
	spin.value_changed.connect(func(value: float) -> void:
		store(ctx, setting, value / scale, page))
	return spin


## A number as the page's own slider row: the track, then its value beside it. The stored value
## keeps the schema units; `scale` only changes what the player sees.
static func slider(setting: TYPES.Declaration, font_size: int, page: Node,
		ctx: Dictionary) -> HBoxContainer:
	var scale := setting.scale
	if is_zero_approx(scale):
		scale = 1.0
	var unit := setting.unit
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var slider := HSlider.new()
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.scrollable = false
	slider.focus_mode = Control.FOCUS_ALL
	slider.min_value = setting.low * scale
	slider.max_value = setting.high * scale
	slider.step = setting.step if setting.step > 0.0 else 0.01 * scale
	slider.custom_minimum_size = Vector2(float(font_size) * 9.0, font_size * 1.6)
	slider.value = setting.get_num() * scale
	var value := STYLE.label("", "Muted", font_size - 2)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.custom_minimum_size.x = float(font_size) * 3.0
	value.text = slider_text(slider.value, unit)
	slider.value_changed.connect(func(at: float) -> void:
		value.text = slider_text(at, unit)
		store(ctx, setting, at / scale, page))
	box.add_child(slider)
	box.add_child(value)
	return box


static func slider_text(value: float, unit: String) -> String:
	var rounded := roundf(value)
	var text := String.num(rounded, 0) if absf(value - rounded) < 0.001 else String.num(value, 1)
	return text + unit


## A choice: a few short values as the page's Segment pills in one track, otherwise the themed
## dropdown, which cannot overflow the row.
static func choice(setting: TYPES.Declaration, font_size: int, page: Node,
		ctx: Dictionary) -> Control:
	var texts: Array[String] = []
	for index: int in setting.options.size():
		texts.append(setting.labels[index] if index < setting.labels.size()
			else setting.options[index])
	if pills_fit(texts, font_size, page):
		return pills(setting, texts, font_size, page, ctx)
	var option := OptionButton.new()
	for index: int in setting.options.size():
		option.add_item(texts[index])
		option.set_item_metadata(index, setting.options[index])
	var current := setting.get_choice()
	for index: int in option.item_count:
		if str(option.get_item_metadata(index)) == current:
			option.select(index)
			break
	option.add_theme_font_size_override("font_size", font_size - 2)
	option.item_selected.connect(func(index: int) -> void:
		store(ctx, setting, str(option.get_item_metadata(index)), page))
	return option


## A few short choices fit side by side, measured as the page measures them: the pills, their
## padding and the track's, against the room a row's control has.
static func pills_fit(texts: Array[String], font_size: int, page: Node) -> bool:
	if texts.size() < 2 or texts.size() > MOST_PILLS:
		return false
	for text: String in texts:
		if text.length() > PILL_LABEL_CHARS:
			return false
	var room := 0.0
	if is_instance_valid(page) and typeof(page.get("_room")) == TYPE_FLOAT:
		room = float(page.get("_room"))
	if room <= 0.0:
		return true
	var width := 10.0 + 4.0 * (texts.size() - 1)
	for text: String in texts:
		width += STYLE.BOLD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			font_size - 4).x + 30.0
	return width <= room


## Every value a pill in one track, the chosen one lit, one press picks another.
static func pills(setting: TYPES.Declaration, texts: Array[String], font_size: int,
		page: Node, ctx: Dictionary) -> Control:
	var track := PanelContainer.new()
	track.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track.add_theme_stylebox_override("panel", STYLE.rounded(STYLE.box(
		Color(0.05, 0.02, 0.09, 0.4), Color(1, 1, 1, 0.1), 1, 99, 4, 4)))
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 4)
	track.add_child(pills)
	var current := setting.get_choice()
	for index: int in setting.options.size():
		var pill := Button.new()
		pill.text = texts[index]
		pill.theme_type_variation = "Segment"
		pill.toggle_mode = true
		pill.custom_minimum_size = Vector2(0, font_size * 1.75)
		pill.add_theme_font_size_override("font_size", font_size - 4)
		pill.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pill.button_pressed = setting.options[index] == current
		pill.pressed.connect(func() -> void:
			choose_pill(pills, index, setting, page, ctx))
		pills.add_child(pill)
	return track


static func choose_pill(pills: HBoxContainer, index: int, setting: TYPES.Declaration,
		page: Node, ctx: Dictionary) -> void:
	for at: int in pills.get_child_count():
		(pills.get_child(at) as Button).set_pressed_no_signal(at == index)
	store(ctx, setting, setting.options[index], page)


## A set of options stored as an array: one check per option, saved as the checked list.
static func add_list(parent: VBoxContainer, setting: TYPES.Declaration, font_size: int,
		page: Node, ctx: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var selected := setting.get_list()
	var checks: Dictionary = {}
	for option: String in setting.options:
		var check := CheckButton.new()
		check.text = option.capitalize()
		check.button_pressed = selected.has(option)
		check.add_theme_font_size_override("font_size", font_size - 3)
		row.add_child(check)
		checks[option] = check
	for key: String in checks:
		(checks[key] as CheckButton).toggled.connect(func(_on: bool) -> void:
			var values: Array[String] = []
			for name: String in checks:
				if (checks[name] as CheckButton).button_pressed:
					values.append(name)
			store(ctx, setting, values, page))


static func store(ctx: Dictionary, setting: TYPES.Declaration, value: Variant,
		page: Node) -> void:
	ctx.store.call(setting, value)
	redraw(page)


## Canvas hosts (the title screen, the pause menu) draw on demand, so an edit asks for a repaint.
static func redraw(page: Node) -> void:
	if is_instance_valid(page):
		_settings_page_redraw(page)


## Ask the game's settings page to repaint; nothing happens without its own redraw.
static func _settings_page_redraw(page: Node) -> void:
	if is_instance_valid(page) and page.has_method("_redraw"):
		page.call("_redraw")
