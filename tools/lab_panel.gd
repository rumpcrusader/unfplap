extends CanvasLayer
## The lab's own panel, opened with Shift+F9. It owns no game state: every button asks the lab to save or
## reset the test ponies' spots, send them to the library, or bring one in front of Anon. The panel
## frees the mouse while it is open and gives the previous mode back on close.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("tools/lab_panel")

signal save_requested
signal reset_requested
signal library_requested
signal bring_requested(id: String)

const TOGGLE_KEY := KEY_F9
const PANEL_WIDTH := 340.0
const VIEW_MARGIN := 24.0

var _panel: PanelContainer
var _rows: VBoxContainer
var _status: Label
## The mouse mode the game had before the panel opened.
var _previous_mouse := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	hide()


## Fill the panel's mare rows. The lab passes its test ids; an id with a known character row shows
## that name, anything else shows the id.
func setup(ids: Array) -> void:
	if _rows == null:
		return
	for value: Variant in ids:
		var id := str(value)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 20)
		var label := Label.new()
		var named := str(C.char(id).name).strip_edges()
		label.text = named if not named.is_empty() else id
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		label.add_theme_font_size_override("font_size", 16)
		row.add_child(label)
		var button := Button.new()
		button.text = "Bring"
		button.tooltip_text = "Bring %s in front of Anon" % label.text
		button.pressed.connect(bring_requested.emit.bind(id))
		row.add_child(button)
		_rows.add_child(row)
	_fit()


## The one status line the lab writes after an action.
func set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var margin := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var title := Label.new()
	title.text = "unfplap lab"
	title.add_theme_font_size_override("font_size", 20)
	column.add_child(title)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	column.add_child(buttons)
	var save := Button.new()
	save.text = "Save spots"
	save.tooltip_text = "Remember every test pony's current standing spot for the next run"
	save.pressed.connect(save_requested.emit)
	buttons.add_child(save)
	var reset := Button.new()
	reset.text = "Reset spots"
	reset.tooltip_text = "Forget the saved spots and use the built-in table"
	reset.pressed.connect(reset_requested.emit)
	buttons.add_child(reset)
	var library := Button.new()
	library.text = "All to library"
	library.tooltip_text = "Put every test pony in the row outside Golden Oak Library"
	library.pressed.connect(library_requested.emit)
	column.add_child(library)
	column.add_child(HSeparator.new())
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 4)
	column.add_child(_rows)
	column.add_child(HSeparator.new())
	_status = Label.new()
	_status.add_theme_font_size_override("font_size", 14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_status.text = "Save spots keeps this layout for the next run."
	column.add_child(_status)
	var hint := Label.new()
	hint.text = "Shift+F9 closes the panel"
	hint.add_theme_font_size_override("font_size", 13)
	hint.modulate = Color(1.0, 1.0, 1.0, 0.65)
	column.add_child(hint)
	_panel.custom_minimum_size = Vector2(PANEL_WIDTH, 0)
	_fit()


func _fit() -> void:
	if not is_instance_valid(_panel):
		return
	var viewport := get_viewport()
	if viewport == null:
		return
	_panel.size = _panel.get_combined_minimum_size()
	_panel.position = viewport.get_visible_rect().size - _panel.size - Vector2(VIEW_MARGIN, VIEW_MARGIN)


func _toggle() -> void:
	visible = not visible
	if visible:
		_previous_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_fit()
		L.debug("panel opened")
	else:
		Input.mouse_mode = _previous_mouse
		L.debug("panel closed")


func _input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo or not key.shift_pressed or key.physical_keycode != TOGGLE_KEY:
		return
	_toggle()
	get_viewport().set_input_as_handled()
