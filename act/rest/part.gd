extends RefCounted
## The act's bed part: the cradle placement, the scene snapshot and its restore. The cuddle rejoin
## outlives the Act node, so Finish hands it to `act/rest/rejoin.gd`, parented to the mare's body.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")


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


## The body and the bed this act is placed on; the Act re-binds both after a body swap.
var pony: Node3D = null
var bed: Node3D = null
## The scene the act found: the player, her and the bed, captured by Start once its setup has placed
## the pair. The restore stands the pair where the act began.
var scene := Scene.new()


func _init(pony_in: Node3D, bed_in: Node3D) -> void:
	pony = pony_in
	bed = bed_in


func bind(pony_in: Node3D, bed_in: Node3D) -> void:
	pony = pony_in
	bed = bed_in


## Place her on the mattress and settle her upright. Used by the cradle start, which runs it before
## the scene snapshot so the restore captures her where she was laid.
func place_on_bed(at: Transform3D) -> void:
	if not is_instance_valid(pony):
		return
	pony.reset_motion(at)
	pony.reset_physics_interpolation()
	if pony.get("posture") != null:
		pony.request_posture("stand")


## The cradle start wants the placement as one step; the Act keeps the call site.
func place_on_start() -> void:
	place_on_bed(anchor())


## The place on the mattress: the game's own guest transform from the bed's stock rest, installed on
## first use as the game itself does, otherwise the mattress top at the side Anon stands on.
func anchor() -> Transform3D:
	if not is_instance_valid(pony):
		return Transform3D.IDENTITY
	if is_instance_valid(bed):
		var rest: Node3D = WORLD.bed(bed).stock_rest()
		if is_instance_valid(rest):
			var seats := WORLD.bed(rest).couch_seats()
			if seats.size() >= 2:
				var at := WORLD.bed(rest).couch_pony_transform(seats[1])
				if _sane_rest(at):
					return at
	return _anchor_fallback()


## Whether the rest's guest transform lands on this bed rather than at the origin or across the
## house; a rest that cannot measure its own bed is what the fallback is for.
func _sane_rest(at: Transform3D) -> bool:
	return at.origin.is_finite() and at.origin.length_squared() > 0.01 \
		and at.origin.distance_to(bed.global_position) <= 4.0


## The mattress top at the side Anon stands on. She frames the pose from the bed rather than from
## her own root, so only her landing point and facing are needed here.
func _anchor_fallback() -> Transform3D:
	var along := -pony.global_basis.z
	along.y = 0.0
	var at := pony.global_position
	if not is_instance_valid(bed):
		return Transform3D(Basis.looking_at(along.normalized(), Vector3.UP), at)
	var player: Node3D = _player_node()
	var player_at: Vector3 = player.global_position if is_instance_valid(player) else at
	var top := float(bed.get_meta("mattress_top", 0.6))
	var center := bed.to_global(Vector3(0.0, top + 0.02, 0.0))
	var side := bed.global_basis.x
	side.y = 0.0
	side = side.normalized()
	along = -bed.global_basis.z
	along.y = 0.0
	along = along.normalized()
	# The side Anon is on, so a carry from either edge lands on the near half of the mattress.
	at = center + side * signf((player_at - center).dot(side)) * 0.25
	return Transform3D(Basis.looking_at(along, Vector3.UP), at)


## Remember the player, her, the bed and the camera once the start's setup has placed the pair and
## before the presentation takes the camera. A start with no body or no player has no scene to give
## back.
func snapshot_scene() -> void:
	scene.saved = false
	scene.bed_saved = false
	var player := _player_node()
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


## Give the bed back: restore the pre-act scene and stand her. The rejoin decision is Finish's, and
## the helper it spawns re-seats and re-invites the pair once the act is fully released.
func restore_posture(frame: String) -> void:
	if not is_instance_valid(pony):
		return
	# The act's own snapshot puts the player, the pony and the camera back, so the rejoin starts
	# from the same standing spot the act began at.
	if frame == "bed":
		_restore_scene()
	if pony.get("posture") != null:
		pony.request_posture("stand")


func _player_node() -> Node3D:
	return WORLD.player_rig()


## Put the player, her and the camera back relative to the bed as the act found them. The player
## goes back before the camera: setting his yaw rotates the camera child, so the snapshot camera
## transform has to be applied last.
func _restore_scene() -> void:
	if not scene.saved:
		return
	var player := _player_node()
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
