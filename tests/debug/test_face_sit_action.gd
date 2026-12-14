extends "res://mods/unfplap/tests/support/suite.gd"
## The internal bed pose debug actions: the face-sit and cowgirl pair toggles, their view and
## readiness guards, and the pose part's refusal message. Pure fakes; no game scene. The refusal
## order itself is the pose suite's.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/debug/test_face_sit_action.gd

const STEP := preload("res://mods/unfplap/shared/pose_step.gd")
const TABLE := preload("res://mods/unfplap/debug/table.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const HOST := preload("res://mods/unfplap/debug/host.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const TYPES := preload("res://mods/unfplap/act/types.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")


## The readiness the cowgirl gate reads, forced ready: its asset is not authored yet, so the gate
## needs a double that answers both verdicts without a pose engine.
class FakeReadiness extends "res://mods/unfplap/poses/types.gd".PoseReadiness:
	func _init() -> void:
		super(null, null)

	func asset_verdict(_candidate := "") -> PT.PoseVerdict:
		var verdict := PT.PoseVerdict.new()
		verdict.ok = true
		return verdict

	func rig_verdict(_candidate := "") -> PT.PoseVerdict:
		var verdict := PT.PoseVerdict.new()
		verdict.ok = true
		return verdict


## The pose part the action asks: the live view and one edge request. It is a real pose part type,
## so the act's typed context accepts it; every other member is the part's unused surface.
class FakePose extends "res://mods/unfplap/poses/types.gd".Pose:
	var view_id := CATALOG.MISSIONARY
	var result_code := "ok"
	var result_reason := ""
	var target := ""
	var requests := 0
	var readiness_value: PT.PoseReadiness = null

	func sway_offset() -> Vector3:
		return Vector3.ZERO

	func view() -> VIEW:
		var live: VIEW = VIEW.new()
		live.id = view_id
		return live

	func request_pose(target_id: String, _consent := "") -> PT.PoseResult:
		requests += 1
		target = target_id
		return PT.PoseResult.make(result_code, result_reason)

	func place() -> bool:
		return true

	func refit_placement() -> bool:
		return true

	func release_placement() -> void:
		pass

	func request(_pose_id: String) -> bool:
		return false

	func exit() -> bool:
		return false

	func update(_dt: float) -> void:
		pass

	func tick(_tick: STEP) -> void:
		pass

	func present(_tick: STEP) -> void:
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

	func bind(_bindings: BINDINGS) -> void:
		pass

	func tail() -> PT.PoseTail:
		return null

	func act_body() -> PT.PoseActBody:
		return null

	func readiness() -> PT.PoseReadiness:
		return readiness_value

	func debug_diagnostics() -> PT.PoseDiagnostics:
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

	func debug_reload_authored(_candidate := "") -> String:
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
	executor.host = HOST.new()
	check(not executor.facesit_available(), "no live act closes the face-sit gate")
	check(not executor.cowgirl_available(), "no live act closes the cowgirl gate")
	executor.host.act = func() -> Node: return act
	pose.view_id = CATALOG.STANDING
	check(not executor.facesit_available(), "a standing view closes the face-sit gate")
	check(not executor.cowgirl_available(), "a standing view closes the cowgirl gate")
	pose.view_id = CATALOG.MISSIONARY
	check(executor.facesit_available(), "a missionary view opens the face-sit gate")
	check(not executor.cowgirl_available(),
		"a missionary view without readiness keeps the cowgirl gate closed")
	pose.readiness_value = FakeReadiness.new()
	check(executor.cowgirl_available(), "a ready pose and rig open the cowgirl gate")
	pose.view_id = CATALOG.COWGIRL
	check(executor.cowgirl_available(), "a cowgirl view keeps its gate open")
	pose.view_id = CATALOG.MISSIONARY
	act.ctx.metrics.player_pony = true
	check(not executor.cowgirl_available(), "a pony player closes the cowgirl gate")
	act.ctx.metrics.player_pony = false
	act.ctx.headset_view = true
	check(not executor.cowgirl_available(), "a headset eye closes the cowgirl gate")
	act.ctx.headset_view = false
	pose.readiness_value = null
	check(not executor.cowgirl_available(), "a released readiness closes the cowgirl gate")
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
	executor.host = HOST.new()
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

	pose.result_code = "ok"
	pose.result_reason = ""
	executor.host.act = Callable()
	guard = TABLE.run("cowgirl_variant", executor)
	check(pose.requests == 3, "a host without a live act asks the cowgirl edge nothing")
	check(guard == "No act.", "a host without a live act is refused for cowgirl")
	executor.host.act = func() -> Node: return act

	pose.view_id = CATALOG.STANDING
	guard = TABLE.run("cowgirl_variant", executor)
	check(pose.requests == 3, "a standing view asks the cowgirl edge nothing")
	check(guard == "Only in a missionary act.", "a standing view is refused for cowgirl")

	pose.view_id = CATALOG.MISSIONARY
	result = TABLE.run("cowgirl_variant", executor)
	check(pose.requests == 4 and pose.target == CATALOG.COWGIRL,
		"the cowgirl action requests cowgirl from missionary")
	check(result == "Pose cowgirl: ok.", "the cowgirl action returns the human result")

	pose.view_id = CATALOG.COWGIRL
	TABLE.run("cowgirl_variant", executor)
	check(pose.requests == 5 and pose.target == CATALOG.MISSIONARY,
		"the cowgirl action requests missionary from cowgirl")

	pose.result_code = "refused"
	pose.result_reason = "the pose is not steady"
	var cowgirl_refused := TABLE.run("cowgirl_variant", executor)
	check(pose.requests == 6, "a refused cowgirl action still asks the pose part")
	check(cowgirl_refused == "Pose refused: the pose is not steady.",
		"the cowgirl action returns the refusal reason")
	act.free()
	root.remove_child(executor)
	executor.free()
