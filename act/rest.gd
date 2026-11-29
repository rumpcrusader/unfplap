extends RefCounted
## The act's bed part: the mattress placement, the scene snapshot and its restore. The cuddle
## rejoin outlives the Act node, so `rejoin_bed_cuddle()` hands it to `act/rest/rejoin.gd`, parented
## to the mare's body.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const BED := preload("res://mods/unfplap/act/rest/bed.gd")
const CONTROL := preload("res://mods/unfplap/act/rest/control.gd")
const REJOIN := preload("res://mods/unfplap/act/rest/rejoin.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

## The rejoin helper's node name, so a new act does not start a second one on the same body.
const REJOIN_NAME := "UnfplapBedRejoin"


## The pre-act scene token. A moving bed carries the whole scene with it, so the restore applies the
## bed's rigid delta since this capture. The camera is kept whole because its child transform is
## written after the rig is back in place.
class Scene extends RefCounted:
	var saved := false
	var player := Transform3D.IDENTITY
	var pony := Transform3D.IDENTITY
	var camera: Camera3D = null
	var camera_at := Transform3D.IDENTITY
	var bed_saved := false
	var bed := Transform3D.IDENTITY


## The live act values one rejoin decision reads. The Act fills this once at Finish.
class Rejoin extends RefCounted:
	var serial := -1
	var player_pony := false
	var headset := false
	var summary_grade := "neutral"
	var summary_known := false
	var satisfaction := 0.0
	var aftercare_min := 10


## The body and the bed this act is placed on; the Act re-binds both after a body swap.
var pony: Node3D = null
var bed: Node3D = null
## The one live act, so the rejoin can tell a new act from the one that just ended.
var act_lock: ACT_LOCK = null
## The running rejoin helper, or null. It is parented to the body and frees itself.
var rejoin: Node = null
## The scene the act found: the player, her and the bed, captured by Start once its setup has placed
## the pair. The restore stands the pair where the act began.
var scene := Scene.new()


func _init(pony_in: Node3D, bed_in: Node3D, act_lock_in: ACT_LOCK) -> void:
	pony = pony_in
	bed = bed_in
	act_lock = act_lock_in


func bind(pony_in: Node3D, bed_in: Node3D) -> void:
	pony = pony_in
	bed = bed_in


## Place her on the mattress and settle her upright. Used by the cradle start.
func place_on_bed(anchor: Transform3D) -> void:
	if not is_instance_valid(pony):
		return
	pony.reset_motion(anchor)
	pony.reset_physics_interpolation()
	var tree: SceneTree = pony.get_tree()
	for _i in 3:
		if tree == null:
			break
		await tree.physics_frame
		if not is_instance_valid(pony) or not pony.is_inside_tree():
			return
		if pony.grounded():
			break
	pony.reset_physics_interpolation()
	if pony.get("posture") != null:
		pony.request_posture("stand")


## The cradle start wants the placement as one step; the Act keeps the call site.
func place_on_start() -> void:
	await place_on_bed(BED.anchor(pony, bed, player_node()))


## Releases a managed bed/couch rest without standing her. The start uses it for a lying source
## and for a cradle whose game seat entry would otherwise stand her on the next tick.
func release_managed() -> bool:
	return CONTROL.release_managed(pony)


## Remember the player, her, the bed and the camera once the start's setup has placed the pair and
## before the presentation takes the camera. A start with no body or no player has no scene to give
## back.
func snapshot_scene() -> void:
	scene.saved = false
	scene.bed_saved = false
	var player := player_node()
	if not is_instance_valid(pony) or not is_instance_valid(player):
		return
	scene.camera = WORLD.camera()
	if is_instance_valid(scene.camera):
		scene.camera_at = scene.camera.global_transform
	scene.player = player.global_transform
	scene.pony = pony.global_transform
	scene.bed_saved = is_instance_valid(bed)
	if scene.bed_saved:
		scene.bed = (bed as Node3D).global_transform
	scene.saved = true


## Refresh the camera's part of the token once the entrance has settled. The start captured it while
## the shot was still opening, so its restore would put the camera back at the entrance's framing.
## The player and her keep the start's capture: that is the spot the act began at, and the posed
## position is not.
func resnapshot() -> void:
	if not scene.saved:
		return
	scene.camera = WORLD.camera()
	if is_instance_valid(scene.camera):
		scene.camera_at = scene.camera.global_transform


## Give the bed back: restore the pre-act scene and stand her. A bed act that ended well is
## re-seated and re-invited by `rejoin_bed_cuddle()` once the act is fully released; the second
## argument stays on the signature because the rejoin decision is the caller's.
func restore_posture(frame: String, _rejoin_cuddle := false) -> void:
	if not is_instance_valid(pony):
		return
	# The act's own snapshot puts the player, the pony and the camera back, so the rejoin starts
	# from the same standing spot the act began at.
	if frame == "bed":
		_restore_scene()
	if pony.get("posture") != null:
		pony.request_posture("stand")


## A bed missionary end that can return to the cuddle: desktop human Anon at the unforced end of an
## act that did not go badly. A skipped summary falls back to the aftercare readiness rule.
func rejoin_wanted(values: Rejoin) -> bool:
	if values.player_pony or values.headset:
		return false
	if not WORLD.ready() or not is_instance_valid(player_node()):
		return false
	if values.summary_known:
		return values.summary_grade != "bad"
	return values.satisfaction >= float(values.aftercare_min)


## Hand the stock cuddle rejoin to a helper that survives the Act node. It waits for this act's
## lock release, then retries the stock invite until the bed accepts or the window closes.
func rejoin_bed_cuddle(bed_node: Node3D, act_serial: int) -> void:
	if not is_instance_valid(pony) or not is_instance_valid(bed_node):
		return
	if is_instance_valid(rejoin):
		return
	if not pony.is_inside_tree():
		return
	if pony.get_node_or_null(REJOIN_NAME) != null:
		return
	var helper: REJOIN = REJOIN.new()
	helper.name = REJOIN_NAME
	helper.pony = pony
	helper.bed_node = bed_node
	helper.act_serial = act_serial
	helper.act_lock = act_lock
	pony.add_child(helper)
	rejoin = helper
	helper.run()


func player_node() -> Node3D:
	return WORLD.player_rig()


## Put the player, her and the camera back relative to the bed as the act found them. The player
## goes back before the camera: setting his yaw rotates the camera child, so the snapshot camera
## transform has to be applied last.
func _restore_scene() -> void:
	if not scene.saved:
		return
	var player := player_node()
	if not is_instance_valid(pony) or not is_instance_valid(player):
		return
	var delta := Transform3D.IDENTITY
	var bed_shift := 0.0
	if is_instance_valid(bed) and scene.bed_saved:
		delta = (bed as Node3D).global_transform * scene.bed.affine_inverse()
		bed_shift = (bed as Node3D).global_position.distance_to(scene.bed.origin)
	player.global_transform = delta * scene.player
	pony.global_transform = delta * scene.pony
	pony.reset_physics_interpolation()
	if is_instance_valid(scene.camera):
		scene.camera.global_transform = delta * scene.camera_at
		scene.camera.make_current()
	LOG.debug("scene restore: bed_shift=%.2f camera=%s player=%s pony=%s", [
		bed_shift, str((delta * scene.camera_at).origin),
		str((delta * scene.player).origin), str((delta * scene.pony).origin)])
