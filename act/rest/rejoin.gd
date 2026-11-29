extends Node
## The bed cuddle rejoin, parented to the mare's body so it outlives the Act node that started it.
## It waits for the act's lock release, then retries the stock invite until the bed accepts or the
## window closes. A new act, a stand-up or a lost body cancels it.
##
## Finish is the one decision: this helper only runs the exit it is handed.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const SELF := preload("res://mods/unfplap/act/rest/rejoin.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const LOG := preload("res://mods/unfplap/shared/log.gd")

## The body child this helper keeps its name under, so a second one never starts on the same body.
const NODE_NAME := "UnfplapBedRejoin"
const SETTLE_S := 1.5
const RETRY_S := 0.5
const WINDOW_S := 30.0
## The Act releases the lock in its destructor, after Finish has called here.
const LOCK_RELEASE_WAIT_S := 1.0

var pony: Node3D = null
var bed_node: Node3D = null
var act_lock: ACT_LOCK = null
var _done := false


## Finish's one call: spawn the helper on her body and run it. The body child's name is the
## one-instance authority, so an act that ends while an older helper is still trying starts no
## second one.
static func start(pony_body: Node3D, bed: Node3D, lock: ACT_LOCK) -> void:
	if not is_instance_valid(pony_body) or not is_instance_valid(bed):
		return
	if not pony_body.is_inside_tree() or pony_body.get_node_or_null(NODE_NAME) != null:
		return
	var helper: Node = SELF.new()
	helper.name = NODE_NAME
	helper.pony = pony_body
	helper.bed_node = bed
	helper.act_lock = lock
	pony_body.add_child(helper)
	helper.run()


func run() -> void:
	if not await _wait_lock_release():
		_done = true
		queue_free()
		return
	if _done or not is_instance_valid(pony) or not pony.is_inside_tree():
		_done = true
		queue_free()
		return
	var tree: SceneTree = pony.get_tree()
	if tree == null:
		_done = true
		queue_free()
		return
	var player: Node3D = WORLD.player_rig()
	if not WORLD.ready() or not is_instance_valid(player):
		_done = true
		queue_free()
		return
	if not player.has_method("sit_on") or not player.has_method("toggle_couch_sleep"):
		LOG.debug("cuddle rejoin skipped reason=no_player_rest")
		_done = true
		queue_free()
		return
	var rest: Node3D = WORLD.bed(bed_node).stock_rest()
	if not is_instance_valid(rest):
		LOG.debug("cuddle rejoin skipped reason=no_bed_rest")
		_done = true
		queue_free()
		return
	var couch := WORLD.bed(rest)
	var seats := couch.couch_seats()
	if seats.size() < 2:
		LOG.debug("cuddle rejoin skipped reason=no_seats")
		_done = true
		queue_free()
		return
	var player_seat: Node3D = seats[0]
	var guest_seat: Node3D = seats[1]
	if player.get("seat") != player_seat:
		if not WORLD.anon().sit_on(player_seat):
			LOG.debug("cuddle rejoin failed reason=sit")
			_done = true
			queue_free()
			return
	if not bool(player.get_meta("couch_sleeping", false)):
		if not WORLD.anon().toggle_couch_sleep():
			LOG.debug("cuddle rejoin failed reason=recline")
			_done = true
			queue_free()
			return
	# The stock front probe rejects a floor more than half a metre below her feet, so move her first.
	stand_beside_bed(rest, guest_seat)
	# The snuggle support reads the reclined hip targets; an earlier invite seats her standing.
	await tree.create_timer(SETTLE_S).timeout
	if _cancelled():
		_done = true
		queue_free()
		return
	var deadline := Time.get_ticks_msec() + int(WINDOW_S * 1000.0)
	var note := ""
	while Time.get_ticks_msec() < deadline:
		if _cancelled():
			LOG.debug("cuddle rejoin cancelled reason=act")
			_done = true
			queue_free()
			return
		if not bool(player.get_meta("couch_sleeping", false)):
			LOG.debug("cuddle rejoin cancelled reason=stood_up")
			_done = true
			queue_free()
			return
		# The stock accept path treats a social-talk lease as routine and its invite drops the
		# seat argument, so open the bed here and pass the real guest seat.
		if couch.couch_open() and couch.couch_invite(pony, guest_seat):
			LOG.debug("cuddle rejoin invited bed=%s", [str(bed_node.name)])
			_done = true
			queue_free()
			return
		note = rejoin_note(couch)
		await tree.create_timer(RETRY_S).timeout
	LOG.debug("cuddle rejoin failed reason=timeout %s", [note])
	_done = true
	queue_free()


## Finish may call here before the Act's destructor releases the lock; a short wait covers the
## gap without turning the rejoin into a second act route.
func _wait_lock_release() -> bool:
	if act_lock == null:
		return true
	var deadline := Time.get_ticks_msec() + int(LOCK_RELEASE_WAIT_S * 1000.0)
	while act_lock.locked() and Time.get_ticks_msec() < deadline:
		if not is_inside_tree():
			return false
		await get_tree().create_timer(RETRY_S).timeout
	return not act_lock.locked()


## A new act or a lost body ends the rejoin; the lock is the one live-act authority.
func _cancelled() -> bool:
	if not is_instance_valid(pony) or not is_inside_tree():
		return true
	if act_lock != null and act_lock.locked():
		return true
	return false


## Stand her on clear floor beside the bed; the restore leaves her on the mattress.
func stand_beside_bed(rest: Node3D, seat: Node3D) -> void:
	if not is_instance_valid(pony) or not is_instance_valid(seat) or not is_instance_valid(rest):
		return
	var profile: Variant = pony.get("profile")
	var clearance := float(profile.get("clearance")) if profile != null else 1.2
	var radius := float(profile.get("radius")) if profile != null else 0.25
	var front := WORLD.bed(rest).couch_approach(seat)
	var fallback: Vector3 = seat.global_position
	if front.is_finite():
		fallback = front
	var at: Vector3 = WORLD.bed(seat).exit_point(pony, fallback, clearance, radius)
	if not at.is_finite():
		LOG.debug("cuddle rejoin floor=no_space")
		return
	var pose: Transform3D = pony.global_transform
	pose.origin = at
	var euler: Vector3 = pose.basis.get_euler()
	if absf(euler.x) > 0.01 or absf(euler.z) > 0.01:
		# A support-recovery tilt would fight the collider every tick; keep the facing yaw.
		pose.basis = Basis(Vector3.UP, euler.y) * Basis.from_scale(pose.basis.get_scale())
	pony.reset_motion(pose)
	if pony.get("velocity") != null:
		WORLD.set_velocity(pony, Vector3.ZERO)
	pony.reset_physics_interpolation()
	LOG.debug("cuddle rejoin floor=%s", [str(at)])


## A compact state dump for the timeout line. Read-only: the stock invite stays the authority.
func rejoin_note(couch: WORLD.Bed) -> String:
	var parts := PackedStringArray()
	if is_instance_valid(pony):
		var status: Dictionary = pony.posture_status() if pony.has_method("posture_status") else {}
		parts.append("posture=" + str(status.get("requested", "")))
		parts.append("grounded=" + str(pony.grounded()))
		var nav: Node = pony.get_node_or_null("Navigator")
		if nav != null:
			parts.append("nav=" + str(nav.get("command_owner")))
		var until: int = couch.couch_cooldown_until(pony)
		var left := until - Time.get_ticks_msec()
		if left > 0:
			parts.append("cooldown=%dms" % left)
	parts.append("fits=" + str(bool(couch.couch_mare_fits())))
	return " ".join(parts)
