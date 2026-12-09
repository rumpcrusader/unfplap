extends "res://mods/unfplap/tests/support/suite.gd"
## Pure anatomy helpers: the body-fit key, the body-shape key and the off-roster list. The stable
## pony id is `shared/pony_id.gd`, the geometry is `shared/body_rig.gd`, and the adult capability is
## the mares service.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_identity.gd

const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const IDENTITY := preload("res://mods/unfplap/anatomy/identity.gd")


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
	check(BODY_RIG.is_ordinary(BODY_FORM.identity_key(_identity("not_a_base_mare"))),
		"an ordinary modded mare uses the normal body shape")
	check(BODY_RIG.is_ordinary(BODY_FORM.identity_key(null)), "no identity has no body shape")

	# The body-fit key: an integration's metadata, then character_id, then the identity id.
	var pony := FakePony.new()
	pony.identity = _identity("chrysalis", "celestia")
	pony.set_meta("body_fit_id", "chrysalis")
	check(IDENTITY.body_fit_id(pony) == "chrysalis", "metadata wins the body fit")
	pony.remove_meta("body_fit_id")
	check(IDENTITY.body_fit_id(pony) == "celestia", "character_id is the body fit fallback")
	pony.identity = _identity("fluttershy")
	check(IDENTITY.body_fit_id(pony) == "fluttershy", "the identity id is the last fallback")
	pony.identity = null
	check(IDENTITY.body_fit_id(pony).is_empty(), "no identity has no body fit")
	check(IDENTITY.body_fit_id(null).is_empty(), "no pony has no body fit")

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

	# Deduplicated off-roster ids, excluding the base roster.
	var ids: Array[String] = ["not_a_base_mare", "twilight_sparkle", "not_a_base_mare", ""]
	var roster: Array[String] = ["twilight_sparkle"]
	var out := IDENTITY.off_roster_ids(ids, roster)
	check(out.size() == 1 and out[0] == "not_a_base_mare",
		"the off-roster list deduplicates and excludes the base roster")

	finish()
