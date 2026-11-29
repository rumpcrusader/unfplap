extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's anatomy part: the pose at the start and on a fan-out, the per-step phase, depth and
## shot size, one climax per handle, the two command targets and no end of its own.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_anatomy_stage.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")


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


## Her climax fires once per handle, on the first climax step.
func _check_climax() -> void:
	var ctx := _context()
	var fake := FakeAct.new()
	ctx.anatomy_act = fake
	var stage := _stage(ctx)
	stage.step(0.02, _view(), "Progress", true)
	stage.step(0.02, _view(), "Progress", true)
	check_eq(fake.climaxes, 1, "one handle gets one anatomy climax")
	ctx.anatomy_act = FakeAct.new()
	stage.step(0.02, _view(), "Progress", true)
	check_eq((ctx.anatomy_act as FakeAct).climaxes, 1,
		"a new handle gets its own climax")


## V toggles the opening and N asks for the mouth while the anatomy allows it.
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
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(fake.target(), ANATOMY_CORE.Target.MOUTH, "N targets the mouth")
	check_eq(str(fake.last_view.contact_kind), "body",
		"the mouth target leaves the live contact alone")
	fake.target_now = ANATOMY_CORE.Target.VULVA
	fake.mouth_open = false
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(fake.target(), ANATOMY_CORE.Target.VULVA, "a closed oral gate leaves the target")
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
