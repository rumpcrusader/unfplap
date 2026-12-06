extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's anatomy part: the pose at the start and on a fan-out, the per-step phase, depth and
## shot size, one climax per handle, the two command targets and no end of its own.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_anatomy_stage.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const POSE_TYPES := preload("res://mods/unfplap/act/pose/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")


## A presentation that records instead of posing a mesh. It keeps the two target rules the real
## handle owns, so a command that asks through `pose()` lands where the real one would.
class FakeAct extends ANATOMY_CORE.ActPresentation:
	var posed := 0
	var last_family := ""
	var last_frame := ""
	var last_contact := ""
	var last_target_point := Vector3.INF
	var last_view: ANATOMY_CORE.PoseView = null
	var stages: Array[Dictionary] = []
	var climaxes := 0
	var target_now := ANATOMY_CORE.Target.VULVA
	var mouth_open := true
	var ended := false
	var frame_at := Vector3(1.0, 2.0, 3.0)
	var mouth_at := Vector3(4.0, 5.0, 6.0)

	func _init() -> void:
		super(null, null, ANATOMY_CORE.PoseView.new(), Callable(), Callable())

	func pose(view: ANATOMY_CORE.PoseView) -> void:
		posed += 1
		last_view = view
		last_family = str(view.family)
		last_frame = str(view.frame)
		last_contact = str(view.contact_kind)
		last_target_point = view.contact_target
		if str(view.contact_kind) == "mouth":
			if can_target_mouth():
				target_now = ANATOMY_CORE.Target.MOUTH
		elif target_now == ANATOMY_CORE.Target.MOUTH:
			target_now = ANATOMY_CORE.Target.VULVA

	func stage(delta: float, stage_node: ANATOMY_CORE.ActStage) -> void:
		stages.append({
			"phase": stage_node.phase,
			"depth": stage_node.depth,
			"penetration_m": stage_node.penetration_m,
			"size_scale": stage_node.size_scale,
			"delta": delta,
		})

	func climax() -> void:
		climaxes += 1

	func can_target_vulva() -> bool:
		return true

	func can_target_mouth() -> bool:
		return mouth_open

	func target_vulva() -> void:
		target_now = ANATOMY_CORE.Target.VULVA

	func target_anus() -> void:
		target_now = ANATOMY_CORE.Target.ANUS

	func target() -> int:
		return target_now

	func frame_point() -> Vector3:
		return frame_at

	func mouth_point() -> Vector3:
		return mouth_at

	func end() -> void:
		ended = true


## The meter values the stage copies into the anatomy's stage record.
class Metered extends READINESS:
	var live_depth := 0.0
	var live_penetration := 0.0

	func _init() -> void:
		pass

	func depth() -> float:
		return live_depth

	func penetration_m() -> float:
		return live_penetration


## The pose part the anatomy command reaches: its live view id and the one request it records.
class FakePose extends POSE_TYPES.Pose:
	var handle := POSE_VIEW.new()
	var requests := 0
	var last_target := ""
	var last_trigger := ""
	var last_consent := ""
	var reply := "ok"

	func request(_pose_id: String) -> bool:
		return true

	func exit() -> bool:
		return false

	func update(_dt: float) -> void:
		pass

	func present(_dt: float) -> void:
		pass

	func steady() -> bool:
		return true

	func idle() -> bool:
		return true

	func view() -> POSE_VIEW:
		return handle

	func sway_offset() -> Vector3:
		return Vector3.ZERO

	func rebuild(_pose_id := "", _look := Vector3.ZERO, _camera_at := Vector3.INF) -> bool:
		return false

	func set_start(_look: Vector3, _camera_at: Vector3) -> void:
		pass

	func bind_body(_mare: Node3D) -> void:
		pass

	func unmount_body() -> void:
		pass

	func rebind_contacts(_view: POSE_VIEW) -> void:
		pass

	func family() -> String:
		return ""

	func pose_id() -> String:
		return ""

	func bind_ctx(_ctx: T.Context) -> void:
		pass

	func tail() -> POSE_TYPES.PoseTail:
		return null

	func act_body() -> POSE_TYPES.PoseActBody:
		return null

	func readiness() -> POSE_TYPES.PoseReadiness:
		return null

	func diagnostics() -> POSE_TYPES.PoseDiagnostics:
		return null

	func request_pose(target_id: String, trigger := "", consent := "") -> POSE_TYPES.PoseResult:
		requests += 1
		last_target = target_id
		last_trigger = trigger
		last_consent = consent
		return POSE_TYPES.PoseResult.make(reply, "refused")

	func request_command(_command_id: String) -> bool:
		return false

	func snapshot_bones() -> void:
		pass

	func restore_bones() -> void:
		pass

	func write_render_frame(_body_scale: float) -> void:
		pass

	func follow_space(_family: String) -> void:
		pass

	func set_head_back(_value: float) -> void:
		pass

	func aim_look(_point: Vector3, _climaxing: bool) -> void:
		pass

	func trigger_ear_twitch(_impact: float) -> void:
		pass

	func stance_neck_point() -> Vector3:
		return Vector3.INF

	func settle() -> void:
		pass

	func fade_out() -> void:
		pass

	func apply_live_settings() -> void:
		pass

	func reload_authored(_candidate := "") -> String:
		return ""

	func release_mouth_contact() -> void:
		pass

	func pose_changed() -> void:
		pass

	func leave_pose_start() -> void:
		pass

	func leave_pose_body() -> void:
		pass

	func release_pose() -> void:
		pass


## The consent part the command reads: one grant table, no stored config.
class FakeConsent extends CONSENT:
	var granted := {"anal": true, "oral": true}

	func _init() -> void:
		pass

	func allows(key: String) -> bool:
		return bool(granted.get(key, false))


## The HUD toast a refusal writes.
class StatusHud extends HUD:
	var toasts: Array[String] = []

	func _init() -> void:
		pass

	func anatomy_status(text: String, _seconds := 2.0) -> void:
		toasts.append(text)


func run() -> void:
	_check_pose()
	_check_step()
	_check_climax()
	_check_commands()
	_check_release()
	_check_phases()
	if failures == 0:
		print("ACT_ANATOMY_STAGE_PASS")
	finish()


## The act's live pose read is copied into the presentation's own record, once per call.
func _check_pose() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	var view := _view()
	stage.pose(view)
	check_eq(fake.posed, 1, "the start poses the anatomy once")
	check_eq(fake.last_family, "standing", "the anatomy reads the pose family")
	check_eq(fake.last_frame, "standing", "the anatomy reads the pose frame")
	check_eq(fake.last_contact, "body", "the anatomy reads the live contact")
	check(fake.last_target_point.is_equal_approx(Vector3(0.5, 0.0, 0.25)),
		"the anatomy reads the live contact target")
	stage.pose(null)
	check_eq(fake.posed, 1, "a pose without a view writes nothing")


## One fixed step: the phase, the stroke and the shot size, then the two world points.
func _check_step() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	var meter := ctx.readiness as Metered
	meter.live_depth = 0.4
	meter.live_penetration = 0.12
	stage.step(0.02, _view(), "Progress", false)
	check_eq(fake.stages.size(), 1, "each step stages the anatomy once")
	var row: Dictionary = fake.stages[0]
	check_eq(int(row["phase"]), ANATOMY_CORE.Phase.ACTIVE, "the stage carries the live phase")
	check_approx(float(row["depth"]), 0.4, "the stage carries the stroke depth")
	check_approx(float(row["penetration_m"]), 0.12, "the stage carries the penetration")
	check_approx(float(row["size_scale"]), ctx.camera.size_scale, "the stage carries the shot size")
	check_approx(float(row["delta"]), 0.02, "the stage carries the step")
	check(ctx.anatomy_stage.opening().is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"the opening reaches the owners")
	check(ctx.anatomy_stage.mouth().is_equal_approx(Vector3(4.0, 5.0, 6.0)),
		"the mouth point reaches the owners")
	check(ctx.anatomy_stage.hole_ready(), "the hole reads ready while the anatomy can target it")
	check(ctx.anatomy_stage.oral_ready(), "the mouth reads ready while the anatomy can target it")
	fake.frame_at = Vector3.INF
	fake.mouth_at = Vector3.INF
	stage.step(0.02, _view(), "Progress", false)
	check_eq(ctx.anatomy_stage.opening(), Vector3.ZERO, "a missing opening writes the zero sentinel")
	check_eq(ctx.anatomy_stage.mouth(), Vector3.ZERO, "a missing mouth writes the zero sentinel")
	stage.step(0.02, _view(), "Afterglow", false)
	check_eq(int(fake.stages[2]["phase"]), ANATOMY_CORE.Phase.AFTERGLOW,
		"the afterglow phase reaches the anatomy")


## Her climax fires once per act, across a handle replacement: a swap that enters a new handle in
## CLIMAX must not fire the act's climax twice.
func _check_climax() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	stage.step(0.02, _view(), "Progress", true)
	stage.step(0.02, _view(), "Progress", true)
	check_eq(fake.climaxes, 1, "one act fires one anatomy climax")
	var resumed := FakeAct.new()
	ctx.anatomy_act = resumed
	stage.clear_handle()
	check(ctx.anatomy_act == null, "the swap clears the closed handle")
	ctx.anatomy_act = resumed
	stage.step(0.02, _view(), "Progress", true)
	check_eq(resumed.climaxes, 0, "a resumed handle gets no second climax")
	check_eq(resumed.stages.size(), 1, "the cleared stage still steps the new handle")


## V toggles the opening after her consent and N requests the standing oral edge while the anatomy
## allows it; a refusal leaves the pose and names her answer.
func _check_commands() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	stage.step(0.02, _view(), "Progress", false)
	check(ctx.input.request_command(ACT_COMMANDS.HOLE), "the hole command is queued")
	stage.command("Progress", false)
	check_eq(fake.target(), ANATOMY_CORE.Target.ANUS, "V turns the anatomy to the anus")
	stage.command("Progress", false)
	check_eq(fake.target(), ANATOMY_CORE.Target.ANUS, "a command is consumed once")
	ctx.input.request_command(ACT_COMMANDS.HOLE)
	stage.command("Progress", false)
	check_eq(fake.target(), ANATOMY_CORE.Target.VULVA, "V turns the anatomy back")
	var pose := ctx.pose as FakePose
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.requests, 1, "N asks the pose part once")
	check_eq(pose.last_target, CATALOG.STANDING_ORAL, "N requests the standing oral edge")
	check_eq(pose.last_trigger, "oral", "the request is the oral trigger")
	check_eq(pose.last_consent, "oral", "her oral consent travels with the request")
	check_eq(fake.target(), ANATOMY_CORE.Target.MOUTH, "N targets the mouth")
	check_eq(str(fake.last_view.contact_kind), "body",
		"the mouth target leaves the live contact alone")
	pose.handle.id = CATALOG.STANDING_ORAL
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.last_target, CATALOG.STANDING, "N returns from the oral edge")
	check_eq(pose.last_consent, "", "the return edge needs no consent")
	fake.target_now = ANATOMY_CORE.Target.VULVA
	fake.mouth_open = false
	var closed_requests := pose.requests
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.requests, closed_requests, "a closed oral gate leaves the pose alone")
	check_eq(fake.target(), ANATOMY_CORE.Target.VULVA, "a closed oral gate leaves the target")

	var refused := _context()
	var refused_fake := FakeAct.new()
	refused.anatomy_act = refused_fake
	var refused_hud := StatusHud.new()
	refused.hud = refused_hud
	var refused_stage := _stage(refused)
	refused_stage.step(0.02, _view(), "Progress", false)
	(refused.consent as FakeConsent).granted["oral"] = false
	refused.input.request_command(ACT_COMMANDS.ORAL)
	refused_stage.command("Progress", false)
	check_eq((refused.pose as FakePose).requests, 0, "her oral refusal asks for no pose")
	check_eq(refused_fake.target(), ANATOMY_CORE.Target.VULVA,
		"her oral refusal leaves the target")
	check(refused_hud.toasts.has("the pony is not into that"), "her oral refusal is shown")
	refused_hud.free()

	var anal_refused := _context()
	var anal_fake := FakeAct.new()
	anal_refused.anatomy_act = anal_fake
	var anal_hud := StatusHud.new()
	anal_refused.hud = anal_hud
	var anal_stage := _stage(anal_refused)
	anal_stage.step(0.02, _view(), "Progress", false)
	(anal_refused.consent as FakeConsent).granted["anal"] = false
	anal_refused.input.request_command(ACT_COMMANDS.HOLE)
	anal_stage.command("Progress", false)
	check_eq(anal_fake.target(), ANATOMY_CORE.Target.VULVA,
		"her anal refusal leaves the opening")
	check(anal_hud.toasts.has("the pony is not into that"), "her anal refusal is shown")
	(anal_refused.consent as FakeConsent).granted["anal"] = true
	anal_refused.input.request_command(ACT_COMMANDS.HOLE)
	anal_stage.command("Progress", false)
	check_eq(anal_fake.target(), ANATOMY_CORE.Target.ANUS, "her anal consent opens the anus")
	anal_hud.free()

	var dry_ctx := _context()
	var dry := _stage(dry_ctx)
	dry_ctx.input.request_command(ACT_COMMANDS.HOLE)
	dry.command("Progress", false)
	check_empty(dry_ctx.input.take_command(), "a command without an anatomy handle is consumed")
	var cold := _context()
	var cold_fake := FakeAct.new()
	cold.anatomy_act = cold_fake
	var cold_stage := _stage(cold)
	cold.input.request_command(ACT_COMMANDS.HOLE)
	cold_stage.command("Progress", false)
	check_eq(cold_fake.target(), ANATOMY_CORE.Target.ANUS, "a command reads this step's phase")


## The part never ends the handle and drops its context when the Act is over.
func _check_release() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	var view := _view()
	stage.pose(view)
	stage.step(0.02, view, "Progress", false)
	stage.release()
	check(not fake.ended, "the anatomy part never ends the handle")
	check_null(ctx.anatomy_act, "the release drops the anatomy handle")
	stage.pose(view)
	stage.step(0.02, view, "Progress", false)
	check_eq(fake.posed, 1, "a released part poses nothing")
	check_eq(fake.stages.size(), 1, "a released part steps nothing")


## The act's state names and climax phase map onto the anatomy's own phase values.
func _check_phases() -> void:
	check_eq(STAGE.phase_of("Start"), ANATOMY_CORE.Phase.POSING_IN, "the entrance maps")
	check_eq(STAGE.phase_of("Progress"), ANATOMY_CORE.Phase.ACTIVE, "the live act maps")
	check_eq(STAGE.phase_of("Progress", true), ANATOMY_CORE.Phase.CLIMAX, "the climax maps")
	check_eq(STAGE.phase_of("Afterglow"), ANATOMY_CORE.Phase.AFTERGLOW, "the afterglow maps")
	check_eq(STAGE.phase_of("Finish(COMPLETED)"), ANATOMY_CORE.Phase.RESTORE,
		"the restore maps")
	check_eq(STAGE.phase_of("IDLE"), ANATOMY_CORE.Phase.POSING_IN, "an unknown name is the entrance")


func _context() -> T.Context:
	var ctx := T.Context.new()
	ctx.camera = CAMERA.new(null, null)
	ctx.readiness = Metered.new()
	ctx.input = ACT_INPUT.new()
	ctx.input.bind()
	var pose := FakePose.new()
	pose.handle.id = CATALOG.STANDING
	ctx.pose = pose
	ctx.consent = FakeConsent.new()
	return ctx


func _stage(ctx: T.Context) -> STAGE:
	var stage := STAGE.new()
	stage.bind(ctx)
	ctx.anatomy_stage = stage
	return stage


func _view() -> POSE_VIEW:
	var view := POSE_VIEW.new()
	view.family = "standing"
	view.frame = "standing"
	view.contact_kind = "body"
	view.contact_target = Vector3(0.5, 0.0, 0.25)
	return view
