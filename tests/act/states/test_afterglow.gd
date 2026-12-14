extends "res://mods/unfplap/tests/support/suite.gd"
## The held afterglow: the row gives both families a target and a flick, the state applies each
## once, the tail handle's writes reach whichever tail modifier the pose profile installed, and the
## close window runs without a summary.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/states/test_afterglow.gd

const STEP := preload("res://mods/unfplap/shared/pose_step.gd")
const AFTERGLOW_PRESENTATION := preload("res://mods/unfplap/act/afterglow_presentation.gd")
const AFTERGLOW := preload("res://mods/unfplap/act/states/afterglow.gd")
const MODIFIERS := preload("res://mods/unfplap/poses/modifiers.gd")
const TAIL_LAY := preload("res://mods/unfplap/poses/tail_lay.gd")
const TAIL_POSE := preload("res://mods/unfplap/body/tail_pose.gd")
const POSE_TYPES := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const T := preload("res://mods/unfplap/act/types.gd")


## The wing return only advances while it is active.
class FakeWings extends WINGS:
	var ticks := 0

	func _init() -> void:
		pass

	func _wing_return_tick(_delta: float) -> void:
		ticks += 1


## The modifier table as the tail handle reaches it: the afterglow's two writes recorded.
class FakeMods extends RefCounted:
	var targets: Array[float] = []
	var flicks: Array[int] = []

	func tail_target(value: float) -> void:
		targets.append(value)

	func flick(count: int) -> void:
		flicks.append(count)


## The pose part the afterglow applies its row to: only the mouth release, the settle and the tail
## handle it calls.
class FakePose extends POSE_TYPES.Pose:
	var settles := 0
	var mouth_releases := 0
	var handle: POSE_TYPES.PoseTail = null

	func place() -> bool:
		return true

	func refit_placement() -> bool:
		return true

	func release_placement() -> void:
		pass

	func request(_pose_id: String) -> bool:
		return true

	func exit() -> bool:
		return false

	func update(_dt: float) -> void:
		pass

	func tick(_tick: POSE_TYPES.STEP) -> void:
		pass

	func present(_tick: POSE_TYPES.STEP) -> void:
		pass

	func steady() -> bool:
		return true

	func idle() -> bool:
		return true

	func view() -> POSE_TYPES.PoseView:
		return null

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

	func rebind_contacts(_view: POSE_TYPES.PoseView) -> void:
		pass

	func family() -> String:
		return ""

	func pose_id() -> String:
		return ""

	func bind(_bindings: BINDINGS) -> void:
		pass

	func tail() -> POSE_TYPES.PoseTail:
		return handle

	func act_body() -> POSE_TYPES.PoseActBody:
		return null

	func readiness() -> POSE_TYPES.PoseReadiness:
		return null

	func debug_diagnostics() -> POSE_TYPES.PoseDiagnostics:
		return null

	func request_pose(_target_id: String, _consent := "") -> POSE_TYPES.PoseResult:
		return POSE_TYPES.PoseResult.make("refused")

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
		settles += 1

	func fade_out() -> void:
		pass

	func apply_live_settings() -> void:
		pass

	func debug_reload_authored(_candidate := "") -> String:
		return ""

	func release_mouth_contact() -> void:
		mouth_releases += 1

	func pose_changed() -> void:
		pass

	func leave_pose_start() -> void:
		pass

	func leave_pose_body() -> void:
		pass

	func release_pose() -> void:
		pass


var _presentation: AFTERGLOW_PRESENTATION
var _mods: FakeMods
var _tail: POSE_TYPES.PoseTail


func before() -> void:
	_presentation = AFTERGLOW_PRESENTATION.new()
	_presentation.wire(null, null)
	_mods = FakeMods.new()
	_tail = POSE_TYPES.PoseTail.new(_mods)


func run() -> void:
	_check_rows()
	_check_state_apply()
	_check_close_window()
	_check_wing_return()
	_check_handle_routes()
	if failures == 0:
		print("AFTERGLOW_PASS")
	finish()


## Both families ask for a raised tail and a flick: the held afterglow applies the row for a bed act
## as well as a standing one.
func _check_rows() -> void:
	for family: String in ["bed", "standing"]:
		var view := VIEW.new()
		view.family = family
		_presentation.bind_view(view)
		var row := _presentation.presentation()
		check(row.tail_target > 0.0, "the %s afterglow row raises her tail" % family)
		check(row.tail_flicks > 0, "the %s afterglow row asks for a flick" % family)


## The state applies the row once: one target, one flick and the pose settles first.
func _check_state_apply() -> void:
	var view := VIEW.new()
	view.family = "missionary"
	_presentation.bind_view(view)
	var pose := FakePose.new()
	pose.handle = _tail
	var ctx := T.Context.new()
	ctx.pose = pose
	ctx.pose_view = pose.view()
	ctx.afterglow = _presentation
	var state := AFTERGLOW.new()
	state.call("_apply_presentation", ctx, _presentation)
	var row := _presentation.presentation()
	check_eq(pose.mouth_releases, 1, "the afterglow releases the mouth contact once")
	check_eq(pose.settles, 1, "the afterglow settles the pose once")
	check_eq(_mods.targets, [row.tail_target], "the afterglow applies the row's tail target once")
	check_eq(_mods.flicks, [row.tail_flicks], "the afterglow applies the row's flick once")


## The standing close window runs without a summary and records the caress; a bed afterglow has no
## window and a cancel closes it without the reward.
func _check_close_window() -> void:
	var view := VIEW.new()
	view.family = "standing"
	view.afterglow_row = {"close_window": true}
	_presentation.bind_view(view)
	_presentation.caress_active = Callable(self, "_caressed")
	_presentation.begin()
	for _step in 90:
		_presentation.close_tick(0.1)
	check(_presentation.close_rewarded, "the standing close window runs")
	check(_presentation.close_caress_earned, "the caress earns the close reward")
	var cancelled := VIEW.new()
	cancelled.family = "standing"
	cancelled.afterglow_row = {"close_window": true}
	_presentation.bind_view(cancelled)
	_presentation.begin()
	_presentation.cancel_close()
	check(not _presentation.close_rewarded, "a cancel closes the window without the reward")


func _caressed() -> bool:
	return true


## The held state owns the wing return tick; it advances only while the fold is active.
func _check_wing_return() -> void:
	var wings := FakeWings.new()
	wings.afterglow_tick(0.1)
	check_eq(wings.ticks, 0, "an idle wing return does not tick")
	wings.set("_wing_returning", true)
	wings.afterglow_tick(0.1)
	check_eq(wings.ticks, 1, "the active wing return takes the state's tick")


## The tail handle's writes are the modifier table's, and the bed profile installs the lay instead
## of the standing tail: both live tails must take the target and the flick, or a bed act's afterglow
## moves nothing.
func _check_handle_routes() -> void:
	var standing := MODIFIERS.new(null)
	var bed := MODIFIERS.new(null)
	var pose_tail := TAIL_POSE.new()
	var lay := TAIL_LAY.new()
	# The two profile-owned tails, pinned on purpose: this asserts the routing, not the install.
	standing.set("_tail", pose_tail)
	bed.set("_tail_lay", lay)
	standing.tail_target(0.55)
	standing.flick(2)
	bed.tail_target(0.35)
	bed.flick(2)
	check(near(float(pose_tail.target_amount), 0.55), "the standing tail takes the target")
	check(near(float(pose_tail.get("_flick_cycles")), 2.0), "the standing tail takes the flick")
	check(near(float(lay.lift_target), 0.35), "the bed tail takes the target")
	check(near(float(lay.get("_flick_cycles")), 2.0), "the bed tail takes the flick")
	check_eq(float(lay.get("_flick_time")), 0.0, "the bed tail's flick starts on the next frame")
	# A rebuilt pose settles both live tails; the bed lay's own slow fade must not replay.
	standing.settle()
	bed.settle()
	check(near(float(pose_tail.amount), 1.0), "settle puts the standing tail at full")
	check(near(float(lay.amount), 1.0), "settle puts the bed tail lay at full")
	check(near(float(lay.lift_amount), 0.0) and near(float(lay.lift_target), 0.0),
		"settle clears the bed tail's lift")
	pose_tail.free()
	lay.free()
