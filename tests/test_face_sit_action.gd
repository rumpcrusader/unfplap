extends "res://mods/unfplap/tests/support/suite.gd"
## The bed face-sit debug action: the pair toggle, its view guard and the pose part's refusal
## message. Pure fakes; no game scene. The refusal order itself is the pose suite's.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/test_face_sit_action.gd

const TABLE := preload("res://mods/unfplap/debug/table.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const PT := preload("res://mods/unfplap/act/pose/types.gd")
const TYPES := preload("res://mods/unfplap/act/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")


## The pose part the action asks: the live view and one edge request. It is a real pose part type,
## so the act's typed context accepts it; every other member is the part's unused surface.
class FakePose extends "res://mods/unfplap/act/pose/types.gd".Pose:
	var view_id := CATALOG.MISSIONARY
	var result_code := "ok"
	var result_reason := ""
	var target := ""
	var trigger := ""
	var requests := 0

	func sway_offset() -> Vector3:
		return Vector3.ZERO

	func view() -> VIEW:
		var live: VIEW = VIEW.new()
		live.id = view_id
		return live

	func request_pose(target_id: String, trigger_id := "",
			_consent := "") -> PT.PoseResult:
		requests += 1
		target = target_id
		trigger = trigger_id
		return PT.PoseResult.make(result_code, result_reason)

	func request(_pose_id: String) -> bool:
		return false

	func exit() -> bool:
		return false

	func update(_dt: float) -> void:
		pass

	func present(_dt: float) -> void:
		pass

	func steady() -> bool:
		return false

	func idle() -> bool:
		return true

	func rebuild(_pose_id := "", _look := Vector3.ZERO, _camera_at := Vector3.INF) -> bool:
		return false

	func set_start(_look: Vector3, _camera_at: Vector3) -> void:
		pass

	func bind_body(_mare: Node3D) -> void:
		pass

	func unmount_body() -> void:
		pass

	func rebind_contacts(_view: VIEW) -> void:
		pass

	func family() -> String:
		return ""

	func pose_id() -> String:
		return ""

	func bind_ctx(_ctx: TYPES.Context) -> void:
		pass

	func tail() -> PT.PoseTail:
		return null

	func act_body() -> PT.PoseActBody:
		return null

	func readiness() -> PT.PoseReadiness:
		return null

	func diagnostics() -> PT.PoseDiagnostics:
		return null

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


## The Act node the debug host returns. It is a real Act type, because the debug executor's host
## read casts to it, and it stays out of the tree so `_ready` never starts an act; only the typed
## context is its own, with the pose part the button reads.
class FakeAct extends "res://mods/unfplap/act/node.gd":
	var ctx := TYPES.Context.new()

	func _init() -> void:
		pass

	func context() -> TYPES.Context:
		return ctx


func run() -> void:
	_check_gate()
	_check_action()
	if failures == 0:
		print("FACE_SIT_ACTION_PASS")
	finish()


func _check_gate() -> void:
	var executor := EXECUTOR.new()
	root.add_child(executor)
	var act := FakeAct.new()
	var pose := FakePose.new()
	act.ctx.pose = pose
	executor.host = EXECUTOR.Host.new()
	check(not executor.facesit_available(), "no live act closes the face-sit gate")
	executor.host.act = func() -> Node: return act
	pose.view_id = CATALOG.STANDING
	check(not executor.facesit_available(), "a standing view closes the face-sit gate")
	pose.view_id = CATALOG.MISSIONARY
	check(executor.facesit_available(), "a missionary view opens the face-sit gate")
	pose.view_id = CATALOG.BED_FACESIT
	check(executor.facesit_available(), "a face-sit view keeps the gate open")
	root.remove_child(executor)
	executor.free()
	act.free()


func _check_action() -> void:
	var executor := EXECUTOR.new()
	root.add_child(executor)
	var act := FakeAct.new()
	var pose := FakePose.new()
	act.ctx.pose = pose
	act.ctx.pose_view = pose.view()
	executor.host = EXECUTOR.Host.new()
	executor.host.act = func() -> Node: return act

	executor.host.act = Callable()
	var guard := TABLE.run("facesit_variant", executor)
	check(pose.requests == 0, "a host without a live act asks the pose part nothing")
	check(guard == "No act.", "a host without a live act is refused")
	executor.host.act = func() -> Node: return act

	pose.view_id = CATALOG.STANDING
	guard = TABLE.run("facesit_variant", executor)
	check(pose.requests == 0, "a standing view asks the pose part nothing")
	check(guard == "Only in a missionary act.", "a standing view is refused")

	pose.view_id = CATALOG.MISSIONARY
	var result := TABLE.run("facesit_variant", executor)
	check(pose.requests == 1 and pose.target == CATALOG.BED_FACESIT,
		"the action requests bed_facesit from missionary")
	check(pose.trigger == "facesit", "the action names its trigger")
	check(result == "Pose bed_facesit: ok.", "the action returns the human result")

	pose.view_id = CATALOG.BED_FACESIT
	TABLE.run("facesit_variant", executor)
	check(pose.requests == 2 and pose.target == CATALOG.MISSIONARY,
		"the action requests missionary from bed_facesit")

	pose.result_code = "refused"
	pose.result_reason = "a kiss is running"
	var refused := TABLE.run("facesit_variant", executor)
	check(pose.requests == 3, "a refused action still asks the pose part")
	check(refused == "Pose refused: a kiss is running.",
		"the action returns the refusal reason")
	act.free()
	root.remove_child(executor)
	executor.free()
