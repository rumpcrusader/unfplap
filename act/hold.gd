extends RefCounted
## The act's scene lease: the navigator, the player hold, the standing face turn, the shared
## excitement Beat and the pre-act scene token. One per act; the Act takes the lease at Start and
## gives it back in Finish. A failed start gives back exactly what this ledger took, so the same
## teardown serves every route.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

## The act lease's owner namespace: `unfplap:<id>`.
const TOKEN_ACT := "unfplap:"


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


## The body the lease holds; the Act re-binds it after a body swap.
var pony: Node3D = null
## The pose family the face-turn hold reads; the Act keeps it current.
var pose_family := ""
## The scene the act found: the player, her, the bed and the camera. It is captured by Start once
## its setup has placed the pair, and given back in Finish.
var scene := Scene.new()
## The bed the token was captured on, so the restore can apply its own move.
var scene_bed: Node3D = null
var nav: Node = null
var token := ""
var nav_old_wander := true
var face_turn_rate_owned := false
var face_turn_rate_saved := -1.0
var locked_player := false
## The value the game had before this lease took `controls_locked`, and whether the take happened.
var controls_owned := false
var controls_saved := false
var had_kiss_hold := false
## The kisser whose physics frame the player lock stops, and the frame it ran at before the lock.
var kisser: Node = null
var kisser_processing := false
## Named holds on the game's excitement Beat, one per owner that asked for it.
var _beat_holders: Array[String] = []
var _beat: Timer = null
var _beat_saved := false
var _beat_paused := false


func _init(pony_in: Node3D) -> void:
	pony = pony_in


## A body swap re-points the same ledger at the new body; the ownership flags are unchanged.
func rebind(pony_in: Node3D) -> void:
	pony = pony_in


## The Act keeps the current pose family here; only the standing face-turn hold reads it.
func set_pose_family(family: String) -> void:
	pose_family = family


## Remember the player, her, the bed and the camera once the start's setup has placed the pair and
## before the presentation takes the camera. A start with no body or no player has no scene to give
## back.
func capture_scene(bed: Node3D) -> void:
	scene.saved = false
	scene.bed_saved = false
	scene_bed = bed
	var player: Node3D = WORLD.player_rig()
	if not is_instance_valid(pony) or not is_instance_valid(player):
		return
	scene.camera = WORLD.camera()
	if is_instance_valid(scene.camera):
		scene.camera_at = scene.camera.global_transform
	scene.player = player.global_transform
	scene.pony = pony.global_transform
	scene.bed_saved = is_instance_valid(bed)
	if scene.bed_saved:
		scene.bed = bed.global_transform
	scene.saved = true


## Refresh the camera's part of the token once the entrance has settled. The start captured it while
## the shot was still opening, so its restore would put the camera back at the entrance's framing.
## The player and her keep the start's capture: that is the spot the act began at, and the posed
## position is not.
func resnapshot_camera() -> void:
	if not scene.saved:
		return
	scene.camera = WORLD.camera()
	if is_instance_valid(scene.camera):
		scene.camera_at = scene.camera.global_transform


## Put the player, her and the camera back relative to the bed as the act found them. The player
## goes back before the camera: setting his yaw rotates the camera child, so the snapshot camera
## transform has to be applied last.
func restore_scene() -> void:
	if not scene.saved:
		return
	var player: Node3D = WORLD.player_rig()
	if not is_instance_valid(pony) or not is_instance_valid(player):
		return
	var delta := Transform3D.IDENTITY
	var bed_shift := 0.0
	if is_instance_valid(scene_bed) and scene.bed_saved:
		delta = scene_bed.global_transform * scene.bed.affine_inverse()
		bed_shift = scene_bed.global_position.distance_to(scene.bed.origin)
	player.global_transform = delta * scene.player
	pony.global_transform = delta * scene.pony
	pony.reset_physics_interpolation()
	if is_instance_valid(scene.camera):
		scene.camera.global_transform = delta * scene.camera_at
		scene.camera.make_current()
	LOG.debug("scene restore: bed_shift=%.2f camera=%s player=%s pony=%s", [
		bed_shift, str((delta * scene.camera_at).origin),
		str((delta * scene.player).origin), str((delta * scene.pony).origin)])


## Take the navigator: the act owns the lease and holds her in place. The token is the runtime's
## `unfplap:<id>` owner string.
func claim_nav(owner_id: String) -> bool:
	return _claim(owner_id)


func _claim(owner_id: String) -> bool:
	if not is_instance_valid(pony):
		return false
	var lease := WORLD.navigator(pony)
	nav = lease.node()
	if nav == null:
		return false
	if lease.reserved() != "":
		return false
	nav_old_wander = lease.wander()
	token = TOKEN_ACT + owner_id
	lease.stay()
	lease.set_owner(token)
	lease.set_wander(false)
	return lease.owner() == token


## Re-assert the lease on every tick if another system changed the owner.
func keep_nav() -> void:
	# The handle the claim recorded, not the live body read: a teardown that lost the body still
	# has to give the lease back.
	if nav == null or not is_instance_valid(nav):
		return
	var lease := WORLD.navigator(nav)
	if lease.owner() != token:
		lease.stay()
		lease.set_owner(token)
		lease.set_wander(false)


## Give the navigator back and restore the wander flag it had before the act.
func release_nav() -> void:
	if nav == null or not is_instance_valid(nav):
		nav = null
		token = ""
		return
	var lease := WORLD.navigator(nav)
	if lease.owner() == token:
		lease.set_owner("")
	lease.set_wander(nav_old_wander)
	nav = null
	token = ""


## Hold the standing face-turn rate at zero without pausing locomotion or emotions. A forced call
## also pauses it in a non-standing pose, for the failed-start report.
func pause_face_turn(force: bool = false) -> void:
	if (not force and pose_family != "standing") or not is_instance_valid(pony):
		return
	var view := WORLD.pony(pony)
	if face_turn_rate_owned:
		if absf(view.face_turn_rate()) > 0.0001:
			view.set_face_turn_rate(0.0)
		return
	var rate := view.face_turn_rate()
	if is_nan(rate):
		return
	face_turn_rate_saved = rate
	if absf(face_turn_rate_saved) > 0.0001:
		view.set_face_turn_rate(0.0)
		face_turn_rate_owned = true


func restore_face_turn() -> void:
	if face_turn_rate_owned and is_instance_valid(pony):
		WORLD.pony(pony).set_face_turn_rate(face_turn_rate_saved)
	face_turn_rate_owned = false
	face_turn_rate_saved = -1.0


## Drop the conversation listener while the act owns her attention, so another speaker cannot turn
## her away. The Act passes false in the afterglow and the restore.
func keep_attention(held := true) -> void:
	if not held or not is_instance_valid(pony):
		return
	WORLD.navigator(pony).set_conversation_target(null, false)


## Hold the player's controls for the act: movement with the game's `kiss_hold` meta and the game's
## own `controls_locked`, which is what its inventory, fly and jump gates read. The kiss's own
## eligibility borrows an unlocked value around its one call. The seated stand-up hold is not this
## lease's: the act's input shield writes it while the act lives and the player initiator owns the
## idle value it restores afterwards.
func lock_player() -> void:
	if not WORLD.ready():
		return
	var body: Node3D = WORLD.player_rig()
	if not is_instance_valid(body):
		return
	if not controls_owned:
		controls_saved = WORLD.anon().controls_locked()
		controls_owned = true
	WORLD.anon().set_controls_locked(true)
	had_kiss_hold = body.has_meta("kiss_hold")
	if not had_kiss_hold:
		body.set_meta("kiss_hold", true)
	var found: Node = WORLD.affection().kisser()
	if is_instance_valid(found):
		kisser = found
		kisser_processing = kisser.is_physics_processing()
		if kisser_processing:
			kisser.set_physics_process(false)
	locked_player = true


func unlock_player() -> void:
	if not locked_player:
		return
	if is_instance_valid(kisser) and kisser_processing:
		kisser.set_physics_process(true)
	kisser = null
	kisser_processing = false
	if is_instance_valid(WORLD.player_rig()):
		var body: Node3D = WORLD.player_rig()
		if controls_owned:
			WORLD.anon().set_controls_locked(controls_saved)
		if not had_kiss_hold and body.has_meta("kiss_hold"):
			body.remove_meta("kiss_hold")
	controls_owned = false
	controls_saved = false
	locked_player = false


## Release the held carry and return whether the carry was ours. A refused cradle start uses the
## false answer to abort.
func release_carry() -> bool:
	if not is_instance_valid(WORLD.world_root()):
		return false
	var reach: Node = WORLD.interactor()
	if not is_instance_valid(reach) or not is_instance_valid(pony):
		return false
	if not WORLD.affection().carry_ours(reach, pony):
		return false
	WORLD.affection().end_interaction(pony)
	WORLD.affection().clear_carry(reach)
	WORLD.affection().carry_released(WORLD.affection().carry_actions(reach))
	return true


## End the game's cuddle session before the act takes the pose.
func end_cuddle() -> void:
	if not is_instance_valid(pony):
		return
	var session: Node = pony.get_node_or_null("CuddleSession")
	if session != null and (bool(session.get("enabled")) or float(session.get("blend")) > 0.0):
		WORLD.affection().end_cuddle(session)
	if pony.has_meta("cuddle_active"):
		pony.remove_meta("cuddle_active")


## Acquire a named hold on the game's excitement Beat: the first holder saves the current pause
## state and every holder keeps it paused. Repeating an owner is idempotent.
## A caller asks under its own name rather than writing the timer: a release then knows another
## owner may still need the Beat paused and only the final one resumes it.
func hold_beat(owner: String) -> void:
	if owner.is_empty() or _beat_holders.has(owner):
		return
	if not is_instance_valid(_beat):
		_beat = null
		_beat_saved = false
	if not _beat_saved:
		_resolve_beat()
	_beat_holders.append(owner)
	if is_instance_valid(_beat):
		_beat.paused = true


## Release a named hold; only the last release gives the saved pause state back.
func release_beat(owner: String) -> void:
	var index := _beat_holders.find(owner)
	if index >= 0:
		_beat_holders.remove_at(index)
	if not _beat_holders.is_empty():
		return
	_restore_beat()


func _resolve_beat() -> void:
	if not is_instance_valid(pony):
		return
	var excitement: Variant = pony.get("excitement")
	if not excitement is Node:
		return
	var beat: Variant = (excitement as Node).get_node_or_null("Beat")
	if not beat is Timer:
		return
	_beat = beat as Timer
	_beat_paused = _beat.paused
	_beat_saved = true


func _restore_beat() -> void:
	if _beat_saved and is_instance_valid(_beat):
		_beat.paused = _beat_paused
	_beat = null
	_beat_saved = false
	_beat_paused = false
