extends "res://mods/unfplap/tests/support/suite.gd"
## The changelings provider selects a shape by the mod's stable id and by the label the game
## shows for her, never by a copy of the game's reworked spelling; the pack boundary uses the
## game's spelling for outbound requests and the mod's stable spelling for forms and reads.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_changelings_ids.gd

const CHANGELINGS := preload("res://mods/unfplap/integrations/changelings.gd")
const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeMod extends Node:
	var actor: Node3D = null
	var disguised_as := ""
	var busy := false
	var cabinet := false
	var last_disguise := ""
	var disguise_calls := 0
	var reveal_calls := 0

	func disguise(target: String) -> void:
		last_disguise = target
		disguise_calls += 1

	func reveal() -> void:
		reveal_calls += 1

	func at_cabinet() -> bool:
		return cabinet


class FakeBody extends Node3D:
	var near_calls: Array[bool] = []
	var far_mesh_enabled := true

	func set_near_mesh(on: bool) -> void:
		near_calls.append(on)


func run() -> void:
	_check_names()
	_check_pack_boundary()
	_check_rig_meshes()
	if failures == 0:
		print("INTEGRATIONS_CHANGELINGS_IDS_PASS")
	finish()


func _check_names() -> void:
	C.reset_providers()
	var source := CHANGELINGS.new()
	var candidates: Array[String] = source.call("_shape_candidates")
	check(candidates.has("rarity") and candidates.has("fluttershy"),
		"the shape list carries the stable base ids")
	check(not candidates.has("charity") and not candidates.has("flustershy"),
		"the shape list carries no game spelling")
	check(int(source.call("_name_score", "wear rarity", "rarity")) > 0,
		"a stable id selects the shape")
	check(int(source.call("_name_score", "wear fluttershy", "fluttershy")) > 0,
		"another stable id selects its shape")
	var label := str(C.char("rarity").name).strip_edges().to_lower()
	check(not label.is_empty(), "the game gives the shape a display label")
	check(int(source.call("_name_score", "wear " + label, "rarity")) > 0,
		"the game's display label selects the shape")
	check(int(source.call("_name_score", "wear ponka po", "rarity")) == 0,
		"an unrelated game label matches nothing")
	source.free()


func _check_pack_boundary() -> void:
	var source := CHANGELINGS.new()
	source.mod_active = Callable(self, "_active")
	var mod := FakeMod.new()
	var body := Node3D.new()
	root.add_child(source)
	root.add_child(body)
	root.add_child(mod)
	mod.add_to_group("changelings_mod")
	mod.actor = body

	check(source.request_form(body, "rarity", BODY_CHANGE.Origin.PLAYER),
		"a stable shape request is accepted")
	check_eq(mod.last_disguise, PONY_ID.game_id("rarity"),
		"the pack receives the game spelling of the shape")
	check_eq(source.target_form_id(), "rarity", "the change keeps the stable shape id")

	body.set_meta("geometry_variant", "changeling=charity|unfplap=deadbeef")
	check_eq(source.presented_form_id(body), "rarity",
		"a game-spelled geometry variant reads as the stable shape")
	check_eq(source._pack_shape(body, mod), "rarity",
		"the packed body reports the stable shape")
	body.remove_meta("geometry_variant")
	mod.disguised_as = PONY_ID.game_id("rarity")
	check_eq(source.presented_form_id(body), "rarity",
		"the pack's disguised_as reads as the stable shape")
	check_eq(source.current_shape(), "rarity", "the current shape keeps the stable id")

	source._end_change()
	mod.busy = true
	check(not source.request_form(body, "fluttershy", BODY_CHANGE.Origin.PLAYER),
		"a busy pack refuses before a change begins")
	check(not source.change_in_progress(), "a refused request leaves no change running")
	check_eq(mod.disguise_calls, 1, "a busy pack is not called")
	mod.busy = false

	mod.cabinet = true
	check(not source.request_form(body, "fluttershy", BODY_CHANGE.Origin.PLAYER),
		"a pack at the arcade cabinet refuses before a change begins")
	check_eq(mod.disguise_calls, 1, "a pack at the cabinet is not called")
	mod.cabinet = false

	check(not source.request_form(body, "not_a_shape", BODY_CHANGE.Origin.PLAYER),
		"a shape outside the roster is refused")
	check_eq(mod.disguise_calls, 1, "an unknown shape never reaches the pack")

	check(source.request_own_form(body, BODY_CHANGE.Origin.PLAYER),
		"an own-form request is accepted")
	check_eq(mod.reveal_calls, 1, "the pack receives the reveal request")
	source._end_change()
	mod.busy = true
	check(not source.request_own_form(body, BODY_CHANGE.Origin.PLAYER),
		"a busy pack refuses a reveal before a change begins")
	check_eq(mod.reveal_calls, 1, "a busy pack is not asked to reveal")
	mod.busy = false

	_drop(source)
	_drop(mod)
	_drop(body)


## Preparing the ready node itself switches a borrowed shape to the game's rig meshes, before
## its first process can ask for the merged near or far LOD.
func _check_rig_meshes() -> void:
	var source := CHANGELINGS.new()
	source.mod_active = Callable(self, "_active")
	var body := FakeBody.new()
	body.set_meta("geometry_variant", "changeling=charity")
	var own := FakeBody.new()
	root.add_child(source)
	root.add_child(body)
	root.add_child(own)
	var form := source.prepare_body(body, null)
	check_eq(form.form_id, "rarity", "preparing a copied shape returns its borrowed form")
	check(body.near_calls.has(false),
		"preparing a borrowed body switches off the game's near mesh")
	check(not body.far_mesh_enabled,
		"preparing a borrowed body switches off the game's far mesh")
	var own_form := source.prepare_body(own, null)
	check(own_form.form_id.is_empty(), "preparing her own body returns the own form")
	check_empty(own.near_calls, "her own form leaves the pack's near mesh setting alone")
	check(own.far_mesh_enabled, "her own form leaves the pack's far mesh setting alone")
	_drop(source)
	_drop(body)
	_drop(own)


func _active() -> bool:
	return true


func _drop(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.is_inside_tree():
		node.get_parent().remove_child(node)
	node.free()
