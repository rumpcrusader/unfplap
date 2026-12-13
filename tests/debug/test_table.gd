extends "res://mods/unfplap/tests/support/suite.gd"
## The debug action table: the pages, the settings-only split, the labels and the gate. The wheel's
## own input path is `test_wheel.gd`.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/debug/test_table.gd

const TABLE := preload("res://mods/unfplap/debug/table.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const ACTIONS := preload("res://mods/unfplap/debug/actions.gd")


## The cycle-phase read the labels ask the actions node.
class PhaseNode extends Node:
	var phase := "heat"

	func debug_cycle_phase() -> String:
		return phase


## The pose gate the wheel asks while it builds the Act page.
class PoseNode extends Node:
	var facesit := false
	var cowgirl := false
	var glance := false
	var shape := false

	func facesit_available() -> bool:
		return facesit

	func cowgirl_available() -> bool:
		return cowgirl

	func glance_available() -> bool:
		return glance

	func shape_source_active() -> bool:
		return shape


func run() -> void:
	_check_roots()
	_check_pages()
	_check_registry()
	_check_labels()
	_check_gate()
	await _check_dispatch()
	if failures == 0:
		print("DEBUG_TABLE_PASS")
	finish()


func _check_roots() -> void:
	check(TABLE.wheel_root(false) == "mare", "no act opens the Mare page")
	check(TABLE.wheel_root(true) == "act", "a live act opens the Act page")
	check(TABLE.wheel_title("mare") == "Mare", "the Mare page is titled")
	check(TABLE.wheel_title("act") == "Act", "the Act page is titled")


func _check_pages() -> void:
	check(TABLE.wheel_actions("mare") == [
		"show_data", "bed_cuddle", "cycle_heat", "sex_ready",
		"deep_stretch", "give_stool"], "the Mare page order is stable")
	check(TABLE.wheel_actions("act") == [
		"show_data", "force_climax", "force_tolerance_warning", "force_tolerance_stop",
		"force_act_face", "deep_stretch", "reload_pose"], "the Act page order is stable")
	var gate := PoseNode.new()
	check(not TABLE.wheel_actions("act", gate).has("facesit_variant"),
		"the face-sit slot is off the Act page outside its pair")
	gate.facesit = true
	check(TABLE.wheel_actions("act", gate) == [
		"show_data", "force_climax", "facesit_variant", "force_tolerance_warning",
		"force_tolerance_stop", "force_act_face", "deep_stretch", "reload_pose"],
		"the face-sit slot joins the Act page in its pair")
	check(not TABLE.wheel_actions("act", gate).has("cowgirl_variant"),
		"the cowgirl slot stays off the Act page while its asset and rig are not ready")
	check(not TABLE.wheel_actions("mare", gate).has("facesit_variant"),
		"the face-sit slot stays on the Act page")
	gate.cowgirl = true
	check(TABLE.wheel_actions("act", gate) == [
		"show_data", "force_climax", "facesit_variant", "cowgirl_variant",
		"force_tolerance_warning", "force_tolerance_stop", "force_act_face", "deep_stretch",
		"reload_pose"], "the cowgirl slot joins the Act page beside the face-sit")
	check(not TABLE.wheel_actions("mare", gate).has("cowgirl_variant"),
		"the cowgirl slot stays on the Act page")
	gate.glance = true
	check(TABLE.wheel_actions("act", gate) == [
		"show_data", "force_climax", "facesit_variant", "cowgirl_variant",
		"force_tolerance_warning", "force_tolerance_stop", "force_act_face", "force_glance",
		"deep_stretch", "reload_pose"],
		"the glance slot joins the Act page in a standing act")
	check(not TABLE.wheel_actions("mare", gate).has("force_glance"),
		"the glance slot stays on the Act page")
	gate.shape = true
	check(TABLE.wheel_actions("act", gate) == [
		"show_data", "force_climax", "facesit_variant", "cowgirl_variant", "form_true",
		"form_name", "force_tolerance_warning", "force_tolerance_stop", "force_act_face",
		"force_glance", "deep_stretch", "reload_pose"],
		"the form slots join the Act page with a shape source")
	check(not TABLE.wheel_actions("mare", gate).has("form_true"),
		"the form slots stay on the Act page")
	gate.free()
	for page: String in ["mare", "act"]:
		var actions: Array[String] = TABLE.wheel_actions(page)
		var seen := {}
		check(not actions.is_empty(), "%s page has actions" % page)
		for name: String in actions:
			check(not seen.has(name), "%s page has no duplicate %s" % [page, name])
			seen[name] = true
			check(TABLE.ACTIONS.has(name), "%s page action %s is registered" % [page, name])


func _check_registry() -> void:
	for wheel_only: String in ["reload_pose", "give_stool"]:
		check(TABLE.ACTIONS.has(wheel_only),
			"the wheel-only action %s stays registered" % wheel_only)
		check(_wheel_has(wheel_only), "the wheel carries %s" % wheel_only)
		check(not bool(TABLE.ACTIONS[wheel_only].get("panel", true)),
			"the wheel-only action %s stays off the settings blocks" % wheel_only)
	check(TABLE.wheel_actions("act").has("reload_pose"),
		"the pose reload sits on the Act page")
	check(not TABLE.wheel_actions("mare").has("reload_pose"),
		"the pose reload stays off the Mare page")
	check(TABLE.wheel_actions("mare").has("give_stool"),
		"the footstool sits on the Mare page")
	check(not TABLE.wheel_actions("act").has("give_stool"),
		"the footstool stays off the Act page")
	for page: String in TABLE.WHEEL_PAGES:
		for name: String in TABLE.wheel_actions(page):
			check(not bool(TABLE.ACTIONS[name].get("panel", true)),
				"the wheel action %s stays off the settings blocks" % name)
	var facesit: Dictionary = TABLE.ACTIONS.get("facesit_variant", {})
	check(not facesit.is_empty(), "the face-sit action is registered")
	check(not bool(facesit.get("panel", true)), "the face-sit action is wheel-only")
	check(str(facesit.get("short", "")) == "Face-sit",
		"the face-sit action has its wheel label")
	check(str(facesit.get("requires", "")) == "facesit_pose",
		"the face-sit action names its pose gate")
	var cowgirl: Dictionary = TABLE.ACTIONS.get("cowgirl_variant", {})
	check(not cowgirl.is_empty(), "the cowgirl action is registered")
	check(not bool(cowgirl.get("panel", true)), "the cowgirl action is wheel-only")
	check(str(cowgirl.get("short", "")) == "Cowgirl",
		"the cowgirl action has its wheel label")
	check(str(cowgirl.get("requires", "")) == "cowgirl_pose",
		"the cowgirl action names its pose gate")
	for name: String in TABLE.ACTIONS:
		if name.begins_with("anatomy_") or name.begins_with("tail_") \
				or name.begins_with("placement_"):
			check(not _wheel_has(name), "the wheel leaves the anatomy action %s out" % name)
	check(str(TABLE.ACTIONS["cycle_heat"].get("phase", "")) == "heat",
		"cycle heat carries its phase")
	check(str(TABLE.ACTIONS["cycle_heat"].get("match_label", "")) == "Clear heat",
		"cycle heat carries its Clear label")
	check(not bool(TABLE.ACTIONS["bed_cuddle"].get("panel", true)),
		"the bed cuddle is wheel-only")
	check(str(TABLE.ACTIONS["bed_cuddle"].get("short", "")) == "Bed cuddle",
		"the bed cuddle has its wheel label")
	check(not bool(TABLE.ACTIONS["sex_ready"].get("panel", true)),
		"the sex-ready action is wheel-only")
	check(str(TABLE.ACTIONS["sex_ready"].get("short", "")) == "Sex ready",
		"the sex-ready action has its wheel label")
	check(not bool(TABLE.ACTIONS["force_act_face"].get("panel", true)),
		"the face action is wheel-only")
	var glance: Dictionary = TABLE.ACTIONS.get("force_glance", {})
	check(not glance.is_empty(), "the glance action is registered")
	check(not bool(glance.get("panel", true)), "the glance action is wheel-only")
	check(str(glance.get("short", "")) == "Glance", "the glance action has its wheel label")
	check(str(glance.get("requires", "")) == "glance_pose",
		"the glance action names its pose gate")
	check(TABLE.ACTIONS.has("force_climax"), "the force-climax action is registered")
	check(str(TABLE.ACTIONS["force_climax"].get("label", "")) == "Force climax",
		"the force-climax action label")
	check(str(TABLE.ACTIONS["force_climax"].get("short", "")) == "Climax",
		"the force-climax wheel label")
	check(not bool(TABLE.ACTIONS["force_climax"].get("panel", true)),
		"the force-climax action is wheel-only")
	check(TABLE.ACTIONS.has("deep_stretch"), "the deep-stretch action is registered")
	check(not bool(TABLE.ACTIONS["deep_stretch"].get("panel", true)),
		"the deep-stretch action is wheel-only")
	for name: String in ["form_true", "form_name"]:
		check(not bool(TABLE.ACTIONS[name].get("panel", true)),
			"the form action %s is wheel-only" % name)
	var registry := ACTIONS.new()
	var registry_ids: Array = registry.ids()
	registry_ids.sort()
	var table_ids: Array = TABLE.ACTIONS.keys()
	table_ids.sort()
	check(registry_ids == table_ids, "every table action has one registry body")


## One clear desktop frame, then one closed gate at a time.
func _check_gate() -> void:
	check(TABLE.wheel_gate(true, false, true, false, false, true, true, false, false,
		false), "a captured, focused desktop frame opens the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, false, false,
		false, false), "a free mouse refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, true, false, true, true, false,
		false, false), "a paused tree refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, false,
		true, false), "a focused text field refuses the wheel")
	check(not TABLE.wheel_gate(false, false, true, false, false, true, true, false,
		false, false), "debug off refuses the wheel")
	check(not TABLE.wheel_gate(true, true, true, false, false, true, true, false,
		false, false), "a headless display refuses the wheel")
	check(not TABLE.wheel_gate(true, false, false, false, false, true, true, false,
		false, false), "no world refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, true, true, true, false,
		false, false), "a headset eye refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, false, true, false,
		false, false), "an unfocused window refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, true,
		false, false), "an open menu refuses the wheel")
	check(not TABLE.wheel_gate(true, false, true, false, false, true, true, false,
		false, true), "a held left button refuses the wheel")


## The table resolves its target from the node it is given: a node without the action runs nothing.
func _check_dispatch() -> void:
	check(TABLE.run("no_such_action", null).is_empty(), "an unknown action runs nothing")
	var node := EXECUTOR.new()
	root.add_child(node)
	await process_frame
	check(TABLE.run("show_data", node) == "Player not ready.",
		"the table dispatch reaches the actions node")
	check(TABLE.action_short("show_data") == "Show data",
		"the table short label needs no node")
	check(TABLE.action_label("show_data") == "Show data",
		"the table full label needs no node")
	var press := _button(MOUSE_BUTTON_MIDDLE, true)
	check(not node.debug_wheel_input(press),
		"the live wheel input refuses while the headless gate is closed")
	var bare := Node.new()
	check(TABLE.run("show_data", bare).is_empty(), "a node without the action runs nothing")
	bare.free()
	root.remove_child(node)
	node.free()


func _button(index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.pressed = pressed
	return event


func _check_labels() -> void:
	var node := PhaseNode.new()
	check(TABLE.action_label("cycle_heat", null) == "Force heat",
		"cycle heat defaults to Force without a target")
	check(TABLE.action_short("cycle_heat", null) == "Force heat",
		"the short cycle heat defaults to Force without a target")
	node.phase = "heat"
	check(TABLE.action_label("cycle_heat", node) == "Clear heat",
		"cycle heat shows Clear in heat")
	check(TABLE.action_short("cycle_heat", node) == "Clear heat",
		"the short cycle heat shows Clear in heat")
	node.phase = "normal"
	check(TABLE.action_label("cycle_heat", node) == "Force heat",
		"cycle heat returns to Force outside heat")
	node.free()


func _wheel_has(name: String) -> bool:
	for page: String in TABLE.WHEEL_PAGES:
		if TABLE.wheel_actions(page).has(name):
			return true
	return false
