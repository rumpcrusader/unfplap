extends RefCounted
## A stable presented body: the current node, its form, the identity id and the typed world views
## resolved from that node. The node and the form may change; this object does not. The body
## component is the only writer, and a consumer reads the node at use instead of caching it.
##
## One handle per presented entity: `for_id` is how the act, the anatomy and the change service ask
## for the same object instead of each building one.

const BodyForm := preload("form.gd")
const World := preload("../world/api.gd")
const PonyAffection := preload("res://world/relationships/pony_affection.gd")
const Wardrobe := preload("res://world/characters/accessories/pony_wardrobe.gd")
const BodyFace := preload("face.gd")
const BodyPhysical := preload("physical.gd")
const Coat := preload("coat.gd")
const Tail := preload("tail.gd")
const BodyWings := preload("wings.gd")
const Self := preload("handle.gd")
const RumpCone := preload("../shared/rump_cone.gd")

## A face or eye point farther than this from her body is a corrupted pose, not a face; the
## placement and the kiss refuse it rather than move the player to a bad point.
const MAX_FACE_DISTANCE_M := 5.0
## The default rump anchor offsets over the hind-femur midpoint.
const RUMP_CENTER_HEIGHT_M := 0.08
const RUMP_CENTER_BACK_M := 0.10
## The game collision profile's fallbacks when the presented body carries none.
const DEFAULT_CAPSULE_CLEARANCE_M := 1.2
const DEFAULT_CAPSULE_RADIUS_M := 0.25

## The current body; null while unbound, cleared, or bound to a node that was freed.
var _node: Node3D = null
var _form: BodyForm.BodyForm = null
var _id := ""
## A weak cache only: it never owns a handle, so the lifetime question stays with the consumers and
## a dead entry is replaced the next time that id is asked for.
static var _by_id: Dictionary[String, WeakRef] = {}
## The typed views are re-pointed on every bind and dropped by the clear.
var _pony: World.Pony = null
var _navigator: World.Navigator = null
## The face view is rebuilt with the node, so a retarget never writes through the old body.
var _face: BodyFace = null
## One passive physical sub-view, one coat view, one tail view and one wing view for the pair's
## whole life; all read the node at use.
var _physical: BodyPhysical = null
var _coat: Coat = null
var _tail: Tail = null
var _wings: BodyWings = null


## A null form becomes BodyForm.default_form(node); the sub-views are created once here and
## retained across every retarget. A handle built with an id is the one handle for that entity.
func _init(node: Node3D = null, id: String = "", form: BodyForm.BodyForm = null) -> void:
	_id = id
	_physical = BodyPhysical.new(self)
	_coat = Coat.new(self)
	_tail = Tail.new(self)
	_wings = BodyWings.new(self)
	_bind(node, form if form != null else BodyForm.default_form(node))
	if not id.is_empty():
		_by_id[id] = weakref(self)


## The one handle for this entity: created bound on the first ask, and the body presented last for
## that id owns it. The id is the caller's identity key, and the mod's own one-live-body-per-identity
## rule (the mares roster keys by it too) is what makes that unambiguous; a null node revises the
## form on the body already bound.
static func for_id(id: String, node: Node3D, form: BodyForm.BodyForm = null) -> Self:
	var ref: WeakRef = _by_id.get(id)
	var body: Self = ref.get_ref() as Self if ref != null else null
	if body == null:
		return Self.new(node, id, form)
	if node != null and body.presented_is(node):
		body.adopt(null, form)
	else:
		body.adopt(node, form)
	return body


## This entity now presents `node` with `form`; false when the node is missing. A null node revises
## the form on the body already bound.
func adopt(node: Node3D, form: BodyForm.BodyForm = null) -> bool:
	if node == null:
		if form != null:
			_set_form(form)
		return true
	if not is_instance_valid(node):
		return false
	_bind(node, form if form != null else BodyForm.default_form(node))
	return true


## Internal: retarget to the presented body and form. `for_id` only.
func _bind(node: Node3D, form: BodyForm.BodyForm) -> void:
	_node = node if is_instance_valid(node) else null
	_form = form if form != null else BodyForm.default_form(_node)
	_pony = World.pony(_node) if _node != null else null
	_navigator = World.navigator(_node) if _node != null else null
	_face = BodyFace.new(_node) if _node != null else null
	if _coat != null:
		_coat.clear_targets()


## Internal: replace the form on the same presented body. `for_id` only.
func _set_form(form: BodyForm.BodyForm) -> void:
	if form != null:
		_form = form


## Internal: drop the node and views but keep the id. `for_id` only.
func _clear() -> void:
	_node = null
	_pony = null
	_navigator = null
	_face = null
	if _coat != null:
		_coat.clear_targets()


## True while the presented node exists and is inside the tree.
func live() -> bool:
	return is_instance_valid(_node) and _node.is_inside_tree()


## True while the presented node is exactly this node: the identity compare a swap record or a
## roster body needs, without either side holding the node.
func presented_is(node: Node3D) -> bool:
	return is_instance_valid(node) and node == _node


## The stable identity id, unchanged by a form change.
func id() -> String:
	return _id


## The relationship key the presented body carries for the held mood's owner, or "" when it has
## none. This is not the identity id: an empty key is what the mood face reads as still hers.
func relationship_id() -> String:
	if not is_instance_valid(_node):
		return ""
	var value: Variant = _node.get_meta("relationship_id", "")
	return value if value is String else ""


## The current form; never null while the handle is constructed.
func form() -> BodyForm.BodyForm:
	return _form


## Apply the form to the presented body: the legacy mirror keys and the live body scale.
func apply_form(form: BodyForm.BodyForm) -> void:
	if form == null:
		return
	_form = form
	if not is_instance_valid(_node):
		return
	_node.set_meta("body_fit_id", form.fit_id)
	if form.owned_mesh_meta.is_empty():
		if _node.has_meta("anatomy_owned_meta"):
			_node.remove_meta("anatomy_owned_meta")
	else:
		_node.set_meta("anatomy_owned_meta", form.owned_mesh_meta)
	if is_instance_valid(form.tail_root):
		_node.set_meta("tail_pose_root", form.tail_root)
	elif _node.has_meta("tail_pose_root"):
		_node.remove_meta("tail_pose_root")
	if _pony != null:
		_pony.set_body_scale(form.body_scale)


## The current form id, or the identity id for the own form.
func form_id() -> String:
	var value := _form.form_id.strip_edges() if _form != null else ""
	return value if not value.is_empty() else _id


## The form's display name, or the node's name when the form has none.
func display_name() -> String:
	var named := _form.form_name.strip_edges() if _form != null else ""
	if not named.is_empty():
		return named
	if is_instance_valid(_node):
		return str(_node.name)
	return _id


## The body-fit key the anatomy's placement rows resolve against.
func fit_id() -> String:
	return _form.fit_id if _form != null else ""


## The body-shape key the pose and the anatomy measure her from; empty is the shared mare body.
func rig_id() -> String:
	return _form.rig_id if _form != null else ""


## The presented body's live scale; 1.0 when the body is gone.
func scale() -> float:
	var view := pony()
	return view.body_scale() if view != null else 1.0


## Her rest eye line in world space, from the rest head bone; NAN without one. A bow must not move
## it, which is why the rest pose is read rather than the live eye.
func rest_eye_height() -> float:
	var view := pony()
	var skeleton := view.skeleton() if view != null else null
	if skeleton == null:
		return NAN
	var head := skeleton.find_bone("pony_head")
	if head < 0:
		return NAN
	var at := (skeleton.global_transform * skeleton.get_bone_global_rest(head).origin)
	return at.y if _face_ok(at) else NAN


## The point on her face the act aims at: her head carried forward by `forward_share` of her body
## scale; INF when the skeleton cannot answer.
func face_point(forward_share: float) -> Vector3:
	var view := pony()
	var skeleton := view.skeleton() if view != null else null
	if skeleton == null:
		return Vector3.INF
	var head := skeleton.find_bone("pony_head")
	if head < 0:
		var neck_point := _neck_point(skeleton)
		return neck_point if _face_ok(neck_point) else Vector3.INF
	var at := skeleton.global_transform * skeleton.get_bone_global_pose(head).origin
	var neck := skeleton.find_bone("pony_neck2")
	if neck < 0:
		return at if _face_ok(at) else Vector3.INF
	var base := skeleton.global_transform * skeleton.get_bone_global_pose(neck).origin
	var direction := at - base
	if direction.length_squared() < 0.000001:
		return at if _face_ok(at) else Vector3.INF
	var point := at + direction.normalized() * forward_share * scale()
	return point if _face_ok(point) else Vector3.INF


## The rump center: the hind-femur midpoint plus the caller's tuned height and backset, with the
## shared approximate anchor when the skeleton is unavailable.
func rump_point(center_height: float = RUMP_CENTER_HEIGHT_M,
		center_back: float = RUMP_CENTER_BACK_M) -> Vector3:
	if not live():
		return Vector3.INF
	var back: Vector3 = _node.global_basis.z.normalized()
	var point := RumpCone.approx_point_at(_node.global_position, _node.global_basis)
	var skeleton := _pony.skeleton() if _pony != null else null
	if skeleton != null:
		var left := skeleton.find_bone("pony_femur_L")
		var right := skeleton.find_bone("pony_femur_R")
		if left >= 0 and right >= 0:
			var a := skeleton.global_transform * skeleton.get_bone_global_pose(left).origin
			var b := skeleton.global_transform * skeleton.get_bone_global_pose(right).origin
			point = (a + b) * 0.5 + Vector3.UP * center_height + back * center_back
	return point


## A corrupted live pose can put a bone origin kilometres away; a face read that far is not a
## face, and the placement/kiss must not follow it.
func _face_ok(point: Vector3) -> bool:
	return point.is_finite() and point.distance_to(position()) <= MAX_FACE_DISTANCE_M


## The neck chain midpoint, the face point's fallback when her head bone is missing.
func _neck_point(skeleton: Skeleton3D) -> Vector3:
	var first := skeleton.find_bone("pony_neck1")
	var second := skeleton.find_bone("pony_neck2")
	if first >= 0 and second >= 0:
		var a := skeleton.global_transform * skeleton.get_bone_global_pose(first).origin
		var b := skeleton.global_transform * skeleton.get_bone_global_pose(second).origin
		return (a + b) * 0.5
	if second >= 0:
		return skeleton.global_transform * skeleton.get_bone_global_pose(second).origin
	return Vector3.INF


## The presented body's world position; ZERO when the body is gone.
func position() -> Vector3:
	return _node.global_position if is_instance_valid(_node) else Vector3.ZERO


## The presented body's world basis; IDENTITY when the body is gone.
func basis() -> Basis:
	return _node.global_basis if is_instance_valid(_node) else Basis.IDENTITY


## Her rig's joint-limit table, or null when the presented body carries none. The pose rig clamps
## through the typed pony view; this is the table itself.
func joint_limits() -> Object:
	if not is_instance_valid(_node):
		return null
	return _node.get("joint_limits") as Object


## A basis-only write for the camera view; never resets motion. A full transform write
## (Hold's scene restore) uses reset_motion().
func set_basis(value: Basis) -> void:
	if is_instance_valid(_node):
		_node.global_basis = value


## A position-only write for the oral turn's root path; never resets motion.
func set_position(value: Vector3) -> void:
	if is_instance_valid(_node):
		_node.global_position = value


## The presented body's world transform; IDENTITY when the body is gone.
func transform() -> Transform3D:
	return _node.global_transform if is_instance_valid(_node) else Transform3D.IDENTITY


## Attach a helper to her body under `name`, once: a second one of that name is refused, so each
## act-scoped helper has one instance per body.
func attach_node(node: Node, name: String) -> bool:
	if not is_instance_valid(_node) or not is_instance_valid(node):
		return false
	if _node.get_node_or_null(name) != null:
		return false
	node.name = name
	_node.add_child(node)
	return true


## One named child another part attached to her body, or null. This is the read side of
## `attach_node`; the caller owns the game or integration name, the body owns the node.
func find_attachment(name: String) -> Node:
	if name.is_empty() or not is_instance_valid(_node):
		return null
	return _node.get_node_or_null(name)


## The collision body the game moves for her, for the floor and prop queries that exclude a
## capsule; null when the presented node is not one. `PlayerBody` answers with his rig.
func collision() -> PhysicsBody3D:
	if not is_instance_valid(_node):
		return null
	return _node as PhysicsBody3D


## The collision profile's clearance, or the default when she carries no profile.
func capsule_clearance() -> float:
	var profile: Variant = _collision_profile()
	return float(profile.get("clearance")) if profile != null else DEFAULT_CAPSULE_CLEARANCE_M


## The collision profile's radius, or the default when she carries no profile.
func capsule_radius() -> float:
	var profile: Variant = _collision_profile()
	return float(profile.get("radius")) if profile != null else DEFAULT_CAPSULE_RADIUS_M


## The raw game collision profile on the presented body, or null when it carries none.
func _collision_profile() -> Variant:
	if not is_instance_valid(_node):
		return null
	return _node.get("profile")


## The one raw-node escape hatch, for APIs that require the current node.
## Never cache it across a body change; guard with live().
func node() -> Node3D:
	return _node if is_instance_valid(_node) else null


## The typed physical views the remaining parts read. The face/reactions/kiss views are private to
## act/body; the wing view is the body's own typed drive and answers here.
func pony() -> World.Pony:
	if _pony == null and is_instance_valid(_node):
		_pony = World.pony(_node)
	return _pony


## Her expression controller and dialogue face. The view follows the presented node through the
## handle, so the face parts ask her body for it instead of resolving one from the node.
func face() -> BodyFace:
	return _face


func navigator() -> World.Navigator:
	if _navigator == null and is_instance_valid(_node):
		_navigator = World.navigator(_node)
	return _navigator


## The passive physical-part sub-view. It reads the current node at use and never
## caches it; only the physical consumers in the plan are allowed to call this.
func physical() -> BodyPhysical:
	return _physical

## The coat query and the flank patch it reads. It reads the current node at use and follows a
## retarget; this is how a hand asks her body where the coat is.
func coat() -> Coat:
	return _coat


## The passive tail view: the chain she carries and the root an integration gave her. It reads
## the current node at use and follows a retarget; this is how a part asks where her tail is.
func tail() -> Tail:
	return _tail


## The wing view: the game's open-wing node and the Beat that spreads it, behind one stable handle.
## It resolves them from whichever body is presented now, and a part keeps driving her wings
## through it across a change.
func wings() -> BodyWings:
	return _wings


## Her requested posture name; empty when the body keeps no posture.
func posture() -> String:
	var view := pony()
	return view.posture_requested() if view != null else ""


## Request a posture; a body with no posture ignores it.
func request_posture(value: String) -> void:
	var view := pony()
	if view != null:
		view.request_posture(value)


## True while the game holds her.
func is_held() -> bool:
	return pony().is_held() if pony() != null else false


## True while the body reports itself grounded.
func grounded() -> bool:
	return pony().grounded() if pony() != null else false


## True while the game marks her asleep.
func sleeping() -> bool:
	if not is_instance_valid(_node):
		return false
	var value: Variant = _node.get("sleeping")
	return value if value is bool else false


## Clear the game's sleeping flag.
func wake() -> void:
	if not is_instance_valid(_node) or _node.get("sleeping") == null:
		return
	_node.sleeping = false


## Set or remove one of the free-form flags the world reads on her body. The world tests the key,
## so an off flag is removed rather than stored false.
func set_flag(name: String, on: bool) -> void:
	if name.is_empty() or not is_instance_valid(_node):
		return
	if on:
		_node.set_meta(name, true)
	elif _node.has_meta(name):
		_node.remove_meta(name)


## True while the named flag is set on her body.
func has_flag(name: String) -> bool:
	return is_instance_valid(_node) and _node.has_meta(name)

## What the wardrobe would have on her now, the game's own kinds; empty without a wardrobe or a
## live body.
func worn() -> Array[String]:
	var kinds: Array[String] = []
	var wardrobe := _wardrobe()
	if wardrobe == null or _id.is_empty():
		return kinds
	for kind: Variant in wardrobe.wanted(_id, wardrobe._season()).keys():
		kinds.append(str(kind))
	return kinds


## Take these garment kinds off her through the game's wardrobe and let it re-dress what is left.
## False when the wardrobe or the body is missing, or there is nothing to remove.
func undress(kinds: Array[String]) -> bool:
	if kinds.is_empty() or not live() or _id.is_empty():
		return false
	var wardrobe := _wardrobe()
	if wardrobe == null:
		return false
	for kind: String in kinds:
		wardrobe.set_worn(_id, kind, false)
	wardrobe.dress(_node, _id, wardrobe._season())
	return true


## The game's one wardrobe node, or null when it is missing. The group is how every game-side
## caller finds it.
func _wardrobe() -> Wardrobe:
	if not is_instance_valid(_node):
		return null
	var tree := _node.get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group("pony_wardrobe") as Wardrobe


## The stock Affection attachment node, or null. This is a typed game-attachment read,
## not a second body-handle escape; node() stays the only presented-body escape.
func affection() -> Node:
	if not is_instance_valid(_node):
		return null
	return _node.get_node_or_null("Affection")


## The stock Affection kind, or "".
func affection_kind() -> String:
	var node := affection()
	if node == null:
		return ""
	var kind: Variant = node.get("kind")
	return kind if kind is String else ""


## She bucks the given body: the game's own affection buck, refused while she is held, seated or
## out of the target's reach. `PlayerBody` extends this handle, so either form passes. The game acts
## on a physics body, and every player form presents one.
func buck(other: Self) -> bool:
	if other == null:
		return false
	var target := other.node() as CharacterBody3D
	var attachment := affection() as PonyAffection
	if target == null or attachment == null:
		return false
	return attachment.buck(target)


## True while the reach's arms hold her; a caller asks her body instead of the affection API.
func carried_by(reach: Node) -> bool:
	if not is_instance_valid(_node) or not is_instance_valid(reach):
		return false
	return World.affection().carry_ours(reach, _node)


## End her hold interaction; a body the game is not holding is left alone.
func end_interaction() -> void:
	if is_instance_valid(_node):
		World.affection().end_interaction(_node)


## Reset the body's physics interpolation.
func reset_physics_interpolation() -> void:
	if is_instance_valid(_node):
		_node.reset_physics_interpolation()


## Put the body at a transform without its own motion; this is the full-transform path
## Hold's scene restore uses.
func reset_motion(at: Transform3D) -> void:
	if not is_instance_valid(_node):
		return
	if _node.has_method("reset_motion"):
		_node.reset_motion(at)
		return
	_node.global_transform = at


## Set the presented body's velocity; the player handle has its own rig-targeted overload.
func set_velocity(value: Vector3) -> void:
	if live():
		World.set_velocity(_node, value)


## Release a game rest/couch lease on this body.
func release_rest() -> bool:
	if not is_instance_valid(_node):
		return true
	return World.release_rest(_node)
