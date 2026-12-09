extends RefCounted
## The Act's anatomy part: one per act, driven by the Act's own step. It feeds the presented anatomy
## act the current phase, stroke and shot scale, sends on the hole or oral choice it receives, and
## fires her climax once. The anatomy node ends the handle; this part drops it when the act ends.
##
## It only poses, steps, targets and climaxes the handle it is given, and it drops its context when
## the Act is over so the reference graph does not outlive the act.

const T := preload("res://mods/unfplap/act/types.gd")
const POSE_TYPES := preload("res://mods/unfplap/act/pose/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/anatomy_stage")

var _ctx_ref: WeakRef = null
## His anatomy node, handed in by `BodyActions` when the act's handles open; null outside an act.
var _anon_node: ANON_ANATOMY = null


## The act's context, held weakly: the context owns this part, so a strong handle would keep the
## whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null
## The presentation's own pose and stage records. The act's live view is copied in, never aliased,
## because the presentation keeps what it is handed.
var _view := ANATOMY_CORE.PoseView.new()
var _stage := ANATOMY_CORE.ActStage.new()
## True once this act's climax has fired for the live handle. A per-act flag, not a handle
## identity: a swap replaces the handle and must not fire the climax a second time.
var _climax_fired := false
## The two world points and the two live targets this part owns; the pose layers, the shot and the
## card read them instead of a record.
var _opening := Vector3.ZERO
var _mouth := Vector3.ZERO
var _hole_ready := false
var _oral_ready := false
## Debug: the row's own cadence, so the stage's read of the meter is one line a second.
var _row_left := 0.0


## Bind the act context. The anatomy handle arrives later, from the start or a resume.
func bind(ctx: T.Context) -> void:
	_ctx_ref = weakref(ctx)


## Hand in his anatomy node when the act's handles open; the pose parts read his handle through it.
func wire_anon(node: ANON_ANATOMY) -> void:
	_anon_node = node


## Pose the anatomy at the act's live view: the start, the resume and every pose fan-out.
func pose(view: Variant) -> void:
	var act := _act()
	if act == null or view == null:
		return
	_fill(view)
	act.pose(_view)


## One fixed step: the phase, the stroke and the shot size into the stage, the anatomy tick, then
## the two world points the pose layers and the shot read.
func step(dt: float, view: Variant, state: String, climax: bool) -> void:
	var act := _act()
	if act == null:
		return
	_fill(view)
	_stage.phase = phase_of(state, climax)
	if _ctx().readiness != null:
		_stage.depth = _ctx().readiness.depth()
		_stage.penetration_m = _ctx().readiness.penetration_m()
	if _ctx().camera != null:
		_stage.size_scale = _ctx().camera.size_scale
	_stage_row(dt)
	act.stage(dt, _stage)
	_hole_ready = act.can_target_vulva()
	_oral_ready = act.can_target_mouth()
	if _stage.phase == ANATOMY_CORE.Phase.CLIMAX and not _climax_fired:
		_climax_fired = true
		act.climax()
	var opening := act.frame_point()
	_opening = opening if opening.is_finite() else Vector3.ZERO
	var mouth := act.mouth_point()
	_mouth = mouth if mouth.is_finite() else Vector3.ZERO


## Debug: one row a second with the depth and penetration the anatomy is handed, so a part that
## rests at zero names the meter's number rather than the part's own.
func _stage_row(dt: float) -> void:
	_row_left -= dt
	if _row_left > 0.0:
		return
	_row_left = 1.0
	L.debug("depth=%.3f penetration_m=%.3f", [
		float(_stage.depth), float(_stage.penetration_m)])


## One discrete command the player's key or the VR hand queued. The hole toggles the opening after
## her consent; the oral command requests the pose's standing oral edge, or its return. A command
## with no anatomy handle is consumed and dropped.
func command(state: String, climax: bool) -> void:
	if _ctx() == null or _ctx().input == null:
		return
	var id := _ctx().input.take_command()
	if id.is_empty():
		return
	var act := _act()
	if act == null:
		return
	# The command lands before this step's stage call, so the phase it gates on is read from the
	# act's own name rather than from the previous step.
	_stage.phase = phase_of(state, climax)
	match id:
		ACT_COMMANDS.HOLE:
			_toggle_hole(act)
		ACT_COMMANDS.ORAL:
			_toggle_oral(act)


## The hole command: the anal opening only after her stored consent, the vulva on a second press.
## A target that is not one of the two openings is normalised to the vulva first.
func _toggle_hole(act: ANATOMY_CORE.ActPresentation) -> void:
	if act.target() == ANATOMY_CORE.Target.ANUS:
		act.target_vulva()
		return
	if not act.can_target_vulva():
		return
	if act.target() != ANATOMY_CORE.Target.VULVA:
		act.target_vulva()
		return
	if not _allows("anal"):
		_show_status("%s is not into that" % _ctx().display_name())
		return
	act.target_anus()


## The oral command: request the standing oral edge, or its return when it already runs. Her
## consent is passed only on the forward edge; a refusal names her answer, not a missing edge.
func _toggle_oral(act: ANATOMY_CORE.ActPresentation) -> void:
	if not act.can_target_mouth():
		return
	var pose: POSE_TYPES.Pose = _ctx().pose
	if pose == null:
		return
	var view: Variant = pose.view()
	var from_id := str(view.id) if view != null else ""
	var target := ""
	if from_id == CATALOG.STANDING:
		target = CATALOG.STANDING_ORAL
	elif from_id == CATALOG.STANDING_ORAL:
		target = CATALOG.STANDING
	if target.is_empty():
		return
	var consent := ""
	if target == CATALOG.STANDING_ORAL:
		if not _allows("oral"):
			_show_status("%s is not into that" % _ctx().display_name())
			return
		consent = "oral"
	var result: POSE_TYPES.PoseResult = pose.request_pose(target, "oral", consent)
	if result != null and result.ok:
		L.debug("oral pose %s -> %s: ok", [from_id, target])
		if target == CATALOG.STANDING_ORAL:
			_target_mouth(act)
		return
	L.debug("oral pose %s -> %s refused: %s (%s)", [
		from_id, target, str(result.code if result != null else ""),
		str(result.reason if result != null else "")])
	if result != null:
		_show_status(result.reason)


## Her stored consent for one anatomy command key.
func _allows(key: String) -> bool:
	return _ctx() != null and _ctx().consent != null and _ctx().consent.allows(key)


## The act's one status line; a missing HUD is a quiet no-op.
func _show_status(text: String) -> void:
	if text.is_empty() or _ctx() == null or _ctx().hud == null:
		return
	_ctx().hud.anatomy_status(text, 2.0)


## A body swap closes the live handle: drop it and the target points but keep the part's context and
## this act's climax flag, so the resume enters a new handle without a second climax.
func clear_handle() -> void:
	var ctx := _ctx()
	if ctx != null:
		ctx.anatomy_act = null
	_hole_ready = false
	_oral_ready = false
	_opening = Vector3.ZERO
	_mouth = Vector3.ZERO
	_anon_node = null


## A revised form re-presented her mesh: pose the live handle again without re-entering the act, so
## the anatomy's own view follows the new mesh while the act's handle stays the one that entered.
func refresh_body_form() -> void:
	var ctx := _ctx()
	if ctx == null or ctx.pose == null:
		return
	pose(ctx.pose.view())


## The Act is over: give the handle and the context back so nothing of the act is kept alive.
func release() -> void:
	if _ctx() != null:
		_hole_ready = false
		_oral_ready = false
		_opening = Vector3.ZERO
		_mouth = Vector3.ZERO
		_ctx().anatomy_act = null
	_ctx_ref = null
	_anon_node = null
	_climax_fired = false


## The act's state name and its climax phase as the anatomy phase. Anything else is the entrance.
static func phase_of(state: String, climax := false) -> int:
	match state:
		"Progress":
			return ANATOMY_CORE.Phase.CLIMAX if climax else ANATOMY_CORE.Phase.ACTIVE
		"Afterglow":
			return ANATOMY_CORE.Phase.AFTERGLOW
		_:
			if state.begins_with("Finish"):
				return ANATOMY_CORE.Phase.RESTORE
	return ANATOMY_CORE.Phase.POSING_IN


## The mouth target is a pose-view state, not a method on the handle: the presentation learns it in
## its pose call. The live contact goes straight back, so the tick still reads the pose's own
## contact and only the target changes.
func _target_mouth(act: ANATOMY_CORE.ActPresentation) -> void:
	if not act.can_target_mouth():
		return
	var contact := str(_view.contact_kind)
	_view.contact_kind = "mouth"
	act.pose(_view)
	_view.contact_kind = contact


## Copy the act's live pose read into the presentation's own record.
func _fill(view: Variant) -> void:
	if view == null:
		return
	_view.family = str(view.family)
	_view.frame = str(view.frame)
	_view.contact_kind = str(view.contact_kind)
	var target: Variant = view.contact_target
	_view.contact_target = target if target is Vector3 else Vector3.INF
	_view.bed_frame = view.bed_frame


## His live anatomy handle, or null outside an act or with the anatomy part off.
func anon() -> ANATOMY_CORE.AnonBody:
	return _anon_node.handle() if is_instance_valid(_anon_node) else null


## Her live opening and mouth in world space, and the two targets the card offers.
func opening() -> Vector3:
	return _opening


func mouth() -> Vector3:
	return _mouth


func hole_ready() -> bool:
	return _hole_ready


func oral_ready() -> bool:
	return _oral_ready


func _act() -> ANATOMY_CORE.ActPresentation:
	return _ctx().anatomy_act if _ctx() != null else null
