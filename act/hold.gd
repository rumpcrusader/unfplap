extends RefCounted
## The act's scene lease: the navigator, the player hold, the standing face turn, the shared
## excitement Beat and the pre-act scene token. One per act; the Act takes the lease at Start and
## gives it back in Finish. A failed start gives back exactly what this ledger took, so the same
## teardown serves every route.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/handle.gd")
const PlayerBody := preload("../body/player_body.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/hold")

## The act lease's owner namespace: `unfplap:<id>`.
const TOKEN_ACT := "unfplap:"


## The pre-act scene token. A moving bed carries the whole scene with it, so the restore applies the
## bed's rigid delta since this capture. The camera is not part of it: the act's view owns the one
## camera give-back.
class Scene extends RefCounted:
	var saved := false
	var player := Transform3D.IDENTITY
	var pony := Transform3D.IDENTITY
	var bed_saved := false
	var bed := Transform3D.IDENTITY


## The body the lease holds; the Act re-binds it after a body swap.
var body: Body = null
## The player whose rig and controls the lease holds.
var player: PlayerBody = null
## The pose family the face-turn hold reads; the Act keeps it current.
var pose_family := ""
## The scene the act found: the player, her, the bed and the camera. It is captured by Start once
## its setup has placed the pair, and given back in Finish.
var scene := Scene.new()
## The bed the token was captured on, so the restore can apply its own move.
var scene_bed: Node3D = null
## The navigator view the claim made, kept beside its node so a body swap gives back the old
## body's lease rather than the new body's.
var _nav_view: WORLD.Navigator = null
var _nav_node: Node = null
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


func _init(body_in: Body, player_in: PlayerBody) -> void:
	body = body_in
	player = player_in


## A body swap re-points the same ledger at the new body; the ownership flags are unchanged. A
## shared Beat hold survives the swap, so the new body's own timer is resolved and paused here.
func rebind(body_in: Body) -> void:
	body = body_in
	_beat = null
	_beat_saved = false
	_beat_paused = false
	if _beat_holders.is_empty():
		return
	_resolve_beat()
	if is_instance_valid(_beat):
		_beat.paused = true


## Release the body-bound claims before a swap: restore the old kisser's process and the old Beat,
## then forget them. The player's controls stay locked for the act; that is the exit's release.
func release_body() -> void:
	if is_instance_valid(kisser) and kisser_processing:
		kisser.set_physics_process(true)
	kisser = null
	kisser_processing = false
	_restore_beat()


## The Act keeps the current pose family here; only the standing face-turn hold reads it.
func set_pose_family(family: String) -> void:
	pose_family = family


## Remember the player, her and the bed once the start's setup has placed the pair and before the
## presentation takes the camera. A start with no body or no player has no scene to give back.
func capture_scene(bed: Node3D) -> void:
	scene.saved = false
	scene.bed_saved = false
	scene_bed = bed
	var rig := player.rig() if player != null else null
	if body == null or body.node() == null or not is_instance_valid(rig):
		return
	scene.player = rig.global_transform
	scene.pony = body.transform()
	scene.bed_saved = is_instance_valid(bed)
	if scene.bed_saved:
		scene.bed = bed.global_transform
	scene.saved = true


## Put the player, her and the bed back relative to the bed as the act found them. The camera is the
## act view's to give back; this token never writes it.
func restore_scene() -> void:
	if not scene.saved:
		return
	var rig := player.rig() if player != null else null
	if body == null or body.node() == null or not is_instance_valid(rig):
		return
	var delta := Transform3D.IDENTITY
	var bed_shift := 0.0
	if is_instance_valid(scene_bed) and scene.bed_saved:
		delta = scene_bed.global_transform * scene.bed.affine_inverse()
		bed_shift = scene_bed.global_position.distance_to(scene.bed.origin)
	rig.global_transform = delta * scene.player
	body.reset_motion(delta * scene.pony)
	body.reset_physics_interpolation()
	L.debug("scene restore: bed_shift=%.2f player=%s pony=%s", [
		bed_shift, str((delta * scene.player).origin), str((delta * scene.pony).origin)])


## Take the navigator: the act owns the lease and holds her in place. The token is the runtime's
## `unfplap:<id>` owner string.
func claim_nav(owner_id: String) -> bool:
	return _claim(owner_id)


func _claim(owner_id: String) -> bool:
	if body == null or not body.live():
		return false
	var lease := body.navigator()
	if lease == null:
		return false
	var nav_node := lease.node()
	if nav_node == null:
		return false
	if lease.reserved() != "":
		return false
	nav_old_wander = lease.wander()
	token = TOKEN_ACT + owner_id
	lease.stay()
	lease.set_owner(token)
	lease.set_wander(false)
	if lease.owner() != token:
		return false
	_nav_view = lease
	_nav_node = nav_node
	return true


## Re-assert the lease on every tick if another system changed the owner.
func keep_nav() -> void:
	# The view the claim recorded, not the live body read: a teardown that lost the body still
	# has to give the lease back.
	if _nav_view == null or _nav_node == null or not is_instance_valid(_nav_node):
		return
	if _nav_view.owner() != token:
		_nav_view.stay()
		_nav_view.set_owner(token)
		_nav_view.set_wander(false)


## Give the navigator back and restore the wander flag it had before the act.
func release_nav() -> void:
	if _nav_view == null or _nav_node == null or not is_instance_valid(_nav_node):
		_nav_view = null
		_nav_node = null
		token = ""
		return
	if _nav_view.owner() == token:
		_nav_view.set_owner("")
	_nav_view.set_wander(nav_old_wander)
	_nav_view = null
	_nav_node = null
	token = ""


## Hold the standing face-turn rate at zero without pausing locomotion or emotions. A forced call
## also pauses it in a non-standing pose, for the failed-start report.
func pause_face_turn(force: bool = false) -> void:
	if (not force and pose_family != "standing") or body == null or not body.live():
		return
	var view := body.pony()
	if view == null:
		return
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
	if face_turn_rate_owned and body != null and body.live():
		var view := body.pony()
		if view != null:
			view.set_face_turn_rate(face_turn_rate_saved)
	face_turn_rate_owned = false
	face_turn_rate_saved = -1.0


## Drop the conversation listener while the act owns her attention, so another speaker cannot turn
## her away. The Act passes false in the afterglow and the restore.
func keep_attention(held := true) -> void:
	if not held or body == null or not body.live():
		return
	var view := body.navigator()
	if view != null:
		view.set_conversation_target(null, false)


## Hold the player's controls for the act: movement with the game's `kiss_hold` meta and the game's
## own `controls_locked`, which is what its inventory, fly and jump gates read. The kiss's own
## eligibility borrows an unlocked value around its one call. The seated stand-up hold is not this
## lease's: the act's input shield writes it while the act lives and the player initiator owns the
## idle value it restores afterwards.
func lock_player() -> void:
	if not WORLD.ready() or player == null:
		return
	var rig := player.rig()
	if not is_instance_valid(rig):
		return
	if not controls_owned:
		controls_saved = player.controls_locked()
		controls_owned = true
	player.set_controls_locked(true)
	had_kiss_hold = player.kiss_hold()
	if not had_kiss_hold:
		player.set_kiss_hold(true)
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
	if player != null and is_instance_valid(player.rig()):
		if controls_owned:
			player.set_controls_locked(controls_saved)
		if not had_kiss_hold and player.kiss_hold():
			player.set_kiss_hold(false)
	controls_owned = false
	controls_saved = false
	locked_player = false


## Release the held carry and return whether the carry was ours. A refused cradle start uses the
## false answer to abort.
func release_carry() -> bool:
	if not is_instance_valid(WORLD.world_root()):
		return false
	var reach: Node = WORLD.interactor()
	var pony := body.node() if body != null else null
	if not is_instance_valid(reach) or pony == null:
		return false
	if not WORLD.affection().carry_ours(reach, pony):
		return false
	WORLD.affection().end_interaction(pony)
	WORLD.affection().clear_carry(reach)
	WORLD.affection().carry_released(WORLD.affection().carry_actions(reach))
	return true


## End the game's cuddle session before the act takes the pose.
func end_cuddle() -> void:
	if body == null:
		return
	var physical := body.physical()
	var session: Node = physical.cuddle_session()
	if session != null and (bool(session.get("enabled")) or float(session.get("blend")) > 0.0):
		WORLD.affection().end_cuddle(session)
	if physical.cuddle_active():
		physical.clear_cuddle()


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
	if body == null or not body.live():
		return
	var excitement := body.physical().excitement()
	if excitement == null:
		return
	var beat: Variant = excitement.get_node_or_null("Beat")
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
