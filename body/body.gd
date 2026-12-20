extends RefCounted
## One mare or player as a stable object: which node presents her, the form she carries, her id and
## the game reads taken from that node. The node and form can change under it. The component alone
## writes it; a consumer reads through it at use.
##
## `for_id` hands back the same object for an identity; `of` finds that object from a node without
## moving it to a different body.

const BodyForm := preload("form.gd")
const World := preload("../world/api.gd")
const PonyId := preload("../shared/pony_id.gd")
const DockFit := preload("../shared/dock_fit.gd")
const PonyAffection := preload("res://world/relationships/pony_affection.gd")
const Wardrobe := preload("res://world/characters/accessories/pony_wardrobe.gd")
const HybridDock := preload("res://world/characters/hybrid_mare/hybrid_dock.gd")
const HybridMare := preload("res://world/characters/hybrid_mare/hybrid_mare.gd")
const HybridBoop := preload("res://world/characters/hybrid_mare/hybrid_boop.gd")
const DockTailMount := preload("res://world/characters/hybrid_mare/dock_tail_mount.gd")
const Awareness := preload("res://world/ai/pony_awareness.gd")
const Face := preload("face.gd")
const BodyPhysical := preload("physical.gd")
const Coat := preload("coat.gd")
const Tail := preload("tail.gd")
const BodyWings := preload("wings.gd")
const Shape := preload("shape.gd")
const Self := preload("body.gd")
const RumpCone := preload("../shared/rump_cone.gd")
const BodyRig := preload("../shared/body_rig.gd")

## The four callbacks around a body replacement. A subscriber connects to the one it needs and
## reads the handle at use for everything else.
signal will_transform
signal transformed
signal form_revised
signal transform_failed
signal lost

## The game's `set_body_scale()` clamps the capsule to this range; a form carries the clamped
## value so the descriptor, the mesh scale and the capsule never disagree.
const BODY_SCALE_MIN := 0.25
const BODY_SCALE_MAX := 4.0
## A face or eye point farther than this from her body is a corrupted pose, not a face; the
## placement and the kiss refuse it rather than move the player to a bad point.
const MAX_FACE_DISTANCE_M := 5.0
## The default rump anchor offsets over the hind-femur midpoint.
const RUMP_CENTER_HEIGHT_M := 0.08
const RUMP_CENTER_BACK_M := 0.10
## The game collision profile's fallbacks when the presented body carries none.
const DEFAULT_CAPSULE_CLEARANCE_M := 1.2
const DEFAULT_CAPSULE_RADIUS_M := 0.25
## The geometry-variant segment this body adds so the game's merged LOD caches key the mod's
## geometry state separately from foreign variants.
const _GEOMETRY_TAG := "unfplap="

## The current body; null while unbound, cleared, or bound to a node that was freed.
var _node: Node3D = null
## The game attention listener saved while an act pins it to Anon; see `pin_attention`.
var _attention_saved: Node3D = null
var _attention_pinned := false
var _form: BodyForm.BodyForm = null
var _id := ""
## True between the pre-change event and the commit/abort. The component alone writes it.
var _transforming := false
## The node whose exit hook is already armed; a retarget does not arm the same node twice.
var _exit_node: Node3D = null
## A weak cache only: it never owns a handle, so the lifetime question stays with the consumers and
## a dead entry is replaced the next time that id is asked for.
static var _by_id: Dictionary[String, WeakRef] = {}
## One query object for every handle: constructing a second one resets the game's global sight and
## hearing cooldowns, so perception must never allocate per call.
static var _awareness: Awareness = null
## The shape gateway factory body_change installs once; every handle gets the same live view.
static var _shape_factory: Callable = Callable()
## The shape gateway for this identity, or null when no provider service is installed.
var _shape: Shape = null
## The navigator view is re-pointed on every bind and dropped by the clear.
var _navigator: World.Navigator = null
## The game's joint-limit table on the current body, resolved once per presented body.
var _limits: Object = null
## The face view is rebuilt with the node, so a retarget never writes through the old body.
var _face: Face = null
## The stock Affection child, resolved once while it stays under the presented node.
var _affection: Node = null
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
	if _shape_factory.is_valid():
		_shape = _shape_factory.call(self) as Shape
	_bind(node, form if form != null else BodyForm.default_form(node))
	if not id.is_empty():
		_by_id[id] = weakref(self)


## Install the one shape gateway factory; body_change calls this at boot.
static func set_shape_factory(factory: Callable) -> void:
	_shape_factory = factory


## The one handle for this entity: created bound on the first ask, and the body presented last for
## that id owns it. The id is the caller's identity key, and the mod's own one-live-body-per-identity
## rule (the mares roster keys by it too) is what makes that unambiguous; a null node revises the
## form on the body already bound. A replacement while a change is in progress is the change's own
## commit, so a consumer ask never retargets underneath it.
static func for_id(id: String, node: Node3D, form: BodyForm.BodyForm = null) -> Self:
	var key := PonyId.original_id(id.strip_edges())
	var ref: WeakRef = _by_id.get(key)
	var body: Self = ref.get_ref() as Self if ref != null else null
	if body == null:
		return Self.new(node, key, form)
	if node != null and body.presented_is(node):
		if form != null:
			body.apply_form(form)
		return body
	if body._transforming:
		return body
	body.adopt(node, form)
	return body


## Resolve the object already known for this node's identity, creating one bound to it on the first
## ask. An object owned by another node is returned unchanged: a read cannot replace a provider's
## form. An invalid node answers an unbound object, and a node without an identity is not
## remembered.
static func of(node: Node) -> Self:
	var presented := node as Node3D
	if not is_instance_valid(presented):
		return Self.new()
	var id := PonyId.of(presented)
	if not id.is_empty():
		var ref: WeakRef = _by_id.get(id)
		var found: Self = ref.get_ref() as Self if ref != null else null
		if found != null:
			return found
	return Self.new(presented, id, BodyForm.default_form(presented))


## This entity now presents `node` with `form`; false when the node is missing. A null node revises
## the form on the body already bound. The change path is `begin_transform`/`commit_transform`; a
## direct adopt is the first ask or a roster fallback.
func adopt(node: Node3D, form: BodyForm.BodyForm = null) -> bool:
	if node == null:
		if form != null:
			apply_form(form)
		return true
	if not is_instance_valid(node):
		return false
	if presented_is(node):
		if form != null:
			apply_form(form)
		return true
	_bind(node, form)
	return true


## Internal: retarget to the presented body and form without announcing it. The commit path emits
## the one `transformed`; a first ask has nobody to tell yet.
func _bind(node: Node3D, form: BodyForm.BodyForm) -> void:
	restore_attention()
	_node = node if is_instance_valid(node) else null
	_form = form if form != null else BodyForm.default_form(_node)
	_navigator = World.navigator(_node) if _node != null else null
	_limits = null
	_face = Face.new(_node) if _node != null else null
	_affection = null
	if _shape != null:
		_shape.bind_body(_node)
	if _coat != null:
		_coat.clear_targets()
	_arm_exit()


## Internal: replace the form on the same presented body without announcing it.
func _set_form(form: BodyForm.BodyForm) -> void:
	if form != null:
		_apply_form_now(form)


## Internal: drop the node and views but keep the id and form.
func _clear() -> void:
	restore_attention()
	_node = null
	_navigator = null
	_limits = null
	_face = null
	_affection = null
	if _shape != null:
		_shape.bind_body(null)
	if _coat != null:
		_coat.clear_targets()


## One exit hook per presented node: a body that leaves without a change gives its bindings back.
func _arm_exit() -> void:
	if _node == null or _node == _exit_node:
		return
	_exit_node = _node
	_node.tree_exiting.connect(_on_body_exit.bind(_node), CONNECT_ONE_SHOT)


func _on_body_exit(node: Node3D) -> void:
	if not presented_is(node):
		return
	_clear()
	if not _transforming:
		lost.emit()


## Start one change while the old body is still bound. The provider/service owns the timing; this
## only announces it once.
func begin_transform() -> void:
	if _transforming:
		return
	_transforming = true
	will_transform.emit()


## Commit the change: the handle now presents `node` with `form`, and every subscriber reads the
## new body through the same object.
func commit_transform(node: Node3D, form: BodyForm.BodyForm) -> void:
	if not is_instance_valid(node):
		abort_transform()
		return
	_bind(node, form)
	_apply_form_now(_form)
	_transforming = false
	transformed.emit()


## The change ended without a new body. The old body may survive; the handle keeps it.
func abort_transform() -> void:
	if not _transforming:
		return
	_transforming = false
	transform_failed.emit()


## True while a provider change is between its pre and post events.
func transforming() -> bool:
	return _transforming



## True while the presented node exists and is inside the tree.
func live() -> bool:
	return is_instance_valid(_node) and _node.is_inside_tree()


## True while she is awake and nobody is holding her: the transient half an offer reads.
func available() -> bool:
	return live() and not sleeping() and not is_held()


## True while the presented node is exactly this node: the identity compare a swap record or a
## roster body needs, without either side holding the node.
func presented_is(node: Node3D) -> bool:
	return is_instance_valid(node) and node == _node


## The stable identity id, unchanged by a form change.
func id() -> String:
	return _id


## The body presented right now, as an opaque token two handles can compare. It is the same value
## for two handles on one node, changes on a retarget, and is zero while unbound; compare it, never
## interpret it.
func presented_id() -> int:
	return _node.get_instance_id() if is_instance_valid(_node) else 0


## The relationship key the presented body carries for the held mood's owner, or "" when it has
## none. This is not the identity id: an empty key is what the mood face reads as still hers.
func relationship_id() -> String:
	if not is_instance_valid(_node):
		return ""
	var value: Variant = _node.get_meta("relationship_id", "")
	if not value is String:
		return ""
	return PonyId.original_id(value)


## The current form; never null while the handle is constructed.
func form() -> BodyForm.BodyForm:
	return _form


## Apply the form to the presented body: the legacy mirror keys, the live body scale and the LOD
## rebuild. A same-body revision is the only path that announces `form_revised`; the retarget path
## is `commit_transform`.
func apply_form(form: BodyForm.BodyForm) -> void:
	if form == null:
		return
	var changed := _apply_form_now(form)
	if changed and live():
		form_revised.emit()


## Internal: write the form and its mirror keys; true when anything actually changed.
func _apply_form_now(form: BodyForm.BodyForm) -> bool:
	form.body_scale = _valid_scale(form.body_scale)
	var changed := not _same_form(_form, form)
	_form = form
	if not is_instance_valid(_node):
		return changed
	if _coat != null:
		_coat._clear_surfaces()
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
	_set_body_scale(form.body_scale)
	refresh_lod()
	return changed


## The same typed values, so a provider form that arrives after the default still refreshes when a
## source's own form has the same empty form id and revision as the default own form.
static func _same_form(a: BodyForm.BodyForm, b: BodyForm.BodyForm) -> bool:
	if a == null or b == null:
		return a == b
	if a.pony_id != b.pony_id or a.form_id != b.form_id or a.form_name != b.form_name:
		return false
	if a.fit_id != b.fit_id or a.owned_mesh_meta != b.owned_mesh_meta:
		return false
	if a.tail_root != b.tail_root or not is_equal_approx(a.body_scale, b.body_scale):
		return false
	return a.rig_id == b.rig_id and a.revision == b.revision


## A provider scale that is not finite falls back to the body's ordinary scale; anything outside
## the game's clamp is the nearest value the capsule can take.
static func _valid_scale(value: float) -> float:
	if not is_finite(value):
		return 1.0
	return clampf(value, BODY_SCALE_MIN, BODY_SCALE_MAX)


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
	if not is_instance_valid(_node):
		return 1.0
	var value: Variant = _node.get("body_scale")
	return float(value) if value is float or value is int else 1.0


## Write her live scale through the game's setter when it has one, else the bare field. Only
## `apply_form` writes it, so the form remains the one source of the prescribed scale.
func _set_body_scale(value: float) -> void:
	if not is_instance_valid(_node):
		return
	var live: Variant = _node.get("body_scale")
	if _node.has_method("set_body_scale"):
		if live == null or not is_equal_approx(float(live), value):
			_node.set_body_scale(value)
	elif live != null:
		_node.body_scale = value


## Her rest eye line in world space, from the rest head bone; NAN without one. A bow must not move
## it, which is why the rest pose is read rather than the live eye.
func rest_eye_height() -> float:
	var skeleton := skeleton()
	if skeleton == null:
		return NAN
	var head_bone := skeleton.find_bone("pony_head")
	if head_bone < 0:
		return NAN
	var at := (skeleton.global_transform * skeleton.get_bone_global_rest(head_bone).origin)
	return at.y if _face_ok(at) else NAN


## The point on her face the act aims at: her head carried forward by `forward_share` of her body
## scale; INF when the skeleton cannot answer.
func face_point(forward_share: float) -> Vector3:
	var skeleton := skeleton()
	if skeleton == null:
		return Vector3.INF
	var head_bone := skeleton.find_bone("pony_head")
	if head_bone < 0:
		var neck_point := _neck_point(skeleton)
		return neck_point if _face_ok(neck_point) else Vector3.INF
	var at := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin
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
	var skeleton := skeleton()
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


## An authored mare rest point in the presented body's own space. A known body carries a different
## rear anchor, so the point is carried from the mare anchor to that body's and multiplied by the
## live scale; the head is the game's own head on every body it sits on, so a head point needs no
## remap. The ordinary mare body is already the authored space.
func authored_point(position: Vector3, region: String) -> Vector3:
	if region == "head" or BodyRig.is_ordinary(rig_id()):
		return position
	var size := maxf(scale(), 0.1)
	var rear := BodyRig.rear_of(rig_id())
	return Vector3(position.x * size,
		rear.y + (position.y - BodyRig.MARE_REAR_Y) * size,
		rear.z + (position.z - BodyRig.MARE_REAR_Z) * size)


## How far an authored area may miss the coat. A remapped point has moved off the mare its area was
## measured on, so it is allowed a wider miss than a point already in the body's own space.
func authored_fit_distance(region: String) -> float:
	if region == "head" or BodyRig.is_ordinary(rig_id()):
		return Coat.MAX_DISTANCE_M
	return Coat.REMAPPED_DISTANCE_M


## One shoulder bone's world origin, for a reach that starts from the posed skeleton rather than
## from the body root; INF when the skeleton or that bone cannot answer.
func shoulder_point(side: String) -> Vector3:
	var skeleton := skeleton()
	if skeleton == null:
		return Vector3.INF
	var bone := skeleton.find_bone("pony_shoulder_" + side)
	if bone < 0:
		return Vector3.INF
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin


## The normalized head-to-hips axis in world space. A missing bone or a collapsed pose answers
## FORWARD, so a caller always gets a direction instead of a zero vector to special-case.
func body_axis() -> Vector3:
	var skeleton := skeleton()
	if skeleton == null:
		return Vector3.FORWARD
	var head_bone := skeleton.find_bone("pony_head")
	var hips_bone := skeleton.find_bone("pony_hips")
	if head_bone < 0 or hips_bone < 0:
		return Vector3.FORWARD
	var head_at := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone).origin
	var hips_at := skeleton.global_transform * skeleton.get_bone_global_pose(hips_bone).origin
	var axis := head_at - hips_at
	if axis.length_squared() < 0.000001:
		return Vector3.FORWARD
	return axis.normalized()


## Clamp a bone basis through her joint limits; the input basis when they cannot answer. The pose
## rig asks the body to clamp, so the raw table stays private.
func joint_constrain(bone: int, basis: Basis) -> Basis:
	var limits: Variant = _joint_limits()
	if limits == null or not limits.has_method("constrain"):
		return basis
	var held: Variant = limits.constrain(bone, basis)
	return held if held is Basis else basis


## The game's joint-limit table on the presented body, or null. Positive-only cache: the game
## binds the table after the body exists, so a missing one is retried; a found one lives until the
## next retarget.
func _joint_limits() -> Object:
	if _limits != null and is_instance_valid(_limits):
		return _limits
	if not is_instance_valid(_node):
		return null
	_limits = _node.get("joint_limits") as Object
	return _limits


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


## One visible face frame: the OpenPony head origin and the model's face forward/up.
class FaceFrame extends RefCounted:
	var origin := Vector3.ZERO
	var forward := Vector3.FORWARD
	var up := Vector3.UP


## The game's tail-seat values for one body in body mesh space; seated is false until the game has
## seated her tail. The collar is the cap centre after the tail move, the shift is the tail trim
## from the reference and the two dock values are the dock trims.
class DockSeat extends RefCounted:
	var seated := false
	var collar := NAN
	var shift := Vector3.ZERO
	var dock_y := 0.0
	var dock_scale := 1.0


## Debug only: the presented game node for a debug action's target rows. The shipped path never
## calls this; consumers use the typed body reads.
func debug_node() -> Node3D:
	return _node if is_instance_valid(_node) else null


## The visible face frame for a posed native head: the OpenPony head origin and the model's face
## forward/up. The native head bone carries the model side on +Z, so a gaze that aims the bone's own
## +Z turns the side of the face at the target. Null when the body has no hybrid face.
func face_frame(head_rest: Basis, model: Basis, head_world: Transform3D) -> FaceFrame:
	var hybrid := _node as HybridMare
	if hybrid == null:
		return null
	var pivot: Node3D = hybrid.pivot
	var pivot_basis: Basis = pivot.global_basis if is_instance_valid(pivot) \
		else (hybrid as Node3D).global_basis
	var forward_local := (head_rest.inverse() * (model * -pivot_basis.z)).normalized()
	var up_local := (head_rest.inverse() * (model * pivot_basis.y)).normalized()
	var forward := (head_world.basis * forward_local).normalized()
	var up := (head_world.basis * up_local).normalized()
	if not forward.is_finite() or not up.is_finite():
		return null
	var out := FaceFrame.new()
	out.origin = head_world.origin
	out.forward = forward
	out.up = up
	var link := hybrid.neck_link
	if link != null:
		var offsets: Array[Transform3D] = link._offsets
		if offsets.size() >= 3:
			out.origin = (head_world * offsets[2]).origin
	var boop := hybrid.boop_node as HybridBoop
	if boop != null and is_instance_valid(boop.head_skeleton):
		var m_head := boop.head_skeleton.find_bone("mHead")
		if m_head >= 0:
			out.origin = (boop.head_skeleton.global_transform \
				* boop.head_skeleton.get_bone_global_pose(m_head)).origin
	return out


## Her expression controller and dialogue face. The view follows the presented node through the
## handle, so the face parts ask her body for it instead of resolving one from the node.
func face() -> Face:
	return _face


func navigator() -> World.Navigator:
	if _navigator == null and is_instance_valid(_node):
		_navigator = World.navigator(_node)
	return _navigator


## The passive physical-part sub-view. It reads the current node at use and never
## caches it; only the physical consumers in the plan are allowed to call this.
func physical() -> BodyPhysical:
	return _physical


## True while her body reports an active cuddle marker or a live cuddle session still enabled or
## blending. The physical sub-view owns the read; this is the world-side question without it.
func cuddling() -> bool:
	return _physical.cuddle_active()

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


## The shape gateway body_change installed on this handle, or null outside a world.
func shape() -> Shape:
	return _shape


## Her identity resource; null when the body has none.
func identity() -> Resource:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("identity")
	return value if value is Resource else null


## True when the presented body carries an identity resource.
func has_identity() -> bool:
	return identity() != null


## True when her identity marks her as a filly. A body with no identity is not one.
func is_filly() -> bool:
	var value := identity()
	return value != null and value.get("filly") == true


## True when her identity marks her as a stallion. A body with no identity is not one.
func is_stallion() -> bool:
	var value := identity()
	return value != null and value.get("stallion") == true


## True when her identity carries wings; an identity without the op has none.
func has_wings() -> bool:
	var value: Variant = identity()
	if value == null or not value.has_method("has_wings"):
		return false
	return value.has_wings() == true


## Her body skeleton; null when the body has none.
func skeleton() -> Skeleton3D:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("skeleton")
	return value if value is Skeleton3D else null


## Her head node; null when the body has none.
func head() -> Node:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("head")
	return value if value is Node and is_instance_valid(value) else null


## Her head's mouth rig, which takes the viseme and expression writes.
func mouth() -> Node:
	var found := head()
	if found == null:
		return null
	var value: Variant = found.get("mouth")
	return value if value is Node and is_instance_valid(value) else null


## Her devkit hair node; null when the body has none.
func hair() -> Node3D:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("hair")
	return value if value is Node3D and is_instance_valid(value) else null


## Her hair skeleton; null when the body has none.
func hair_skeleton() -> Skeleton3D:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("hair_skeleton")
	return value if value is Skeleton3D and is_instance_valid(value) else null


## Her model root; null when the body has none.
func model() -> Node:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("_model")
	return value if value is Node and is_instance_valid(value) else null


## The drawn body mesh under her model; null when the body has none.
func body_mesh() -> MeshInstance3D:
	var root := model()
	if root == null:
		return null
	var value: Variant = root.find_child("MareBody", true, false)
	return value if value is MeshInstance3D and is_instance_valid(value) else null


## The game dock mesh; null when she has none.
func dock() -> MeshInstance3D:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.find_child("OpenPonyDock", true, false)
	return value if value is MeshInstance3D and is_instance_valid(value) else null


## The game's tail-seat values for her body, copied; unseated when the game has not seated her.
func dock_seat() -> DockSeat:
	var out := DockSeat.new()
	if not is_instance_valid(_node) or not _node.has_meta(DockTailMount.SEATED):
		return out
	var value: Variant = _node.get_meta(DockTailMount.SEATED)
	if not value is Dictionary:
		return out
	var seat := value as Dictionary
	out.seated = true
	var collar: Variant = seat.get("collar", NAN)
	out.collar = float(collar) if collar is float or collar is int else NAN
	var shift: Variant = seat.get("shift")
	if shift is Vector3:
		out.shift = shift
	var dock_y: Variant = seat.get("dock_y", 0.0)
	out.dock_y = float(dock_y) if dock_y is float or dock_y is int else 0.0
	var dock_scale: Variant = seat.get("dock_scale", 1.0)
	out.dock_scale = float(dock_scale) if dock_scale is float or dock_scale is int else 1.0
	return out


## Replace the game's tail-seat values after a placement edit; false when the game has not seated
## her, so the mod never creates a seat of its own.
func set_dock_seat(shift: Vector3, collar: float, dock_y: float, dock_scale: float) -> bool:
	if not is_instance_valid(_node) or not _node.has_meta(DockTailMount.SEATED):
		return false
	var seat: Dictionary = {}
	var value: Variant = _node.get_meta(DockTailMount.SEATED)
	if value is Dictionary:
		seat = (value as Dictionary).duplicate(true)
	seat["collar"] = collar
	seat["shift"] = shift
	seat["dock_y"] = dock_y
	seat["dock_scale"] = dock_scale
	_node.set_meta(DockTailMount.SEATED, seat)
	return true


## Rebuild the game dock mesh from its fit and the current seat values. The game owns the dock's
## body skin, parent, ring snapping and lift.
func refresh_dock() -> void:
	if not is_instance_valid(_node):
		return
	var mesh_node := dock()
	if mesh_node == null:
		return
	mesh_node.mesh = HybridDock.dock_mesh(_node, HybridDock.read_fit())


## The live dock fit; null when the body is gone or the fit is empty.
func dock_fit() -> DockFit:
	if not is_instance_valid(_node):
		return null
	var fit := DockFit.new()
	fit.data = HybridDock.effective_fit(_node, HybridDock.read_fit())
	return null if fit.data.is_empty() else fit


## The mesh a dock fit renders; null for a missing fit.
func dock_fitted_mesh(fit: DockFit) -> ArrayMesh:
	if fit == null:
		return null
	return HybridDock.fitted_mesh(fit.data, false)


## A dock mesh reached onto her rump; the input mesh when she cannot answer.
func dock_reach(mesh: ArrayMesh) -> ArrayMesh:
	if mesh == null or not is_instance_valid(_node) or identity() == null:
		return mesh
	return HybridDock.reach_rump(mesh, _node, false)


## Let the stock flank patch copy her body materials before the anatomy patches them.
func claim_body_materials() -> void:
	if not is_instance_valid(_node):
		return
	var flank: Variant = _node.get_node_or_null("FlankTouch")
	if flank == null or not flank.has_method("_own_body_materials"):
		return
	flank._own_body_materials()


## Her hair link; null when the body has none.
func hair_link() -> Node:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("hair_link")
	return value if value is Node and is_instance_valid(value) else null


## True when the hair link carries its pelvis offset.
func hair_link_ready() -> bool:
	var link := hair_link()
	return link != null and link.get("pelvis_offset") is Transform3D


## The hair link's pelvis offset; identity when the link is absent.
func hair_link_pelvis() -> Transform3D:
	var link := hair_link()
	if link == null:
		return Transform3D.IDENTITY
	var value: Variant = link.get("pelvis_offset")
	return value if value is Transform3D else Transform3D.IDENTITY


## Write the hair link's pelvis offset; nothing happens without a link.
func set_hair_link_pelvis(value: Transform3D) -> void:
	var link: Variant = hair_link()
	if link != null:
		link.pelvis_offset = value


## Let the hair link re-read her body after a pelvis write.
func notify_hair_link() -> void:
	var link: Variant = hair_link()
	if link != null and link.has_method("_body_updated"):
		link._body_updated()


## True while the far LOD mesh or its impostor is shown. The game has no public getter for its
## far-mesh flag, so the public far-mesh nodes' visibility is the observable.
func far_mesh_shown() -> bool:
	if not is_instance_valid(_node):
		return false
	var far: Variant = _node.get("far_mesh")
	if far is MeshInstance3D and is_instance_valid(far) and (far as MeshInstance3D).visible:
		return true
	var impostor: Variant = _node.get("impostor")
	return impostor is MeshInstance3D and is_instance_valid(impostor) \
		and (impostor as MeshInstance3D).visible


## Switch the near/far LOD; a body without the switch is left alone.
func set_near_mesh(on: bool) -> void:
	if not is_instance_valid(_node) or not _node.has_method("set_near_mesh"):
		return
	_node.set_near_mesh(on)


## Keep a body on the game's rig meshes without building its merged near or far LOD. A borrowed
## disguise body has a fresh geometry key, so its first merged-mesh gather reads every source
## surface from the GPU on the main thread and stalls for seconds; her own body disables both
## switches for the same reason. Call it before the body asks for either merged mesh.
func use_rig_meshes() -> void:
	use_rig_meshes_on(_node)


## Keep a raw body node on the game's rig meshes before it has a committed handle. A provider
## calls this from the node-ready hook, before the new body's first process asks for its merged
## near or far mesh; a node without either game switch is left alone.
static func use_rig_meshes_on(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	if node.has_method("set_near_mesh"):
		node.call("set_near_mesh", false)
	if node.get("far_mesh_enabled") != null:
		node.set("far_mesh_enabled", false)


## Rebuild the merged LOD after geometry changed through the game's public variant hook.
func forget_far_mesh() -> void:
	refresh_lod()


## Rebuild the merged LOD for the body's current geometry through the game's public geometry
## variant hook. The variant token is deterministic, so a geometry move gets a new near/far cache
## id (including its disk entry), an unchanged body is a no-op and foreign variant segments stay.
func refresh_lod() -> void:
	if not live() or not _node.has_method("refresh_geometry_variant"):
		return
	var current := str(_node.get_meta(&"geometry_variant", ""))
	_node.refresh_geometry_variant(_compose_geometry_variant(current))


## Put this body's geometry token into the game's variant string, keeping every foreign segment.
func _compose_geometry_variant(current: String) -> String:
	var own := _GEOMETRY_TAG + _geometry_token()
	var parts := PackedStringArray()
	var replaced := false
	for part: String in current.split("|", false):
		if part.begins_with(_GEOMETRY_TAG):
			if not replaced:
				parts.append(own)
				replaced = true
			continue
		parts.append(part)
	if not replaced:
		parts.append(own)
	return "|".join(parts)


## A deterministic digest of the mod-owned geometry inputs: the carried form, the live scale, the
## hair link's pelvis pose and any source-owned tail placement.
func _geometry_token() -> String:
	var parts := PackedStringArray(["lod-v1"])
	if _form != null:
		parts.append(_form.form_id)
		parts.append(_form.fit_id)
		parts.append(_form.rig_id)
		parts.append(_form.owned_mesh_meta)
		parts.append("form_scale=%.5f" % _form.body_scale)
		parts.append("revision=%d" % _form.revision)
	if is_instance_valid(_node):
		var live_scale: Variant = _node.get("body_scale")
		if live_scale is float or live_scale is int:
			parts.append("scale=%.5f" % float(live_scale))
		var link := hair_link()
		if link != null:
			parts.append("pelvis=" + _transform_text(hair_link_pelvis()))
		if _form != null and is_instance_valid(_form.tail_root):
			var root: Node3D = _form.tail_root
			var parent := root.get_parent() as Node3D
			if parent != null:
				parts.append("root_parent=" + _transform_text(parent.transform))
			parts.append("root=" + _transform_text(root.transform))
	return "|".join(parts).sha256_text().substr(0, 16)


## One transform in a stable, compact text form for the geometry digest.
static func _transform_text(value: Transform3D) -> String:
	var b := value.basis
	return "%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f" % [
		b.x.x, b.x.y, b.x.z, b.y.x, b.y.y, b.y.z, b.z.x, b.z.y, b.z.z,
		value.origin.x, value.origin.y, value.origin.z]


## Her native eye modifier; null when the body has none.
func eye_motion() -> Node:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("eye_motion")
	return value if value is Node and is_instance_valid(value) else null


## Her blush sustainer; null when the body has none.
func boop() -> Node:
	if not is_instance_valid(_node):
		return null
	var value: Variant = _node.get("boop_node")
	return value if value is Node and is_instance_valid(value) else null


## The head skeleton the blush sustainer holds; null when the body has none.
func head_skeleton() -> Skeleton3D:
	var sustainer := boop()
	if sustainer == null:
		return null
	var value: Variant = sustainer.get("head_skeleton")
	return value if value is Skeleton3D and is_instance_valid(value) else null


## The point on her stock affection that answers for her mouth; INF while it cannot answer.
func mouth_point() -> Vector3:
	var node := affection()
	if node == null or not node.has_method("mouth_point"):
		return Vector3.INF
	var value: Variant = node.mouth_point()
	return value if value is Vector3 else Vector3.INF


## Her skull centre in world space; INF when the body has no head surfaces.
func skull_world() -> Vector3:
	var sustainer := boop()
	if sustainer == null or not sustainer.has_method("skull_world"):
		return Vector3.INF
	var value: Variant = sustainer.skull_world()
	return value if value is Vector3 else Vector3.INF


## Her nose tip in world space; INF when the body has no head surfaces.
func nose_world() -> Vector3:
	var sustainer := boop()
	if sustainer == null or not sustainer.has_method("nose_world"):
		return Vector3.INF
	var value: Variant = sustainer.nose_world()
	return value if value is Vector3 else Vector3.INF


## Where she listens from: her own point, or her root plus UP when the body answers none.
func listen_point() -> Vector3:
	if not is_instance_valid(_node):
		return Vector3.INF
	if _node.has_method("listen_point"):
		var point: Variant = _node.listen_point()
		if point is Vector3:
			return point
	return _node.global_position + Vector3.UP


## Turn her secondary gaze toward `angles`; false when the gaze cannot take the turn.
func look_toward(secondary: Object, angles: Vector3, weight: float) -> bool:
	if not is_instance_valid(secondary) or not secondary.has_method("look_toward"):
		return false
	var gaze: Variant = secondary
	gaze.look_toward(angles, weight)
	return true


## Aim the eyes and the game's attention together, so the eye update cannot replace the glance's
## target with a stray attention point. The game's attention object exposes no public eye-target or
## interest write, and the action-gaze path also turns her neck and holds a latch, so these two
## writes stay one isolated adapter until a direct focus write exists.
func focus_eyes(target: Vector3) -> void:
	if not is_instance_valid(_node):
		return
	var eye: Variant = eye_motion()
	if eye != null:
		eye.target_world = target
		eye.target_weight = 1.0
	var attention: Variant = _node.get("attention")
	if attention != null and is_instance_valid(attention):
		attention.eye_target = target
		attention.interest = 1.0


## Pin the game's own attention listener to `target` while the act's pose owns her head. The
## listener is what `hybrid_attention.advance` turns her secondary head look toward, so leaving it
## on the navigator's point makes the pose gaze and the game fight over the neck. The exported
## attention target is public, so the pin sets no action-gaze latch. False when the body has no
## game attention.
func pin_attention(target: Node3D) -> bool:
	if not is_instance_valid(_node) or not is_instance_valid(target):
		return false
	var hybrid := _node as HybridMare
	if hybrid == null or hybrid.attention == null:
		return false
	if not _attention_pinned:
		_attention_saved = hybrid.attention_target
		_attention_pinned = true
	if hybrid.attention_target != target:
		hybrid.attention_target = target
	return true


## Put the pre-pin attention listener back once; safe to repeat.
func restore_attention() -> void:
	if not _attention_pinned:
		return
	var hybrid := _node as HybridMare
	if hybrid != null and hybrid.attention != null:
		hybrid.attention_target = _attention_saved
	_attention_saved = null
	_attention_pinned = false


## Kept for callers, but a no-op: the game disables world ink globally, so there is no outline
## pass to mask her meshes out of.
func exclude_from_outline(_mesh: MeshInstance3D) -> void:
	pass


## Her cradle doze while Anon carries her; 0 when the body has no carry rest. The stock carry rest
## reports only a coarse situation string, which cannot express this threshold, so reading its
## doze value directly stays one isolated adapter until a public numeric read exists.
func cradle_drowse() -> float:
	if not is_instance_valid(_node):
		return 0.0
	var rest: Node = _node.get_node_or_null("CradleRest")
	if rest == null:
		return 0.0
	var value: Variant = rest.get("drowse")
	return float(value) if value is float or value is int else 0.0


## Her awareness facing from the body's own op; a zero vector when the body cannot answer.
func awareness() -> Vector3:
	if not is_instance_valid(_node) or not _node.has_method("awareness_forward"):
		return Vector3.ZERO
	var value: Variant = _node.awareness_forward()
	return value if value is Vector3 else Vector3.ZERO


## The one awareness query object. Constructing an `Awareness` resets the game's global
## mind-your-head cache, so a shared instance is the difference between a query and a town-wide
## cooldown reset.
static func _awareness_query() -> Awareness:
	if _awareness == null or not is_instance_valid(_awareness):
		_awareness = Awareness.new()
	return _awareness


## Whether she hears `other` within the stock hearing range; a non-body is out of earshot.
func can_hear(other: Node) -> bool:
	var observer := _node as Node3D
	var source := other as Node3D
	if not is_instance_valid(observer) or not is_instance_valid(source):
		return false
	return _awareness_query().can_hear(observer, source, Awareness.HEARING_RANGE)


## Whether she sees `other` under the stock sight, facing and clear-path rules.
func can_see(other: Node) -> bool:
	var observer := _node as Node3D
	var target := other as Node3D
	if not is_instance_valid(observer) or not is_instance_valid(target):
		return false
	return _awareness_query().visible(observer, target)


## Whether her requested posture has finished settling; false when the body keeps no posture.
func posture_settled() -> bool:
	if not is_instance_valid(_node) or not _node.has_method("posture_status"):
		return false
	var status: Variant = _node.posture_status()
	return status is Dictionary and bool((status as Dictionary).get("settled", false))


## The reason her current action is interrupted; empty when nothing interrupts.
func interruption_reason() -> String:
	if not is_instance_valid(_node) or not _node.has_method("action_interruption_reason"):
		return ""
	return str(_node.action_interruption_reason())


## Her current face-turn rate; NAN when the body has none.
func face_turn_rate() -> float:
	if not is_instance_valid(_node):
		return NAN
	var value: Variant = _node.get("face_turn_rate")
	return float(value) if value is float or value is int else NAN


## Write her face-turn rate; a body without it keeps its own.
func set_face_turn_rate(value: float) -> void:
	if not is_instance_valid(_node) or _node.get("face_turn_rate") == null:
		return
	_node.face_turn_rate = value


## Stop her current spoken line; a body without the op is left alone.
func stop_speaking() -> void:
	if is_instance_valid(_node) and _node.has_method("stop_speaking"):
		_node.stop_speaking()


## True while the body reports a spoken line.
func speaking() -> bool:
	if not is_instance_valid(_node) or not _node.has_method("is_speaking"):
		return false
	return bool(_node.is_speaking())


## Pause or resume her motion; a body without the member is left alone.
func set_motion_paused(paused: bool) -> void:
	if not is_instance_valid(_node) or _node.get("motion_paused") == null:
		return
	_node.motion_paused = paused


## Her requested posture name; empty when the body keeps no posture.
func posture() -> String:
	if not is_instance_valid(_node) or not _node.has_method("posture_status"):
		return ""
	var status: Variant = _node.posture_status()
	if not status is Dictionary:
		return ""
	return str((status as Dictionary).get("requested", ""))


## Request a posture; a body with no posture ignores it.
func request_posture(value: String) -> void:
	if is_instance_valid(_node) and _node.has_method("request_posture"):
		_node.request_posture(value)


## True while the game holds her.
func is_held() -> bool:
	if not is_instance_valid(_node) or not _node.has_method("is_held"):
		return false
	return bool(_node.is_held())


## True while the body reports itself grounded.
func grounded() -> bool:
	if not is_instance_valid(_node) or not _node.has_method("grounded"):
		return false
	return bool(_node.grounded())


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


## What the wardrobe would have on her now, the game's own kinds; empty without a wardrobe or a
## live body.
func worn() -> Array[String]:
	var kinds: Array[String] = []
	var wardrobe := _wardrobe()
	if wardrobe == null or _id.is_empty():
		return kinds
	var game_id := PonyId.game_id(_id)
	for kind: Variant in wardrobe.wanted(game_id, _season(wardrobe)).keys():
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
	var game_id := PonyId.game_id(_id)
	for kind: String in kinds:
		wardrobe.set_worn(game_id, kind, false)
	wardrobe.dress(_node, game_id, _season(wardrobe))
	return true


## The stock wardrobe reads its season only through a private helper; this isolated adapter keeps
## the handle's own reads on one call until the game exposes a public season getter.
func _season(wardrobe: Wardrobe) -> String:
	return wardrobe._season()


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
		_affection = null
		return null
	if is_instance_valid(_affection) and _affection.get_parent() == _node:
		return _affection
	_affection = _node.get_node_or_null("Affection")
	return _affection


## The stock Affection kind, or "".
func affection_kind() -> String:
	var node := affection()
	if node == null:
		return ""
	var kind: Variant = node.get("kind")
	return kind if kind is String else ""


## She bucks the given body: the game's own affection buck, refused while she is held, seated or
## out of the target's reach. `PlayerBody` extends this handle, so either form passes. The game acts
## on a physics body, and the target handle answers its collision body rather than the avatar it
## presents.
func buck(other: Self) -> bool:
	if other == null:
		return false
	var target := other.collision() as CharacterBody3D
	var attachment := affection() as PonyAffection
	if target == null or attachment == null:
		return false
	return attachment.buck(target)


## True while the reach's arms hold her; a caller asks her body instead of the affection API.
func carried_by(reach: Node) -> bool:
	if not is_instance_valid(_node) or not is_instance_valid(reach):
		return false
	return reach.get("held") == _node and reach.get("cradled") == true


## End her hold interaction; a body the game is not holding is left alone.
func end_interaction() -> void:
	if is_instance_valid(_node) and _node.has_method("end_interaction"):
		_node.end_interaction()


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
	if not live() or _node.get("velocity") == null:
		return
	_node.velocity = value


## Release a game rest/couch lease on this body.
func release_rest() -> bool:
	if not is_instance_valid(_node):
		return true
	return World.release_rest(_node)
