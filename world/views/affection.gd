extends RefCounted
## The scene's stock kisser, bound, plus the affection, cuddle and carry nodes the act writes.

const AFFECTION_POSE := preload("res://world/relationships/affection_pose.gd")
const TOUCH_BRIDGE := preload("res://mods/unfplap/shared/touch_bridge.gd")

var _kisser: Node


func _init(kisser: Node) -> void:
	_kisser = kisser


func _bound() -> Node:
	return _kisser


## The kisser as the reader takes it: a freed kisser is the same as no kisser.
func _kisser_node() -> Node:
	return _kisser if is_instance_valid(_kisser) else null


## The scene's stock kisser; null when the scene has none.
func kisser() -> Node:
	return _kisser_node()


## Start the stock kiss from her side; false when the kisser refuses or lacks the op.
func begin_from_pony(pony: Node3D) -> bool:
	var kisser := _kisser_node()
	if not is_instance_valid(kisser) or not kisser.has_method("begin_from_pony"):
		return false
	return bool(kisser.call("begin_from_pony", pony))


## Start the stock kiss at the act's placed pair and hand it to the player kisser. The walk-up
## reach does not apply; the affection's own gates still do.
func begin_kiss(kisser: Node, affection: Node, target: Vector3, eye: Vector3,
		face: Basis) -> bool:
	if not is_instance_valid(affection) or not affection.has_method("begin"):
		return false
	affection.set("eye", eye)
	affection.set("face", face)
	if not bool(affection.call("begin", "kiss", target, true)):
		return false
	if str(affection.get("kind")) != "kiss":
		return false
	if is_instance_valid(kisser):
		kisser.set("_active", affection)
		kisser.set("_her_kiss", true)
		kisser.set("_used_hold", true)
	return true


## Drop the kisser's own latch so the next kiss starts clean.
func clear_kisser() -> void:
	var kisser := _kisser_node()
	if not is_instance_valid(kisser):
		return
	kisser.set("_active", null)
	kisser.set("_her_kiss", false)
	kisser.set("_used_hold", false)


## End the stock affection through its own op.
func end(affection: Node) -> void:
	if is_instance_valid(affection) and affection.has_method("end"):
		affection.call("end")


## Clear the affection's own 60 s stare afterglow.
func cancel_afterglow(affection: Node) -> void:
	if is_instance_valid(affection) and affection.has_method("cancel_afterglow"):
		affection.call("cancel_afterglow")


## Feed the affection Anon's live mouth target, eye and face.
func feed(affection: Node, target: Vector3, eye: Vector3, face: Basis) -> void:
	if not is_instance_valid(affection):
		return
	affection.set("target", target)
	affection.set("eye", eye)
	affection.set("face", face)


## Whether the stock kiss pose exposes the side latch the act pins.
func side_known(pose: SkeletonModifier3D) -> bool:
	return is_instance_valid(pose) and pose.get("_side") != null


## Pin the stock kiss pose to one side and hold it there.
func pin_side(pose: SkeletonModifier3D, side: float, hold_s: float) -> void:
	if not is_instance_valid(pose):
		return
	pose.set("_side", side)
	pose.set("_side_now", side)
	pose.set("_side_wait", hold_s)


## Release the stock kiss pose's side hold.
func release_side(pose: SkeletonModifier3D) -> void:
	if is_instance_valid(pose) and pose.get("_side_wait") != null:
		pose.set("_side_wait", 0.0)


## Settle the excitement Beat's hold so the stock horn sparkle does not fire.
func settle_excitement(excitement: Node) -> void:
	if is_instance_valid(excitement):
		excitement.set("_until", 0.0)


## End a cuddle session at once.
func end_cuddle(session: Node) -> void:
	if is_instance_valid(session) and session.has_method("end"):
		session.call("end", true)


## Whether a hoof hold reports itself active.
func hoof_active(hoof: Object) -> bool:
	if not is_instance_valid(hoof) or not hoof.has_method("active"):
		return false
	return bool(hoof.call("active"))


## Whether this reach holds and cradles this pony.
func carry_ours(reach: Node, pony: Node3D) -> bool:
	if not is_instance_valid(reach) or not is_instance_valid(pony):
		return false
	return reach.get("held") == pony and reach.get("cradled") == true


## The pony this reach holds in the bridal carry; null when its arms are empty.
func carried(reach: Node) -> Node3D:
	if not is_instance_valid(reach) or reach.get("cradled") != true:
		return null
	var held: Variant = reach.get("held")
	return held as Node3D if held is Node3D and is_instance_valid(held) else null


## The reach's desktop action node; null when it keeps none.
func carry_actions(reach: Node) -> Node:
	if not is_instance_valid(reach):
		return null
	var actions: Variant = reach.get("desktop_actions")
	return actions as Node if actions is Node else null


## Clear the carry flags the salute path leaves behind.
func clear_carry(reach: Node) -> void:
	if not is_instance_valid(reach):
		return
	reach.set("held", null)
	reach.set("cradled", false)
	reach.set("_drop_upright", false)
	reach.set("_laying", -1.0)
	reach.set("_sleepy_kiss", false)
	reach.set("_lean", 0.0)
	reach.set("_lay", {})


## Tell the desktop actions the carried pony was released.
func carry_released(actions: Node) -> void:
	if is_instance_valid(actions) and actions.has_method("pony_released"):
		actions.call("pony_released")


## End her hold interaction.
func end_interaction(pony: Node) -> void:
	if is_instance_valid(pony) and pony.has_method("end_interaction"):
		pony.call("end_interaction")


## Fire the touch host's caress event; a bridge without a callable stays silent.
func caress(touch: TOUCH_BRIDGE) -> void:
	if touch != null and touch.run.is_valid():
		touch.run.call("caress")


## The stock kiss settings document; a caller's write reaches the game's own rows.
func kiss_settings() -> Dictionary:
	return AFFECTION_POSE.kiss_settings()
