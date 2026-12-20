extends "res://mods/unfplap/tests/support/suite.gd"
## The Color tab: the player palette pickers, presets, Rainbow, Reset and the mare colour rows.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_ui_color.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const COLOR_UI := preload("res://mods/unfplap/config/ui/color.gd")
const PAGE := preload("res://mods/unfplap/config/ui/page.gd")


func run() -> void:
	_check_color_ui()
	if failures == 0:
		print("CONFIG_UI_COLOR_PASS")
	finish()


func _context() -> Dictionary:
	return C._ui_context(Callable())


func _check_color_ui() -> void:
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
	PAGE.build(list, TYPES.COLOR, 16, null, _context())

	var labels: Array = []
	_collect_labels(list, labels)
	for text: String in ["Pole", "Tip", "Hue", "Saturation", "Reset to default",
			"Inner folds colour", "Clitoris colour"]:
		check(labels.has(text), "the Color tab draws %s" % text)
	var tooltips: Array = []
	_collect_tooltips(list, tooltips)
	for preset: String in COLOR_UI.PRESETS:
		check(tooltips.has(preset), "the Color tab has the %s swatch" % preset)
	check(tooltips.has("Rainbow"), "the Color tab has the Rainbow swatch")

	var pole_preview := _preview_for(list, "Pole")
	var tip_preview := _preview_for(list, "Tip")
	check(pole_preview != null and tip_preview != null,
		"both pickers draw a preview in the Color tab")
	if pole_preview != null and tip_preview != null:
		check_eq(pole_preview.color.to_html(false), C.part_color.to_html(false),
			"the Pole preview reads the saved colour")
		check_eq(tip_preview.color.to_html(false), C.part_tip_color.to_html(false),
			"the Tip preview reads the saved colour")
	var bars: Array = []
	_collect_bars(list, bars)
	check_eq(bars.size(), 4, "the Color tab draws a Hue and Saturation bar per picker")

	# A two-colour preset stores both through the funnel and refreshes the pickers.
	var human := _button_tooltip(list, "Human")
	check(human != null, "the Human preset is a button")
	if human != null:
		human.pressed.emit()
		check_eq(C.part_color.to_html(false), Color("ffe0d0").to_html(false),
			"a preset writes the pole colour")
		check_eq(C.part_tip_color.to_html(false), Color("ee8a93").to_html(false),
			"a two-colour preset writes its own tip")
		check(not C.part_rainbow, "choosing a preset turns Rainbow off")
		check(bool(human.get_meta("selected", false)), "the chosen preset is marked selected")
		if pole_preview != null and tip_preview != null:
			check_eq(pole_preview.color.to_html(false), C.part_color.to_html(false),
				"a preset moves the Pole preview")
			check_eq(tip_preview.color.to_html(false), C.part_tip_color.to_html(false),
				"a preset moves the Tip preview")

	# A single-colour preset lightens its tip by the shared content rule.
	var blue := _button_tooltip(list, "Blue")
	if blue != null:
		blue.pressed.emit()
		var blue_tip := Color("4a7bd0").lightened(COLOR_UI.TIP_LIGHTEN)
		check_eq(C.part_color.to_html(false), Color("4a7bd0").to_html(false),
			"a one-colour preset writes its pole")
		check_eq(C.part_tip_color.to_html(false), blue_tip.to_html(false),
			"a one-colour preset lightens the tip")
		check(bool(blue.get_meta("selected", false)), "the Blue preset turns selected")
		if human != null:
			check(not bool(human.get_meta("selected", false)),
				"a previous preset clears its selected mark")

	# Rainbow sets its flag and marks itself selected; a colour edit turns it off again.
	var rainbow := _button_tooltip(list, "Rainbow")
	check(rainbow != null, "the Rainbow swatch is a button")
	if rainbow != null:
		rainbow.pressed.emit()
		check(C.part_rainbow, "Rainbow stores its flag")
		check(bool(rainbow.get_meta("selected", false)),
			"the active Rainbow swatch is marked selected")
		if blue != null:
			check(not bool(blue.get_meta("selected", false)),
				"Rainbow clears the preset mark")

	# Dragging a bar updates only the local preview; releasing commits and turns Rainbow off.
	var pole_before := C.part_color.to_html(false)
	if bars.size() == 4:
		var pole_hue: Control = bars[0] as Control
		var pole_sat: Control = bars[1] as Control
		pole_hue.set("value", 0.5)
		pole_sat.set("value", 0.5)
		pole_hue.emit_signal("changed", 0.5)
		pole_sat.emit_signal("changed", 0.5)
		check_eq(C.part_color.to_html(false), pole_before,
			"dragging a bar leaves the stored colour alone")
		check(C.part_rainbow, "dragging a bar leaves Rainbow alone until release")
		if pole_preview != null:
			check(pole_preview.color.is_equal_approx(Color.from_hsv(0.5, 0.5, 1.0)),
				"dragging a bar updates the local preview")
		pole_sat.emit_signal("released")
		check_eq(C.part_color.to_html(false), Color.from_hsv(0.5, 0.5, 1.0).to_html(false),
			"releasing a bar commits the picked colour")
		check(not C.part_rainbow, "committing a picked colour turns Rainbow off")
		if rainbow != null:
			check(not bool(rainbow.get_meta("selected", false)),
				"a colour edit clears the Rainbow mark")
		if pole_preview != null:
			check_eq(pole_preview.color.to_html(false), C.part_color.to_html(false),
				"the Pole preview settles on the stored colour")

	# Reset returns the three player declarations to their shipped defaults.
	var reset := _find_button_text(list, "Reset to default")
	check(reset != null, "the Color tab has the Reset button")
	if reset != null:
		check(not reset.disabled, "a custom palette enables Reset")
		reset.pressed.emit()
		var pole_default := Color.from_string(str(C._decl("part_color").default), C.part_color)
		var tip_default := Color.from_string(str(C._decl("part_tip_color").default),
			C.part_tip_color)
		check_eq(C.part_color.to_html(false), pole_default.to_html(false),
			"Reset restores the pole default")
		check_eq(C.part_tip_color.to_html(false), tip_default.to_html(false),
			"Reset restores the tip default")
		check(not C.part_rainbow, "Reset turns Rainbow off")
		check(reset.disabled, "Reset disables itself once the defaults are in place")
		if pole_preview != null and tip_preview != null:
			check_eq(pole_preview.color.to_html(false), C.part_color.to_html(false),
				"Reset refreshes the Pole preview")
			check_eq(tip_preview.color.to_html(false), C.part_tip_color.to_html(false),
				"Reset refreshes the Tip preview")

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


func _collect_bars(node: Node, out: Array) -> void:
	if node.has_signal("released") and node is Control:
		out.append(node)
	for child: Node in node.get_children():
		_collect_bars(child, out)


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


func _preview_for(node: Node, title: String) -> ColorRect:
	var label := _find_label_text(node, title)
	if label == null or label.get_parent() == null:
		return null
	for child: Node in label.get_parent().get_children():
		if child is ColorRect:
			return child as ColorRect
	return null


func _find_label_text(node: Node, text: String) -> Label:
	if node is Label and (node as Label).text.strip_edges() == text:
		return node as Label
	for child: Node in node.get_children():
		var found := _find_label_text(child, text)
		if found != null:
			return found
	return null
