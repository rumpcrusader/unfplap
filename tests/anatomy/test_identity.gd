extends "res://mods/unfplap/tests/support/suite.gd"
## The body-fit key and the body-shape key. The stable pony id is `shared/pony_id.gd`, the
## geometry is `shared/body_rig.gd`, and the adult capability is the mares service.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_identity.gd

const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")


class FakeIdentity extends Resource:
	var id := ""
	var character_id := ""


class FakePony extends Node3D:
	var identity: Resource = null


func _identity(id: String, character_id := "") -> FakeIdentity:
	var identity := FakeIdentity.new()
	identity.id = id
	identity.character_id = character_id
	return identity


func run() -> void:
	# A modded copy uses the canon body shape through character_id; an ordinary mare does not.
	check_eq(BODY_FORM.identity_key(_identity("custom_celestia", "celestia")), "celestia",
		"a modded Celestia copy uses the princess body shape")
	check_eq(BODY_FORM.identity_key(_identity("luna")), "luna",
		"the canon id selects the body shape")
	check_eq(BODY_FORM.identity_key(_identity("custom_celeste", "celeste")), "celestia",
		"a game-spelled princess copy uses the stable body shape")
	check(BODY_RIG.is_ordinary(BODY_FORM.identity_key(_identity("not_a_base_mare"))),
		"an ordinary modded mare uses the normal body shape")
	check(BODY_RIG.is_ordinary(BODY_FORM.identity_key(null)), "no identity has no body shape")

	# The body-fit key: an integration's metadata, then character_id, then the identity id.
	var pony := FakePony.new()
	pony.identity = _identity("chrysalis", "celestia")
	pony.set_meta("body_fit_id", "chrysalis")
	check(BODY_FORM.body_fit_id(pony) == "chrysalis", "metadata wins the body fit")
	pony.remove_meta("body_fit_id")
	check(BODY_FORM.body_fit_id(pony) == "celestia", "character_id is the body fit fallback")
	pony.identity = _identity("fluttershy")
	check(BODY_FORM.body_fit_id(pony) == "fluttershy", "the identity id is the last fallback")
	pony.identity = _identity("flustershy")
	check(BODY_FORM.body_fit_id(pony) == "fluttershy",
		"a game-spelled identity returns to the stable body fit")
	pony.set_meta("body_fit_id", "charity")
	check(BODY_FORM.body_fit_id(pony) == "rarity",
		"a game-spelled integration fit returns to the stable row")
	pony.remove_meta("body_fit_id")
	pony.identity = null
	check(BODY_FORM.body_fit_id(pony).is_empty(), "no identity has no body fit")
	check(BODY_FORM.body_fit_id(null).is_empty(), "no pony has no body fit")

	# The shape key follows the body she is wearing now, so a copy on a princess body fits that body
	# and a princess wearing an ordinary body does not.
	pony.identity = _identity("celestia")
	check_eq(BODY_FORM.body_fit_id(pony), "celestia",
		"her own princess body names the shape")
	pony.set_meta("body_fit_id", "chrysalis")
	check(BODY_RIG.is_ordinary(BODY_FORM.body_fit_id(pony)),
		"a princess wearing an ordinary body drops the princess shape")
	pony.remove_meta("body_fit_id")
	pony.identity = _identity("chrysalis", "celestia")
	check_eq(BODY_FORM.body_fit_id(pony), "celestia",
		"a copied princess body names the shape")
	check_eq(BODY_FORM.identity_key(pony.identity), "celestia",
		"the identity path keeps the copied body shape")
	pony.set_meta("body_fit_id", "chrysalis")
	check(BODY_RIG.is_ordinary(BODY_FORM.body_fit_id(pony)),
		"the body-fit metadata wins over the identity shape")
	# The default own form keeps the identity's body shape as its rig even when the placement fit
	# is a provider's custom row: the row is hers, her body is Celestia's.
	var own := BODY_FORM.default_form(pony)
	check_eq(own.fit_id, "chrysalis", "the default own form keeps the placement fit")
	check_eq(own.rig_id, "celestia", "a custom placement row never names the body shape")
	pony.remove_meta("body_fit_id")
	pony.identity = null
	check(BODY_RIG.is_ordinary(BODY_FORM.body_fit_id(pony)), "no identity has no worn body shape")
	check(BODY_RIG.is_ordinary(BODY_FORM.body_fit_id(null)), "no pony has no worn body shape")
	pony.free()

	finish()
