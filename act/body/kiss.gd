extends RefCounted
## The body's kiss part, standing only: the game's own kiss, and the legs that must not slide under
## it. Her bed kiss is a gaze the camera aims and a face the face system animates; her score is the
## Act's call site. One per act, owned by `BodyActions`.

const World := preload("../../world/api.gd")
const BodyRig := preload("../../shared/body_rig.gd")
const KissLegs := preload("kiss_legs.gd")
const KissReach := preload("kiss_reach.gd")
const Motion := preload("../motion.gd")
const PoseTypes := preload("../pose/types.gd")
const Hold := preload("../hold.gd")
const Body := preload("../../body/handle.gd")
const PlayerBody := preload("../../body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/body/kiss")

## The stock kisser's lip offset under his eye, at the reference height. The standing settings add
## to it.
const KISS_MOUTH_DROP_M := 0.07
const KISS_MOUTH_FORWARD_M := 0.02
## The stock pose's side hold: effectively forever, so its own side switch cannot fire mid-kiss.
const KISS_SIDE_HOLD_S := 9999.0
## A base kiss whose camera/target or stock mouth is farther than this from her body is corrupt;
## the act refuses or ends it instead of letting the stock kiss run kilometres away.
const KISS_MAX_DISTANCE_M := 3.0


## The live act values the kiss reads. `BodyActions` fills this once per act and keeps it current;
## the kiss never reads the Act node.
class Reads extends RefCounted:
	var anon_height_scale := 1.0
	var lean_view_side := 0.0
	var standing_lean_scale := 1.0
	## Anon's actual mouth camera; a bed act frames the shot through a separate view.
	var camera: Camera3D = null
	## True while the act is in a live phase (ACTIVE or CLIMAX).
	var live := false


## The stable body the kiss works on; the same-node bind test reads its typed pony view.
var body: Body = null
var _bound_pony: World.Pony = null
var pony_id := ""
var reads := Reads.new()
var _pose: PoseTypes.Pose = null
var _hold: Hold = null
var _player: PlayerBody = null
var _base_kiss_active := false
var _base_kiss_releasing := false
## Latched for the whole kiss (including the Affection release) so rock noise cannot flip sides.
var _kiss_pony_side := 0.0
## The kiss lean the camera eases; every pose layer reads it rather than the act record.
var _amount := 0.0
var _kiss_diag_clock := 0.0
var _base_kiss_affection: Node = null
var _base_kiss_pose: SkeletonModifier3D = null
var _base_kiss_pose_index := -1
var _base_kiss_excitement: Node = null
var _kiss_forelegs_planted := false
var _kiss_leg_pin: KissLegs = null
## A royal body's reach past the stock pose's neck limit; null for an ordinary body.
var _kiss_reach: KissReach = null
## The game's own kiss rows, as the player left them, captured by the first zeroing and put back by
## `reset()` or `restore_rows()`. Static because the rows outlive the act that lifted them.
static var _saved_rear := NAN
static var _saved_hooves := NAN


func _init(body_in: Body, pony_id_in: String, pose: PoseTypes.Pose, hold: Hold,
		player: PlayerBody) -> void:
	body = body_in
	_bound_pony = body_in.pony() if body_in != null else null
	pony_id = pony_id_in
	_pose = pose
	_hold = hold
	_player = player


## The live pose family from the pose view; empty outside a built pose.
func _pose_family() -> String:
	var pose_view: Variant = _pose.view() if _pose != null else null
	return str(pose_view.family) if pose_view != null else ""


## A body swap re-points the same kiss at the new body. The cached pony view is the comparison:
## the stable handle is unchanged across a retarget. The active kiss, the shown latch and the stock
## rows start over, so a stale kiss cannot survive the flame.
func bind_body(body_in: Body) -> void:
	if body_in == null:
		return
	var presented := body_in.pony()
	if presented == _bound_pony:
		body = body_in
		return
	# Reset while the old body is still the one the stock kiss/modifier belong to.
	reset()
	set_shown(false)
	body = body_in
	_bound_pony = presented


## A kiss the act asked for; `side` is the raw lean side the player asked with. The stock kiss takes
## the pony's own sign, then the act's latch keeps the raw value the camera and the pose read.
## False when the game refused, so the act can tell and score nothing.
func start(side: float) -> bool:
	if _base_kiss_active or _base_kiss_releasing:
		return false
	_kiss_pony_side = Motion.kiss_pony_side(side)
	_kiss_diag_clock = 0.0
	if not _start_base_kiss():
		return false
	_kiss_pony_side = side
	return true


## One frame: feed the paused stock kisser his mouth and face, hold the side pin, finish a release.
func tick(delta: float) -> void:
	if _base_kiss_releasing:
		var releasing := _base_kiss_affection
		if not is_instance_valid(releasing) or float(releasing.get("amount")) <= 0.001:
			_restore_base_kiss_pose()
	if not _base_kiss_active:
		return
	_kiss_diag_clock -= delta
	if _kiss_diag_clock <= 0.0:
		_kiss_diag_clock = 1.0
		_kiss_diag()
	if not _base_kiss_active:
		return
	_update_base_kiss()
	_pin_base_side()


## The act ended the kiss; the stock pose eases out and the legs follow it.
func stop() -> void:
	_end_base_kiss()


## The act is over: stop the kiss, clear the act's shown latch and put back every global it changed.
func reset() -> void:
	stop()
	set_shown(false)
	_kiss_pony_side = 0.0
	_restore_base_kiss_pose()


## The stock kiss rows are the game's globals and outlive any act; a world close puts them back.
static func restore_rows() -> void:
	if is_nan(_saved_rear):
		return
	var settings := World.affection().kiss_settings()
	settings["rear"] = _saved_rear
	settings["hooves"] = _saved_hooves
	_saved_rear = NAN
	_saved_hooves = NAN


## The stock affection is running or easing out.
func active() -> bool:
	return _base_kiss_active or _base_kiss_releasing


## The Progress state's own latch: the kiss the player asked for this act. The stock kiss
## outlives it through its release, which `active()` answers; a reader that must follow both asks
## the two together.
var _shown := false


## The player's latch only; the stock kiss keeps its own running answer. The camera ramps from
## this one, so a stock release cannot hold the shot at full lean.
func shown() -> bool:
	return _shown


func set_shown(value: bool) -> void:
	_shown = value


## The eased kiss lean, from zero (no kiss) to one, and the latched side the player leaned.
func amount() -> float:
	return _amount


func side() -> float:
	return _kiss_pony_side


## The camera owns the easing; it writes the one value every pose layer reads.
func set_amount(value: float) -> void:
	_amount = value


func set_side(value: float) -> void:
	_kiss_pony_side = value


## The act's per-frame read feed, written once per step by `BodyActions.kiss_reads`.
func apply_reads(live: bool, camera: Camera3D, lean_side: float, height_scale: float,
		lean_scale: float) -> void:
	reads.live = live
	reads.camera = camera
	reads.lean_view_side = lean_side
	reads.anon_height_scale = height_scale
	reads.standing_lean_scale = lean_scale


## Anon's chosen height over the reference rig, the scale his mouth offset was tuned on.
func _kiss_height_scale() -> float:
	return reads.anon_height_scale


## Anon's lips: the base game's own mouth offset from the camera origin, plus the standing
## presentation's additional offsets. The shipped zeros therefore mean "no extra offset", not
## "aim at his eye".
func _kiss_mouth_offset() -> Vector3:
	var drop := KISS_MOUTH_DROP_M
	var forward := KISS_MOUTH_FORWARD_M
	var right := 0.0
	if _pose_family() == "standing":
		drop += C.mouth_drop
		forward += C.mouth_forward
		right = C.mouth_right
	return Vector3(right, -drop, -forward) * _kiss_height_scale()


## The kiss's lateral distance at Anon's height; the fixed constant outside the standing pose.
func _kiss_side_m() -> float:
	var side := Motion.KISS_LEAN_SIDE_M
	if _pose_family() == "standing":
		side = C.lean_side
	return side * _kiss_height_scale()


func _apply_kiss_forelegs() -> void:
	if _kiss_forelegs_planted:
		return
	var settings := World.affection().kiss_settings()
	if is_nan(_saved_rear):
		_saved_rear = float(settings.get("rear", 1.0))
		_saved_hooves = float(settings.get("hooves", 1.0))
	settings["rear"] = 0.0
	settings["hooves"] = 0.0
	_kiss_forelegs_planted = true
	L.debug("forelegs planted")


func _restore_kiss_forelegs() -> void:
	if not _kiss_forelegs_planted:
		return
	restore_rows()
	_kiss_forelegs_planted = false


## The base kiss's chest flex runs after body_sway's upper-arm pin. This extra modifier runs
## last and brings the visible hoof tips back to where they were before the kiss.
func _start_kiss_leg_pin() -> void:
	if is_instance_valid(_kiss_leg_pin) or body == null or not body.live():
		return
	var skeleton := _skeleton()
	if skeleton == null:
		return
	_kiss_leg_pin = KissLegs.new()
	_kiss_leg_pin.name = "UnfplapKissLegPin"
	_kiss_leg_pin.body = body
	skeleton.add_child(_kiss_leg_pin)
	skeleton.move_child(_kiss_leg_pin, skeleton.get_child_count() - 1)
	_kiss_leg_pin.capture()
	L.debug("foreleg pin captured")


func _stop_kiss_leg_pin() -> void:
	if is_instance_valid(_kiss_leg_pin):
		_kiss_leg_pin.queue_free()
	_kiss_leg_pin = null


## The act pins her body, so a royal form cannot step the rest of the way to his lips; this is the
## act's own reach. It runs before the foreleg pin, which keeps the hooves while the front lowers;
## an ordinary form gets no reach node.
func _start_kiss_reach() -> void:
	if is_instance_valid(_kiss_reach) or body == null or not body.live():
		return
	if BodyRig.is_ordinary(body.rig_id()):
		return
	var skeleton := _skeleton()
	if skeleton == null:
		return
	_kiss_reach = KissReach.new()
	_kiss_reach.name = "UnfplapKissReach"
	_kiss_reach.body = body
	_kiss_reach.affection = _base_kiss_affection
	skeleton.add_child(_kiss_reach)
	skeleton.move_child(_kiss_reach, skeleton.get_child_count() - 1)
	_kiss_reach.want = true
	L.debug("kiss reach on")


func _stop_kiss_reach() -> void:
	if is_instance_valid(_kiss_reach):
		_kiss_reach.want = false


func _free_kiss_reach() -> void:
	if is_instance_valid(_kiss_reach):
		_kiss_reach.queue_free()
	_kiss_reach = null


## The body's live skeleton, or null when the handle or the rig is absent.
func _skeleton() -> Skeleton3D:
	if body == null:
		return null
	var pony := body.pony()
	return pony.skeleton() if pony != null else null


## Reuse the game's own kiss; the pose modifier is moved last so its IK layers on top.
func _start_base_kiss() -> bool:
	if body == null or not body.live() or not World.ready() \
			or _player == null or not _player.live():
		L.debug("base refuse reason=no_body pony=%s", [pony_id])
		return false
	var affection := body.find_attachment("Affection")
	var affection_view := World.affection()
	var kisser := affection_view.kisser()
	if not is_instance_valid(affection) or not is_instance_valid(kisser):
		L.debug("base refuse reason=no_kisser pony=%s affection=%s kisser=%s", [
			pony_id, str(is_instance_valid(affection)), str(is_instance_valid(kisser))])
		return false
	if not str(affection.get("kind")).is_empty():
		L.debug("base refuse reason=busy pony=%s kind=%s", [
			pony_id, str(affection.get("kind"))])
		return false
	var view := _mouth_view()
	if not is_instance_valid(view):
		L.debug("base refuse reason=no_view pony=%s", [pony_id])
		return false
	var target := _target(view)
	var eye := view.global_position
	if not target.is_finite() or not eye.is_finite() \
			or body.position().distance_to(eye) > KISS_MAX_DISTANCE_M:
		L.debug("base refuse reason=far pony=%s eye=%s gap=%.2f", [
			pony_id, str(eye), body.position().distance_to(eye)])
		return false
	if not affection_view.begin_kiss(kisser, affection, target, eye,
			view.global_basis.orthonormalized()):
		L.debug("base refuse reason=stock pony=%s kind=%s gap=%.2f", [
			pony_id, str(affection.get("kind")),
			body.position().distance_to(eye)])
		return false
	_apply_kiss_forelegs()
	_base_kiss_active = true
	_base_kiss_releasing = false
	_base_kiss_affection = affection
	# The stock pose can start from a corrupted target on a custom rig; end it before its own
	# mouth/target gap turns into a kilometres-wide kiss.
	var pony_view := body.pony()
	var stock_mouth: Variant = pony_view.mouth_point(affection) if pony_view != null else null
	var stock_target: Variant = affection.get("target")
	if stock_mouth is Vector3 and stock_target is Vector3 \
			and (stock_mouth as Vector3).distance_to(stock_target as Vector3) \
				> KISS_MAX_DISTANCE_M:
		L.debug("base refuse reason=stock_far pony=%s", [pony_id])
		_end_base_kiss()
		return false
	_suppress_base_kiss_excitement()
	var pose_node: Variant = affection.get("pose")
	var skeleton := _skeleton()
	if pose_node is SkeletonModifier3D and skeleton != null:
		var index := skeleton.get_children().find(pose_node)
		if index >= 0:
			_base_kiss_pose = pose_node as SkeletonModifier3D
			_base_kiss_pose_index = index
			skeleton.move_child(_base_kiss_pose, skeleton.get_child_count() - 1)
			_pin_base_side()
	_start_kiss_reach()
	_start_kiss_leg_pin()
	L.debug("base start pony=%s", [pony_id])
	return true


func _end_base_kiss() -> void:
	if not _base_kiss_active:
		return
	_base_kiss_active = false
	_restore_base_kiss_excitement()
	var affection := _base_kiss_affection
	if is_instance_valid(affection):
		var affection_view := World.affection()
		if str(affection.get("kind")) == "kiss":
			affection_view.end(affection)
		# Even if the affection already ended itself, clear its 60 s stare afterglow.
		affection_view.cancel_afterglow(affection)
	if is_instance_valid(World.world_root()):
		World.affection().clear_kisser()
	if _player != null and _player.live() and reads.live:
		_player.set_kiss_hold(true)
	_base_kiss_releasing = is_instance_valid(_base_kiss_pose)
	_stop_kiss_reach()
	if not _base_kiss_releasing:
		_base_kiss_affection = null
		_restore_kiss_forelegs()
		_stop_kiss_leg_pin()
		_free_kiss_reach()


## Keep the AffectionPose last while its own 0.6 s release eases out, then restore the child order.
## The latched side survives the release: the camera is still fading its lateral path, and a new
## kiss or the act's reset is the only thing that changes it.
func _restore_base_kiss_pose() -> void:
	_restore_kiss_forelegs()
	_stop_kiss_leg_pin()
	_free_kiss_reach()
	if is_instance_valid(_base_kiss_pose):
		World.affection().release_side(_base_kiss_pose)
	_base_kiss_releasing = false
	if is_instance_valid(_base_kiss_pose) and body != null and body.live():
		var skeleton := _skeleton()
		if skeleton != null:
			var index := clampi(_base_kiss_pose_index, 0, skeleton.get_child_count() - 1)
			skeleton.move_child(_base_kiss_pose, index)
	_base_kiss_pose = null
	_base_kiss_pose_index = -1
	_base_kiss_affection = null
	_restore_base_kiss_excitement()


## A base kiss otherwise plays the stock horn sparkle, which reads as spellcasting.
## Hold the shared act-level Beat instead; the Act restores it after the last holder.
func _suppress_base_kiss_excitement() -> void:
	if is_instance_valid(_base_kiss_excitement):
		return
	if body == null:
		return
	var excitement := body.physical().excitement()
	if excitement == null:
		return
	_base_kiss_excitement = excitement
	if _hold != null:
		_hold.hold_beat("kiss")
	World.affection().settle_excitement(_base_kiss_excitement)


func _restore_base_kiss_excitement() -> void:
	if _hold != null:
		_hold.release_beat("kiss")
	_base_kiss_excitement = null


## Pin the game's AffectionPose to the side Anon leaned to, so their heads interlock.
## The stock kiss switches sides on its own; a renamed field skips this quietly.
func _pin_base_side() -> void:
	if not _base_kiss_active or not is_instance_valid(_base_kiss_pose):
		return
	if absf(_kiss_pony_side) <= 0.5:
		return
	var affection_view := World.affection()
	if not affection_view.side_known(_base_kiss_pose):
		return
	affection_view.pin_side(_base_kiss_pose, _kiss_pony_side, KISS_SIDE_HOLD_S)


## The player kisser is paused for the whole act, so it cannot write these itself. Feed the base
## kiss the live mouth and face, exactly as pony_kisser would.
func _update_base_kiss() -> void:
	var affection := _base_kiss_affection
	if not is_instance_valid(affection):
		return
	var view := _mouth_view()
	if not is_instance_valid(view):
		return
	World.affection().feed(affection, _target(view), view.global_position,
		view.global_basis.orthonormalized())


## Once a second while a base kiss runs: confirms she is on the latched side and whether any
## remaining clip is a joint limit, a reach miss, or Anon's eye clearance pushing her back.
func _kiss_diag() -> void:
	var affection := _base_kiss_affection
	if not is_instance_valid(affection):
		return
	var pose: Variant = affection.get("pose")
	var pose_side := 0.0
	var limited := 0.0
	var miss := 0.0
	var cleared := ""
	if pose != null:
		pose_side = float(pose.get("_side_now"))
		limited = rad_to_deg(float(pose.get("limited")))
		miss = float(pose.get("miss"))
		cleared = str(pose.get("cleared_by"))
	var pony_view: Variant = body.pony() if body != null else null
	var cam_roll := 0.0
	var head_roll := 0.0
	var skull_lateral := 0.0
	var mouth_gap := -1.0
	var view := _mouth_view()
	if is_instance_valid(view) and pony_view != null:
		var target := _target(view)
		var right := view.global_basis.x.normalized()
		var mouth: Vector3 = pony_view.mouth_point(affection)
		if mouth.is_finite():
			mouth_gap = mouth.distance_to(target)
		if mouth_gap > KISS_MAX_DISTANCE_M:
			L.debug("base stop reason=far pony=%s gap=%.2f", [pony_id, mouth_gap])
			_end_base_kiss()
			return
		var skull: Vector3 = pony_view.skull_world()
		if skull.is_finite():
			skull_lateral = (skull - target).dot(right)
		var camera: Camera3D = reads.camera
		cam_roll = rad_to_deg(camera.rotation.z) if is_instance_valid(camera) else 0.0
		var skeleton: Skeleton3D = pony_view.skeleton()
		if skeleton != null:
			var head_bone := skeleton.find_bone("pony_head")
			if head_bone >= 0:
				var head_t := skeleton.global_transform * skeleton.get_bone_global_pose(head_bone)
				var up := head_t.basis.y.normalized()
				var view_up := view.global_basis.y.normalized()
				head_roll = rad_to_deg(up.signed_angle_to(view_up, -view.global_basis.z.normalized()))
	var lateral := Motion.kiss_lateral_offset(reads.lean_view_side, _kiss_pony_side,
		_amount, reads.standing_lean_scale, _kiss_side_m())
	L.debug("diag base=%s pony_side=%.2f pose_side=%.2f cam_roll=%.1f head_roll=%.1f skull_lat=%.3f gap=%.3f limited=%.1fdeg miss=%.3fm clear=%s lateral=%.3f", [
		str(_base_kiss_active), _kiss_pony_side, pose_side, cam_roll, head_roll,
		skull_lateral, mouth_gap, limited, miss, cleared, lateral])


func _target(view: Camera3D) -> Vector3:
	if not is_instance_valid(view):
		return Vector3.INF
	return view.global_position + view.global_basis * _kiss_mouth_offset()


## Anon's actual mouth camera. A bed act frames the shot through a separate view, so the game
## camera is the one his mouth belongs to.
func _mouth_view() -> Camera3D:
	var view := _player.camera() if _player != null else null
	if is_instance_valid(view):
		return view
	return reads.camera
