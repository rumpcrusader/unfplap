extends RefCounted
## The pose part a suite drives: one implementation of the whole `PT.Pose` surface, so a suite
## records only the calls its own subject makes instead of restating every pass-through.

const STEP := preload("res://mods/unfplap/shared/pose_step.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const T := preload("res://mods/unfplap/act/types.gd")


## The neutral part: no pose, no verdicts, an empty view. A suite subclasses it and overrides only
## the calls it counts or answers.
class FakePose extends PT.Pose:
	var handle := POSE_VIEW.new()
	var family_name := ""
	var pose := ""

	func request(_pose_id: String) -> bool:
		return true

	func exit() -> bool:
		return false

	func update(_dt: float) -> void:
		pass

	func tick(_tick: STEP) -> void:
		pass

	func present(_tick: STEP) -> void:
		pass

	func steady() -> bool:
		return true

	func idle() -> bool:
		return true

	func view() -> PT.PoseView:
		return handle

	func sway_offset() -> Vector3:
		return Vector3.ZERO

	func place() -> bool:
		return true

	func refit_placement() -> bool:
		return true

	func release_placement() -> void:
		pass

	func rebuild(_pose_id := "", _look := Vector3.ZERO, _camera_at := Vector3.INF) -> bool:
		return false

	func set_start(_look: Vector3, _camera_at: Vector3) -> void:
		pass

	func bind_body(_mare: Node3D) -> void:
		pass

	func unmount_body() -> void:
		pass

	func rebind_contacts(_view: PT.PoseView) -> void:
		pass

	func family() -> String:
		return family_name

	func pose_id() -> String:
		return pose

	func bind(_bindings: BINDINGS) -> void:
		pass

	func tail() -> PT.PoseTail:
		return null

	func act_body() -> PT.PoseActBody:
		return null

	func readiness() -> PT.PoseReadiness:
		return null

	func debug_diagnostics() -> PT.PoseDiagnostics:
		return null

	func request_pose(_target_id: String, _consent := "") -> PT.PoseResult:
		return null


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
