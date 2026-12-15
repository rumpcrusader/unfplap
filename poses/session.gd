extends "types.gd".Pose
## The Act's pose part: one session per act. It owns the live pose engine, its phase and the
## operations the Act and the presentation parts need; the phase is internal and the Act only
## requests poses and reads when they settle.
##
## Update order is the engine's: the edge, the switches, the face, the events and the mods. Present
## order is the engine's too: the space, the act body, the skeleton and the sway, written after the
## game's own writers so the authored pose survives to the renderer.

const STEP := preload("res://mods/unfplap/shared/pose_step.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const ENGINE := preload("res://mods/unfplap/poses/engine.gd")
const PLACEMENT := preload("res://mods/unfplap/poses/placement.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")

## The typed handles the engine returns, reachable from the facade so a consumer imports one file.
## They stay the engine's classes; this is an alias, never a second definition.
const PoseResult := PT.PoseResult
const PoseTail := PT.PoseTail
const PoseActBody := PT.PoseActBody

## The player-bound internals the engine owns. They follow the player handle and have no separate
## retarget path; the review manifest names them so a new one is a deliberate change.
const PLAYER_PARTS: Array[String] = [
	"poses/act_body_host.gd",
	"poses/standing_anon.gd",
	"poses/missionary_anon.gd",
	"poses/anon_hip_thrust.gd",
	"poses/anon_thrust.gd",
]

## The engine's one state value, mirrored into the view: a request enters, the entrance ramp makes
## it steady, an edge returns it to steady and the fade-out returns it to none.
var _phase := PT.Phase.NONE
## The live entrance and restore spans; the pose ramp runs on the same clock, and the timer keeps
## the phase moving on a rig that is not being re-skinned that frame.
const ENTER_SECONDS := 0.1
const EXIT_SECONDS := 0.4
var _phase_left := 0.0
var _engine: ENGINE = null
var _placement: PLACEMENT = null
var _view: POSE_VIEW = null
var _mare: Node3D = null
## The typed handles the pose package reads. The Act fills the record; a standalone session keeps
## an empty one, so no Act is required to run the pose. The record is the engine's and the parts'
## one view of the Act, and the release breaks it with the rest of the graph.
var _bindings_ref: WeakRef = null
## A standalone session's own record, kept strongly; the Act's is only weakly referenced.
var _owned_bindings: BINDINGS = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null

## The one start aim the Act's Start measures; the idle default is the head's own forward.
var _look := Vector3.ZERO
var _camera_at := Vector3.INF
## The pose the act is in, kept across the engine's release so a body swap can rebuild it.
var _pose_id := ""
## The pose family the act is in, kept across a body unmount for the rebuild and the camera.
var _family := ""


func _init(mare: Node = null, bindings: Object = null, host: Node = null) -> void:
	_mare = mare as Node3D if is_instance_valid(mare) else null
	if bindings != null:
		_bindings_ref = weakref(bindings)
	else:
		_owned_bindings = BINDINGS.new()
		_bindings_ref = weakref(_owned_bindings)
	_bindings().pose = self
	_engine = ENGINE.new(_bindings(), host)
	_placement = PLACEMENT.new()
	_placement.bind(_bindings())
	_bindings().placement = _placement
	if is_instance_valid(_mare):
		_engine.bind_body(_mare)
	_view = _engine.view()


## Point the package at the Act's typed handles. The Act fills the record after every body-bound
## part exists; the pair stays the session's own, so a body swap only needs `bind_body`.
func bind(bindings: Object) -> void:
	if _bindings() == null or bindings == null:
		return
	_owned_bindings = null
	_bindings_ref = weakref(bindings)
	bindings.pose = self
	_engine.bind(bindings)
	if _placement != null:
		_placement.bind(bindings)
		bindings.placement = _placement


## The standing body sway's last world offset, or zero while no sway is installed.
func sway_offset() -> Vector3:
	return _engine.sway_offset() if _engine != null else Vector3.ZERO


## The start's one placement, called by the body session after the part graph exists.
func place() -> bool:
	return _placement.place() if _placement != null else false


## Re-solve the eye and aim for the new form, keeping the start's spot.
func refit_placement() -> bool:
	return _placement.refit() if _placement != null else false


## Give back what the placement took.
func release_placement() -> void:
	if _placement != null:
		_placement.release()


## Re-bind the posed body after a swap. The pose is rebuilt on the new skeleton by `rebuild()`.
func bind_body(mare: Node3D) -> void:
	_mare = mare if is_instance_valid(mare) else null
	_engine.bind_body(_mare)


## The one start aim the camera measured before the entrance.
func set_start(look: Vector3, camera_at: Vector3) -> void:
	_look = look
	_camera_at = camera_at


## Enter from NONE, or switch from STEADY. False while a blend is running or the request is refused.
func request(pose_id: String) -> bool:
	if pose_id.is_empty():
		return false
	if _phase == PT.Phase.NONE:
		var start := PT.PoseStart.new()
		start.pose_id = pose_id
		start.look = _look
		start.camera_at = _camera_at
		if not _engine.begin_act(start):
			return false
		_pose_id = pose_id
		_family = str(_view.family)
		_phase_left = ENTER_SECONDS
		_phase = PT.Phase.ENTERING
		return true
	if _phase == PT.Phase.STEADY:
		if pose_id == str(_view.id):
			return false
		var result: PT.PoseResult = _engine.request_pose(pose_id, "")
		if result == null or not result.ok:
			return false
		_pose_id = pose_id
		_phase = PT.Phase.TRANSITIONING
		return true
	return false


## Rebuild the live pose on a new skeleton, keeping the pose the act had; the entrance ramp is
## skipped because the act is continuing, not entering. The pose id defaults to the one the act was
## in before its release; the aim is re-measured by the caller after the swap.
func rebuild(pose_id := "", look := Vector3.ZERO, camera_at := Vector3.INF) -> bool:
	var target := pose_id if not pose_id.is_empty() else _pose_id
	if target.is_empty():
		return false
	_look = look
	_camera_at = camera_at
	var start := PT.PoseStart.new()
	start.pose_id = target
	start.look = _look
	start.camera_at = _camera_at
	if not _engine.rebuild_act(start):
		return false
	_pose_id = target
	_family = str(_view.family)
	_phase = PT.Phase.STEADY
	_view.pose_state = POSE_VIEW.STEADY
	return true


## Start the exit. False when there is no live pose; the fade settles in `update()`. A session that
## never entered has no fade and no teardown to run, so this is its one release: the Act calls
## `exit()` on every route, including a start that failed before the first request.
func exit() -> bool:
	if _phase == PT.Phase.NONE:
		_release_graph()
		return false
	if _phase == PT.Phase.EXITING:
		return false
	_engine.fade_out()
	_phase_left = EXIT_SECONDS
	_phase = PT.Phase.EXITING
	return true


## One fixed step for the Act: the engine's ordered tick, then the pose group this part owns into
## the frame's record. The hands and the presentation read the family, contact and path from the
## same step the engine just ticked.
func tick(tick: STEP) -> void:
	update(tick.dt)
	_fill_tick(tick)


func update(dt: float) -> void:
	match _phase:
		PT.Phase.NONE:
			return
		PT.Phase.ENTERING:
			_phase_left -= maxf(dt, 0.0)
			_tick(dt)
			if _phase_left <= 0.0 or _engine.entered():
				_phase = PT.Phase.STEADY
		PT.Phase.STEADY:
			_tick(dt)
		PT.Phase.TRANSITIONING:
			_tick(dt)
			if not _engine.blending():
				_pose_id = str(_view.id)
				_family = str(_view.family)
				_phase = PT.Phase.STEADY
				# The bed rig was placed for the source pose. Re-place it once on the target's
				# own eye so the camera cut resets completely instead of keeping the old base.
				if _placement != null:
					_placement.rebase_pose()
		PT.Phase.EXITING:
			_phase_left -= maxf(dt, 0.0)
			_tick(dt)
			if _phase_left <= 0.0 or _engine.exited():
				_release()


func present(_tick: STEP) -> void:
	if _phase == PT.Phase.NONE:
		return
	_engine.follow_space(str(_view.family))
	_engine.write_render_frame(_body_scale())


## The entrance or transition blend is done.
func steady() -> bool:
	return _phase == PT.Phase.STEADY


## There is no live pose; the exit has settled.
func idle() -> bool:
	return _phase == PT.Phase.NONE


func view() -> POSE_VIEW:
	return _view


## The pose family the act is in; empty before the first request.
func family() -> String:
	return _family


## The pose id the act is in, kept across a body unmount; empty before the first request.
func pose_id() -> String:
	return _pose_id


## Remove the old body's pose claims without the final clear: a body swap rebuilds on the new body.
## The pose id, the family and the engine survive; the bone snapshot is cleared for the new one.
func unmount_body() -> void:
	if _engine == null:
		return
	_engine.unmount_body()
	if _phase != PT.Phase.NONE:
		_view.pose_state = POSE_VIEW.IDLE
	_phase = PT.Phase.NONE


## Re-begin the mouth or face contact drivers after the new stage points exist.
func rebind_contacts(view: POSE_VIEW) -> void:
	if _engine != null:
		_engine.rebind_contacts(view)


## The standing tail consumers move; a released pose's handle is a no-op.
func tail() -> PT.PoseTail:
	return _engine.tail()


## The act's own Anon body; a released pose's handle reports not live.
func act_body() -> PT.PoseActBody:
	return _engine.act_body()


## The asset and rig verdicts the scene gate reads.
func readiness() -> PT.PoseReadiness:
	return _engine.readiness()


## The debug rows the Show data action reads.
func debug_diagnostics() -> PT.PoseDiagnostics:
	return _engine.debug_diagnostics()


## One authored edge request, answered with a verdict; a refusal changes nothing at all. An accepted
## edge moves the session into its transition phase exactly like `request()` does, so the published
## pose id and family follow the engine instead of staying on the source row.
func request_pose(target_id: String, consent := "") -> PT.PoseResult:
	if _phase != PT.Phase.STEADY:
		return PT.PoseResult.make("bad_phase", "the pose is not steady")
	if target_id == str(_view.id):
		return PT.PoseResult.make("same", "the pose is already live")
	var result: PT.PoseResult = _engine.request_pose(target_id, consent)
	if result != null and result.ok:
		_pose_id = target_id
		_phase = PT.Phase.TRANSITIONING
	return result



## Snapshot before the act changes her posture or the pose writes bones.
func snapshot_bones() -> void:
	_engine.snapshot_bones()


## Put every pony bone back before the game's animation re-poses her.
func restore_bones() -> void:
	_engine.restore_bones()


## The render-time pose write alone, for a caller that already followed the space this frame.
func write_render_frame(body_scale: float) -> void:
	_engine.write_render_frame(body_scale)


## The live pose frame the camera and hands read: the bed frame or the ground frame.
func follow_space(family: String) -> void:
	_engine.follow_space(family)


## The standing glance's head throw-back; a released pose takes no write.
func set_head_back(value: float) -> void:
	_engine.set_head_back(value)


## Aim the live pose's look point and climax weight for this rendered frame.
func aim_look(point: Vector3, climaxing: bool) -> void:
	_engine.aim_look(point, climaxing)


## One thrust's ear flick; a released pose or a disabled feature ignores it.
func trigger_ear_twitch(impact: float) -> void:
	_engine.trigger_ear_twitch(impact)


## The authored stance's neck midpoint, for the start's one aim measurement.
func stance_neck_point() -> Vector3:
	return _engine.stance_neck_point()


## A rebuilt pose starts settled; a fresh entrance keeps its ramp.
func settle() -> void:
	_engine.settle()


## The restore's fade: release the live pose weight and the standing tail toward zero.
func fade_out() -> void:
	_engine.fade_out()


## One live settings edit: refresh the live config, the running edge and the modifiers.
func apply_live_settings() -> void:
	_engine.apply_live_settings()


## Re-read the live pose's authored asset, or a candidate's, in place.
func debug_reload_authored(candidate: String = "") -> String:
	return _engine.debug_reload_authored(candidate)


## Release the mouth contact while the oral turn continues.
func release_mouth_contact() -> void:
	_engine.release_mouth_contact()


## One pose-change fan-out: the modifier profile and the act-body channel. Idempotent.
func pose_changed() -> void:
	_engine.pose_changed()


## The pose-scope start step of the one teardown: the rig-check cache, the face driver, the tail lay
## and the bed and ground frames, keeping the pose node, the modifiers, the config and the view.
func leave_pose_start() -> void:
	_engine.leave_pose_start()


## The pose-scope body step of the one teardown: the live-installed extra modifiers.
func leave_pose_body() -> void:
	_engine.leave_pose_body()


## The final pose clear. Safe to repeat; a pose change never calls it. The abort's flush route
## reaches the final clear without the settled exit, so the graph break happens here too.
func release_pose() -> void:
	_engine.release_pose()
	_release_graph()


## One fixed step: the engine's ordered tick. The space follow belongs to `present()`, which runs it
## before the pose write.
func _tick(dt: float) -> void:
	_engine.tick(dt)


## The frame's pose group, written from the read model this part owns. The view is the one object
## `view()` hands a consumer, so the record points at it rather than copying it.
func _fill_tick(tick: STEP) -> void:
	tick.pose_view = _view
	if _view == null:
		return
	tick.pose_id = _view.id
	tick.pose_family = _view.family
	tick.pose_contact = _view.contact_kind
	tick.pose_path = str(_view.hands.get("path", ""))
	tick.pose_state = _view.pose_state
	tick.pose_weight = _view.weight


## The settled exit: the pose-scope steps, the final clear and the bone snapshot restore, in the
## order the one teardown built them, then the break that lets the session go.
func _release() -> void:
	_engine.leave_pose_start()
	_engine.leave_pose_body()
	_engine.release_pose()
	_engine.restore_bones()
	_release_graph()
	_phase = PT.Phase.NONE


## The one break of the engine's part graph, after the teardown has returned every bone and freed
## every node. The engine stays reachable so a late facade call reads an inert pose; a second call
## changes nothing.
func _release_graph() -> void:
	var bindings := _bindings()
	if bindings != null and bindings.pose == self:
		bindings.pose = null
	_owned_bindings = null
	_bindings_ref = null
	if _placement != null:
		_placement.release()
	_placement = null
	if _engine == null:
		return
	_engine.release()


func _body_scale() -> float:
	if not is_instance_valid(_mare):
		return 1.0
	var value: Variant = _mare.get("body_scale")
	return float(value) if value != null else 1.0
