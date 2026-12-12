extends RefCounted
## A passive view of her visible tail: the chain she carries and the root an integration gave her.
## It holds a weak parent reference, reads the owning handle's body at use and caches nothing, so
## it follows a retarget without a rebind.

## The devkit hair tail, root first.
const HAIR_NAMES: Array[String] = ["mTail1", "mTail2", "mTail3", "mTail4", "mTail5", "mTail6"]
## The native body tail on fitted exports, root first.
const BODY_NAMES: Array[String] = ["pony_tail_01", "pony_tail_02", "pony_tail_03",
	"pony_tail_04", "pony_tail_05"]

## The fallback dock offsets from the hips, and the last-resort height over her origin.
const DOCK_BACK_M := 0.18
const DOCK_UP_M := 0.05
const DOCK_FALLBACK_UP_M := 0.7
## The reference collar sits just below and in front of the body's own tail root when the game's
## baked reference table is unavailable.
const DOCK_REFERENCE_FALLBACK := Vector3(0.0, -0.0044, -0.0235)

const DockTailMount := preload("res://world/characters/hybrid_mare/dock_tail_mount.gd")

## One resolved chain: the skeleton that owns it, its root-first bones and which one it is.
class Chain extends RefCounted:
	var skeleton: Skeleton3D = null
	var bones: Array[int] = []
	var hair := false

var _owner_ref: WeakRef = null


## `body` is the owning Body/PlayerBody; stored weakly so the pair can collect.
func _init(body: RefCounted) -> void:
	_owner_ref = weakref(body)


## The owning handle, or null once it was collected.
func _owner() -> Variant:
	return _owner_ref.get_ref() if _owner_ref != null else null


## The chain the visible tail lives on; null when she has none. The hair tail wins, so a devkit
## mare never loses its visible tail to the native body bones.
func chain() -> Chain:
	var owner: Variant = _owner()
	if owner == null:
		return null
	var hair_skeleton := owner.hair_skeleton() as Skeleton3D
	if hair_skeleton != null:
		var hair := chain_of(hair_skeleton)
		if hair != null:
			return hair
	var body_skeleton := owner.skeleton() as Skeleton3D
	return chain_of(body_skeleton) if body_skeleton != null else null


## The chain on one skeleton, the one a modifier is parented to; null when it has none. This is
## the read that stays right while a body change is still re-installing the modifiers.
func chain_of(skeleton: Skeleton3D) -> Chain:
	if skeleton == null:
		return null
	var hair := _bones(skeleton, HAIR_NAMES)
	if not hair.is_empty():
		return _chain(skeleton, hair, true)
	var body := _bones(skeleton, BODY_NAMES)
	if not body.is_empty():
		return _chain(skeleton, body, false)
	return null


## The game's reference collar anchor in body mesh space, or INF when the body cannot answer it.
## The baked game table wins; her own tail root is the last fallback.
func dock_reference() -> Vector3:
	var baked := DockTailMount.reference_anchor()
	if baked.is_finite():
		return baked
	var owner: Variant = _owner()
	if owner == null:
		return Vector3.INF
	var skeleton := owner.skeleton() as Skeleton3D
	if skeleton == null:
		return Vector3.INF
	var bone := skeleton.find_bone("pony_tail_01")
	if bone < 0:
		return Vector3.INF
	return skeleton.get_bone_global_rest(bone).origin + DOCK_REFERENCE_FALLBACK


## The vertical centre of the pinned hair tail cap in body bind space, or NAN when unmeasurable.
## The game's own mount measure owns the transform, so the seat and the game cannot drift apart.
func dock_cap_centre() -> float:
	var owner: Variant = _owner()
	if owner == null or not owner.live():
		return NAN
	var measured: Dictionary = DockTailMount.measure(owner.node())
	var value: Variant = measured.get("cap_centre")
	return float(value) if value is float or value is int else NAN


## The tail root an integration set on her, or null. The modifiers turn it instead of bones; the
## metadata is the source and the property the fallback.
func root() -> Node3D:
	var owner: Variant = _owner()
	if owner == null:
		return null
	var node: Node3D = owner.node()
	if not is_instance_valid(node):
		return null
	var value: Variant = null
	if node.has_meta("tail_pose_root"):
		value = node.get_meta("tail_pose_root")
	if not value is Node3D:
		value = node.get("tail_pose_root")
	return value as Node3D if is_instance_valid(value) else null


## Her dock: the tail base on the hair skeleton, the hips fallback, then her origin. INF when the
## handle has no live body.
func dock_point() -> Vector3:
	var owner: Variant = _owner()
	if owner == null or not owner.live():
		return Vector3.INF
	var hair := owner.hair_skeleton() as Skeleton3D
	if hair != null:
		var tail_bone := hair.find_bone("mTail1")
		if tail_bone >= 0:
			return hair.global_transform * hair.get_bone_global_pose(tail_bone).origin
	var skeleton := owner.skeleton() as Skeleton3D
	if skeleton != null:
		var hips := skeleton.find_bone("pony_hips")
		if hips >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(hips).origin \
				+ owner.basis().z.normalized() * DOCK_BACK_M + Vector3.UP * DOCK_UP_M
	return owner.position() + Vector3.UP * DOCK_FALLBACK_UP_M


## The direction a custom tail root points along, from its own bones; the model's rear otherwise.
func direction(root: Node3D) -> Vector3:
	var skeleton := root as Skeleton3D
	if skeleton != null and skeleton.get_bone_count() > 1:
		var first := skeleton.get_bone_global_pose(0).origin
		var last := skeleton.get_bone_global_pose(skeleton.get_bone_count() - 1).origin
		var value: Vector3 = last - first
		if value.length_squared() > 0.000001:
			return value.normalized()
	return Vector3.BACK


func _chain(skeleton: Skeleton3D, bones: Array[int], hair: bool) -> Chain:
	var found := Chain.new()
	found.skeleton = skeleton
	found.bones = bones
	found.hair = hair
	return found


func _bones(skeleton: Skeleton3D, names: Array[String]) -> Array[int]:
	var result: Array[int] = []
	for name: String in names:
		var bone := skeleton.find_bone(name)
		if bone >= 0:
			result.append(bone)
	return result
