extends RefCounted
## The pose part's own types. Imported as `const PT` in production and `const PoseTypes` where a
## hands or kiss file names it beside its own model.
##
## The Act sees only the abstract `Pose` surface; the verdicts, the diagnostics rows, the tail and
## the act body are typed handles the pose engine returns. A handle is a view of the live engine,
## never a second authority.

## The read model the presentation parts read; the session fills it.
const PoseView := preload("res://mods/unfplap/shared/pose_view.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const DIAG := preload("res://mods/unfplap/act/pose/diagnostics.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const Camera := preload("res://mods/unfplap/act/camera/camera.gd")
const Placement := preload("res://mods/unfplap/act/pose/placement.gd")
const Stool := preload("res://mods/unfplap/act/stool.gd")
const AnatomyStage := preload("res://mods/unfplap/act/anatomy_stage.gd")
const Readiness := preload("res://mods/unfplap/act/readiness/part.gd")
const ActInput := preload("res://mods/unfplap/act/input.gd")
const BodySession := preload("res://mods/unfplap/act/body/session.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")

## The pose's phase. `NONE` is the absence of a pose, not a state class; request is the entry.
enum Phase { NONE, ENTERING, STEADY, TRANSITIONING, EXITING }


## The typed handles and plain values the pose package reads. The Act fills it as each body-bound
## part appears and hands the one record to the package, so a part built early still sees a later
## handle. A handle left null is the part this act does not run, so a suite's partial fixture needs
## no placeholder. It is a record of handles, never the Act's context: the per-frame values arrive
## on the tick.
class PoseBindings extends RefCounted:
	## Her stable presented-body handle and the player's stable rig handle.
	var body: Body = null
	var player: PlayerBody = null
	var camera: Camera = null
	## The pose part itself, the one handle the placement, the standing body and the contact
	## drivers reach their own read model through. The session writes it at construction.
	var pose: Pose = null
	var pose_view: PoseView = null
	var placement: Placement = null
	var stool: Stool = null
	var anatomy_stage: AnatomyStage = null
	var readiness: Readiness = null
	var input: ActInput = null
	var body_session: BodySession = null
	var dialogue: Dialogue = null
	var mare_id := ""
	var request: Types.ActStartRequest = null
	## The act's fixed step, for a part the pose driver calls outside the tick.
	var physics_delta := 0.0


## One pose request's verdict; `ok` is true only for the accepted code.
class PoseResult extends RefCounted:
	var ok := false
	var code := ""
	var reason := ""

	static func make(code_value: String, reason_text := "") -> PoseResult:
		var out := PoseResult.new()
		out.code = code_value
		out.ok = code_value == "ok"
		out.reason = reason_text
		return out


## The start values the settings cannot supply.
class PoseStart extends RefCounted:
	var pose_id := ""
	var look := Vector3.ZERO
	var camera_at := Vector3.INF


## The standing tail, as consumers move it.
class PoseTail extends RefCounted:
	var _mods: Variant = null

	func _init(mods: Variant) -> void:
		_mods = mods

	## The lift/flick weight the afterglow sets.
	func target(value: float) -> void:
		if _mods != null:
			_mods.tail_target(value)

	func flick(count: int) -> void:
		if _mods != null:
			_mods.flick(count)

	## The thrust wave the reaction facade adds at the stroke.
	func thrust(weight: float) -> void:
		if _mods != null:
			_mods.thrust(weight)

	## The release's break: a handle must never be the thing that keeps the modifier table, and
	## through it the engine, alive. Every call on a released handle is a no-op.
	func _release_graph() -> void:
		_mods = null


## One asset or rig readiness answer.
class PoseVerdict extends RefCounted:
	var ok := false
	var reason := ""
	var missing: Array[String] = []


## The asset and rig verdicts the scene gate reads.
class PoseReadiness extends RefCounted:
	var _session: Variant = null
	var _assets: Variant = null
	var _rig_checked := false
	var _rig_skeleton := 0
	var _rig_revision := -1
	var _rig_asset_path := ""
	var _rig_missing_bones: Array[String] = []

	func _init(session: Variant, assets: Variant) -> void:
		_session = session
		_assets = assets

	## The candidate's pose-asset verdict, with the gate row's reason.
	func asset_verdict(candidate := "") -> PoseVerdict:
		var verdict := PoseVerdict.new()
		if _assets == null:
			verdict.reason = "pose_asset: released"
			return verdict
		var spec: Variant = _assets.candidate_spec(candidate)
		if spec == null:
			verdict.reason = "pose_asset: no pose"
			return verdict
		var asset: Variant = _assets.asset_for_spec(spec)
		if asset == null:
			verdict.reason = "pose_asset: no asset for %s" % str(spec.id)
			return verdict
		if not asset.available:
			var why: String = asset.error
			verdict.reason = "pose_asset: %s" % (why if not why.is_empty() else "not loaded")
			return verdict
		if not asset.usable(str(spec.frame)):
			verdict.reason = "pose_asset: %s asset in a %s pose" % [asset.frame, str(spec.frame)]
			return verdict
		verdict.ok = true
		return verdict

	## The candidate's rig verdict: the authored bones the live rig lacks, cached per skeleton and
	## asset revision.
	func rig_verdict(candidate := "") -> PoseVerdict:
		var verdict := PoseVerdict.new()
		if _session == null or _assets == null:
			return verdict
		var pony: Variant = _session._pony()
		var sk: Variant = pony.get("skeleton") if is_instance_valid(pony) else null
		if not sk is Skeleton3D:
			return verdict
		var skeleton := sk as Skeleton3D
		var instance := skeleton.get_instance_id()
		var asset_path: String = _assets.asset_path_for(candidate)
		if asset_path.is_empty():
			asset_path = AUTHORED.PATH
		if _rig_checked and instance == _rig_skeleton and _rig_revision == AUTHORED.revision \
				and _rig_asset_path == asset_path:
			verdict.missing = _rig_missing_bones
		else:
			_rig_checked = true
			_rig_skeleton = instance
			_rig_revision = AUTHORED.revision
			_rig_asset_path = asset_path
			_rig_missing_bones = _assets.diagnostic_asset(candidate).missing_bones(skeleton)
			verdict.missing = _rig_missing_bones
		verdict.ok = verdict.missing.is_empty()
		verdict.reason = _rig_reason(verdict.missing)
		return verdict

	## The release's break: the verdict handle stops viewing the engine and its asset table, so a
	## verdict held by a consumer cannot keep the engine graph alive. Its answers stay false.
	func _release_graph() -> void:
		_session = null
		_assets = null
		_reset()

	## Clear the cache after a pose-scope leave or a release.
	func _reset() -> void:
		_rig_checked = false
		_rig_skeleton = 0
		_rig_revision = -1
		_rig_asset_path = ""
		_rig_missing_bones = []

	func _rig_reason(missing: Array[String]) -> String:
		if missing.is_empty():
			return ""
		var names: PackedStringArray = []
		for i in mini(3, missing.size()):
			names.append(str(missing[i]))
		var text := "pose_rig: missing %s" % ", ".join(names)
		if missing.size() > 3:
			text += " (+%d more)" % (missing.size() - 3)
		return text


## The debug rows.
class PoseDiagnostics extends RefCounted:
	var _diag: DIAG = null

	func _init(diag: DIAG) -> void:
		_diag = diag

	func debug_state_rows(state: int) -> Array[String]:
		if _diag == null:
			return []
		return _diag.debug_state_rows(state)

	func debug_gaze_rows() -> Array[String]:
		if _diag == null:
			return []
		return _diag.debug_gaze_rows()

	func debug_contact_rows() -> Array[String]:
		if _diag == null:
			return []
		return _diag.debug_contact_rows()

	## The release's break: the diagnostics handle drops the module that reads the engine, so a
	## debug panel that still holds this handle reads empty rows instead of a released session.
	func _release_graph() -> void:
		_diag = null


## The act's own Anon body, as consumers see it.
class PoseActBody extends RefCounted:
	var _act_body: Variant = null

	func _init(act_body: Variant) -> void:
		_act_body = act_body

	## True while the adapter is installed and active.
	func live() -> bool:
		return _act_body != null and _act_body.live()

	func mouth_point() -> Vector3:
		return _act_body.mouth_point() if _act_body != null else Vector3.INF

	## The adapter's placed eye transform, or null while it has not cached one.
	func eye_transform() -> Variant:
		return _act_body.eye_transform() if _act_body != null else null

	## His placed avatar's world transform.
	func transform() -> Transform3D:
		return _act_body.transform() if _act_body != null else Transform3D.IDENTITY

	func refresh_palm() -> void:
		if _act_body != null:
			_act_body.refresh_palm()

	## The adapter node, or null outside a bed act body.
	func node() -> Node:
		return _act_body.node() if _act_body != null else null

	## The release's break: the act-body handle stops viewing the host, so an afterglow or a debug
	## reader that still holds it reads an absent body instead of a released engine.
	func _release_graph() -> void:
		_act_body = null


## The Act's pose part. One per act; the Act requests poses and reads when they settle. This is the
## whole surface the Act and the presentation parts see; the phase stays inside the session.
@abstract
class Pose extends RefCounted:
	## Enter from NONE, or switch from STEADY. False while a blend is running.
	@abstract
	func request(pose_id: String) -> bool

	## Start the exit. False when there is no live pose.
	@abstract
	func exit() -> bool

	@abstract
	func update(dt: float) -> void

	## One fixed step with the frame's record: the update work, then the pose group this part owns.
	@abstract
	func tick(tick: T.Tick) -> void

	## One render frame. It reads the live view the tick settled, not the record.
	@abstract
	func present(tick: T.Tick) -> void

	## The entrance or transition blend is done.
	@abstract
	func steady() -> bool

	## There is no live pose; the exit has settled.
	@abstract
	func idle() -> bool

	@abstract
	func view() -> PoseView

	## The pose family the act is in; empty before the first request.
	@abstract
	func family() -> String

	## The pose id the act is in; empty before the first request.
	@abstract
	func pose_id() -> String

	## The standing body sway's last world offset; zero while no sway is installed.
	@abstract
	func sway_offset() -> Vector3

	## Rebuild the live pose on a new skeleton after a body swap; empty ids keep the act's pose.
	@abstract
	func rebuild(pose_id := "", look := Vector3.ZERO, camera_at := Vector3.INF) -> bool

	## The one start aim the entrance uses.
	@abstract
	func set_start(look: Vector3, camera_at: Vector3) -> void

	## Re-bind the posed body and the act's read model after a swap.
	@abstract
	func bind_body(mare: Node3D) -> void

	## Remove the old body's pose claims without breaking the part graph: the pose node, the
	## modifiers, the space and the contact captures go while the pose id, the family and the engine
	## stay for the rebuild on the new body.
	@abstract
	func unmount_body() -> void

	## Re-begin the oral/face contact drivers after a swap rebuilt the stage points.
	@abstract
	func rebind_contacts(view: PoseView) -> void

	## Point the package at the Act's typed handles. The Act fills the record after every part
	## exists and calls this once; a session built without one keeps an empty record.
	@abstract
	func bind(bindings: PoseBindings) -> void

	## The standing tail, the act's Anon body and the asset/rig verdict handles.
	@abstract
	func tail() -> PoseTail

	@abstract
	func act_body() -> PoseActBody

	@abstract
	func readiness() -> PoseReadiness

	@abstract
	func debug_diagnostics() -> PoseDiagnostics

	## One authored edge or one command against the live control set.
	@abstract
	func request_pose(target_id: String, consent := "") -> PoseResult

	@abstract
	func request_command(command_id: String) -> bool

	## The pre-act bone snapshot and its one restore.
	@abstract
	func snapshot_bones() -> void

	@abstract
	func restore_bones() -> void

	## The render-time operations the camera and the presentation call.
	@abstract
	func write_render_frame(body_scale: float) -> void

	@abstract
	func follow_space(family: String) -> void

	@abstract
	func set_head_back(value: float) -> void

	@abstract
	func aim_look(point: Vector3, climaxing: bool) -> void

	@abstract
	func trigger_ear_twitch(impact: float) -> void

	@abstract
	func stance_neck_point() -> Vector3

	@abstract
	func settle() -> void

	@abstract
	func fade_out() -> void

	@abstract
	func apply_live_settings() -> void

	@abstract
	func debug_reload_authored(candidate := "") -> String

	@abstract
	func release_mouth_contact() -> void

	@abstract
	func pose_changed() -> void

	## The one pose teardown ledger's steps; `exit()` runs them in this order as it settles.
	@abstract
	func leave_pose_start() -> void

	@abstract
	func leave_pose_body() -> void

	@abstract
	func release_pose() -> void
