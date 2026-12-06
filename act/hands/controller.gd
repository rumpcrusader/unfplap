extends "res://mods/unfplap/act/hands/port.gd"
## Composition root for the per-hand actions; it never places a palm.

const T := preload("res://mods/unfplap/act/types.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const PATH_SELECTOR := preload("res://mods/unfplap/act/hands/path_selector.gd")
const CARESS := preload("res://mods/unfplap/act/hands/caress.gd")
const REACH := preload("res://mods/unfplap/act/hands/reach.gd")
const SMACK := preload("res://mods/unfplap/act/hands/smack.gd")
const SMACK_TARGET := preload("res://mods/unfplap/act/hands/smack_target.gd")

const SMACK_ZONE_RADIUS_M := 0.035
## A palm target that moved less than this since the last write is the same target: the render
## frame can repeat a fixed-step target, and the sphere fit can toggle the triangle under the palm
## without the palm moving. It stays below the smallest real caress step so the oval never stalls.
const HOLD_DEADBAND_M := 0.0002
const HOLD_DEADBAND_RAD := 0.0005

var _ctx_ref: WeakRef = null


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null
var _pony: Node3D = null
var _profile: Dictionary = {}
var _flank: Node = null
## The frame last written per hand, so a hold that did not move visibly is not written again.
var _held: Dictionary[String, Transform3D] = {}
## The last pose-change path and contact the hook saw, so a steady tick does nothing.
var _hook_path := ""
var _hook_contact := ""
var _hook_seen := false

var _engine: PLACEMENT = null
var _selector: PATH_SELECTOR = null
var _caress: CARESS = null
var _reach: REACH = null
var _smack: SMACK = null
var _target: SMACK_TARGET = null


func _init(ctx: T.Context = null) -> void:
	_ctx_ref = weakref(ctx)
	_engine = PLACEMENT.new()
	_selector = PATH_SELECTOR.new()
	_caress = CARESS.new(self, _ctx())
	_reach = REACH.new(self, _ctx())
	_smack = SMACK.new(self)
	_target = SMACK_TARGET.new(self)


## Drop every peer and action module at part exit; the hands part calls it once. No module
## points back here strongly, so dropping these links frees the whole graph.
func _release() -> void:
	_ctx_ref = null
	_pony = null
	_flank = null
	_held.clear()
	_engine = null
	_selector = null
	_caress = null
	_reach = null
	_smack = null
	_target = null


## One frame: settle a released reach; when `actionable`, also advance the caress and smack.
func tick(delta: float, actionable: bool) -> void:
	if _ctx() == null:
		return
	_sync()
	_reach.tick()
	if not actionable:
		_caress.end()
		_smack.cancel()
		return
	_caress.tick(delta)
	_smack.tick(delta)


## One render frame: the caress writes its palm targets from the pose this frame is drawn with.
func present(delta: float) -> void:
	if _ctx() == null or _caress == null:
		return
	_sync()
	_caress.present(delta)


## Retarget on a pose or contact change; the standing ↔ oral pair keeps holds.
func pose_changed(view: POSE_VIEW) -> void:
	if view == null:
		return
	var path := str(view.hands.get("path", ""))
	var contact := str(view.contact_kind)
	if _hook_seen and path == _hook_path and contact == _hook_contact:
		return
	var old_path := _hook_path
	var path_changed := _hook_seen and path != _hook_path
	_hook_seen = true
	_hook_path = path
	_hook_contact = contact
	if path_changed:
		_caress.warm_paths()
	# The standing ↔ oral pair is one contact-driven path: the mouth switch, not the request,
	# retargets the caress so the blend can capture the live hand frames.
	var contact_pair := (path == "oral" and old_path == "standing") \
		or (path == "standing" and old_path == "oral")
	if path_changed and not contact_pair:
		_caress.end()


## LEFT/RIGHT start or hold the shoulder reach; NONE releases it.
func set_reach(side: MODEL.Side) -> void:
	if _ctx() == null:
		return
	_sync()
	if side == MODEL.Side.NONE:
		_reach.settle()
		return
	_reach.start(side)


## True while a shoulder reach still owns a hand.
func reach_active() -> bool:
	return _reach.active()


## Swing one smack from the act input route. The part's `smack` owns the live and phase gates.
func smack() -> void:
	if _ctx() == null:
		return
	_sync()
	var now := Time.get_ticks_msec()
	if not _smack.can_start(now):
		return
	if not is_instance_valid(_flank) or not _flank.has_method("impact"):
		return
	var target := _target.target(_caress.active(MODEL.Side.LEFT),
		_caress.active(MODEL.Side.RIGHT), _reach.owns(MODEL.Side.LEFT),
		_reach.owns(MODEL.Side.RIGHT), float(_ctx().camera.lean_side), _pose_family() == "standing")
	if target.valid and _ctx().player != null and is_instance_valid(_ctx().player.rig()):
		# End the hold before the swing starts, so nothing is left to resume.
		if target.caressing:
			_caress.end_side(target.side)
		if target.reaching:
			_reach.cancel(target.side)
		_smack.begin(target.side, target.index, target.at, target.from_frame, target.target,
			target.normal, target.from_coat, target.standing, now)
		hold(target.side, target.from_frame)
		return
	_smack.instant(target.index, target.at)


## Idempotent per-act reset; the exit, a fresh act and a body swap call it. The cached flank node
## belongs to the old body, so the next sync resolves the new one; both game hold targets are
## cleared while the old handles still exist.
func reset() -> void:
	release_all()
	_flank = null
	_caress.reset()
	_smack.reset()
	_reach.reset()
	_held.clear()
	if _engine != null:
		_engine.reset()
	if _selector != null:
		_selector.reset()
	_hook_seen = false
	_hook_path = ""
	_hook_contact = ""


## True while either hand holds a caress.
func any_active() -> bool:
	return _caress.any_active()


func pony() -> Node3D:
	return _pony


## The mare's stable body handle; the coat placement reads its typed views.
func body() -> Body:
	return _ctx().mare if _ctx() != null else null


func driver() -> Node:
	return _hand_driver()


func path() -> PATH_BASE:
	if _selector == null:
		return null
	return _selector.path(_pony, _ctx())


func engine() -> PLACEMENT:
	return _engine


func presentation() -> MODEL.SmackPresentation:
	return _smack_config()


func smack_zone_radius() -> float:
	return maxf(0.0, float(_profile.get("smack_zone_radius", SMACK_ZONE_RADIUS_M)))


func body_scale() -> float:
	var mare := _ctx().mare if _ctx() != null else null
	return clampf(mare.scale(), 0.5, 2.0) if mare != null and mare.live() else 1.0


func frozen() -> bool:
	return _ctx() != null and bool(_ctx().host.call_value(_ctx().host.auto_panel_open, false))


func debug() -> bool:
	return _ctx() != null and C.caress_debug


func smack_owns(side: MODEL.Side) -> bool:
	return _smack != null and _smack.owns_hand(side)


## The reaching hand is not a caress target while its shoulder hold is live.
func reach_owns(side: MODEL.Side) -> bool:
	return _reach != null and _reach.owns(side)


func hand_frame(side: MODEL.Side) -> Transform3D:
	var hand := _hand_driver()
	if not is_instance_valid(hand) or not hand.has_method("hand_frame"):
		return Transform3D(Basis(), Vector3.INF)
	return _ctx().player.anon().hand_frame(hand, MODEL.side_key(side))


func hold(side: MODEL.Side, frame: Transform3D) -> void:
	var hand := _hand_driver()
	if not is_instance_valid(hand) or not hand.has_method("set_hold_target"):
		return
	var key := MODEL.side_key(side)
	var last: Variant = _held.get(key)
	if last is Transform3D and not _hold_moved(last, frame):
		return
	if frame.is_finite():
		_held[key] = frame
	if _ctx() != null and _ctx().player != null:
		_ctx().player.anon().set_hold_target(hand, key, frame, "rub")


func release_hold(side: MODEL.Side) -> void:
	var hand := _hand_driver()
	_held.erase(MODEL.side_key(side))
	if not is_instance_valid(hand) or not hand.has_method("clear_hold_target"):
		return
	if _ctx() != null and _ctx().player != null:
		_ctx().player.anon().clear_hold_target(hand, MODEL.side_key(side))


## Clear both game holds while the body handle still answers. Without this the last palm target
## outlives the part and the next act starts under a stale hand.
func release_all() -> void:
	release_hold(MODEL.Side.LEFT)
	release_hold(MODEL.Side.RIGHT)


## True when `frame` differs from the last applied frame by more than the deadband, in position
## or rotation.
func _hold_moved(last: Transform3D, frame: Transform3D) -> bool:
	if last.origin.distance_to(frame.origin) > HOLD_DEADBAND_M:
		return true
	var before := last.basis.get_rotation_quaternion()
	var after := frame.basis.get_rotation_quaternion()
	return before.angle_to(after) > HOLD_DEADBAND_RAD


func flank() -> Node:
	return _flank


func flank_impact(index: int, at: Vector3, strength: float) -> void:
	if not is_instance_valid(_flank):
		return
	var mare := _ctx().mare if _ctx() != null else null
	var view := mare.physical().flank() if mare != null else null
	if view != null:
		view.impact(index, at, strength)


func touch(kind: String) -> void:
	if _ctx() != null:
		_ctx().host.touch(kind)


func impact(strength: float) -> void:
	if _ctx() != null and _ctx().body_session != null:
		_ctx().body_session.smack(strength)


## Read the live scene handles and configs from the typed act view.
func _sync() -> void:
	if _ctx() == null:
		_pony = null
		_profile = {}
		return
	var mare := _ctx().mare
	_pony = mare.node() if mare != null else null
	var profile: Variant = _ctx().profile
	_profile = profile if profile is Dictionary else {}
	if not is_instance_valid(_flank) and is_instance_valid(_pony) and mare != null:
		_flank = mare.physical().flank_node()


## The act camera position; the path anchors are chosen on the side it actually sees.
func _hand_driver() -> Node:
	if _ctx() == null:
		return null
	if _pose_family() == "bed":
		# The pose part owns the act body; the hand paths read only its live driver node.
		var body: Variant = _ctx().host.missionary_body()
		return body.node() if body != null and body.live() else null
	var driver: Variant = _ctx().host.pose_driver()
	if is_instance_valid(driver) and driver is Node:
		return driver as Node
	return null


func _pose_family() -> String:
	var view: Variant = _ctx().pose_view if _ctx() != null else null
	return str(view.family) if view != null else ""


## The standing smack's own values; the bed keeps the model's defaults.
func _smack_config() -> MODEL.SmackPresentation:
	var out := MODEL.SmackPresentation.new()
	if _pose_family() != "standing":
		return out
	out.raise_m = C.raise_m
	out.pitch_deg = C.smack_pitch_deg
	out.arc_m = C.arc_m
	out.height_m = C.height_m
	out.hind_m = C.hind_m
	out.raise_speed = C.raise_speed
	out.return_speed = C.return_speed
	return out
