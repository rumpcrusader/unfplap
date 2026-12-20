extends RefCounted
## Preset swatches paint both player colours at once from fixed content; the colour rows stay
## generic pickers, so this is the one hand-built row inside the Anatomy section.

const TYPES := preload("res://mods/unfplap/config/types.gd")
const WIDGETS := preload("res://mods/unfplap/config/ui/widgets.gd")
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


## Build the preset card under the You section's colour rows, with its Reset button.
static func build(parent: VBoxContainer, font_size: int, page: Node, ctx: Dictionary,
		pole_setting: TYPES.Declaration, tip_setting: TYPES.Declaration,
		rainbow_setting: TYPES.Declaration, pole_picker: ColorPickerButton,
		tip_picker: ColorPickerButton) -> Control:
	if pole_setting == null or tip_setting == null or rainbow_setting == null:
		return null
	var refs := {
		"ctx": ctx,
		"page": page,
		"pole_setting": pole_setting,
		"tip_setting": tip_setting,
		"rainbow_setting": rainbow_setting,
		"pole_picker": pole_picker,
		"tip_picker": tip_picker,
	}
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", WIDGETS.row_box(page, false))
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var label := STYLE.label("Presets", "", font_size)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var swatches := HFlowContainer.new()
	swatches.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	swatches.add_theme_constant_override("h_separation", 8)
	swatches.add_theme_constant_override("v_separation", 8)
	row.add_child(swatches)
	var size := Vector2(float(font_size) * 2.4, float(font_size) * 1.7)
	for preset: String in PRESETS:
		var entry: Variant = PRESETS[preset]
		var pole := Color(str(entry[0] if entry is Array else entry))
		var tip := Color(str(entry[1])) if entry is Array else pole.lightened(TIP_LIGHTEN)
		var swatch := Button.new()
		swatch.tooltip_text = preset
		swatch.custom_minimum_size = size
		swatch.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_swatch(swatch, pole)
		swatch.pressed.connect(_apply_preset.bind(pole, tip, refs))
		swatches.add_child(swatch)
	var reset := Button.new()
	reset.text = "Reset to default"
	reset.theme_type_variation = "Danger"
	reset.add_theme_font_size_override("font_size", font_size - 2)
	reset.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	reset.pressed.connect(_reset_defaults.bind(refs))
	row.add_child(reset)
	return card


static func _style_swatch(button: Button, color: Color) -> void:
	button.add_theme_stylebox_override("normal",
		STYLE.rounded(STYLE.box(color, Color(1, 1, 1, 0.18), 1, 10, 4, 4)))
	var hover := STYLE.rounded(STYLE.box(color.lightened(0.08), STYLE.PINK, 2, 10, 4, 4))
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("hover_pressed", hover)
	button.add_theme_stylebox_override("focus",
		STYLE.rounded(STYLE.box(Color.TRANSPARENT, STYLE.PINK, 2, 12, 4, 4)))


static func _apply_preset(pole: Color, tip: Color, refs: Dictionary) -> void:
	var ctx: Dictionary = refs["ctx"]
	var page: Node = refs["page"]
	var pole_setting: TYPES.Declaration = refs["pole_setting"]
	var tip_setting: TYPES.Declaration = refs["tip_setting"]
	WIDGETS.store(ctx, pole_setting, pole, page)
	WIDGETS.store(ctx, tip_setting, tip, page)
	_turn_rainbow_off(refs)
	_set_picker(refs["pole_picker"], pole)
	_set_picker(refs["tip_picker"], tip)


static func _turn_rainbow_off(refs: Dictionary) -> void:
	var rainbow: TYPES.Declaration = refs["rainbow_setting"]
	if rainbow.get_bool():
		WIDGETS.store(refs["ctx"], rainbow, false, refs["page"])


static func _reset_defaults(refs: Dictionary) -> void:
	var pole_setting: TYPES.Declaration = refs["pole_setting"]
	var tip_setting: TYPES.Declaration = refs["tip_setting"]
	var rainbow_setting: TYPES.Declaration = refs["rainbow_setting"]
	pole_setting.reset()
	tip_setting.reset()
	rainbow_setting.reset()
	_set_picker(refs["pole_picker"], pole_setting.get_color())
	_set_picker(refs["tip_picker"], tip_setting.get_color())
	WIDGETS.redraw(refs["page"])


static func _set_picker(picker: ColorPickerButton, color: Color) -> void:
	if not is_instance_valid(picker):
		return
	picker.set_block_signals(true)
	picker.color = color
	picker.set_block_signals(false)
