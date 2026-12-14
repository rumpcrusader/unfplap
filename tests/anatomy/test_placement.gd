extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy placement: the global default, the provider and player layers, the body-fit key,
## the stable id and the saved override.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_placement.gd

const ANATOMY := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const ANATOMY_PLACEMENT := preload("res://mods/unfplap/anatomy/mare/shell/placement.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const PROVIDERS := preload("res://mods/unfplap/config/providers.gd")
const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PLACEMENT_CHAIN := preload("res://mods/unfplap/config/placement.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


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


func _pony(id: String, filly := false, stallion := false) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	identity.filly = filly
	identity.stallion = stallion
	pony.identity = identity
	pony.set_meta("relationship_id", id)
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

	# The cowgirl trim is its own world-vertical drop; no other pose reads it.
	var cowgirl_before: Transform3D = place_mesh.transform
	C._set_value("cowgirl_vulva_drop_mm", 40.0)
	place.placement.load()
	place.placement.apply(false, 0.0, null, true)
	var cowgirl_dropped: Transform3D = place_mesh.transform
	check(near(cowgirl_dropped.origin.y, cowgirl_before.origin.y - 0.04)
		and near(cowgirl_dropped.origin.x, cowgirl_before.origin.x)
		and near(cowgirl_dropped.origin.z, cowgirl_before.origin.z),
		"the cowgirl trim drops the anatomy shell by its debug distance")
	place.placement.load()
	place.placement.apply(false, 0.0, null)
	check(place_mesh.transform.is_equal_approx(cowgirl_before),
		"the cowgirl drop never reaches another pose")
	C._set_value("cowgirl_vulva_drop_mm", 0.0)
	place.placement.load()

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

	meta_first.free()
	finish()
