extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy placement: the global default, the provider and player layers, the body-fit key,
## the stable id, the saved override and the tail seat integration.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_placement.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/controller.gd")
const ANATOMY_API := preload("res://mods/unfplap/anatomy/core.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const ANATOMY_PLACEMENT := preload("res://mods/unfplap/anatomy/placement.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const PLACEMENT_CHAIN := preload("res://mods/unfplap/config/placement.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TAIL_HIDE := preload("res://mods/unfplap/anatomy/tail/hide.gd")
const TAIL_SEAT := preload("res://mods/unfplap/anatomy/tail/seat.gd")


## The placement a body fit resolves before the player's saved row.
func _default_placement(id: String, fit := "") -> Dictionary:
	return PLACEMENT_CHAIN.default_for(C, id, fit)


## The placement a pony's record resolves for a body fit.
func _placement(id: String, fit := "") -> Dictionary:
	return C.char(id).placement_for(fit)


## Whether the player saved a differing placement row for that body fit.
func _has_override(id: String, fit := "") -> bool:
	return C.char(id).has_placement_override(fit)


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass

class FakePony extends Node3D:
	var identity: Resource
	var rig: Node
	var skeleton: Skeleton3D
	var hair: Node
	var hair_skeleton: Skeleton3D
	var hair_link: Node
	var head_width := 1.0
	var head_width_factor := 1.0
	var _far_mesh_shown := false


class FakeHairLink extends Node:
	var pelvis_offset := Transform3D.IDENTITY


class FakePlayer extends Node3D:
	var camera: Variant = null


class FakeWorld extends Node:
	var mares: Array = []

func _pony(id: String, filly := false, stallion := false) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	identity.filly = filly
	identity.stallion = stallion
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	return pony


## A pony rigged enough for the tail seat's capability check: both skeletons, a hair link and a
## dock. It has no body model, so the seat cannot measure it.
func _rigged_pony(id: String) -> FakePony:
	var pony := _pony(id)
	pony.skeleton = Skeleton3D.new()
	pony.add_child(pony.skeleton)
	pony.hair_skeleton = Skeleton3D.new()
	pony.add_child(pony.hair_skeleton)
	pony.hair_link = FakeHairLink.new()
	pony.add_child(pony.hair_link)
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	dock.mesh = BoxMesh.new()
	pony.add_child(dock)
	return pony


func run() -> void:
	# Placement and preferences use the relationship id first; the identity id is the fallback.
	var meta_first := _pony("visual_id")
	meta_first.set_meta("relationship_id", "relationship_id")
	root.add_child(meta_first)
	check(PONY_ID.of(meta_first) == "relationship_id", "relationship id wins")
	# The placement reads the same stable id: an override saved on the relationship id is the one
	# `load()` applies, not the identity id's row.
	var meta_place := ANATOMY_PLACEMENT.new()
	meta_place.setup(meta_first)
	var meta_mesh := MeshInstance3D.new()
	meta_mesh.mesh = BoxMesh.new()
	meta_place.set_mesh(meta_mesh, Transform3D.IDENTITY, "")
	var rel_override := _placement("relationship_id")
	rel_override["offset_x"] = 0.321
	PLACEMENT_CHAIN.save(C, "relationship_id", rel_override)
	meta_place.load()
	check(near(meta_place.base_place().origin.x, 0.321),
		"anatomy placement uses the relationship id")
	PLACEMENT_CHAIN.save(C, "relationship_id",
		_default_placement("relationship_id"))
	meta_mesh.free()

	var default_place := _default_placement("")
	var modded_place := _default_placement("not_a_base_mare")
	check(modded_place == default_place, "an off-roster mare uses the global anatomy placement")

	# A provider placement wins over the catalog/global default; a player's sparse row still wins.
	var placed_id := "provider_placement_mare"
	PROVIDERS.register(2, PROVIDERS.Descriptor.from_dict({
		"id": placed_id, "source": "anatomy_test", "placement": {"tail_y": 0.09}}))
	check(near(float(_placement(placed_id)["tail_y"]), 0.09),
		"a provider placement beats the global default")
	var placement_override := _placement(placed_id)
	placement_override["tail_y"] = 0.11
	PLACEMENT_CHAIN.save(C, placed_id, placement_override)
	check(near(float(_placement(placed_id)["tail_y"]), 0.11),
		"a player placement beats the provider")
	PROVIDERS.unregister(2, placed_id)
	check(near(float(_placement(placed_id)["tail_y"]), 0.11),
		"the player placement survives the provider leaving")
	PLACEMENT_CHAIN.save(C, placed_id,
		_default_placement(placed_id))
	check(not _has_override(placed_id),
		"clearing the player placement returns to the global default")

	# A body fit selects the provider/catalog default while the player override stays on the
	# stable pony id. A disguise therefore uses the copied pony's fit, not her own.
	var fit_owner := "chrysalis"
	PROVIDERS.register(3, PROVIDERS.Descriptor.from_dict({
		"id": fit_owner, "source": "anatomy_test",
		"placement": {"offset_y": 0.51, "offset_z": 0.271, "scale": 0.462}}))
	var own_fit := _placement(fit_owner, fit_owner)
	check(near(float(own_fit.get("offset_y", 0.0)), 0.51),
		"the body fit resolves the provider placement")
	var disguise_fit := _placement(fit_owner, "fluttershy")
	check(disguise_fit == _placement("fluttershy"),
		"a copied body uses the target pony's fit")
	check(_placement("fluttershy", "fluttershy")
		== _placement("fluttershy"),
		"the fit default leaves a base mare unchanged")
	own_fit["offset_y"] = float(own_fit.get("offset_y", 0.0)) + 0.02
	PLACEMENT_CHAIN.save(C, fit_owner, own_fit, fit_owner)
	check(near(float(_placement(fit_owner, fit_owner).get("offset_y", 0.0)),
		0.53), "the player override follows the stable id")
	check(_placement("fluttershy", "fluttershy")
		== _placement("fluttershy"),
		"another mare's fit stays unchanged by the override")
	PLACEMENT_CHAIN.save(C, fit_owner,
		_default_placement(fit_owner, fit_owner), fit_owner)
	check(not _has_override(fit_owner, fit_owner),
		"clearing the fit override returns to the provider placement")
	PROVIDERS.unregister(3, fit_owner)

	# Tail seat: an eligible pony with no measurable body gets no seat row, but still reports as
	# seatable.
	var seat := TAIL_SEAT.new()
	root.add_child(seat)
	var rigged := _rigged_pony("twilight_sparkle")
	root.add_child(rigged)
	seat.call("attach", rigged)
	check(seat.row(rigged) == null, "an unmeasurable body gets no seat row")
	check(bool(seat.call("can_seat", rigged)), "the seat still reports the pony as seatable")
	# A retargeted handle reads the new body; an old row must not use it for its old pony.
	var transformed := _rigged_pony("seat_binding_mare")
	root.add_child(transformed)
	var binding_handle := BODY_HANDLE.for_id("seat_binding_mare", rigged)
	check(bool(seat.call("_seat_ready", rigged, binding_handle)),
		"the row's own body is seat-ready")
	BODY_HANDLE.for_id("seat_binding_mare", transformed)
	check(not bool(seat.call("_seat_ready", rigged, binding_handle)),
		"a retargeted handle is not seat-ready for the old body")
	check(bool(seat.call("_seat_ready", transformed, binding_handle)),
		"the new body answers its own seat-ready read")
	transformed.free()
	seat.call("refresh_all")
	check(seat.pending_rebuilds() == 0, "a settings tick queues no dock rebuild")
	var seat_row := TAIL_SEAT.SeatRow.new()
	seat_row.tail_y = 0.01
	seat_row.tail_z = -0.02
	check(seat_row.target(Vector3(0.1, 0.2, 0.3)).is_equal_approx(Vector3(0.1, 0.21, 0.28)),
		"the row target adds its tail trims to the reference")
	seat.call("_mark_dirty", seat_row)
	check(seat.pending_rebuilds() == 1, "a placement edit queues one dock rebuild")
	seat.call("_flush_dirty")
	check(seat.pending_rebuilds() == 0, "the settle pass drains the queue")

	# A late form on a body with no row is a no-op; a source-owned tail root is never a row.
	var borrowed := BODY_FORM.default_form(rigged)
	borrowed.form_id = "borrowed_form"
	borrowed.fit_id = "fluttershy"
	seat.call("refresh_handle", rigged, BODY_HANDLE.for_id("late_form_mare", rigged, borrowed))
	check(seat.row(rigged) == null, "a late form on an unseated body stays a no-op")
	var source_form := BODY_FORM.default_form(rigged)
	source_form.fit_id = "twilight_sparkle"
	source_form.tail_root = Node3D.new()
	seat.call("refresh_handle", rigged, BODY_HANDLE.for_id("late_form_mare", rigged, source_form))
	check(seat.row(rigged) == null, "a source-owned tail root is not a seat row")
	source_form.tail_root.free()
	seat.call("release", rigged)
	check(seat.row(rigged) == null, "release keeps an unseated body rowless")
	# A body whose dock arrives after the anatomy present keeps a short retry until it is ready.
	var late := _rigged_pony("late_seat_mare")
	root.add_child(late)
	var late_handle := BODY_HANDLE.for_id("late_seat_mare", late)
	var late_dock := late.get_node("OpenPonyDock") as MeshInstance3D
	var late_mesh := late_dock.mesh
	late_dock.mesh = null
	seat.set_process(false)
	seat.call("attach", late, late_handle)
	var pending: Dictionary = seat.get("_pending")
	check(pending.has(late), "a late dock queues a seat retry")
	late_dock.mesh = late_mesh
	seat.call("_retry_pending", 0.5)
	check(not pending.has(late), "the retry drains once the dock arrives")
	late.free()
	seat.set_process(true)
	rigged.free()
	seat.free()

	# Dock colour is visibility/colour only. The old placement pinned the mesh top to the dock's
	# buried base ring, which dropped a low-docked mare's anatomy by up to 9 cm.
	var place := ANATOMY.new()
	place.setup(null, null)
	var place_mesh := MeshInstance3D.new()
	place_mesh.mesh = BoxMesh.new()
	place.add_child(place_mesh)
	place.placement.setup(null)
	place.placement.set_mesh(place_mesh, Transform3D.IDENTITY, "")
	place.placement.load()
	var place_pos := Vector3(
		float(default_place["offset_x"]),
		float(default_place["offset_y"]),
		float(default_place["offset_z"]))
	var dock_before := C.dock_style
	C._set_value("dock_style", "coat")
	place.placement.apply(false, 0.0, null)
	var dock_on: Transform3D = place_mesh.transform
	C._set_value("dock_style", "hide")
	place.placement.apply(false, 0.0, null)
	var dock_off: Transform3D = place_mesh.transform
	check(dock_on.is_equal_approx(dock_off), "the dock switch never moves the anatomy")
	check(near(dock_on.origin.y, place_pos.y + float(ANATOMY_PLACEMENT.LIFT)),
		"placement uses the calibrated lift")

	# The ordinary typed rig maps exactly to the empty array the pre-form callers passed.
	place.placement.set_mesh(place_mesh, Transform3D.IDENTITY, "")
	place.placement.load()
	place.placement.apply(false, 0.0, null)
	check(place_mesh.transform.is_equal_approx(dock_on),
		"the ordinary rig maps to the same placement the empty profile did")

	# A princess body scales about the shared mare anchor, like the old array did.
	var princess_size := BODY_RIG.size_of("celestia")
	var princess_rear := BODY_RIG.rear_of("celestia")
	place.placement.set_mesh(place_mesh, Transform3D.IDENTITY, "celestia")
	place.placement.load()
	place.placement.apply(false, 0.0, null)
	var princess_place: Transform3D = place_mesh.transform
	var lifted := place_pos + Vector3(0.0, float(ANATOMY_PLACEMENT.LIFT), 0.0)
	check(near(princess_place.origin.x, lifted.x * princess_size)
		and near(princess_place.origin.y, princess_rear.y
			+ (lifted.y - BODY_RIG.MARE_REAR_Y) * princess_size)
		and near(princess_place.origin.z, princess_rear.z
			+ (lifted.z - BODY_RIG.MARE_REAR_Z) * princess_size),
		"the princess body places the anatomy about the shared mare anchor")

	# The form's fit selects the row the placement reads.
	var fit_provider := "form_fit_mare"
	PROVIDERS.register(5, PROVIDERS.Descriptor.from_dict({
		"id": fit_provider, "source": "anatomy_test",
		"placement": {"offset_x": 0.123}}))
	var fit_place := ANATOMY_PLACEMENT.new()
	fit_place.setup(meta_first)
	var fit_mesh := MeshInstance3D.new()
	fit_mesh.mesh = BoxMesh.new()
	fit_place.set_mesh(fit_mesh, Transform3D.IDENTITY, "")
	fit_place.load(fit_provider)
	check(near(fit_place.base_place().origin.x, 0.123),
		"the form fit selects the placement row")
	PROVIDERS.unregister(5, fit_provider)
	fit_mesh.free()
	C._set_value("dock_style", dock_before)
	place.free()

	# Saved placements migrate once onto the current default: v0 rows get all three shifts, v1 the
	# lateral and forward steps, v2 the forward step, and a v3 row is left alone.
	var v0 := PLACEMENT.migrate_legacy({"version": 0, "fluttershy": {
		"position": [-0.005, 0.5, 0.281], "pitch": 6.0, "scale": 0.662}})
	check(int(v0.get("version", 0)) == PLACEMENT.LEGACY_VERSION, "v0 placements migrate forward")
	var v0_pos: Array = v0["fluttershy"]["position"]
	check(near(float(v0_pos[0]), 0.0), "v0 row loses the lateral bias")
	check(near(float(v0_pos[2]), 0.289), "v0 row keeps both forward shifts")
	var v1 := PLACEMENT.migrate_legacy({"version": 1, "rarity": {
		"position": [-0.005, 0.5, 0.286], "pitch": 6.0, "scale": 0.662}})
	var v1_pos: Array = v1["rarity"]["position"]
	check(near(float(v1_pos[0]), 0.0), "v1 row loses the lateral bias")
	check(near(float(v1_pos[2]), 0.289), "v1 row gets the current forward step")
	var v2 := PLACEMENT.migrate_legacy({"version": 2, "rarity": {
		"position": [-0.004, 0.5, 0.286]}})
	var v2_pos: Array = v2["rarity"]["position"]
	check(near(float(v2_pos[0]), -0.004), "v2 row keeps its lateral offset")
	check(near(float(v2_pos[2]), 0.289), "v2 row gets the current forward step")
	var v3 := PLACEMENT.migrate_legacy({"version": 3, "rarity": {
		"position": [-0.004, 0.5, 0.289]}})
	var v3_pos: Array = v3["rarity"]["position"]
	check(near(float(v3_pos[2]), 0.289), "current rows are not touched")

	# The facade delegates the Placement actions to the editor; the editor resolves the pointed
	# mare through the debug facade's aim rule and never keeps a second target.
	var editor_player := FakePlayer.new()
	root.add_child(editor_player)
	editor_player.camera = Camera3D.new()
	root.add_child(editor_player.camera)
	WORLD.bind_player(editor_player)
	var editor_pony := _pony("editor_mare")
	root.add_child(editor_pony)
	# In front of the rig camera, 2 m out and inside the aim tube.
	editor_pony.global_position = Vector3(0.0, 0.0, -2.0)
	var editor_world := FakeWorld.new()
	root.add_child(editor_world)
	editor_world.mares = [editor_pony]
	WORLD.bind_world(editor_world)
	var service: ANATOMY_API = ANATOMY_API.new()
	root.add_child(service)
	var target_before := C.edit_target
	C._set_value("edit_target", "mare")
	var port := TYPES.PlacementPort.new()
	port.body_fit_id = Callable(service, "debug_body_fit_id")
	port.can_dock = Callable(service, "debug_can_dock")
	port.can_seat = Callable(service, "debug_can_seat")
	port.tail_report = Callable(service, "debug_tail_report")
	port.refresh = Callable(service, "debug_placement_refresh")
	var editor := C.placement_editor(port)
	check(C.placement_editor(port) == editor, "the service builds the editor once")
	check(editor.debug(editor_pony, "text", 0.0, false).begins_with("editor_mare"),
		"the editor reads the named pony and draws the placement text")

	# The Default target applies on the action itself and Reset restores the shipped block, so the
	# editor has no save step left.
	C._set_value("edit_target", "default")
	var shipped_y := float(C._decl("offset_y").default)
	check(str(editor.debug(editor_pony, "y", 0.01, false)).begins_with("default"),
		"the editor nudges the global default")
	check(near(float(_default_placement("")["offset_y"]),
		shipped_y + 0.01), "a default nudge is applied without a save action")
	check(str(editor.debug(editor_pony, "save", 0.0, false)) == "Unknown placement action.",
		"the editor has no save action")
	editor.debug(editor_pony, "reset", 0.0, false)
	check(near(float(_default_placement("")["offset_y"]), shipped_y),
		"reset restores the shipped default placement")
	C._set_value("edit_target", target_before)
	service.shutdown()
	root.remove_child(service)
	service.free()
	# The service caches the editor for the process; this suite's port points at the freed service.
	C._placement_editor = null
	root.remove_child(editor_pony)
	editor_pony.free()
	root.remove_child(editor_player.camera)
	(editor_player.camera as Camera3D).free()
	root.remove_child(editor_player)
	editor_player.free()
	root.remove_child(editor_world)
	editor_world.free()
	WORLD.unbind()

	# Debug tail collapse: the modifier scales both bones and restores them without moving joints.
	var tail_skeleton := Skeleton3D.new()
	tail_skeleton.add_bone("mTail1")
	tail_skeleton.add_bone("mTail2")
	tail_skeleton.set_bone_parent(1, 0)
	root.add_child(tail_skeleton)
	var tail_modifier := TAIL_HIDE.new()
	tail_modifier.bones = [&"mTail1", &"mTail2"]
	tail_skeleton.add_child(tail_modifier)
	var joint_0 := tail_skeleton.get_bone_pose(0).origin
	var joint_1 := tail_skeleton.get_bone_pose(1).origin
	tail_modifier.call("set_hiding", true)
	tail_modifier.call("_process_modification")
	check(near(tail_skeleton.get_bone_pose_scale(0).x, TAIL_HIDE.HIDE_SCALE),
		"first tail bone collapses")
	check(near(tail_skeleton.get_bone_pose_scale(1).x, TAIL_HIDE.HIDE_SCALE),
		"child tail bone collapses")
	check(tail_skeleton.get_bone_pose(0).origin.is_equal_approx(joint_0)
		and tail_skeleton.get_bone_pose(1).origin.is_equal_approx(joint_1),
		"collapsing the tail leaves both joints in place")
	tail_modifier.call("set_hiding", false)
	check(near(tail_skeleton.get_bone_pose_scale(0).x, 1.0), "first tail bone restores")
	check(near(tail_skeleton.get_bone_pose_scale(1).x, 1.0), "child tail bone restores")
	check(tail_skeleton.get_bone_pose(0).origin.is_equal_approx(joint_0)
		and tail_skeleton.get_bone_pose(1).origin.is_equal_approx(joint_1),
		"restoring the tail leaves both joints in place")
	tail_skeleton.free()

	meta_first.free()
	finish()
