extends RefCounted
## The form one presented body carries, kept as a value because a body change must describe a body
## that is not presented yet, or record the one that is leaving; `Body` owns the live one and the
## operations on it.

const BodyRig := preload("../shared/body_rig.gd")
const PonyId := preload("../shared/pony_id.gd")


## One presented body's form. `form_id` is empty for the pony's own body. A form change never
## changes identity: memory, dialogue, the identity gate, preferences, history and the summary all
## read the identity, never this record.
class BodyForm extends RefCounted:
	var pony_id: String = ""
	var form_id: String = ""
	var form_name: String = ""
	var fit_id: String = ""
	## The body shape a form borrows; empty is the shared mare body. The pose and the anatomy read
	## the geometry for it from `shared/body_rig.gd`, never from this record.
	var rig_id: String = ""
	var owned_mesh_meta: String = ""
	var tail_root: Node3D = null
	var body_scale: float = 1.0
	var revision: int = 0

	## True for the identity's own body; a borrowed or custom form carries an id.
	func is_own() -> bool:
		return form_id.is_empty()


## Build the identity's own form for a pony: stable id, own name and fit, the body shape the identity
## itself wears, no source marker or tail root, and the body's live scale. A provider overrides it
## with its form.
static func default_form(pony: Node3D) -> BodyForm:
	var form := BodyForm.new()
	if not is_instance_valid(pony):
		return form
	var identity: Variant = pony.get("identity")
	form.pony_id = PonyId.from(str(pony.get_meta("relationship_id", "")), identity)
	form.form_name = form.pony_id
	if identity != null:
		var display: Variant = identity.get("display_name")
		if display != null and not str(display).strip_edges().is_empty():
			form.form_name = str(display).strip_edges()
	form.fit_id = body_fit_id(pony)
	# A fit key names a body shape only when it is a known one; otherwise it is a placement row on
	# the identity's own body (a provider's custom row is not the shape it sits on).
	form.rig_id = form.fit_id if not BodyRig.is_ordinary(form.fit_id) \
		else identity_key(identity)
	var live_scale: Variant = pony.get("body_scale")
	form.body_scale = maxf(float(live_scale), 0.1) if live_scale != null else 1.0
	return form


## The body-fit key a placement row resolves against: an integration sets `body_fit_id` when the
## visible body is not the identity's usual one, and the identity id is the last fallback.
static func body_fit_id(pony: Variant) -> String:
	if not is_instance_valid(pony):
		return ""
	var meta := str(pony.get_meta("body_fit_id", "")).strip_edges()
	if not meta.is_empty():
		return PonyId.original_id(meta)
	return identity_key(pony.get("identity"))


## The identity's own key: a copied body's `character_id` first, then its identity id.
static func identity_key(identity: Variant) -> String:
	if identity == null:
		return ""
	var character: Variant = identity.get("character_id")
	var key := str(character) if character != null else ""
	if key.is_empty():
		var identity_id: Variant = identity.get("id")
		key = str(identity_id) if identity_id != null else ""
	return PonyId.original_id(key)
