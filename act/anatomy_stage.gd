extends RefCounted
## The Act's anatomy stage: one per act, owned by the Act and stepped after the state update.
## It carries the act's phase, decides which contact and target are live, times her winks and fires
## the one climax; the mare and player anatomy only receive thrust, aim and purpose-neutral shape
## values through their nodes.
##
## It resolves the nodes at `enter()` through the anatomy locator, and either may be null: an
## absent anatomy leaves the act, its pose parts and the shot on their own paths. A missing node is
## retried periodically, so one that lands after a body swap can still join; every reference is
## dropped when the act exits. The typed handles arrive once in `bind_act`; the stage never reads
## the Act's context.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const POSE_TYPES := preload("res://mods/unfplap/poses/types.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const MareNode := preload("res://mods/unfplap/anatomy/mare/node.gd")
const AnonNode := preload("res://mods/unfplap/anatomy/anon/node.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")

## The selected opening of a presented act.
enum Target { VULVA, ANUS, MOUTH }
## The act phase the stage carries.
enum Phase { POSING_IN, ACTIVE, CLIMAX, AFTERGLOW, RESTORE }

## The pose read model one act fills. The stage owns it and reuses it per change.
class PoseView extends RefCounted:
	var family := ""
	var frame := ""
	var contact_kind := ""
	var contact_target := Vector3.INF
	## The spec's contact block, when the caller's live view carries one; the trims read it.
	var contact: Dictionary = {}
	## The spec's anatomy placement trim: `missionary`, `standing` or a sitting/none mode.
	var trims := ""
	## Null outside a missionary act; the trims read it.
	var bed_frame: Variant = null

## The per-frame act values one act fills. The stage owns it and reuses it per tick.
class ActStage extends RefCounted:
	var phase := Phase.POSING_IN
	var depth := 0.0
	var penetration_m := 0.0
	var size_scale := 1.0

## Her own wink cadence: touching winks slower than a pulled-out shaft after the climax.
const TOUCH_WINK_MIN_S := 4.0
const TOUCH_WINK_MAX_S := 7.0
const OUT_WINK_MIN_S := 1.0
const OUT_WINK_MAX_S := 2.0
const TOUCH_MARGIN_M := 0.02
const PULLED_OUT_PHASE := 0.35
## The climax pulse train: three beats of the internal shell's wink.
const CLIMAX_BEATS := 3
## The face-sit's own wink cadence: single or double beats at irregular intervals.
const FACE_WINK_MIN_S := 3.0
const FACE_WINK_MAX_S := 5.0
const FACE_WINK_BEATS_MIN := 1
const FACE_WINK_BEATS_MAX := 2
## A replaced body's anatomy node can reach the roster after the act's resume grace. The stage
## re-asks the locator on this cadence, so an absent or half-bound pair costs one lookup per
## interval instead of a tree lookup every step.
const LATE_ATTACH_POLL_S := 0.5

## The act's two stable body handles: the mare's and the player's, the same pair the nodes resolve
## through. Null on the release route.
var _body: Body = null
var _player: PlayerBody = null
## The parts the command and the step read: the pose the oral edge requests, the meter and shot the
## unfed step falls back on, the input command queue, her stored consent and the status line.
var _pose: POSE_TYPES.Pose = null
var _readiness: READINESS = null
var _camera: CAMERA = null
var _input: ACT_INPUT = null
var _consent: CONSENT = null
var _hud: HUD = null
## The anatomy locator the nodes resolve through.
var _anatomy: Anatomy = null
## The two nodes resolved for this act, or null when the anatomy is absent.
var _mare: MareNode = null
var _anon: AnonNode = null
## The stage's own pose and frame records, copied from the act's live view.
var _view := PoseView.new()
var _stage := ActStage.new()
## The live opening this stage owns; the pose layers read it instead of a record.
var _opening := Vector3.ZERO
var _opening_axis := Vector3.ZERO
var _opening_finite := false
var _hole_ready := false
var _oral_ready := false
## The vulva point published to the face-sit's kiss camera.
var _vulva := Vector3.ZERO
## The live opening target; the mouth is a pose edge, not an anatomy hole.
var _target := Target.VULVA
## True once this act's climax has fired. A per-act flag, not a node identity: a body swap
## re-enters the nodes and must not fire the climax a second time.
var _climax_fired := false
## True while the face contact has parked the part.
var _face_parted := false
## The act's wink schedule; mode 0 is nothing, 1 touching, 2 pulled out after a climax, 3 the
## face-sit's timed strong wink.
var _act_wink_next := 0.0
var _act_wink_mode := 0
## The countdown to the next locator re-ask; a fully bound pair keeps it at its interval.
var _late_attach_wait := 0.0
## The pose frame last pushed to the mare controller; unchanged frames skip the call.
var _pose_frame_valid := false
var _pose_frame_family := ""
var _pose_frame_trim := ""
var _pose_frame_bed: Variant = null


## Bind the act's typed handles once, after the body-bound parts exist. `body` and `player` are the
## stable handles the locator resolves through; `readiness` and `camera` answer the step a state
## route does not feed a frame; the rest serve the two commands and the status line.
func bind_act(body: Body, player: PlayerBody, pose: POSE_TYPES.Pose, readiness: READINESS,
		camera: CAMERA, input: ACT_INPUT, consent: CONSENT, hud: HUD) -> void:
	_body = body
	_player = player
	_pose = pose
	_readiness = readiness
	_camera = camera
	_input = input
	_consent = consent
	_hud = hud


## Bind the anatomy locator; `enter()` resolves the mare and player nodes through it once.
func bind_anatomy(anatomy: Anatomy) -> void:
	_anatomy = anatomy


## Open the act on both nodes. `family` is the pose's own family word; the nodes receive no act,
## phase or target, only their begin/enter edge. Either node may be absent.
func enter(family: String) -> void:
	_mare = null
	_anon = null
	if _anatomy != null and _body != null:
		_mare = _anatomy.mare(_body)
		_anon = _anatomy.player(_player)
	_view.family = family
	_view.frame = family
	_view.contact_kind = "none"
	_view.contact_target = Vector3.INF
	_view.contact.clear()
	_view.trims = ""
	_view.bed_frame = null
	_pose_frame_valid = false
	_stage.phase = Phase.POSING_IN
	_stage.depth = 0.0
	_stage.penetration_m = 0.0
	_stage.size_scale = 1.0
	_opening = Vector3.ZERO
	_opening_axis = Vector3.ZERO
	_opening_finite = false
	_vulva = Vector3.ZERO
	_target = Target.VULVA
	_hole_ready = false
	_oral_ready = false
	_face_parted = false
	_act_wink_mode = 0
	_act_wink_next = 0.0
	# `enter()` already resolved both nodes; the first late re-ask waits one interval.
	_late_attach_wait = LATE_ATTACH_POLL_S
	if is_instance_valid(_mare):
		_mare.begin_act()
		_mare.set_pose_frame(family, null)
	if is_instance_valid(_anon):
		_anon.enter_act()
		# A new act starts with no pelvis handshake from the body before it.
		_anon.reset_pelvis()


## Close the act on both nodes and drop the references. `parts` is the release route: it also drops
## the typed handles (the stage no longer belongs to an act) and this act's climax flag. The suspend
## route keeps the flag and the handles so the resume enters fresh nodes without a second climax.
func exit(parts: bool) -> void:
	if is_instance_valid(_mare):
		_mare.end_act()
	if is_instance_valid(_anon):
		if parts:
			_anon.leave_act()
		else:
			_anon.exit_act()
	elif parts and _anatomy != null and _player != null:
		var remaining := _anatomy.player(_player)
		if is_instance_valid(remaining):
			remaining.leave_act()
	_mare = null
	_anon = null
	_hole_ready = false
	_oral_ready = false
	_opening = Vector3.ZERO
	_opening_axis = Vector3.ZERO
	_opening_finite = false
	_vulva = Vector3.ZERO
	_face_parted = false
	_pose_frame_valid = false
	_act_wink_mode = 0
	_act_wink_next = 0.0
	if parts:
		# The release route forgets the Act's graph: the command queue, the meter and the camera
		# would otherwise keep this stage and the session it reaches alive in a ring.
		_body = null
		_player = null
		_pose = null
		_readiness = null
		_camera = null
		_input = null
		_consent = null
		_hud = null
		_climax_fired = false


## Pose the anatomy at the act's live view: the start, the resume and every pose fan-out. The
## mouth contact is the only view state that selects the mouth target on its own.
func pose(view: Variant) -> void:
	if view == null:
		return
	_fill(view)
	_sync_pose_frame()
	if str(_view.contact_kind) == "mouth":
		if can_target_mouth():
			_target = Target.MOUTH
	elif _target == Target.MOUTH:
		_target = Target.VULVA


## One fixed step: the phase, the stroke and the shot size, then the contact's own drive. The meter
## and the camera are the handles the Act bound, so the stage reads them at use.
func step(dt: float, view: Variant, state: String, climax: bool) -> void:
	if _body == null:
		return
	_fill(view)
	_stage.phase = phase_of(state, climax)
	if _readiness != null:
		_stage.depth = _readiness.depth()
		_stage.penetration_m = _readiness.penetration_m()
	if _camera != null:
		_stage.size_scale = _camera.size_scale
	_sync_pose_frame()
	_late_attach(dt)
	var contact := _contact_kind()
	if contact == "face":
		_face_tick()
	else:
		_resume_part()
		_body_tick(dt, contact == "mouth")
	_hole_ready = can_target_vulva()
	_oral_ready = can_target_mouth()
	_fire_climax()
	_wink_tick(dt, contact)


## A same-body form revision re-reads the act's live view, so the placement trim and the grip
## padding follow the new form's pose and frame.
func refresh_body_form() -> void:
	if _pose == null:
		return
	pose(_pose.view())


## One discrete command the player's key or the VR hand queued. The hole toggles the opening after
## her consent; the oral command requests the pose's standing oral edge, or its return. A command
## with no anatomy node is consumed and dropped.
func command(state: String, climax: bool) -> void:
	if _input == null:
		return
	var id := _input.take_command()
	if id.is_empty():
		return
	# The command lands before this step's stage call, so the phase it gates on is read from the
	# act's own name rather than from the previous step.
	_stage.phase = phase_of(state, climax)
	match id:
		ACT_COMMANDS.HOLE:
			if is_instance_valid(_mare):
				_toggle_hole()
		ACT_COMMANDS.ORAL:
			# The oral edge is her body's pose, not an anatomy hole, so it survives an absent shell.
			_toggle_oral()


## The live opening point for the pose layers; the zero sentinel without an anatomy.
func opening() -> Vector3:
	return _opening


## Her live vulva point, the face contact's anus target and its axis. The camera reads them at its
## own step; the values are the last anatomy step's, the same pair the pose contact drives.
func vulva_point() -> Vector3:
	return _vulva


func anus_point() -> Vector3:
	return _opening if _contact_kind() == "face" else Vector3.ZERO


func anus_axis() -> Vector3:
	return _opening_axis if _contact_kind() == "face" else Vector3.ZERO


## The opening the cross-mod live record reports for the live phase, or none outside it.
func api_in_use() -> String:
	if _stage.phase not in [Phase.ACTIVE, Phase.CLIMAX]:
		return "none"
	if _contact_kind() == "mouth" or _target == Target.MOUTH:
		return "mouth"
	if _contact_kind() == "face" or _target == Target.ANUS:
		return "anus"
	return "vulva"


## Her live vulva point for the cross-mod live record, or INF when unavailable.
func api_vulva_point() -> Vector3:
	if not is_instance_valid(_mare):
		return Vector3.INF
	var point := _mare.vulva_point()
	return point if point.is_finite() else Vector3.INF


## Her live anus point for the cross-mod live record, or INF when unavailable.
func api_anus_point() -> Vector3:
	if not is_instance_valid(_mare):
		return Vector3.INF
	var point := _mare.anus_point()
	return point if point.is_finite() else Vector3.INF


## The pose's mouth anchor for the cross-mod live record while a mouth contact is live, or INF.
func api_mouth_point() -> Vector3:
	if _contact_kind() != "mouth":
		return Vector3.INF
	var target := _view.contact_target
	return target if target.is_finite() else Vector3.INF


func hole_ready() -> bool:
	return _hole_ready


func oral_ready() -> bool:
	return _oral_ready


## Debug only: the live shell's clitoris shape weights for the show-data rows.
func debug_shape_rows() -> Array[String]:
	if not is_instance_valid(_mare):
		return ["shell=absent"]
	return _mare.debug_shape_rows()


## His live anatomy node, or null outside an act or with the player anatomy off.
func anon() -> AnonNode:
	return _anon if is_instance_valid(_anon) else null


## The soft touch reaction on her live mesh; a node absent is a quiet no-op.
func react() -> void:
	if is_instance_valid(_mare):
		_mare.react()


## The act's state name and its climax phase as the anatomy phase. Anything else is the entrance.
static func phase_of(state: String, climax := false) -> int:
	match state:
		"Progress":
			return Phase.CLIMAX if climax else Phase.ACTIVE
		"Afterglow":
			return Phase.AFTERGLOW
		_:
			if state.begins_with("Finish"):
				return Phase.RESTORE
	return Phase.POSING_IN


## The hole command: the anal opening only after her stored consent, the vulva on a second press.
## A target that is not one of the two openings is normalised to the vulva first.
func _toggle_hole() -> void:
	if _target == Target.ANUS:
		_target = Target.VULVA
		return
	if not can_target_vulva():
		return
	if _target != Target.VULVA:
		_target = Target.VULVA
		return
	if not _allows("anal"):
		_show_status("%s is not into that" % _display_name())
		return
	_target = Target.ANUS


## The oral command: request the standing oral edge, or its return when it already runs. Her
## consent is passed only on the forward edge; a refusal names her answer, not a missing edge.
func _toggle_oral() -> void:
	if not can_target_mouth():
		return
	var pose := _pose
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
			_show_status("%s is not into that" % _display_name())
			return
		consent = "oral"
	var result: POSE_TYPES.PoseResult = pose.request_pose(target, consent)
	if result != null and result.ok:
		if target == CATALOG.STANDING_ORAL:
			_target = Target.MOUTH
		return
	if result != null:
		_show_status(result.reason)


## Her stored consent for one anatomy command key.
func _allows(key: String) -> bool:
	return _consent != null and _consent.allows(key)


## The act's one status line; a missing HUD is a quiet no-op.
func _show_status(text: String) -> void:
	if text.is_empty() or _hud == null:
		return
	_hud.anatomy_status(text, 2.0)


## Her display name as the refusal lines say it; the neutral name when the body handle is gone.
func _display_name() -> String:
	return _body.display_name() if _body != null else "the pony"


## True while the act may present the vulva/anus target: a live phase, the holes switch and no
## mouth or face contact owning the pair.
func can_target_vulva() -> bool:
	if _stage.phase not in [Phase.ACTIVE, Phase.CLIMAX]:
		return false
	if not C.anatomy_holes:
		return false
	return _contact_kind() not in ["mouth", "face"]


## True while the act may present the standing oral edge: the live phase, a standing family, her
## oral switch and no face contact.
func can_target_mouth() -> bool:
	if _stage.phase != Phase.ACTIVE:
		return false
	if not C.anatomy_oral or str(_view.family) != "standing":
		return false
	return _contact_kind() != "face"


## The opening the shell is driven with this step; `Opening.NONE` relaxes it for face, mouth,
## afterglow and the posed-in/restore frames.
func _opening_for(thrusting: bool) -> int:
	if not thrusting:
		return MareNode.Opening.NONE
	return MareNode.Opening.ANUS if _target == Target.ANUS else MareNode.Opening.VULVA


## The ordinary body contact: her opening target, his part aim and the shape drive.
func _body_tick(dt: float, mouth: bool) -> void:
	var mare := _mare
	var anon := anon()
	if not is_instance_valid(mare):
		_opening = Vector3.ZERO
		_opening_axis = Vector3.ZERO
		_opening_finite = false
		return
	var point := mare.opening_point()
	var axis := mare.opening_axis()
	var shaft_radius := 0.0
	if anon != null and anon.showing():
		shaft_radius = anon.girth_at(point)
	var active := _stage.phase in [Phase.ACTIVE, Phase.CLIMAX]
	var thrusting := active and not mouth and anon != null and anon.showing()
	if thrusting:
		_set_shaft(anon, axis)
		mare.thrust(_opening_for(true), _stage.depth, shaft_radius)
	else:
		mare.thrust(MareNode.Opening.NONE, 0.0, 0.0)
		mare.clear_penetration_params()
	# The shell has this step's shape now; read the opening the pose and the shot aim at.
	point = mare.opening_point()
	axis = mare.opening_axis()
	_opening_finite = point.is_finite()
	_opening = point if _opening_finite else Vector3.ZERO
	_opening_axis = axis if axis.is_finite() else Vector3.ZERO
	if anon == null:
		return
	anon.set_throb(_throb_level(thrusting, mouth))
	if not anon.showing():
		return
	var target := _contact_point(mouth, point)
	var rear := Vector3.ZERO if mouth else _opening_axis
	var normal := Vector3.ZERO if mouth else _opening_axis
	var penetration := _stage.penetration_m if thrusting else 0.0
	anon.track(target, rear, penetration, dt)
	# The cock angle belongs to the cowgirl's body contact; a mouth turn keeps the part neutral.
	var pitch := 0.0
	if not mouth and str(_view.trims) == "cowgirl":
		pitch = C.cowgirl_cock_pitch_deg
	anon.set_aim(normal, target, pitch)


## Face contact: park the part once, hold the shell neutral and target her anus; no aim or track
## write.
func _face_tick() -> void:
	if not _face_parted:
		_face_parted = true
		if is_instance_valid(_anon):
			_anon.exit_act()
	if is_instance_valid(_mare):
		_mare.thrust(MareNode.Opening.NONE, 0.0, 0.0)
		_mare.clear_penetration_params()
		var point := _mare.anus_point()
		var vulva := _mare.vulva_point()
		var axis := _mare.opening_axis()
		_opening_finite = point.is_finite()
		_opening = point if _opening_finite else Vector3.ZERO
		_opening_axis = axis if axis.is_finite() else Vector3.ZERO
		_vulva = vulva if vulva.is_finite() else Vector3.ZERO
	if is_instance_valid(_anon):
		_anon.set_throb(0.0)


## The first non-face frame gives the part back once; a fresh node is already showing.
func _resume_part() -> void:
	if not _face_parted:
		return
	_face_parted = false
	if is_instance_valid(_anon):
		_anon.enter_act()


## Her climax fires once per act: the pulse train, the stopped shaft writes and the fluid.
func _fire_climax() -> void:
	if _stage.phase != Phase.CLIMAX or _climax_fired:
		return
	_climax_fired = true
	if not is_instance_valid(_mare):
		return
	var face := _contact_kind() == "face"
	var point := _mare.anus_point() if face else _mare.opening_point()
	var axis := _mare.opening_axis()
	_mare.wink(CLIMAX_BEATS)
	_mare.clear_penetration_params()
	if point.is_finite():
		_mare.fluid_burst(point, axis)


## Her own wink cadence: a face contact runs its timed strong pulse; otherwise nothing while
## thrusting deeply, slow while touching and quick once the climax has passed and he is out. The
## act owns the decision; the shell only plays the pulse.
func _wink_tick(dt: float, contact: String) -> void:
	if not is_instance_valid(_mare) or _stage.phase != Phase.ACTIVE:
		_act_wink_mode = 0
		_act_wink_next = 0.0
		return
	if contact == "face":
		if _act_wink_mode != 3:
			_act_wink_mode = 3
			_act_wink_next = _wink_interval(3)
		_act_wink_next -= dt
		if _act_wink_next > 0.0:
			return
		_act_wink_next = _wink_interval(3)
		_mare.wink(randi_range(FACE_WINK_BEATS_MIN, FACE_WINK_BEATS_MAX))
		return
	if contact == "mouth" or _target == Target.ANUS:
		_act_wink_mode = 0
		_act_wink_next = 0.0
		return
	var touching := false
	var anon := anon()
	if anon != null and anon.showing() and _opening_finite:
		var tip := anon.tip_center()
		touching = tip.is_finite() and tip.distance_to(_opening) <= TOUCH_MARGIN_M
	var mode := _wink_mode(_stage.depth, touching, _climax_fired)
	if mode != _act_wink_mode:
		_act_wink_mode = mode
		_act_wink_next = _wink_interval(mode)
	if mode == 0:
		return
	_act_wink_next -= dt
	if _act_wink_next > 0.0:
		return
	_act_wink_next = _wink_interval(mode)
	_mare.wink(1)


## The old act wink decision, now the stage's own.
func _wink_mode(depth: float, touching: bool, climaxed: bool) -> int:
	if depth >= PULLED_OUT_PHASE:
		return 0
	if touching:
		return 1
	return 2 if climaxed else 0


func _wink_interval(mode: int) -> float:
	if mode == 3:
		return randf_range(FACE_WINK_MIN_S, FACE_WINK_MAX_S)
	if mode == 2:
		return randf_range(OUT_WINK_MIN_S, OUT_WINK_MAX_S)
	return randf_range(TOUCH_WINK_MIN_S, TOUCH_WINK_MAX_S)


## The shaft mask the shell projects the closed lips onto, from his live part.
func _set_shaft(anon: AnonNode, fallback_axis: Vector3) -> void:
	var pivot := anon.root_now()
	var tip := anon.tip_world()
	if not pivot.is_finite() or not tip.is_finite():
		_mare.clear_penetration_params()
		return
	var span := tip - pivot
	var length := span.length()
	if length <= 0.0001:
		_mare.clear_penetration_params()
		return
	var axis := span / length
	if not axis.is_finite() or axis.length_squared() <= 0.000001:
		axis = fallback_axis
	_mare.set_penetration_params(pivot, axis, length, anon.shaft_radii())


## The mouth anchor is the pose's own target, falling back to her opening when the pose has not
## written it; the opening contact aims at her live hole.
func _contact_point(mouth: bool, point: Vector3) -> Vector3:
	if not mouth:
		return point
	var target: Variant = _view.contact_target
	if target is Vector3 and (target as Vector3).is_finite():
		return target
	return point


## The throb level: quiet outside a live opening contact, the configured beat while active and a
## harder one through the climax moment.
func _throb_level(thrusting: bool, mouth: bool) -> float:
	if _stage.phase not in [Phase.ACTIVE, Phase.CLIMAX]:
		return 0.0
	if _stage.phase == Phase.CLIMAX:
		return 1.5 if (thrusting or mouth) else 0.0
	if thrusting or mouth:
		return 1.0
	return 0.0


## The live pose family word the oral gate reads.
func _contact_kind() -> String:
	return str(_view.contact_kind)


## The pose frame the controller's placement trim follows.
func _sync_pose_frame() -> void:
	if not is_instance_valid(_mare):
		return
	var family := str(_view.family)
	var trim := str(_view.trims)
	var bed: Variant = _view.bed_frame
	if _pose_frame_valid and family == _pose_frame_family and trim == _pose_frame_trim \
			and _same_bed_frame(bed, _pose_frame_bed):
		return
	_pose_frame_valid = true
	_pose_frame_family = family
	_pose_frame_trim = trim
	_pose_frame_bed = bed
	_mare.set_pose_frame(family, bed, trim)


static func _same_bed_frame(a: Variant, b: Variant) -> bool:
	if a is Transform3D and b is Transform3D:
		return (a as Transform3D).is_equal_approx(b as Transform3D)
	return a == b


## A body swap can replace the body between the act's suspend and resume, and the roster may place
## the replacement anatomy node after the act's roster grace. Re-ask the locator on a slow cadence
## so a late node still joins the act; the phase, stroke, target, wink cadence and climax flag are
## the act's and stay untouched. A bound pair costs one timer read, not a tree lookup.
func _late_attach(dt: float) -> void:
	if is_instance_valid(_mare) and is_instance_valid(_anon):
		_late_attach_wait = LATE_ATTACH_POLL_S
		return
	_late_attach_wait -= dt
	if _late_attach_wait > 0.0:
		return
	_late_attach_wait = LATE_ATTACH_POLL_S
	if _anatomy == null:
		return
	if not is_instance_valid(_mare):
		_mare = _anatomy.mare(_body)
		if is_instance_valid(_mare):
			_pose_frame_valid = false
			_mare.begin_act()
			_mare.set_pose_frame(str(_view.family), _view.bed_frame)
	if not is_instance_valid(_anon):
		_anon = _anatomy.player(_player)
		if is_instance_valid(_anon):
			_anon.enter_act()
			# The late node missed the act's start handshake; clear the stale pelvis once.
			_anon.reset_pelvis()


## Copy the act's live pose read into the stage's own record.
func _fill(view: Variant) -> void:
	if view == null:
		return
	_view.family = str(view.family)
	_view.frame = str(view.frame)
	_view.contact_kind = str(view.contact_kind)
	var target: Variant = view.contact_target
	_view.contact_target = target if target is Vector3 else Vector3.INF
	var contact: Variant = view.get("contact")
	_view.trims = str((contact as Dictionary).get("trims", "")) if contact is Dictionary else ""
	_view.bed_frame = view.bed_frame
