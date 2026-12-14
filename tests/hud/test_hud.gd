extends "res://mods/unfplap/tests/support/suite.gd"
## HUD style and control rows.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/hud/test_hud.gd

const HUD := preload("res://mods/unfplap/hud/api.gd")
const ACT_LIVE := preload("res://mods/unfplap/shared/act_live.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")


## A bound scene whose eye is in a headset, which has no corner card.
class FakeHeadset extends Node:
	var headset_view := true


## The game's quick-slot bar: its visibility and the layer it draws on.
class FakeHotbar extends Control:
	var _hud: CanvasLayer = null
	var hud_calls: Array = []

	func set_hud_visible(on: bool) -> void:
		hud_calls.append(on)
		if _hud != null:
			_hud.visible = on


## The game's inventory: the quick-slot bar and the HUD flag.
class FakeInventory extends Node:
	var inventory: Variant = null
	var hotbar: Variant = null
	var hud_hidden := false
	var placed := 0

	func _place_hotbar() -> void:
		placed += 1


## The world root the HUD reads its own game facts from.
class FakeGame extends Node:
	var inventory: Variant = null
	var headset_view := false



## The published snapshot the card reads. The act writes the same fields; the test sets them.
func _view() -> ACT_LIVE:
	var facts: ACT_LIVE = ACT_LIVE.new()
	facts.state = "Progress"
	var pose: RefCounted = POSE_VIEW.new()
	pose.family = "standing"
	facts.pose_view = pose
	facts.max_pony_climaxes = 3
	facts.pony_climaxes = 0
	facts.cue = "She is close."
	facts.last_intensity = "firm"
	facts.last_pattern = "steady"
	facts.preferences = {"intensity": "soft", "pattern": "steady"}
	facts.hud_readouts = true
	facts.auto_shape = "cosine"
	facts.auto_min_depth = 0.2
	facts.auto_max_depth = 0.9
	facts.auto_pace = 1.5
	return facts


func run() -> void:
	_check_style()
	_check_anatomy_rows()
	_check_controls()
	_check_form_hint()
	_check_offer_hint()
	_check_inventory()
	_check_card()
	if failures == 0:
		print("HUD_PASS")
	finish()


func _check_style() -> void:
	var cap: PanelContainer = HUD.keycap("W")
	var letter := cap.get_child(0) as Label
	check(letter != null and letter.text == "W", "drawn key cap keeps its key")
	var wide_cap: PanelContainer = HUD.keycap("RMB")
	check(wide_cap.custom_minimum_size.x > cap.custom_minimum_size.x,
		"a multi-character cap is wider")
	var icon: TextureRect = HUD.button_icon("key_q", 28.0)
	check(icon != null and icon.texture != null, "prompt icon resolves")
	check(HUD.button_icon("no_such_icon", 28.0) == null, "missing prompt icon is null")
	var row: HBoxContainer = HUD.prompt_row("button_y", "Make love")
	check(row.get_child_count() == 2, "prompt row is icon plus words")
	var action := row.get_child(1) as Label
	check(action != null and action.text == "Make love", "prompt row reads the offer action")
	check(row.get_child(0) is TextureRect, "prompt row starts with the game icon")
	var capped: HBoxContainer = HUD.prompt_row("", "Make love", "6")
	check(capped.get_child_count() == 2, "a capped prompt row is cap plus words")
	var prompt_cap := capped.get_child(0) as PanelContainer
	check(prompt_cap != null, "a key with no prompt icon draws a cap")
	check(prompt_cap.custom_minimum_size.y >= HUD.PROMPT_ICON_EDGE,
		"the prompt cap matches the game icon height")
	var capped_text := capped.get_child(1) as Label
	check(capped_text != null and capped_text.text == "Make love", "the capped row keeps its words")
	for node: Node in [cap, wide_cap, icon, row, capped]:
		node.free()


func _check_form_hint() -> void:
	var hud: CanvasLayer = HUD.new()
	root.add_child(hud)
	var form := hud.get("_hint_form") as Label
	check(form != null, "the act card builds the form hint row")
	var view := _view()
	hud.call("update_from", view)
	check(form != null and not form.visible, "no form hint without a source state")
	view.form_hint = "Say to her: ask to see the real her."
	hud.call("update_from", view)
	check(form != null and form.visible, "the form hint shows in the act")
	check(form != null and form.text == "Say to her: ask to see the real her.",
		"the form hint keeps its words")
	view.form_hint = ""
	view.state = "Afterglow"
	hud.call("update_from", view)
	check(form != null and not form.visible, "afterglow hides the form hint")
	hud.queue_free()


func _check_anatomy_rows() -> void:
	var hud: CanvasLayer = HUD.new()
	root.add_child(hud)
	var rows: Dictionary = hud.get("_control_rows")
	var hole := rows.get("anatomy_hole") as Control
	var oral := rows.get("anatomy_oral") as Control
	check(hole != null and oral != null, "the control card builds the anatomy rows")
	var view := _view()
	hud.call("update_from", view)
	check(hole != null and not hole.visible, "the anal row hides with Enable Anal off")
	check(oral != null and not oral.visible, "the oral row hides with Enable Oral off")
	view.hole_ready = true
	view.oral_ready = true
	hud.call("update_from", view)
	check(hole != null and hole.visible, "the anal row shows while Enable Anal is on")
	check(oral != null and oral.visible, "the oral row shows while Enable Oral is on")
	view.state = "Afterglow"
	hud.call("update_from", view)
	check(hole != null and not hole.visible and oral != null and not oral.visible,
		"afterglow hides both anatomy rows")
	hud.queue_free()


func _check_controls() -> void:
	var hud: CanvasLayer = HUD.new()
	root.add_child(hud)
	check(hud.get("_hint") != null, "HUD builds its hint stack")
	var y_label := hud.get("_y_label") as Label
	check(y_label != null and y_label.text.is_empty(), "the act-key description starts empty")
	var view := _view()
	hud.call("update_from", view)
	check(y_label.text == "End early", "the act key offers an early end before the first climax")
	var status := hud.get("_hint_status") as Label
	check(status.text.begins_with("❤ 0/3"), "cue line reaches the HUD")
	var readiness := hud.get("_hint_readiness") as Label
	check(readiness.text.begins_with("Wants:"), "readiness line reaches the HUD")
	var controls := hud.get("_controls") as Control
	check(controls != null and controls.visible, "control card shows while active")
	check((hud.get("_hint_readiness") as Control).visible, "the readouts row shares the card")
	var rows: Dictionary = hud.get("_control_rows")
	var pose_row := rows.get("pose") as Control
	check(pose_row != null and not pose_row.visible,
		"standing hides the bed pose cycle row")
	var kiss := rows.get("kiss") as Control
	check(kiss != null and kiss.visible, "kiss row shows while active")
	var row_box := kiss as HBoxContainer
	check(row_box.get_child_count() == 3, "a single-key row is icon, modifier and words")
	var modifier := row_box.get_child(1) as Label
	check(modifier.text == "Hold", "hold controls say so in their own column")
	check((row_box.get_child(2) as Label).text == "Kiss", "kiss row reads its action")
	var lean := rows.get("lean") as Control
	check(lean != null and lean.visible, "lean row shows while active")
	var lean_box := lean as HBoxContainer
	check(lean_box.get_child_count() == 3, "a key-pair row is two keys and words")
	check((lean_box.get_child(2) as Label).text == "Lean",
		"lean row does not spell out both directions")
	var smack := rows.get("smack") as HBoxContainer
	check(smack != null and smack.get_child_count() == 3,
		"a two-key row has both caps and the words")
	check((smack.get_child(2) as Label).text == "Smack", "G and RMB both read Smack")
	var auto_row := rows.get("auto") as Control
	check(auto_row != null and auto_row.visible, "auto thrust row shows while active")
	check(not (hud.get("_hint_auto") as Control).visible, "auto readout hides while manual")
	view.auto_on = true
	hud.call("update_from", view)
	check((hud.get("_hint_auto") as Control).visible, "auto readout shows while auto is on")
	check((hud.get("_hint_auto") as Label).text == "Auto · 20–90% · 1.50/s · Normal",
		"the auto readout maps the raw shape to its settings label")
	check(not (rows.get("thrust") as Control).visible,
		"auto hides the mouse thrust row, which no longer sets depth")
	check((rows.get("auto_settings") as Control).visible,
		"the hold-X hint shows while auto runs")
	check((hud.get("_auto_label") as Label).text == "Switch to manual",
		"X offers manual while auto runs")
	view.auto_on = false
	view.state = "Afterglow"
	hud.call("update_from", view)
	check(auto_row.visible == false, "afterglow hides auto thrust")
	view.state = "Progress"
	hud.call("update_from", view)
	check((hud.get("_auto_label") as Label).text == "Switch to auto",
		"X offers auto while manual")
	check(not (rows.get("auto_settings") as Control).visible,
		"manual mode hides the hold-X hint")
	check((rows.get("thrust") as Control).visible, "manual mode shows the mouse thrust row")
	# The hold-X layer swaps the whole card for its four live rows.
	var layer_rows: Dictionary = hud.get("_layer_rows")
	check(not (layer_rows.get("min") as Control).visible,
		"the auto settings layer is hidden while closed")
	view.auto_on = true
	view.auto_layer_open = true
	hud.call("update_from", view)
	check((layer_rows.get("min") as Control).visible,
		"the layer replaces the card while X is held")
	check(not (rows.get("lean") as Control).visible,
		"normal rows hide while the layer is open")
	var layer_labels: Dictionary = hud.get("_layer_labels")
	check((layer_labels.get("min") as Label).text == "Min depth 20%",
		"the layer row shows its live value")
	check((layer_labels.get("shape") as Label).text.begins_with("Shape"),
		"the shape row shows its value")
	view.auto_layer_open = false
	view.auto_on = false
	hud.call("update_from", view)
	check(not (layer_rows.get("min") as Control).visible,
		"closing the layer hides its rows")
	check((rows.get("lean") as Control).visible, "the normal card returns")
	view.pony_climaxes = 1
	hud.call("update_from", view)
	check(y_label.text == "End", "the act key offers the end after a climax")
	view.state = "Progress"
	view.climax = true
	hud.call("update_from", view)
	check(y_label.text == "End", "the act key ends during a climax")
	view.state = "Afterglow"
	view.climax = false
	hud.call("update_from", view)
	check(y_label.text == "End", "the act key ends the afterglow")
	check((rows.get("smack") as Control).visible == false, "standing afterglow hides the smack")
	check((rows.get("y") as Control).visible, "afterglow keeps the act-key row")
	hud.call("set_act_key", "Y")
	check(_act_cap(rows).text == "Y", "the act-key row follows the setting")
	hud.call("set_act_key", "F")
	check(_act_cap(rows).text == "F", "the act-key row follows a captured key")
	hud.call("set_act_key", "6")
	check(_act_cap(rows).text == "6", "the act-key row returns to 6")
	view.pose_view.family = "bed"
	hud.call("update_from", view)
	check((rows.get("lean") as Control).visible, "missionary afterglow keeps the lean")
	check((rows.get("caress") as Control).visible, "missionary afterglow keeps the caress")
	check_null(rows.get("caress_move"), "the caress movement toggle is gone")
	check((rows.get("kiss") as Control).visible == false, "missionary afterglow hides the kiss")
	check(not pose_row.visible, "bed afterglow hides the pose cycle row")
	view.state = "Progress"
	hud.call("update_from", view)
	check((rows.get("kiss") as Control).visible, "missionary shows the kiss (front lean)")
	check(pose_row.visible, "bed progress shows the pose cycle row")
	var pose_box := pose_row as HBoxContainer
	check(pose_box.get_child_count() == 2
		and (pose_box.get_child(1) as Label).text == "Switch pose",
		"the pose cycle row reads Switch pose on Z")
	view.pose_view.family = "standing"
	hud.call("update_from", view)
	check((rows.get("kiss") as Control).visible, "standing shows the kiss")
	hud.call("show_prompt", "Make love")
	check((hud.get("_prompt") as Control).visible, "fallback prompt shows")
	check((hud.get("_prompt_row") as HBoxContainer).get_child_count() == 2, "fallback prompt is a row")
	hud.call("hide_prompt")
	check(not (hud.get("_prompt") as Control).visible, "fallback prompt hides")
	hud.queue_free()


## The offer hint goes on the game's corner control card and never the centre: a row with the act
## key's cap and the words while the offer stands, faded away with none, and a headset has no card
## so its centred prompt takes the hint instead.
func _check_offer_hint() -> void:
	var hud := HUD.new()
	root.add_child(hud)
	hud.call("offer_hint", "Make love", "6", 0.2)
	var handle: Variant = hud.get("_card")
	check(handle != null and bool(handle.valid()), "the offer hint resolves the game's control card")
	var card: Node = handle.card
	check(_card_texts(card).has("Make love"), "the card shows the offer's words")
	check(_card_texts(card).has("6"), "the card shows the act key's cap")
	check(not (hud.get("_prompt") as Control).visible,
		"the offer hint never uses the centred prompt")
	hud.call("offer_hint", "Needs a footstool", "", 0.2)
	check(_card_texts(card).has("Needs a footstool"), "a blocked hint keeps its own words")
	check(not _card_texts(card).has("Make love"), "a blocked hint replaces the offer's words")
	hud.call("offer_hint", "", "", 1.0)
	check(not _card_texts(card).has("Needs a footstool"), "no offer fades the card's row away")
	var headset := FakeHeadset.new()
	root.add_child(headset)
	hud.call("on_world", headset)
	hud.call("offer_hint", "Make love", "6", 0.2)
	check((hud.get("_prompt") as Control).visible, "a headset shows the centred prompt")
	hud.call("on_world_closed")
	headset.queue_free()
	hud.queue_free()


## The quick-slot borrow reads the game's inventory directly: hide, idempotent hide, restore, and
## the world-close restore.
func _check_inventory() -> void:
	var hud := HUD.new()
	root.add_child(hud)
	var game := FakeGame.new()
	root.add_child(game)
	var inventory := FakeInventory.new()
	root.add_child(inventory)
	var bar := FakeHotbar.new()
	root.add_child(bar)
	var layer := CanvasLayer.new()
	bar.add_child(layer)
	bar._hud = layer
	inventory.hotbar = bar
	game.inventory = inventory
	hud.call("on_world", game)
	hud.set_inventory_hidden(true)
	check(inventory.hud_hidden, "the direct hide sets the inventory flag")
	check(not bar.visible, "the direct hide hides the quick-slot bar")
	check(not layer.visible, "the direct hide hides the bar's layer")
	check(bar.hud_calls == [false], "the bar's own HUD call runs")
	hud.set_inventory_hidden(true)
	check(inventory.placed == 0, "a second hide is idempotent")
	hud.set_inventory_hidden(false)
	check(not inventory.hud_hidden, "the restore gives back the inventory flag")
	check(bar.visible and layer.visible, "the restore gives back the bar and its layer")
	check(inventory.placed == 1, "the restore lets the inventory re-place its slots")
	hud.set_inventory_hidden(true)
	hud.call("on_world_closed")
	check(not inventory.hud_hidden and bar.visible, "a world close restores the quick slots")
	hud.call("on_world", null)
	hud.set_inventory_hidden(true)
	check(hud.inventory_hidden(), "a hide without a world is recorded")
	hud.set_inventory_hidden(false)
	check(not hud.inventory_hidden(), "a restore without a world clears the flag")
	bar.queue_free()
	inventory.queue_free()
	game.queue_free()
	hud.queue_free()


## The card takes the published snapshot and nothing else; no live act passes null and the card is
## left as it was.
func _check_card() -> void:
	var hud := HUD.new()
	root.add_child(hud)
	var hint := hud.get("_hint") as Control
	hud.card(_view())
	check(hint != null and hint.visible, "the typed card shows the act")
	hint.visible = false
	hud.card(null)
	check(not hint.visible, "a null card leaves the card as it is")
	hud.queue_free()


## The words the corner card draws now, as the player sees them.
func _card_texts(card: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if not card is Node or not is_instance_valid(card):
		return out
	for node: Node in (card as Node).find_children("*", "Label", true, false):
		var label := node as Label
		if label != null and label.is_visible_in_tree():
			out.append(label.text)
	return out


## The first child of the act-key row is its drawn cap.
func _act_cap(rows: Dictionary) -> Label:
	var row := rows.get("y") as HBoxContainer
	return (row.get_child(0) as PanelContainer).get_child(0) as Label
