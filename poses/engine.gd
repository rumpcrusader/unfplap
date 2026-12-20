extends RefCounted
## The pose engine: the live pose and its space, the skeleton write, the act body, the teardown and
## the pose diagnostics. This is the private implementation behind `poses/session.gd`; the Act
## never holds it and never sees its phase.

const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const POSE := preload("res://mods/unfplap/poses/skeleton_pose.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const POSE_SPEC := preload("res://mods/unfplap/poses/pose_spec.gd")
const DIAG := preload("res://mods/unfplap/poses/diagnostics.gd")
const MODIFIERS := preload("res://mods/unfplap/poses/modifiers.gd")
const ACT_BODY_HOST := preload("res://mods/unfplap/poses/act_body_host.gd")
const ASSETS := preload("res://mods/unfplap/poses/assets.gd")
const SPACE := preload("res://mods/unfplap/poses/space.gd")
const TRANSITION_SPEC := preload("res://mods/unfplap/poses/transition_spec.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const POSE_STATE := preload("res://mods/unfplap/poses/pose_state.gd")
const ORAL_TURN := preload("res://mods/unfplap/poses/oral_turn.gd")
const FACE_CONTACT := preload("res://mods/unfplap/poses/face_contact.gd")
const STANDING_ANON := preload("res://mods/unfplap/poses/standing_anon.gd")
const SPECS := preload("res://mods/unfplap/poses/definitions.gd")
const REGISTRY := preload("res://mods/unfplap/poses/registry.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The act's live view fields.
## True between a successful `begin()` and `release_pose()`. The Act keeps one part per act.
var _started := false
## True once the part graph is broken: every part has let go of this engine and the session, so a
## facade call that arrives after the teardown stays an inert no-op instead of a reach-in.
var _released := false
## True while the Act is past its entrance; the edge request's phase gate reads it.

## The live pose config, one object shared by the view and the evaluator.
var _pose_config: Dictionary = {}
## The satisfaction-scaled breath phase. It advances on the pose's own tick, so a changing rate
## changes frequency without jumping the sine.
var _breath_clock := 0.0
## The standing tail handle consumers move; it no-ops while no tail is installed.
var _tail_handle: PT.PoseTail = null
## The act-body handle consumers read; it reports nothing while no body is installed.
var _act_body_handle: PT.PoseActBody = null
## The verdict and diagnostic handles; each owns the cache it fills.
var _readiness: PT.PoseReadiness = null
## The diagnostics module the handle forwards to.
var _diag: DIAG = null
var _diagnostics: PT.PoseDiagnostics = null
## The one pose read model for the act, and the registry that validates the static spec table.
var _view: POSE_VIEW
var _registry: REGISTRY

## The live state-machine value; the view mirrors it. `begin()` enters `ENTERING`, settles `STEADY`,
## a request enters `TRANSITIONING` and `release_pose()` exits through `EXITING` to `IDLE`.
var _state := POSE_VIEW.IDLE
## The running edge, or null. A release aborts it without an act exit.
var _run: POSE_STATE.Run = null
var _from_id := ""
var _target_id := ""
var _target_spec: POSE_SPEC = null
## The target's pose block snapshot, the view's `to_config`.
var _target_config: Dictionary = {}
## The authored asset on each side of the live edge, or the live pose's asset outside one; the
## target side is cached at request and adopted on completion.
var _from_asset: AUTHORED = null
var _target_asset: AUTHORED = null

## The pose modifier and the extra scene modifiers the act installs.
var _pose_node: POSE = null
## The tail, its lay, the sways and the ear twitch, with their profile table.
var _mods: MODIFIERS = null
## The standing oral actor/frame turn the session owns. It preloads no scene and reads the pose
## bindings; the edge weight drives it.
var _oral_turn: ORAL_TURN
## The bed face-sit contact driver. The contact switch to `face` begins it and the reverse switch
## or the one act exit restores it; it never ends the act.
var _face_driver: FACE_CONTACT
## A face-sit edge completed after the contact switch captured its mid-blend pair; the next tick
## re-captures from the settled target pose.
var _face_rebegin := false
## The act's own Anon body on the `act_body` specs, or null on the player-body specs; its channel,
## install and placement live in `poses/act_body_host.gd`.
var _act_body_host: ACT_BODY_HOST = null
## The camera position the standing tail chooses its side against, from the begin's start values.
var _tail_anchor := Vector3.INF

## The live bed or ground space and its follow.
var _space: SPACE = null


## The pose's spec/asset resolution and reload.
var _assets: ASSETS = null

## The pony's pre-act bone snapshot.
var _saved_bones: Array[Transform3D] = []
var _saved_hair: Array[Transform3D] = []
var _saved_skeleton: Skeleton3D
var _saved_hair_skeleton: Skeleton3D

## The skeleton whose modifier pass the act drives itself, the callback mode and physics order it
## ran before the pose took it over and whether they are saved. The act advances it once per
## displayed frame, after every writer, so the pose and the sway run once instead of the skeleton
## also running a pass of its own and a second dirty pass behind the render write.
var _skeleton_update: Skeleton3D = null
var _skeleton_update_mode := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
var _skeleton_physics_priority := 0
var _skeleton_update_saved := false
## The presentation-settle bone indices, resolved once per skeleton.
var _settle_skeleton_id := 0
var _settle_hips := -1
var _settle_neck := -1
var _settle_upper_l := -1
var _settle_upper_r := -1
## The rendered frame whose one skeleton advance is already queued. Godot accumulates the delta and
## runs the modifier pass in its deferred update, so a second advance in the same frame would move
## the pose ramp and the sway twice.
var _advanced_frame := -1

## The Act's typed handles and scene values, filled once after the body-bound parts exist. The
## engine keeps no other way back to the Act: a null handle is the part this act does not run. The
## record is held weakly, so the engine never keeps the act graph alive after the node is freed.
var _bindings_ref: WeakRef = null


## The Act's typed handles, or null outside an act and after the release.
func _bindings() -> BINDINGS:
	return _bindings_ref.get_ref() as BINDINGS if _bindings_ref != null else null

## The body this engine poses. The act part hands it the pair it owns, so a body swap re-binds
## here instead of writing through the bindings.
var _body: Node3D = null


func _init(bindings: BINDINGS = null, host: Node = null) -> void:
	_bindings_ref = weakref(bindings) if bindings != null else null
	_view = POSE_VIEW.new()
	_registry = REGISTRY.new()
	_oral_turn = ORAL_TURN.new()
	_face_driver = FACE_CONTACT.new()
	_mods = MODIFIERS.new(self)
	_mods.set_profiles(SPECS.MODIFIER_PROFILES)
	_act_body_host = ACT_BODY_HOST.new(self, host)
	_assets = ASSETS.new(self)
	_space = SPACE.new(self)
	_tail_handle = PT.PoseTail.new(_mods)
	_act_body_handle = PT.PoseActBody.new(_act_body_host)
	_readiness = PT.PoseReadiness.new(self, _assets)
	_bind_oral()
	_bind_face()


## Point the engine at the Act's typed handles. The Act calls it once every part exists.
func bind(bindings: BINDINGS) -> void:
	if _released or bindings == null:
		return
	_bindings_ref = weakref(bindings)
	_bind_oral()
	_bind_face()


## The standing body sway's last world offset, through the installed modifier.
func sway_offset() -> Vector3:
	return _mods.sway_offset() if _mods != null else Vector3.ZERO


## The body this engine poses. The pose session binds it on construction and again on every body
## swap, so the engine never reads the handle.
func bind_body(body: Node3D) -> void:
	if _released:
		return
	_body = body


## The bound body, or null before the bind and after it is freed.
func _pony() -> Node3D:
	return _body if is_instance_valid(_body) else null


## The act's stable id, or "" outside an act.
func _pony_id() -> String:
	return _bindings().mare_id if _bindings() != null else ""


## Push the live per-tick pose values onto the pose node before it writes. The view stays the
## authority; the pose node only carries the values the overlay reads. Steady values skip the
## property write and the diagnostics read the debug lean directly when asked.
func _sync_pose_live(satisfaction: float = NAN, bindings: BINDINGS = null) -> void:
	if not is_instance_valid(_pose_node):
		return
	var contact := str(_view.contact_kind)
	if _pose_node.contact_kind != contact:
		_pose_node.contact_kind = contact
	var glance := float(_view.glance_turn)
	if _pose_node.glance_turn != glance:
		_pose_node.glance_turn = glance
	var kiss := float(_view.kiss_amount)
	if _pose_node.kiss_amount != kiss:
		_pose_node.kiss_amount = kiss
	var level := satisfaction if not is_nan(satisfaction) else _satisfaction_level(bindings)
	if _pose_node.satisfaction != level:
		_pose_node.satisfaction = level
	if _pose_node.breath_clock != _breath_clock:
		_pose_node.breath_clock = _breath_clock


## The live meter as a 0..1 share, or zero before the readiness part exists.
func _satisfaction_level(bindings: BINDINGS = null) -> float:
	var live := bindings if bindings != null else _bindings()
	if live == null or live.readiness == null:
		return 0.0
	return live.readiness.satisfaction_level()


## The entrance ramp has settled, so the pose is fully applied.
func entered() -> bool:
	return _started and (not is_instance_valid(_pose_node) or _pose_node.amount >= 0.999)


## The fade-out has settled, so the pose can be released without a visible cut.
func exited() -> bool:
	return not _started or not is_instance_valid(_pose_node) or _pose_node.amount <= 0.001


## True while an authored edge is running.
func blending() -> bool:
	return _run != null


## The standing tail consumers move; a released pose's handle is a no-op.
func tail() -> PT.PoseTail:
	return _tail_handle


## The act's own Anon body; a released pose's handle reports not live.
func act_body() -> PT.PoseActBody:
	return _act_body_handle


## The asset and rig verdicts the scene gate reads.
func readiness() -> PT.PoseReadiness:
	return _readiness


## The debug rows the Show data action reads; the module and handle are built on the first read.
func debug_diagnostics() -> PT.PoseDiagnostics:
	if _diagnostics == null and not _released:
		_diag = DIAG.new(self, _assets, _space)
		_diagnostics = PT.PoseDiagnostics.new(_diag)
	return _diagnostics


## The one pose read model the act view carries. `begin()` fills it and `release_pose()` clears it;
## the object is never re-created, so a consumer can keep the reference for the act.
func view() -> POSE_VIEW:
	return _view


## Build the pose for a fresh act from its start values. A live pose or a pony with no body skeleton
## returns false with nothing installed; the started flag only follows an install.
func begin_act(start: PT.PoseStart) -> bool:
	return _begin(start)


## Rebuild the live pose on a new skeleton, keeping the pose the act had; the start ramp is skipped
## because the act is continuing, not entering.
func rebuild_act(start: PT.PoseStart) -> bool:
	if not begin_act(start):
		return false
	settle()
	return true


func _begin(start: PT.PoseStart) -> bool:
	if _released:
		return false
	if _started:
		return false
	if start == null:
		return false
	var pony := _pony()
	var skeleton: Variant = pony.get("skeleton") if is_instance_valid(pony) else null
	if not skeleton is Skeleton3D:
		return false
	# A fresh act starts with no edge and no target snapshot; a failed begin never gets here.
	_abort_target()
	_oral_turn.reset()
	_face_driver.reset()
	_face_rebegin = false
	_state = POSE_STATE.next(_state, "begin")
	var start_id := start.pose_id
	var bed: Variant = _bindings().request.bed if _bindings() != null and _bindings().request != null else null
	_pose_node = POSE.new()
	_pose_node.name = "UnfplapPose"
	_pose_node.mare = pony
	_pose_node.body = _bindings().body if _bindings() != null else null
	# Fill the view first: the active settings group, not the act's start id, drives the live config.
	# The sync merges in place, so the modifier, the view and the runtime share one object.
	var start_spec: Variant = _registry.spec(start_id)
	_fill_view(start_spec)
	_view.contact_kind = _spec_contact_kind(start_spec)
	_sync_live_config()
	_pose_node.pose_config = _pose_config
	# Resolve the start asset before the evaluator pair: the same instance is the live rendered
	# asset and both sides of a pose that starts settled.
	var start_asset: AUTHORED = _assets.asset_for_spec(start_spec)
	if start_asset != null and start_asset.available \
			and start_asset.usable(str(_view.frame)):
		_pose_node.authored = start_asset
	_from_asset = _pose_node.authored
	_target_asset = _from_asset
	_assets.sync_view_asset()
	_pose_node.set_pose(_assets.effective_driver(start_spec), _assets.effective_driver(start_spec),
		_assets.effective_delta(start_spec), _assets.effective_delta(start_spec), _pose_config, _pose_config,
		_from_asset, _target_asset)
	_pose_node.set_weight(1.0)
	_pose_node.look_point = start.look
	_pose_node.amount = 0.0
	_pose_node.target_amount = 1.0
	_space.begin(bed, pony)
	if str(_view.frame) != "bed":
		_pose_node.size_name = C.pony_size
	# The game's affection, filly and head modifiers run at the default priority; the pose must
	# follow them so the authored neck and the face link win. The hand scale (10) and tails (20)
	# stay after the pose.
	_pose_node.process_priority = 5
	(skeleton as Skeleton3D).add_child(_pose_node)
	_drive_skeleton(skeleton as Skeleton3D)
	var family := str(_view.family)
	if family == "bed":
		_mods.install_prone_sway(skeleton)
	elif family == "standing":
		_mods.install_body_sway(skeleton)
		if _feature("thrust_ear_twitch"):
			_mods.install_ear_twitch()
		if _bindings() != null and _bindings().camera != null:
			if _bindings().camera.standing_anon != null:
				_bindings().camera.standing_anon.remove()
			_bindings().camera.standing_anon = STANDING_ANON.new(_bindings())
	_started = true
	if family == "bed":
		_mods.install_tail_lay()
	_state = POSE_STATE.next(_state, "entered")
	_view.pose_state = _state
	if family == "standing":
		_tail_anchor = start.camera_at
		_mods.install_tail()
	# The pose boundary: whatever the previous act or pose left in the camera, the face, the
	# hands, the anatomy trim and the pose node starts clean from this row.
	_reset_pose_scope()
	# A row whose base contact is already `face` starts the live mouth follow here, only to capture
	# the residual: the authored asset is already on the bed.
	if str(_view.contact_kind) == "face":
		_begin_face_contact()
		_face_tick(0.0)
	# The start's own install: the fan-out is the one edge that reaches the act body, and a fresh
	# start has no later edge to wait for. Idempotent, so the swap and the settings paths still fan
	# out on their own.
	_fan_out(true)
	return true


## The pose-scope reset: every runtime owner the target row does not define starts clean at a fresh
## begin and again at the target cut. The edge keeps the source state until then; only the row's
## profiles and the config cross the boundary.
func _reset_pose_scope() -> void:
	_view.contact_target = Vector3.INF
	_view.from_contact_kind = "none"
	_view.facing = Basis.IDENTITY
	_view.facing_amount = 0.0
	_view.glance_turn = 0.0
	_view.glance_face = 0.0
	_view.kiss_amount = 0.0
	_face_rebegin = false
	if _face_driver != null:
		_face_driver.reset()
	if is_instance_valid(_pose_node):
		_pose_node.contact_offset = Vector3.ZERO
		_pose_node.head_back = 0.0
		_pose_node.glance_turn = 0.0
	var bindings := _bindings()
	if bindings == null:
		return
	if bindings.camera != null:
		bindings.camera.pose_changed(_view)
		bindings.camera.reset_lean_state()
		bindings.camera.reset_shot()
		if bindings.camera.view != null:
			bindings.camera.view.reset_pose_scope()
	if bindings.anatomy_stage != null:
		bindings.anatomy_stage.pose(_view)


func _fill_view(spec: POSE_SPEC) -> void:
	if spec == null:
		_view.clear()
		return
	_view.fill(spec, _pose_config)


## The spec row's base contact kind (`opening` for standing and missionary, `mouth` for the
## internal oral pose). An edge switch overrides it while it runs; completion settles it here.
func _spec_contact_kind(spec: POSE_SPEC) -> String:
	if spec == null:
		return "none"
	var value: Variant = spec.contact
	return str((value as Dictionary).get("kind", "none")) if value is Dictionary else "none"


## Point the turn at the pose bindings; the driver reads the live mouth, opening and kiss from it.
func _bind_oral() -> void:
	if _oral_turn == null:
		_oral_turn = ORAL_TURN.new()
	_oral_turn.bind(_bindings())


## Bind the face driver to the pose bindings; the anatomy bridge stays behind that handle.
func _bind_face() -> void:
	if _face_driver == null:
		_face_driver = FACE_CONTACT.new()
	_face_driver.bind(_bindings())


## True for the authored oral pair in either direction.
func _oral_pair(from_id: String, to_id: String) -> bool:
	return (from_id == CATALOG.STANDING and to_id == CATALOG.STANDING_ORAL) \
		or (from_id == CATALOG.STANDING_ORAL and to_id == CATALOG.STANDING)


## One authored edge request, answered with `PoseResult`; a refusal changes nothing at all.
func request_pose(target_id: String, consent := "") -> PT.PoseResult:
	if _released:
		return PT.PoseResult.make("bad_phase", "the pose is released")
	var from_id := str(_view.id)
	var target_spec: POSE_SPEC = _registry.spec(target_id)
	var edge_id := from_id + "__" + target_id
	var edge: TRANSITION_SPEC = _registry.edge(edge_id)
	var forms := _request_forms()
	var views := _request_views()
	var checks := _request_checks(target_spec, edge, consent, forms, views)
	var code := POSE_STATE.request_code(_state, from_id, target_id, edge != null, checks)
	if code != "ok":
		return PT.PoseResult.make(code, _reason(code, target_id))
	# The bed face-sit is a live arrangement: its provider must exist before the edge starts.
	if _spec_contact_kind(target_spec) == "face":
		var face_reason := _face_ready()
		if not face_reason.is_empty():
			return PT.PoseResult.make("refused", face_reason)
	var run: POSE_STATE.Run = POSE_STATE.start_edge(edge.data, from_id, target_id)
	if run == null:
		return PT.PoseResult.make("missing_asset", "the edge did not start")
	# Cache the target by settings group, so a row with no blocks of its own (`standing_oral`) still
	# gets the standing pose and presentation.
	_from_id = from_id
	_target_id = target_id
	_target_spec = target_spec
	var group := str(target_spec.settings_group)
	_target_config = _config_for_group(group)
	_target_asset = _assets.asset_for_spec(target_spec)
	_from_asset = _assets.live_asset()
	if _from_asset == null:
		_from_asset = _assets.asset_for_spec(_registry.spec(from_id))
	_run = run
	_state = POSE_STATE.next(_state, "request")
	_fill_transition_view()
	var from_spec: POSE_SPEC = _registry.spec(_from_id)
	_pose_node.set_pose(_assets.effective_driver(from_spec), _assets.effective_driver(_target_spec),
		_assets.effective_delta(from_spec), _assets.effective_delta(_target_spec),
		_pose_config, _target_config, _from_asset, _target_asset)
	_pose_node.set_weight(_run.weight)
	# The edge owns the Anon channel from its first tick: the act body starts the blend off the
	# source profile and eases the target share in. A pure pose toggle otherwise leaves the body on
	# the source profile until a settings edit fans out.
	_act_body_host.apply_channel(_view)
	if _oral_pair(from_id, target_id):
		_oral_turn.begin(target_id == CATALOG.STANDING_ORAL, _view)
	return PT.PoseResult.make("ok")


## The player's live form.
func _request_forms() -> Array[String]:
	var forms: Array[String] = []
	forms.append("pony" if _player_pony() else "human")
	return forms


## The live display.
func _request_views() -> Array[String]:
	var views: Array[String] = []
	views.append("vr" if _headset_view() else "desktop")
	return views


## Why the bed face-sit cannot start right now, or "" when it can: the anatomy master, the live act
## body and the anatomy bridge, and no running kiss.
func _face_ready() -> String:
	if not C.anatomy_mode != "never" or _act_body_host.node() == null:
		return "the anatomy is not available"
	var anatomy_body: Variant = act_body() if _bindings() != null else null
	if anatomy_body == null or not bool(anatomy_body.live()):
		return "the anatomy is not available"
	return ""


func _player_pony() -> bool:
	return _bindings() != null and _bindings().player != null and _bindings().player.is_pony()


func _headset_view() -> bool:
	return WORLD.headset_view()


## The target spec and the edge requirements against the request record, in the order
## `pose_state.request_code()` reports them. A missing flag passes.
func _request_checks(target_spec: POSE_SPEC, edge: TRANSITION_SPEC, consent: String,
		forms: Array[String], views: Array[String]) -> Dictionary:
	var requires: Dictionary = {}
	if edge != null:
		requires = edge.requires
	var form_ok := false
	var view_ok := false
	var asset_ok := false
	if target_spec != null:
		form_ok = _intersects(target_spec.forms, forms)
		view_ok = _intersects(target_spec.views, views)
		asset_ok = not str(target_spec.delta).is_empty() \
				or not str(target_spec.driver).is_empty()
	var wanted_forms: Variant = requires.get("forms", [])
	if form_ok and wanted_forms is Array and not (wanted_forms as Array).is_empty():
		form_ok = _intersects(wanted_forms as Array, forms)
	var wanted_views: Variant = requires.get("views", [])
	if view_ok and wanted_views is Array and not (wanted_views as Array).is_empty():
		view_ok = _intersects(wanted_views as Array, views)
	var features_ok := true
	var wanted_features: Variant = requires.get("features", [])
	if wanted_features is Array:
		for name_value: Variant in wanted_features as Array:
			if not _feature(str(name_value)):
				features_ok = false
				break
	var wanted_consent := str(requires.get("consent", ""))
	var consent_ok := wanted_consent.is_empty() or consent == wanted_consent
	return {
		"form_ok": form_ok,
		"view_ok": view_ok,
		"features_ok": features_ok,
		"consent_ok": consent_ok,
		"asset_ok": asset_ok,
		"locked": false,
	}


func _intersects(declared: Array, live: Array[String]) -> bool:
	for value: Variant in declared:
		if str(value) in live:
			return true
	return false


func _reason(code: String, target_id: String) -> String:
	match code:
		"same":
			return "already %s" % target_id
		"bad_phase":
			return "the act is not active"
		"busy":
			return "a transition is running"
		"not_steady":
			return "the pose is not steady"
		"no_edge":
			return "no edge to %s" % target_id
		"unsupported_form":
			return "the form is not supported"
		"unsupported_view":
			return "the view is not supported"
		"refused":
			return "a requirement is not met"
		"missing_asset":
			return "the target has no pose asset"
		"locked":
			return "the pose is locked"
	return ""


## The transition view: target identity and profiles from `fill()`, the from/to sides and the live
## edge clock. The live config is the from side and the target snapshot the to side.
func _fill_transition_view() -> void:
	var from_contact := str(_view.contact_kind)
	_view.fill(_target_spec, _pose_config)
	# The edge holds the source camera block, shot asset and contact rule; only the cut adopts
	# the target camera. Without the source contact, a face-sit edge would flip its camera path
	# before the pose itself cut.
	_view.from_contact_kind = from_contact
	var from_spec: POSE_SPEC = _registry.spec(_from_id)
	if from_spec != null:
		_view.camera = from_spec.camera
	_view.to_camera = _target_spec.camera
	_view.from_id = _from_id
	_view.to_id = _target_id
	_view.from_config = _pose_config
	_view.to_config = _target_config
	_view.edge_id = _run.id
	_view.edge_t = _run.t
	_view.weight = _run.weight
	_view.pose_state = _state


## Advance the live edge, apply its switches and events, then settle the view; a no-op outside an
## edge. The oral turn follows the same weight, so the frame write and the blend are one frame.
func tick(delta: float) -> void:
	if _released:
		return
	var bindings := _bindings()
	var satisfaction := _satisfaction_level(bindings)
	_breath_clock += maxf(delta, 0.0) * MOTION.breath_scales(satisfaction).x
	_sync_pose_live(satisfaction, bindings)
	var oral_active := _oral_turn.active
	if oral_active and bindings != null and bindings.input != null:
		var auto: Variant = bindings.input.auto_readout()
		_oral_turn.pace = auto.pace if auto != null else 0.0
	if _run == null:
		if oral_active:
			_oral_turn.tick(maxf(delta, 0.0), _view, 1.0)
		_face_tick(delta)
		return
	_run.tick(maxf(delta, 0.0))
	_view.edge_t = _run.t
	_view.weight = _run.weight
	if is_instance_valid(_pose_node):
		_pose_node.set_weight(_view.weight)
	# The Anon channel follows the edge weight every tick, so his pelvis hands the stroke over to
	# the rider smoothly instead of jumping when the edge settles.
	_act_body_host.apply_channel(_view)
	if oral_active:
		_oral_turn.tick(maxf(delta, 0.0), _view, _view.weight)
	_absorb_switches()
	_face_tick(delta)
	_absorb_events()
	if not _run.complete():
		return
	# Capture the target pair before the target snapshot is dropped, adopt its config into the live
	# object, then settle the evaluator on that pose and its authored asset.
	var completed_target := _target_id
	var completed_driver := _assets.effective_driver(_target_spec)
	var completed_delta := _assets.effective_delta(_target_spec)
	var completed_asset: AUTHORED = _target_asset
	var completed_camera: Dictionary = _target_spec.camera
	_adopt_target_config()
	if is_instance_valid(_pose_node):
		_pose_node.authored = completed_asset
		_pose_node.from_authored = completed_asset
		_pose_node.to_authored = completed_asset
		_pose_node.set_pose(completed_driver, completed_driver, completed_delta,
			completed_delta, _pose_config, _pose_config, completed_asset, completed_asset)
		_pose_node.set_weight(1.0)
		_pose_node.pose_config = _pose_config
	_from_asset = completed_asset
	_assets.sync_view_asset()
	_act_body_host.sync_assets(completed_asset)
	_state = POSE_STATE.next(_state, "complete")
	_view.pose_state = _state
	_view.contact_kind = _spec_contact_kind(_target_spec)
	_face_rebegin = _view.contact_kind == "face"
	_view.from_id = _view.id
	_view.to_id = _view.id
	_view.from_config = _pose_config
	_view.to_config = _pose_config
	_view.edge_id = ""
	_view.edge_t = 0.0
	_view.weight = 1.0
	_view.camera = completed_camera
	_view.to_camera = completed_camera
	# The forward edge keeps the turn; the reverse edge returns the captured root and facing and
	# erases the oral keys once. Both run before the target snapshot is dropped.
	if completed_target == CATALOG.STANDING:
		_oral_turn.restore(_view)
	_abort_target()
	# The edge is settled on its target: every source-owned runtime value is dropped, then the
	# target's profile and the act-body channel install fresh. The source owner must not survive
	# into the new pose, and the target owner (the cowgirl ride) must exist before the next steady
	# frame.
	_reset_pose_scope()
	_face_rebegin = _view.contact_kind == "face"
	_fan_out(true)


## Drain the switches that fired since the last tick: the contact channel moves the view's contact,
## and the audio channel names the speech profile.
func _absorb_switches() -> void:
	for name_value: Variant in _run.switches():
		var name := str(name_value)
		var target := _switch_target(name)
		if name == "contact":
			_apply_contact_switch(target)


## Point the view's contact at the authored kind. Leaving the mouth releases the viseme, so a
## reverse edge cannot leave the open mouth behind while the body eases back.
func _apply_contact_switch(kind: String) -> void:
	if kind.is_empty():
		return
	var previous := str(_view.contact_kind)
	_view.contact_kind = kind
	_face_rebegin = false
	if kind == "face":
		_begin_face_contact()
	elif previous == "face":
		if is_instance_valid(_pose_node):
			_face_driver.restore(_view, _pose_node)
		else:
			_face_driver.reset()
	if kind != "mouth":
		_write_viseme("")


## Release the mouth contact while the turn continues: the afterglow holds the turned frame and neck
## pose as the part returns to the opening, and no close window opens.
func release_mouth_contact() -> void:
	if _released or str(_view.contact_kind) != "mouth":
		return
	_apply_contact_switch(str(_spec_contact_kind(_registry.spec(CATALOG.STANDING))))
	_oral_turn.release_contact(_view)


## The one face-contact begin: the pose node drops its last residual first, then the driver captures
## the live mouth/opening. A missing provider leaves the authored pose in place.
func _begin_face_contact(target_view: POSE_VIEW = null) -> void:
	if _face_driver == null or _space == null:
		return
	var view: POSE_VIEW = target_view if target_view != null else _view
	if is_instance_valid(_pose_node):
		_pose_node.contact_offset = Vector3.ZERO
	_face_rebegin = false
	_face_driver.begin(view, _space.frame(view))


## Whether the live face contact may move her root. A row that keeps `follow: false` holds the
## authored seat; the internal face-sit follows the live mouth so her opening stays on it.
func _face_follows() -> bool:
	return bool(_view.contact.get("follow", true))


## Advance the face driver from the live mouth: it writes the pose node's frame-space offset and
## the view's contact target, is a no-op outside a face contact, and allocates nothing.
func _face_tick(delta: float) -> void:
	if _face_driver == null or str(_view.contact_kind) != "face":
		_face_rebegin = false
		return
	if not is_instance_valid(_pose_node):
		return
	if not _face_follows():
		_pose_node.contact_offset = Vector3.ZERO
		_face_rebegin = false
		return
	if _face_rebegin:
		_begin_face_contact()
	_face_driver.tick(maxf(delta, 0.0), _view, _space.frame(_view), _pose_node)


func _switch_target(channel: String) -> String:
	var channels_value: Variant = _run.edge.get("channels", {})
	if not channels_value is Dictionary:
		return ""
	var channel_value: Variant = (channels_value as Dictionary).get(channel)
	if not channel_value is Dictionary:
		return ""
	var channel_data := channel_value as Dictionary
	for key: String in ["set", "profile", "to"]:
		var value := str(channel_data.get(key, ""))
		if not value.is_empty():
			return value
	return ""


## Drain the edge events that fired since the last tick. `speech_stop` and `viseme` are the oral
## edges' own actions. The arrays are the run's own and are not copied.
func _absorb_events() -> void:
	for event_value: Variant in _run.events():
		if not event_value is Dictionary:
			continue
		var event := event_value as Dictionary
		var kind := str(event.get("kind", ""))
		match kind:
			"speech_stop":
				_stop_speech()
			"viseme":
				_write_viseme(str(event.get("value", "")))


## The oral edge's speech stop: the shared turn ends, then her own voice and the held mouth. Her
## body face owns the held shape, so the viseme comes back after the stop.
func _stop_speech() -> void:
	var bindings := _bindings()
	if bindings == null:
		return
	if bindings.dialogue != null and bindings.request != null:
		bindings.dialogue.end_act(bindings.request.event_id, false)
		bindings.dialogue.stop_oral_turn(bindings.mare_id)
	if bindings.body == null or not bindings.body.live():
		return
	if not bindings.body.speaking():
		return
	bindings.body.stop_speaking()
	var face_view := bindings.body.face()
	if face_view != null:
		face_view.hold_viseme()


## One authored oral viseme on her mouth rig; the empty letter releases it.
func _write_viseme(letter: String) -> void:
	var bindings := _bindings()
	if bindings == null or bindings.body == null:
		return
	var face_view := bindings.body.face()
	if face_view == null:
		return
	if letter.is_empty():
		face_view.clear_viseme()
	else:
		face_view.set_viseme(letter)


## Whether the active control set and the live edge lock allow this command. `end` is reserved and
## always allowed. It reports; it does not execute the command.
func apply_live_settings() -> void:
	if not _started:
		return
	_sync_live_config()
	if _target_spec != null:
		var fresh := _config_for_group(str(_target_spec.settings_group))
		_target_config.clear()
		_target_config.merge(fresh, true)
		_oral_turn.write_config(_view)
	pose_changed()
	_act_body_host.refresh_palm()


## Drop the target snapshot and the running edge without touching the live pose or the view.
func _abort_target() -> void:
	_run = null
	_from_id = ""
	_target_id = ""
	_target_spec = null
	_target_config.clear()
	_target_asset = null


## Adopt the target's settings into the live config in place, so the view, the pose node and the
## evaluator all see the target through the same alias object. The caller then drops the snapshot.
func _adopt_target_config() -> void:
	if _target_spec == null or is_same(_target_config, _pose_config):
		return
	_pose_config.clear()
	_pose_config.merge(_target_config, true)
	if is_instance_valid(_pose_node):
		_pose_node.pose_config = _pose_config


## The pose block for a settings group, copied so a transition snapshot can be cleared without
## touching the character's stored block. Standing folds in its typed chin, neck and tail settings;
## other groups use the copied live block unchanged.
func _config_for_group(group: String) -> Dictionary:
	var record := C.char(_pony_id())
	var block: Variant = record.poses.get(group)
	var source: Dictionary = block if block is Dictionary else CATALOG.defaults(group)
	var config := source.duplicate(true)
	if group != CATALOG.STANDING:
		return config
	config["chin_up_deg"] = C.chin_up_deg
	config["neck_down_deg"] = C.neck_down_deg
	config["tail_aside"] = deg_to_rad(C.yaw_deg)
	config["tail_lift"] = deg_to_rad(C.tail_pitch_deg)
	return config


## Refresh the live config in place from the live view's settings group; it never resets the
## authored asset the begin, request, completion, reload and release own.
func _sync_live_config() -> bool:
	var pony := _pony()
	var group := str(_view.settings_group)
	if group.is_empty() or not is_instance_valid(pony):
		return false
	_pose_config.clear()
	_pose_config.merge(_config_for_group(group), true)
	if is_instance_valid(_pose_node):
		_pose_node.pose_config = _pose_config
	if group == CATALOG.STANDING:
		_mods.apply_config()
	return true


## Re-read the live pose's asset in place, plus the running edge's target, or the default
## missionary asset when no pose is live. A running act picks the new pose up on its next frame.
func debug_reload_authored(candidate: String = "") -> String:
	if _released:
		return ""
	return _assets.debug_reload(candidate)

## Snapshot before the act changes her posture or the pose writes bones.
func snapshot_bones() -> void:
	if _released:
		return
	var pony := _pony()
	_saved_bones.clear()
	_saved_hair.clear()
	_saved_skeleton = null
	_saved_hair_skeleton = null
	if not is_instance_valid(pony):
		return
	var sk: Variant = pony.get("skeleton")
	if sk is Skeleton3D:
		_saved_skeleton = sk as Skeleton3D
		for i in (_saved_skeleton as Skeleton3D).get_bone_count():
			_saved_bones.append((_saved_skeleton as Skeleton3D).get_bone_pose(i))
	var hair: Variant = pony.get("hair_skeleton")
	if hair is Skeleton3D:
		_saved_hair_skeleton = hair as Skeleton3D
		for i in (_saved_hair_skeleton as Skeleton3D).get_bone_count():
			_saved_hair.append((_saved_hair_skeleton as Skeleton3D).get_bone_pose(i))


## Put every pony bone back before the game's animation re-poses her. The act's pose modifier is
## already freed when this runs, so nothing rewrites the act pose on top.
func restore_bones() -> void:
	if is_instance_valid(_saved_skeleton) \
			and _saved_bones.size() == _saved_skeleton.get_bone_count():
		for i in _saved_bones.size():
			_saved_skeleton.set_bone_pose(i, _saved_bones[i])
	if is_instance_valid(_saved_hair_skeleton) \
			and _saved_hair.size() == _saved_hair_skeleton.get_bone_count():
		for i in _saved_hair.size():
			_saved_hair_skeleton.set_bone_pose(i, _saved_hair[i])
	_saved_bones.clear()
	_saved_hair.clear()
	_saved_skeleton = null
	_saved_hair_skeleton = null


## The pose-scope start state: clear the rig-check cache, release the tail lay and drop the bed and
## ground frames, keeping the pose node, the modifiers, the config and the view.
func leave_pose_start() -> void:
	if _released:
		return
	_face_rebegin = false
	_readiness._reset()
	if _face_driver != null and _face_driver.active:
		if is_instance_valid(_pose_node):
			_face_driver.restore(_view, _pose_node)
		else:
			_face_driver.reset()
	_mods.release_tail_lay()
	_space.reset()


## Drop the live-installed extra modifiers, keeping the pose node, the standing tail, the config and
## the view.
func leave_pose_body() -> void:
	if _released:
		return
	_mods.remove_extras()


## Remove the old body's pose claims without the final clear: the pose node, the modifiers, the
## space and the contact captures go, while the engine, the view, the config, the registry and the
## assets stay for the rebuild. The bone snapshot is cleared so the new body takes a fresh one,
## and the engine state returns to IDLE so a mid-edge swap cannot leave `request_pose()` busy.
func unmount_body() -> void:
	if _released:
		return
	leave_pose_start()
	leave_pose_body()
	if _face_driver != null and _face_driver.active:
		if is_instance_valid(_pose_node):
			_face_driver.restore(_view, _pose_node)
		else:
			_face_driver.reset()
	if _oral_turn != null:
		_oral_turn.restore(_view)
		_oral_turn.reset()
	_abort_target()
	if _act_body_host != null:
		_act_body_host.release()
	if is_instance_valid(_pose_node):
		_drop(_pose_node)
	_pose_node = null
	_restore_skeleton_update()
	if _mods != null:
		_mods.release()
		_mods.remove_extras()
		_mods.release_tail_lay()
	if _space != null:
		_space.reset()
	_pose_config.clear()
	_from_asset = null
	_target_asset = null
	_started = false
	_tail_anchor = Vector3.INF
	_state = POSE_STATE.next(_state, "exit")
	_state = POSE_STATE.next(_state, "released")
	restore_bones()


## Re-begin the contact drivers on the new body: the face-sit driver after the rebuilt frame, or the
## oral turn when the mouth contact survived the swap. A pose without a contact keeps none.
func rebind_contacts(view: POSE_VIEW) -> void:
	if _released or view == null:
		return
	var kind := str(view.contact_kind)
	if kind == "face":
		if _face_driver != null:
			_begin_face_contact(view)
		return
	if kind == "mouth":
		if _oral_turn != null:
			_oral_turn.begin(str(view.id) == CATALOG.STANDING_ORAL, view)


## The final pose clear: free the pose modifier and the standing tail and reset the act's state, so
## the next `begin()` starts clean. Safe to repeat; a pose change never calls it.
func release_pose() -> void:
	if _released:
		return
	# A release aborts a live edge and returns the oral frame before the view is cleared; it never
	# runs a second act exit.
	_face_rebegin = false
	_oral_turn.restore(_view)
	if _face_driver != null:
		if is_instance_valid(_pose_node):
			_face_driver.restore(_view, _pose_node)
		_face_driver.reset()
	_abort_target()
	_state = POSE_STATE.next(_state, "exit")
	_act_body_host.release()
	if is_instance_valid(_pose_node):
		_drop(_pose_node)
	_pose_node = null
	_restore_skeleton_update()
	_from_asset = null
	_target_asset = null
	_mods.release()
	_started = false
	_pose_config.clear()
	_readiness._reset()
	_space.reset()
	_tail_anchor = Vector3.INF
	_view.clear()
	_oral_turn.reset()
	_state = POSE_STATE.next(_state, "released")


## Break the engine's part graph once the teardown has run. Each part holds this engine in its
## session field and this engine holds the part, so the two keep each other's refcount above zero
## and Godot's collector never frees either side. Idempotent: the second call changes nothing.
func release() -> void:
	if _released:
		return
	_released = true
	_started = false
	_release_graph()


## The ordered break. The handles go inert first, because a consumer may still hold one; then the
## parts that view peers let go; then the leaf parts, while the engine is still whole for them; then
## the engine's own fields. The bone snapshot stays: `restore_bones()` still has to run after the
## flush route, and it is the only thing that clears it.
func _release_graph() -> void:
	_restore_skeleton_update()
	_tail_handle._release_graph()
	_act_body_handle._release_graph()
	_readiness._release_graph()
	if _diagnostics != null:
		_diagnostics._release_graph()
	if _diag != null:
		_diag._release_graph()
	if _mods != null:
		_mods._release_graph()
	if _act_body_host != null:
		_act_body_host._release_graph()
	if _assets != null:
		_assets._release_graph()
	if _space != null:
		_space._release_graph()
	_diag = null
	_mods = null
	_act_body_host = null
	_assets = null
	_space = null
	_oral_turn = null
	_face_driver = null
	_registry = null
	_run = null
	_target_spec = null
	_target_config = {}
	_from_asset = null
	_target_asset = null
	_pose_node = null
	_pose_config = {}
	_bindings_ref = null
	_body = null
	_tail_anchor = Vector3.INF


## One pose-change fan-out: reconcile the modifier profile and apply the `act_body`/`anon` channel;
## the evaluator pair is already set. Idempotent, so a steady tick installs nothing.
func pose_changed() -> void:
	_fan_out(false)


## The one pose fan-out. `fresh` forces every target modifier to install from empty instead of
## keeping a shared owner's springs and cached bones across a pose boundary.
func _fan_out(fresh: bool) -> void:
	if not _started:
		return
	var to_spec: POSE_SPEC = _registry.spec(str(_view.to_id))
	if to_spec == null:
		to_spec = _registry.spec(str(_view.id))
	var from_spec: POSE_SPEC = _registry.spec(str(_view.from_id))
	if from_spec == null:
		from_spec = to_spec
	var from_profile := "" if fresh else _mods.profile_of(from_spec)
	_mods.reconcile(from_profile, _mods.profile_of(to_spec))
	_act_body_host.apply_channel(_view)


## Detach a modifier before freeing it: `queue_free()` alone leaves it parented for the rest of the
## frame, still taking its pass, so a new act in that frame would run two.
func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var parent := node.get_parent()
	if parent != null:
		parent.remove_child(node)
	node.queue_free()


## The render-time pose write. The runtime calls this after the game's own writers so the
## authored missionary pose survives to the renderer.
func _apply_render(skeleton: Skeleton3D) -> void:
	if is_instance_valid(_pose_node):
		_pose_node.apply_render(skeleton)


## Take the skeleton's modifier pass over for the act: save the mode and physics order the game runs
## and switch to MANUAL, so the render write advances it once per displayed frame after every writer
## instead of the skeleton also running its own process pass and a second dirty pass behind it.
func _drive_skeleton(sk: Skeleton3D) -> void:
	if not is_instance_valid(sk):
		return
	if _skeleton_update_saved and _skeleton_update == sk:
		_hold_manual()
		return
	_restore_skeleton_update()
	_skeleton_update = sk
	_skeleton_update_mode = sk.modifier_callback_mode_process
	_skeleton_physics_priority = sk.process_physics_priority
	_skeleton_update_saved = true
	_hold_manual()


## The act's hold on the skeleton: MANUAL mode and the last physics slot, one slot after the pose
## node's own hold. The base locomotion selects a rig mode on its own beat, so this is re-asserted
## at every render write and the pose node re-asserts the mode just before the skeleton's step.
func _hold_manual() -> void:
	if not is_instance_valid(_skeleton_update):
		return
	_skeleton_update.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	_skeleton_update.process_physics_priority = POSE.HOLD_PHYSICS_PRIORITY


## Give the skeleton's modifier pass and physics order back to the game on the instance the pose
## took them from. Safe to repeat, and after a body the engine no longer holds; a rebuild saves the
## new skeleton's own values.
func _restore_skeleton_update() -> void:
	if _skeleton_update_saved and is_instance_valid(_skeleton_update):
		_skeleton_update.modifier_callback_mode_process = _skeleton_update_mode
		_skeleton_update.process_physics_priority = _skeleton_physics_priority
	_skeleton_update_saved = false
	_skeleton_update = null
	_advanced_frame = -1
	_settle_skeleton_id = 0


## Queue this rendered frame's one modifier pass, once the Act's last render writer has run. Godot
## accumulates the delta and runs the modifiers in its deferred update, so a second request in the
## same process frame would move the pose ramp and the sway twice; a zero delta never advances.
func advance_render(dt: float) -> void:
	if _released or not is_instance_valid(_skeleton_update) or dt <= 0.0:
		return
	var frame := Engine.get_process_frames()
	if frame == _advanced_frame:
		return
	_advanced_frame = frame
	_hold_manual()
	_skeleton_update.advance(dt)


## Settle the posed bone chains the presentation reads after the render write: her body root, which
## carries the hips, spine, neck and head, and both hand chains. The rest of the skeleton keeps the
## pose its own last pass left.
func _settle_presentation(sk: Skeleton3D) -> void:
	var skeleton_id := sk.get_instance_id()
	if skeleton_id != _settle_skeleton_id:
		_settle_skeleton_id = skeleton_id
		_settle_hips = sk.find_bone("pony_hips")
		_settle_neck = sk.find_bone("pony_neck1")
		_settle_upper_l = sk.find_bone("pony_upperArm_L")
		_settle_upper_r = sk.find_bone("pony_upperArm_R")
	if _settle_hips >= 0:
		sk.force_update_bone_child_transform(_settle_hips)
	if _settle_neck >= 0:
		sk.force_update_bone_child_transform(_settle_neck)
	if _settle_upper_l >= 0:
		sk.force_update_bone_child_transform(_settle_upper_l)
	if _settle_upper_r >= 0:
		sk.force_update_bone_child_transform(_settle_upper_r)


## The authored stance's neck midpoint in world space, for the start's one aim measurement. It
## writes the live pose at its target amount for the read and puts the entrance amount back.
func stance_neck_point() -> Vector3:
	var pony := _pony()
	var skeleton: Variant = pony.get("skeleton") if is_instance_valid(pony) else null
	if not is_instance_valid(_pose_node) or not skeleton is Skeleton3D:
		return Vector3.INF
	var amount := _pose_node.amount
	_pose_node.amount = 1.0
	_apply_render(skeleton as Skeleton3D)
	_pose_node.amount = amount
	var sk := skeleton as Skeleton3D
	sk.force_update_all_bone_transforms()
	var hips := sk.find_bone("pony_hips")
	if hips >= 0:
		sk.force_update_bone_child_transform(hips)
	var first := sk.find_bone("pony_neck1")
	var second := sk.find_bone("pony_neck2")
	if first >= 0 and second >= 0:
		var a := sk.global_transform * sk.get_bone_global_pose(first).origin
		var b := sk.global_transform * sk.get_bone_global_pose(second).origin
		return (a + b) * 0.5
	if second >= 0:
		return sk.global_transform * sk.get_bone_global_pose(second).origin
	return Vector3.INF


## The render-time step for one frame, in order: sync the live space, place the act's own Anon
## body, write her pose and replay the sway, settle the standing chains the presentation reads, and
## hold the manual pass. The frame's one skeleton modifier pass is queued later, after every act
## render writer; the live view reads his posed head after this write.
func write_render_frame(body_scale: float) -> void:
	if _released:
		return
	var pony := _pony()
	if not is_instance_valid(pony):
		return
	var bindings := _bindings()
	_sync_pose_live(_satisfaction_level(bindings), bindings)
	_hold_manual()
	var family := str(_view.family)
	if family == "standing":
		# Same order as the bed family: sync the ground frame, write the pose after every writer of
		# the frame, then replay the sway on top of that write.
		_space.sync("ground")
		var standing_sk: Variant = pony.get("skeleton")
		if is_instance_valid(_pose_node) and standing_sk is Skeleton3D:
			var standing := standing_sk as Skeleton3D
			_apply_render(standing)
			_mods.apply_render(standing, "standing")
			# The presentation parts read bone global poses after this write; settle only the chains
			# they touch, so a live lean or glance moves the palm, kiss and anatomy touches with the
			# rendered body without a full-skeleton pass.
			_settle_presentation(standing)
		return
	if family != "bed":
		return
	var frame: Transform3D = _space.frame(_view)
	if _space.has_frame(frame):
		_act_body_host.apply_render(frame, body_scale)
	var sk: Variant = pony.get("skeleton")
	if is_instance_valid(_pose_node) and sk is Skeleton3D:
		_apply_render(sk as Skeleton3D)
		_mods.apply_render(sk as Skeleton3D, "bed")


## One thrust's ear flick; a released pose or a disabled feature ignores it.
func trigger_ear_twitch(impact: float) -> void:
	if _released:
		return
	_mods.ear_twitch(impact)


## One thrust's mane spring impulse; a released pose ignores it.
func hair_jolt(weight: float) -> void:
	if _released:
		return
	_mods.bone_jolt(weight)


## One thrust's tail spring impulse; a released pose ignores it.
func tail_jolt(weight: float) -> void:
	if _released:
		return
	_mods.tail_jolt(weight)


## The pose frame the live family reads: the bed frame or the ground frame.
func follow_space(family: String) -> void:
	if _released:
		return
	_space.sync(family)


## The live standing glance's head throw-back; a released pose takes no write.
func set_head_back(value: float) -> void:
	if is_instance_valid(_pose_node):
		_pose_node.head_back = value


## A rebuilt pose starts settled. The body swap re-poses the surviving act inside the flame, so
## the start ramp would be a visible second entrance on the new body.
func settle() -> void:
	if _released:
		return
	if is_instance_valid(_pose_node):
		_pose_node.amount = 1.0
		_pose_node.target_amount = 1.0
	_mods.settle()


func _basis_amount() -> float:
	return _pose_node.amount if is_instance_valid(_pose_node) else 0.0


## The restore's fade: release the live pose weight and the standing tail toward zero.
func fade_out() -> void:
	if _released:
		return
	if is_instance_valid(_pose_node):
		_pose_node.target_amount = 0.0
	_mods.tail_target(0.0)


## Aim the live pose's look point for this rendered frame; the head solve reads it after the pose
## write, and the camera owns the point and the climax weight.
func aim_look(point: Vector3, climaxing: bool) -> void:
	if not is_instance_valid(_pose_node):
		return
	_pose_node.look_point = point
	_pose_node.climaxing = climaxing


## The feature names the pose data may require, and no others. A `requires.features` row names one
## of these; an unknown name fails closed instead of inventing a setting read.
func _feature(name: String) -> bool:
	match name:
		"anatomy_oral":
			return C.anatomy_oral
		"thrust_ear_twitch":
			return C.thrust_ear_twitch
	return false
