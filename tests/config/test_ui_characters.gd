extends "res://mods/unfplap/tests/support/suite.gd"
## The Characters form: the teat-size row in its approved place and the one permission row.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_ui_characters.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHARACTERS_UI := preload("res://mods/unfplap/config/ui/characters.gd")


func run() -> void:
	_check_characters_form()
	if failures == 0:
		print("CONFIG_UI_CHARACTERS_PASS")
	finish()


func _context() -> Dictionary:
	return C._ui_context(Callable())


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
	check(labels.has("Okay with"), "the form draws the permission row")
	check(not labels.has("Takes part in"), "consent and participation share one row")
	for option: String in ["Public", "Anal", "Oral", "Acts", "Anatomy"]:
		check(labels.has(option), "the permission row offers %s" % option)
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
