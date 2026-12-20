extends "res://mods/unfplap/tests/support/suite.gd"
## The Integrations tab: the catalogue-driven mod rows and their Debug block.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_ui_integrations.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const INTEGRATIONS_UI := preload("res://mods/unfplap/config/ui/integrations.gd")
const INTEGRATIONS_CATALOG := preload("res://mods/unfplap/config/catalog/integrations.gd")


func run() -> void:
	_check_integrations_panel()
	if failures == 0:
		print("CONFIG_UI_INTEGRATIONS_PASS")
	finish()


func _context() -> Dictionary:
	return C._ui_context(Callable())


func _decls_in(tab: String) -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in C._decl_order:
		if setting.tab == tab:
			out.append(setting)
	return out


## The catalog-driven tab lists every supported mod, even one that is not installed, with the
## version this mod was verified with and every declared flag. Debug-only switches sit in the
## tab's Debug block.
func _check_integrations_panel() -> void:
	var debug_before := C.debug_mode
	C._set_value("debug_mode", false)
	var list := VBoxContainer.new()
	var debug_section: Control = INTEGRATIONS_UI.build_integrations(list, 16, null, _context())
	var labels: Array = []
	_collect_labels(list, labels)
	check(_find_named(list, "IntegrationsExperimental") == null
		and not labels.has("Experimental"),
		"the Integrations tab has no Experimental notice")
	var entries: Array[Dictionary] = INTEGRATIONS_CATALOG.all()
	check(not entries.is_empty(), "the Integrations tab has an entry")
	for entry: Dictionary in entries:
		var title := "%s by %s" % [str(entry.get("mod_name", "")),
			str(entry.get("author", ""))]
		check(labels.has(title), "the Integrations tab names %s" % title)
		var version := "Verified with version: %s" % str(entry.get("verified_version", ""))
		check(labels.has(version), "the Integrations tab shows %s" % version)
	for setting: TYPES.Declaration in _decls_in(TYPES.INTEGRATIONS):
		check(labels.has(setting.label),
			"the Integrations tab draws %s" % setting.name)
	check(debug_section is Control,
		"the Integrations tab builds its Debug block when it has debug settings")
	check(not (debug_section as Control).visible,
		"the Integrations Debug block is hidden without Enable debug")
	check(labels.has("Debug"), "the Integrations tab has one Debug heading")
	list.free()
	C._set_value("debug_mode", true)
	var debug_list := VBoxContainer.new()
	var shown: Control = INTEGRATIONS_UI.build_integrations(debug_list, 16, null, _context())
	check(shown is Control and (shown as Control).visible,
		"Enable debug shows the Integrations Debug block")
	var debug_labels: Array = []
	_collect_labels(debug_list, debug_labels)
	check(debug_labels.has("Hull width"), "the Debug block draws the hull width row")
	check(debug_labels.has("Hull height"), "the Debug block draws the hull height row")
	check(debug_labels.has("Min hull margin"), "the Debug block draws the min hull margin row")
	check(debug_labels.has("Show hull"), "the Debug block draws the Show hull row")
	check(debug_labels.has("Thrust jiggle"),
		"the Debug block draws the Lively Manes and Tails thrust row")
	check(debug_labels.has("Tail motion"),
		"the Debug block draws the Lively Manes and Tails tail motion row")
	check(debug_labels.has("Mane jolt pattern"),
		"the Debug block draws the Lively Manes and Tails mane jolt pattern row")
	check(debug_labels.has("Mane jolt strength"),
		"the Debug block draws the Lively Manes and Tails mane jolt strength row")
	check(debug_labels.has("Tail jolt strength"),
		"the Debug block draws the Lively Manes and Tails tail jolt strength row")
	check(debug_labels.has("Jolt duration"),
		"the Debug block draws the Lively Manes and Tails jolt duration row")
	debug_list.free()
	C._set_value("debug_mode", debug_before)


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
