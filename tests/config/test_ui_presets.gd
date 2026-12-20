extends "res://mods/unfplap/tests/support/suite.gd"
## The Anatomy player colour rows: generic pickers and flag, the preset swatches, Reset and the
## returned mare colour rows.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_ui_presets.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PAGE := preload("res://mods/unfplap/config/ui/page.gd")
const PRESETS := preload("res://mods/unfplap/config/ui/presets.gd")


func run() -> void:
	_check_color_rows()
	if failures == 0:
		print("CONFIG_UI_PRESETS_PASS")
	finish()


func _context() -> Dictionary:
	return C._ui_context(Callable())


func _check_color_rows() -> void:
	var saved := {
		"anatomy_mode": C.anatomy_mode,
		"part_color": C.part_color,
		"part_tip_color": C.part_tip_color,
		"part_rainbow": C.part_rainbow,
	}
	C._set_value("anatomy_mode", "always")
	C._set_value("part_color", Color("57a857"))
	C._set_value("part_tip_color", Color("9ebd6b"))
	C._set_value("part_rainbow", false)
	var list := VBoxContainer.new()
	root.add_child(list)
	PAGE.build(list, TYPES.ANATOMY, 16, null, _context())

	var labels: Array = []
	_collect_labels(list, labels)
	for text: String in ["Pole colour", "Tip colour", "Rainbow", "Presets",
			"Reset to default", "Inner folds colour", "Clitoris colour"]:
		check(labels.has(text), "the Anatomy tab draws %s" % text)
	check(not labels.has("Hue") and not labels.has("Saturation"),
		"the colour rows draw no Hue or Saturation sliders")
	check(_find_released_control(list) == null, "the Anatomy tab has no hand-built slider")

	var pole_picker := _picker_for(list, "Pole colour")
	var tip_picker := _picker_for(list, "Tip colour")
	check(pole_picker != null, "the Pole colour row uses the generic colour picker")
	check(tip_picker != null, "the Tip colour row uses the generic colour picker")
	if pole_picker != null and tip_picker != null:
		check_eq(pole_picker.color.to_html(false), C.part_color.to_html(false),
			"the Pole picker reads the saved colour")
		check_eq(tip_picker.color.to_html(false), C.part_tip_color.to_html(false),
			"the Tip picker reads the saved colour")
	var rainbow_check := _check_for(list, "Rainbow")
	check(rainbow_check != null, "the Rainbow row uses the generic flag control")
	check(_picker_for(list, "Inner folds colour") is ColorPickerButton,
		"the mare colour rows use the generic colour picker")
	check(_picker_for(list, "Clitoris colour") is ColorPickerButton,
		"the clitoris colour row uses the generic colour picker")

	var tooltips: Array = []
	_collect_tooltips(list, tooltips)
	for preset: String in PRESETS.PRESETS:
		check(tooltips.has(preset), "the preset row has the %s swatch" % preset)
	check(not tooltips.has("Rainbow"), "Rainbow is a flag row rather than a swatch")

	var human := _button_tooltip(list, "Human")
	check(human != null, "the Human preset is a button")
	if human != null:
		human.pressed.emit()
		check_eq(C.part_color.to_html(false), Color("ffe0d0").to_html(false),
			"a preset writes the pole colour")
		check_eq(C.part_tip_color.to_html(false), Color("ee8a93").to_html(false),
			"a two-colour preset writes its own tip")
		check(not C.part_rainbow, "choosing a preset turns Rainbow off")
		if pole_picker != null and tip_picker != null:
			check_eq(pole_picker.color.to_html(false), C.part_color.to_html(false),
				"a preset moves the Pole picker")
			check_eq(tip_picker.color.to_html(false), C.part_tip_color.to_html(false),
				"a preset moves the Tip picker")

	var blue := _button_tooltip(list, "Blue")
	if blue != null:
		blue.pressed.emit()
		var blue_tip := Color("4a7bd0").lightened(PRESETS.TIP_LIGHTEN)
		check_eq(C.part_color.to_html(false), Color("4a7bd0").to_html(false),
			"a one-colour preset writes its pole")
		check_eq(C.part_tip_color.to_html(false), blue_tip.to_html(false),
			"a one-colour preset lightens the tip")

	C._set_value("part_rainbow", true)
	if pole_picker != null:
		pole_picker.color = Color("123456")
		pole_picker.color_changed.emit(Color("123456"))
		check_eq(C.part_color.to_html(false), Color("123456").to_html(false),
			"the generic colour picker writes the pole colour")
		check(not C.part_rainbow, "editing a colour picker turns Rainbow off")

	C._set_value("part_rainbow", true)
	var reset := _find_button_text(list, "Reset to default")
	check(reset != null, "the preset row has the Reset button")
	if reset != null:
		reset.pressed.emit()
		var pole_default := Color.from_string(str(C._decl("part_color").default), C.part_color)
		var tip_default := Color.from_string(str(C._decl("part_tip_color").default),
			C.part_tip_color)
		check_eq(C.part_color.to_html(false), pole_default.to_html(false),
			"Reset restores the pole default")
		check_eq(C.part_tip_color.to_html(false), tip_default.to_html(false),
			"Reset restores the tip default")
		check(not C.part_rainbow, "Reset turns Rainbow off")
		if pole_picker != null and tip_picker != null:
			check_eq(pole_picker.color.to_html(false), pole_default.to_html(false),
				"Reset refreshes the Pole picker")
			check_eq(tip_picker.color.to_html(false), tip_default.to_html(false),
				"Reset refreshes the Tip picker")

	list.free()
	C._set_value("part_color", saved["part_color"])
	C._set_value("part_tip_color", saved["part_tip_color"])
	C._set_value("part_rainbow", saved["part_rainbow"])
	C._set_value("anatomy_mode", saved["anatomy_mode"])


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


func _collect_tooltips(node: Node, out: Array) -> void:
	if node is Control and not (node as Control).tooltip_text.is_empty():
		if not out.has((node as Control).tooltip_text):
			out.append((node as Control).tooltip_text)
	for child: Node in node.get_children():
		_collect_tooltips(child, out)


func _find_released_control(node: Node) -> Control:
	if node is Control and node.has_signal("released"):
		return node as Control
	for child: Node in node.get_children():
		var found := _find_released_control(child)
		if found != null:
			return found
	return null


func _button_tooltip(node: Node, tooltip: String) -> Button:
	if node is Button and (node as Button).tooltip_text == tooltip:
		return node as Button
	for child: Node in node.get_children():
		var found := _button_tooltip(child, tooltip)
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


func _find_label_text(node: Node, text: String) -> Label:
	if node is Label and (node as Label).text.strip_edges() == text:
		return node as Label
	for child: Node in node.get_children():
		var found := _find_label_text(child, text)
		if found != null:
			return found
	return null


func _picker_for(node: Node, label_text: String) -> ColorPickerButton:
	var label := _find_label_text(node, label_text)
	if label == null or label.get_parent() == null or label.get_parent().get_parent() == null:
		return null
	var row := label.get_parent().get_parent()
	for child: Node in row.find_children("*", "ColorPickerButton", true, false):
		return child as ColorPickerButton
	return null


func _check_for(node: Node, label_text: String) -> CheckButton:
	var label := _find_label_text(node, label_text)
	if label == null or label.get_parent() == null or label.get_parent().get_parent() == null:
		return null
	var row := label.get_parent().get_parent()
	for child: Node in row.find_children("*", "CheckButton", true, false):
		return child as CheckButton
	return null
