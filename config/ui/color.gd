extends RefCounted
## The Color tab: the human part's pole and tip pickers, preset swatches, Rainbow and Reset, with
## the mare colour rows beneath. Every value is a declared setting written through the page
## context; a drag updates only the local preview and commits once on release.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WIDGETS := preload("res://mods/unfplap/config/ui/widgets.gd")
const PAGE := preload("res://mods/unfplap/config/ui/page.gd")
const STYLE := preload("res://world/ui/menu_style.gd")

## A preset is a pole colour, or [pole, tip] when the head should differ; otherwise the tip is the
## pole a touch lighter.
const PRESETS := {
	"Human": ["ffe0d0", "ee8a93"],
	"Human2": "f1c9a5",
	"Grey": "CFCFCF",
	"Blue": "4a7bd0",
	"Purple": "E409ED",
	"Red": "D10000",
	"Pink": "f9b8d2",
	"Yellow": "FFFEA8",
	"Vampire": "FFFFFF",
	"Orange": "FFBB00",
}
const TIP_LIGHTEN := 0.15
const RAINBOW_STOPS := ["ff2d2d", "ff9a1f", "ffe61f", "3ddc4a", "2d8cff", "9a4dff"]


## A horizontal gradient bar: click or drag to set the value, left/right keys nudge it.
## `changed` fires on every user move and `released` when the drag or key press is done.
class Bar extends Control:
	signal changed(value: float)
	signal released
	var value := 0.0:
		set(v):
			value = clampf(v, 0.0, 1.0)
			queue_redraw()
	var texture: Texture2D
	var frame_style: StyleBox
	var focus_style: StyleBox
	var handle_color := Color.WHITE
	var handle_outline := Color.BLACK
	var _drag := false

	func _init() -> void:
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_HSIZE

	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, Rect2(Vector2.ZERO, size), false)
		if frame_style != null:
			draw_style_box(frame_style, Rect2(Vector2.ZERO, size))
		var handle := Rect2(value * size.x - 4.0, -2.0, 8.0, size.y + 4.0)
		draw_rect(handle, handle_color)
		draw_rect(handle, handle_outline, false, 1.5)
		if has_focus() and focus_style != null:
			draw_style_box(focus_style, Rect2(Vector2.ZERO, size).grow(2.0))

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			if mouse.button_index != MOUSE_BUTTON_LEFT:
				return
			_drag = mouse.pressed
			if _drag:
				_move(mouse.position.x)
			else:
				released.emit()
		elif event is InputEventMouseMotion and _drag:
			_move((event as InputEventMouseMotion).position.x)
		elif event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right"):
			value += -0.02 if event.is_action_pressed("ui_left") else 0.02
			changed.emit(value)
			released.emit()
			accept_event()

	func _move(x: float) -> void:
		if size.x > 0.0:
			value = x / size.x
			changed.emit(value)


## Fill the Color tab: the player palette card inside the anatomy gate, then the mare colour rows.
static func build(list: VBoxContainer, font_size: int, page: Node, ctx: Dictionary) -> Control:
	var gate := PAGE.anatomy_gate(list, font_size, PAGE.ANATOMY_GATE_NOTE)
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 6)
	gate.add_child(content)
	_build_player(content, font_size, page, ctx)
	var rows := 0
	for setting: TYPES.Declaration in PAGE.decls_for(ctx, TYPES.COLOR):
		if setting.hidden:
			continue
		if rows == 0:
			content.add_child(HSeparator.new())
		WIDGETS.add_row(content, setting, font_size, page, ctx)
		rows += 1
	PAGE.arm_anatomy_gate(gate)
	return null


static func _build_player(parent: VBoxContainer, font_size: int, page: Node,
		ctx: Dictionary) -> void:
	var pole_setting := PAGE.decl(ctx, "part_color")
	var tip_setting := PAGE.decl(ctx, "part_tip_color")
	var rainbow_setting := PAGE.decl(ctx, "part_rainbow")
	if pole_setting == null or tip_setting == null or rainbow_setting == null:
		return
	var refs := {
		"ctx": ctx,
		"page": page,
		"pole_setting": pole_setting,
		"tip_setting": tip_setting,
		"rainbow_setting": rainbow_setting,
		"presets": [],
	}
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", WIDGETS.row_box(page, false))
	parent.add_child(card)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	card.add_child(body)
	refs["pole"] = _build_picker(body, "Pole", "pole", pole_setting, font_size, refs)
	body.add_child(HSeparator.new())
	refs["tip"] = _build_picker(body, "Tip", "tip", tip_setting, font_size, refs)
	_build_swatches(body, font_size, refs)
	var reset := Button.new()
	reset.text = "Reset to default"
	reset.theme_type_variation = "Danger"
	reset.add_theme_font_size_override("font_size", font_size - 2)
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(_reset_defaults.bind(refs))
	body.add_child(reset)
	refs["reset"] = reset
	_refresh_state(refs)


static func _build_picker(parent: VBoxContainer, title: String, part: String,
		setting: TYPES.Declaration, font_size: int, refs: Dictionary) -> Dictionary:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	parent.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)
	var label := STYLE.label(title, "", font_size)
	label.custom_minimum_size.x = float(font_size) * 3.5
	head.add_child(label)
	var preview := ColorRect.new()
	preview.custom_minimum_size = Vector2(float(font_size) * 5.0, float(font_size) * 1.3)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(preview)
	var hue_stops := Gradient.new()
	hue_stops.offsets = PackedFloat32Array([0.0, 1.0 / 6.0, 2.0 / 6.0, 3.0 / 6.0,
		4.0 / 6.0, 5.0 / 6.0, 1.0])
	hue_stops.colors = PackedColorArray([
		Color.from_hsv(0.0, 1.0, 1.0), Color.from_hsv(1.0 / 6.0, 1.0, 1.0),
		Color.from_hsv(2.0 / 6.0, 1.0, 1.0), Color.from_hsv(3.0 / 6.0, 1.0, 1.0),
		Color.from_hsv(4.0 / 6.0, 1.0, 1.0), Color.from_hsv(5.0 / 6.0, 1.0, 1.0),
		Color.from_hsv(1.0, 1.0, 1.0)])
	var hue := _bar(box, "Hue", font_size, hue_stops)
	var sat_stops := Gradient.new()
	sat_stops.offsets = PackedFloat32Array([0.0, 1.0])
	sat_stops.colors = PackedColorArray([Color.WHITE, Color.WHITE])
	var sat := _bar(box, "Saturation", font_size, sat_stops)
	var picker := {
		"part": part,
		"setting": setting,
		"hue": hue,
		"sat": sat,
		"sat_stops": sat_stops,
		"preview": preview,
	}
	hue.changed.connect(func(_value: float) -> void: _preview_color(picker))
	sat.changed.connect(func(_value: float) -> void: _preview_color(picker))
	hue.released.connect(func() -> void: _commit_picker(picker, refs))
	sat.released.connect(func() -> void: _commit_picker(picker, refs))
	_show_color(picker, setting.get_color())
	return picker


static func _build_swatches(parent: VBoxContainer, font_size: int, refs: Dictionary) -> void:
	var swatches := HFlowContainer.new()
	swatches.add_theme_constant_override("h_separation", 8)
	swatches.add_theme_constant_override("v_separation", 8)
	parent.add_child(swatches)
	var size := Vector2(float(font_size) * 2.4, float(font_size) * 1.7)
	for preset: String in PRESETS:
		var entry: Variant = PRESETS[preset]
		var pole := Color(str(entry[0] if entry is Array else entry))
		var tip := Color(str(entry[1])) if entry is Array else pole.lightened(TIP_LIGHTEN)
		var swatch := Button.new()
		swatch.tooltip_text = preset
		swatch.custom_minimum_size = size
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		swatch.pressed.connect(_apply_preset.bind(pole, tip, refs))
		swatches.add_child(swatch)
		(refs["presets"] as Array).append({
			"button": swatch,
			"pole": pole,
			"tip": tip,
		})
	var rainbow := Button.new()
	rainbow.tooltip_text = "Rainbow"
	rainbow.custom_minimum_size = Vector2(float(font_size) * 4.2, float(font_size) * 1.7)
	rainbow.icon = _rainbow_strip()
	rainbow.expand_icon = true
	rainbow.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	rainbow.pressed.connect(_activate_rainbow.bind(refs))
	swatches.add_child(rainbow)
	refs["rainbow"] = rainbow


static func _bar(parent: VBoxContainer, title: String, font_size: int,
		gradient: Gradient) -> Bar:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var label := STYLE.label(title, "Muted", font_size - 3)
	label.custom_minimum_size.x = float(font_size) * 5.0
	row.add_child(label)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(1, 0)
	texture.width = 128
	texture.height = 8
	var bar := Bar.new()
	bar.texture = texture
	bar.custom_minimum_size = Vector2(float(font_size) * 12.0, float(font_size) * 1.4)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.frame_style = STYLE.rounded(STYLE.box(Color.TRANSPARENT, Color(1, 1, 1, 0.22),
		1, 6, 0, 0))
	bar.focus_style = STYLE.rounded(STYLE.box(Color.TRANSPARENT, STYLE.PINK, 2, 8, 0, 0))
	bar.handle_color = STYLE.CREAM
	bar.handle_outline = STYLE.INK
	row.add_child(bar)
	return bar


static func _rainbow_strip() -> Texture2D:
	var gradient := Gradient.new()
	var colors := PackedColorArray()
	var offsets := PackedFloat32Array()
	for i: int in RAINBOW_STOPS.size():
		colors.append(Color(str(RAINBOW_STOPS[i])))
		offsets.append(float(i) / float(RAINBOW_STOPS.size() - 1))
	gradient.colors = colors
	gradient.offsets = offsets
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(1, 0)
	texture.width = 128
	texture.height = 32
	return texture


static func _show_color(picker: Dictionary, color: Color) -> void:
	var hue: Bar = picker["hue"]
	var sat: Bar = picker["sat"]
	hue.value = color.h
	sat.value = color.s
	var stops: Gradient = picker["sat_stops"]
	stops.set_color(0, Color.WHITE)
	stops.set_color(1, Color.from_hsv(color.h, 1.0, 1.0))
	var preview: ColorRect = picker["preview"]
	preview.color = color


static func _preview_color(picker: Dictionary) -> void:
	var hue: Bar = picker["hue"]
	var sat: Bar = picker["sat"]
	var stops: Gradient = picker["sat_stops"]
	stops.set_color(0, Color.WHITE)
	stops.set_color(1, Color.from_hsv(hue.value, 1.0, 1.0))
	var preview: ColorRect = picker["preview"]
	preview.color = Color.from_hsv(hue.value, sat.value, 1.0)


static func _commit_picker(picker: Dictionary, refs: Dictionary) -> void:
	var hue: Bar = picker["hue"]
	var sat: Bar = picker["sat"]
	var color := Color.from_hsv(hue.value, sat.value, 1.0)
	_store_part(str(picker["part"]), color, refs)
	var setting: TYPES.Declaration = picker["setting"]
	_show_color(picker, setting.get_color())
	_refresh_state(refs)


static func _store_part(part: String, color: Color, refs: Dictionary) -> void:
	var ctx: Dictionary = refs["ctx"]
	var page: Node = refs["page"]
	var setting: TYPES.Declaration = refs["pole_setting"] if part == "pole" \
		else refs["tip_setting"]
	WIDGETS.store(ctx, setting, color, page)
	_turn_rainbow_off(refs)


static func _turn_rainbow_off(refs: Dictionary) -> void:
	var setting: TYPES.Declaration = refs["rainbow_setting"]
	if setting.get_bool():
		WIDGETS.store(refs["ctx"], setting, false, refs["page"])


static func _apply_preset(pole: Color, tip: Color, refs: Dictionary) -> void:
	var ctx: Dictionary = refs["ctx"]
	var page: Node = refs["page"]
	WIDGETS.store(ctx, refs["pole_setting"], pole, page)
	WIDGETS.store(ctx, refs["tip_setting"], tip, page)
	_turn_rainbow_off(refs)
	_refresh_pickers(refs)
	_refresh_state(refs)


static func _activate_rainbow(refs: Dictionary) -> void:
	var ctx: Dictionary = refs["ctx"]
	var page: Node = refs["page"]
	WIDGETS.store(ctx, refs["rainbow_setting"], true, page)
	_refresh_state(refs)


static func _reset_defaults(refs: Dictionary) -> void:
	var pole_setting: TYPES.Declaration = refs["pole_setting"]
	var tip_setting: TYPES.Declaration = refs["tip_setting"]
	var rainbow_setting: TYPES.Declaration = refs["rainbow_setting"]
	pole_setting.reset()
	tip_setting.reset()
	rainbow_setting.reset()
	WIDGETS.redraw(refs["page"])
	_refresh_pickers(refs)
	_refresh_state(refs)


static func _refresh_pickers(refs: Dictionary) -> void:
	var pole_setting: TYPES.Declaration = refs["pole_setting"]
	var tip_setting: TYPES.Declaration = refs["tip_setting"]
	_show_color(refs["pole"], pole_setting.get_color())
	_show_color(refs["tip"], tip_setting.get_color())


static func _refresh_state(refs: Dictionary) -> void:
	var pole_setting: TYPES.Declaration = refs["pole_setting"]
	var tip_setting: TYPES.Declaration = refs["tip_setting"]
	var rainbow_on: bool = (refs["rainbow_setting"] as TYPES.Declaration).get_bool()
	var pole := pole_setting.get_color()
	var tip := tip_setting.get_color()
	_set_rainbow_selected(refs["rainbow"], rainbow_on)
	for entry: Variant in refs["presets"] as Array:
		var swatch: Dictionary = entry
		var preset_pole: Color = swatch["pole"]
		var preset_tip: Color = swatch["tip"]
		var selected := not rainbow_on \
			and _same_color(pole, preset_pole) \
			and _same_color(tip, preset_tip)
		_style_swatch(swatch["button"], preset_pole, selected)
	var reset: Button = refs["reset"]
	reset.disabled = not rainbow_on \
		and _same_color(pole, _default_color(pole_setting)) \
		and _same_color(tip, _default_color(tip_setting))


static func _style_swatch(button: Button, color: Color, selected: bool) -> void:
	var border := STYLE.PINK if selected else Color(1, 1, 1, 0.18)
	var width := 2 if selected else 1
	button.add_theme_stylebox_override("normal",
		STYLE.rounded(STYLE.box(color, border, width, 10, 4, 4)))
	var hover := STYLE.rounded(STYLE.box(color.lightened(0.08), STYLE.PINK, 2, 10, 4, 4))
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("focus",
		STYLE.rounded(STYLE.box(Color.TRANSPARENT, STYLE.PINK, 2, 12, 4, 4)))
	button.set_meta("selected", selected)


static func _set_rainbow_selected(button: Button, active: bool) -> void:
	if active:
		var lit := STYLE.rounded(STYLE.box(Color(STYLE.ROSE, 0.28), STYLE.PINK, 2, 14, 6, 4))
		button.add_theme_stylebox_override("normal", lit)
		button.add_theme_stylebox_override("hover", lit)
		button.add_theme_stylebox_override("pressed", lit)
		button.add_theme_stylebox_override("hover_pressed", lit)
	else:
		for state: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			button.remove_theme_stylebox_override(state)
	button.set_meta("selected", active)


static func _default_color(setting: TYPES.Declaration) -> Color:
	var value: Variant = setting.default
	if value is Color:
		return value as Color
	return Color.from_string(str(value), setting.get_color())


static func _same_color(a: Color, b: Color) -> bool:
	return a.to_html(false) == b.to_html(false)
