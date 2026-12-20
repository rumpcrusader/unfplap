extends RefCounted
## The act's hand part: caress, shoulder reach, smack and palm-on-coat contact.
##
## One part per act, built with the act's typed handles. The Act drives it with `tick` on the fixed
## step and `present` in the render pass; both read the reused frame they are handed, never the
## Act's context. The effects the Act must order leave as the frame's `hand_*` one-shots, and the
## three actions settle their one-hand-one-owner claims in the arbiter instead of in each other.

const HT := preload("res://mods/unfplap/act/hands/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const ARBITER := preload("res://mods/unfplap/act/hands/arbiter.gd")
const CARESS := preload("res://mods/unfplap/act/hands/caress.gd")
const REACH := preload("res://mods/unfplap/act/hands/reach.gd")
const SMACK := preload("res://mods/unfplap/act/hands/smack.gd")
const SMACK_TARGET := preload("res://mods/unfplap/act/hands/smack_target.gd")
const PLACEMENT := preload("res://mods/unfplap/act/hands/placement.gd")
const PATH_BASE := preload("res://mods/unfplap/act/hands/path_base.gd")
const MISSIONARY_PATH := preload("res://mods/unfplap/act/hands/paths/missionary.gd")
const FLANK_PATH := preload("res://mods/unfplap/act/hands/paths/standing.gd")
const COWGIRL_PATH := preload("res://mods/unfplap/act/hands/paths/cowgirl.gd")
const FACESIT_PATH := preload("res://mods/unfplap/act/hands/paths/facesit.gd")
const ORAL_PATH := preload("res://mods/unfplap/act/hands/paths/oral.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const PoseTypes := preload("res://mods/unfplap/poses/types.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const SMACK_ZONE_RADIUS_M := 0.035
## A palm target that moved less than this since the last write is the same target: the render
## frame can repeat a fixed-step target, and the sphere fit can toggle the triangle under the palm
## without the palm moving. It stays below the smallest real caress step so the oval never stalls.
const HOLD_DEADBAND_M := 0.0002
const HOLD_DEADBAND_RAD := 0.0005

## The mare's stable presented-body handle; the roster re-points it after a body change.
var _body: Body = null
## The player's stable handle, the destination of the game hold targets.
var _player: PlayerBody = null
## The pose facade, for the act body the bed palms are written to.
var _pose: PoseTypes.Pose = null
## Her stored character rows; the smack's zone radius comes from them.
var _profile: Dictionary = {}

var _arbiter: ARBITER = null
var _engine: PLACEMENT = null
var _caress: CARESS = null
var _reach: REACH = null
var _smack: SMACK = null
var _target: SMACK_TARGET = null
var _missionary: MISSIONARY_PATH = null
var _flank: FLANK_PATH = null
var _cowgirl: COWGIRL_PATH = null
var _facesit: FACESIT_PATH = null
var _oral: ORAL_PATH = null
## The body the path providers were bound to, so a retarget rebinds them once.
var _paths_body: Body = null

## The resolved driver its palm frames are written to; the body, player, pose family, path,
## contact, delta and scale arrive on the frame every tick and render.
var _driver: Node = null
## The cached body scale, re-read on a body change, pose change or reset rather than every tick.
var _scale_body: Body = null
var _scale_node_id := 0
var _scale_ready := false
var _scale_value := 1.0
## The frame last written per hand, so a hold that did not move visibly is not written again.
var _held: Dictionary[String, Transform3D] = {}
## The last pose-change path and contact the hook saw, so a steady hook call does nothing.
var _hook_path := ""
var _hook_contact := ""
var _hook_seen := false
## The lean side the live shoulder reach was offered on, so a held lean does not restart the blend.
var _lean_side: MODEL.Side = MODEL.Side.NONE
## The camera and the input part the step reads, late-bound so the construction order stays acyclic.
var _camera: Variant = null
var _input: Variant = null
## The one reused step record and its one-shot answer.
var _frame := HT.Frame.new()
var _events := HT.Events.new()


## Build one act's hands from the stable handles and the current profile. Nothing on the tick path
## reads the Act graph; the suite may pass its own claim record.
func _init(body: Body = null, player: PlayerBody = null, pose: PoseTypes.Pose = null,
		profile: Dictionary = {}, arbiter: ARBITER = null) -> void:
	_arbiter = arbiter if arbiter != null else ARBITER.new()
	_engine = PLACEMENT.new()
	_missionary = MISSIONARY_PATH.new()
	_flank = FLANK_PATH.new()
	_cowgirl = COWGIRL_PATH.new()
	_facesit = FACESIT_PATH.new()
	_oral = ORAL_PATH.new()
	_caress = CARESS.new(self, _arbiter, _engine)
	_reach = REACH.new(self, _arbiter, _engine)
	_smack = SMACK.new(self, _arbiter)
	_target = SMACK_TARGET.new(self, _arbiter, _engine)
	_body = body
	_player = player
	_pose = pose
	_profile = profile


## Her stored character rows, refreshed by the Act with the frame it already reads them for.
func set_profile(profile: Dictionary) -> void:
	_profile = profile


## Point the hands at the late-built camera and input part the step reads.
func bind_frame(camera: Variant, input: Variant) -> void:
	_camera = camera
	_input = input


## Enter the act: drop a previous act's holds and arm the hands.
func enter() -> void:
	reset()


## One fixed step: settle the reach, then the caress and the smack while the shot takes them. The
## step's inputs come from the camera, the input part and the live pose row; a landed smack and a
## caress credit leave as the returned one-shots.
func tick(dt: float, smack: bool) -> HT.Events:
	_events.touch_kind = ""
	_events.impact = false
	_events.smack_started = false
	if _caress == null:
		return _events
	var frame := _frame
	frame.dt = dt
	frame.smack = smack
	frame.frozen = bool(_input.frozen())
	frame.caress_left = bool(_input.caress_left())
	frame.caress_right = bool(_input.caress_right())
	frame.actionable = bool(_camera.at_actions_allowed())
	frame.same_height_scale = float(_camera.same_height_scale)
	frame.shot_lean = float(_camera.shot_lean)
	frame.size_scale = float(_camera.size_scale)
	frame.lean_side = float(_camera.lean_side)
	frame.lean_action_active = bool(_camera.lean_action_active)
	frame.lean_action_side = float(_camera.lean_action_side)
	var view: POSE_VIEW = _pose.view() if _pose != null else null
	frame.pose_family = str(view.family) if view != null else ""
	frame.pose_contact = str(view.contact_kind) if view != null else "none"
	frame.pose_path = str(view.hands.get("path", "")) if view != null else ""
	frame.body = _body
	frame.player = _player
	frame.touch_kind = ""
	frame.impact = false
	frame.smack_started = false
	_sync(view)
	_reach.tick(frame)
	_consume_lean(frame)
	frame.reach_active = _reach.active()
	if not frame.actionable:
		_caress.end()
		_smack.cancel()
		return _events
	_caress.tick(frame)
	if frame.smack:
		_smack_request(frame)
	_smack.tick(frame)
	_events.touch_kind = frame.touch_kind
	_events.impact = frame.impact
	_events.smack_started = frame.smack_started
	return _events


## The render frame: the palm target is read from her posed bones, so it belongs after the pose
## write. A hand that did not move is not written again.
func present() -> void:
	if _caress == null:
		return
	_sync(_pose.view() if _pose != null else null)
	_caress.present(_frame)


## Leave the part: clear the game's hold targets while the body handles still answer, then drop
## the part graph. The Act calls it once.
func exit() -> void:
	_release_all()
	if _caress != null:
		_caress.reset()
	if _reach != null:
		_reach.reset()
	if _smack != null:
		_smack.reset()
	if _engine != null:
		_engine.reset()
	_reset_paths()
	if _arbiter != null:
		_arbiter.reset()
	_held.clear()
	_caress = null
	_reach = null
	_smack = null
	_target = null
	_arbiter = null
	_engine = null
	_missionary = null
	_flank = null
	_cowgirl = null
	_facesit = null
	_oral = null
	_body = null
	_player = null
	_pose = null
	_lean_side = MODEL.Side.NONE
	_scale_body = null
	_scale_node_id = 0
	_scale_ready = false
	_scale_value = 1.0


## Retarget on a pose or contact change; the standing ↔ oral pair keeps holds.
func pose_changed(view: POSE_VIEW) -> void:
	_scale_ready = false
	if view == null or _caress == null:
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


## The camera's lean action for this step: an active action offers the shoulder reach on the lean's
## side, and a released or spent one eases the hand home. The offer only moves on an edge, because a
## repeated start would restart the hand's blend and pin it to its entry frame.
func _consume_lean(frame: HT.Frame) -> void:
	var side := MODEL.Side.NONE
	if frame.lean_action_active and frame.pose_path == "standing":
		side = MODEL.Side.LEFT if frame.lean_action_side < 0.0 else MODEL.Side.RIGHT
	if side == _lean_side or _reach == null:
		return
	_lean_side = side
	if side == MODEL.Side.NONE:
		_reach.settle()
		return
	_reach.start(side, frame)


## Idempotent per-act reset; the exit, a fresh act and a body swap call it.
func reset() -> void:
	_release_all()
	if _caress != null:
		_caress.reset()
	if _reach != null:
		_reach.reset()
	if _smack != null:
		_smack.reset()
	if _arbiter != null:
		_arbiter.reset()
	_held.clear()
	if _engine != null:
		_engine.reset()
	_reset_paths()
	_hook_seen = false
	_hook_path = ""
	_hook_contact = ""
	_lean_side = MODEL.Side.NONE
	_scale_ready = false
	_scale_body = null
	_scale_node_id = 0
	_scale_value = 1.0


## The shoulder reach this step latched, read by the camera's own lean action.
func reach_active() -> bool:
	return _frame.reach_active


## True while either hand holds a caress.
func any_active() -> bool:
	return _caress != null and _caress.any_active()


## True while the resolved driver accepts a hold target; the palm writes need it.
func can_hold() -> bool:
	return is_instance_valid(_driver) and _driver.has_method("set_hold_target")


## The missionary body's wrist reach for one hand; the driver answers an untyped dictionary.
func reach_info(side: MODEL.Side) -> MODEL.ReachInfo:
	if not is_instance_valid(_driver) or not _driver.has_method("caress_reach"):
		return null
	var value: Variant = Callable(_driver, "caress_reach").call(MODEL.side_key(side))
	if not value is Dictionary:
		return null
	var values: Dictionary = value
	if values.is_empty():
		return null
	var out := MODEL.ReachInfo.new()
	out.valid = true
	var origin: Variant = values.get("origin", Vector3.ZERO)
	if origin is Vector3:
		out.origin = origin
	out.upper = float(values.get("upper", 0.0))
	out.lower = float(values.get("lower", 0.0))
	out.hand = float(values.get("hand", 0.0))
	return out


## The pose path provider the caress, the reach and the debug overlay read. One parent per hand:
## the frame's pose path picks the provider and its mouth contact picks the oral head area.
func path() -> PATH_BASE:
	if _body == null or not _body.live():
		return null
	_bind_paths()
	var view: POSE_VIEW = _pose.view() if _pose != null else null
	var pose_path := str(view.hands.get("path", "")) if view != null else ""
	var contact := str(view.contact_kind) if view != null else "none"
	if pose_path == "missionary":
		return _missionary
	if pose_path == "facesit":
		return _facesit
	# The cowgirl row names its own path; its mouth turn still reads the oral head area.
	if pose_path == "cowgirl":
		return _oral if contact == "mouth" else _cowgirl
	if pose_path != "standing" and pose_path != "oral":
		return null
	return _oral if contact == "mouth" else _flank


## The player's live hand frame for one side, or an infinite transform while the body cannot say.
func hand_frame(side: MODEL.Side) -> Transform3D:
	var hand := _driver
	if not is_instance_valid(hand) or not hand.has_method("hand_frame"):
		return Transform3D(Basis(), Vector3.INF)
	if _player == null or not _player.live():
		return Transform3D(Basis(), Vector3.INF)
	return _player.hand_frame(hand, MODEL.side_key(side))


## Write one palm target through the player's game hold, unless it is the one already written.
func hold(side: MODEL.Side, frame: Transform3D) -> void:
	var hand := _driver
	if not is_instance_valid(hand) or not hand.has_method("set_hold_target"):
		return
	var key := MODEL.side_key(side)
	var last: Variant = _held.get(key)
	if last is Transform3D and not _hold_moved(last, frame):
		return
	if frame.is_finite():
		_held[key] = frame
	if _player != null:
		_player.set_hold_target(hand, key, frame, "rub")


## Clear one game hold and forget the deadband entry with it.
func release_hold(side: MODEL.Side) -> void:
	var hand := _driver
	_held.erase(MODEL.side_key(side))
	if not is_instance_valid(hand) or not hand.has_method("clear_hold_target"):
		return
	if _player != null:
		_player.clear_hold_target(hand, MODEL.side_key(side))


## Resolve the swing for the frame and start it. A refused target still spends the cooldown, so a
## hand that cannot reach the coat cannot be spammed.
func _smack_request(frame: HT.Frame) -> void:
	var now := Time.get_ticks_msec()
	if not _smack.can_start(now):
		return
	var coat := frame.body.coat() if frame.body != null else null
	if coat == null or not coat.impact_ready():
		return
	var presentation := _smack_config(frame)
	var target := _target.target(frame, presentation, _smack_zone_radius())
	if target.valid and _player != null and _player.live():
		# End the hold before the swing starts, so nothing is left to resume.
		if target.caressing:
			_caress.end_side(target.side)
		if target.reaching:
			_reach.cancel(target.side)
		_smack.begin(frame, target.side, target.index, target.at, target.from_frame, target.target,
			target.normal, target.from_coat, target.standing, presentation, now)
		hold(target.side, target.from_frame)
		frame.smack_started = true
		return
	_smack.instant(frame, target.index, target.at)


## Read the frame's scene values and the typed handles once. A body or player on the frame is the
## freshest stable handle; the part's own copies are the fallback outside a stepping Act.
func _sync(view: POSE_VIEW = null) -> void:
	_frame.scale = clampf(_scale_now(), 0.5, 2.0)
	var family := str(view.family) if view != null else ""
	if family == "bed":
		# The pose part owns the act body; the bed palms are written to its live driver node.
		var act_body := _pose.act_body() if _pose != null else null
		_driver = act_body.node() if act_body != null and act_body.live() else null
		return
	_driver = _player.pose_driver() if _player != null else null


## The presented body's scale, cached until a body retarget, pose change or reset. Validation
## checks the live node so a form or body replacement is read on its next tick.
func _scale_now() -> float:
	if _scale_ready and _body != null and _body == _scale_body and _body.live() \
			and _body.presented_id() == _scale_node_id:
		return _scale_value
	_scale_body = _body
	_scale_ready = _body != null and _body.live()
	if not _scale_ready:
		_scale_node_id = 0
		_scale_value = 1.0
		return _scale_value
	_scale_node_id = _body.presented_id()
	_scale_value = _body.scale()
	return _scale_value


## Bind the three path providers once per presented body; their own presented-id cache resets a
## chain after a retarget, and a different body handle rebinds them here.
func _bind_paths() -> void:
	if _paths_body == _body:
		return
	_paths_body = _body
	_missionary.setup(_body)
	_flank.setup(_body)
	_cowgirl.setup(_body)
	_facesit.setup(_body)
	_oral.setup(_body)


func _reset_paths() -> void:
	_paths_body = null
	if _missionary != null:
		_missionary.reset()
	if _flank != null:
		_flank.reset()
	if _cowgirl != null:
		_cowgirl.reset()
	_facesit.reset()
	if _oral != null:
		_oral.reset()


## Clear both game holds while the body handle still answers. Without this the last palm target
## outlives the part and the next act starts under a stale hand.
func _release_all() -> void:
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


## The smack target's zone radius from her character row.
func _smack_zone_radius() -> float:
	return maxf(0.0, float(_profile.get("smack_zone_radius", SMACK_ZONE_RADIUS_M)))


## The standing smack's own values; the bed keeps the model's defaults.
func _smack_config(frame: HT.Frame) -> MODEL.SmackPresentation:
	var out := MODEL.SmackPresentation.new()
	if frame.pose_family != "standing":
		return out
	out.raise_m = C.raise_m
	out.pitch_deg = C.smack_pitch_deg
	out.height_m = C.height_m
	out.hind_m = C.hind_m
	out.raise_speed = C.raise_speed
	out.return_speed = C.return_speed
	return out
