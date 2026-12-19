extends "res://mods/unfplap/tests/support/suite.gd"
## The start ledger and the standing placement: the scene snapshot follows the stand-up, a standing
## act skips it, a cradle lays her on the mattress before it, the footstool is placed on the solved
## spot, the placement writes his yaw, eye and position and locks the camera facing, and a bed act
## or an unsolvable spot writes nothing. The stance trim eases the placed eye line down and gives
## it back.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/states/test_start.gd

const START := preload("res://mods/unfplap/act/states/start.gd")
const PLACEMENT := preload("res://mods/unfplap/poses/placement.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const STOOL := preload("res://mods/unfplap/act/stool.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_TYPES := preload("res://mods/unfplap/act/body/types.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const ANON_NODE := preload("res://mods/unfplap/anatomy/anon/node.gd")
const INTERACTOR := preload("res://player/interactor.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MARE_ID := "start_mare"
## The rig's spot before a placement; far from her so a solved target cannot be mistaken for it.
const RIG_AT := Vector3(3.0, 0.0, 3.0)
## The shipped floor under a solved standing spot, and the lift a placed footstool adds.
const FLOOR_Y := 0.25
const STOOL_LIFT := 0.2


## The roster's two predicates; every live body is ready and available.
class StubMares extends MARES:
	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func reconciled(_handle: BODY) -> bool:
		return true


## The HUD calls the start makes, recorded where the ledger needs it.
class StubHud extends HUD:
	func _init() -> void:
		pass

	func act_inventory(_hidden: bool) -> void:
		pass

	func hide_prompt() -> void:
		pass

	func card(_facts: Variant) -> void:
		pass

	func hide_act() -> void:
		pass

	func hide_all() -> void:
		pass


## The dialogue calls the start makes; the line channel itself is not this suite's subject.
class StubDialogue extends DIALOGUE:
	func _init() -> void:
		pass

	func begin_act(_live: Variant, _now: float, _gap: float) -> void:
		pass

	func reset(_now: float, _gap: float) -> void:
		pass

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func last_spoken_at() -> float:
		return 0.0


## The scene lease the start takes: the carry it frees, the navigator it claims and the scene token
## it captures, recorded. The token itself is the real one.
class StubHold extends HOLD:
	var log: Array[String] = []
	var carries := 0
	var snapshots := 0

	func release_carry() -> bool:
		carries += 1
		log.append("carry")
		return true

	func claim_nav(_owner_id: String) -> bool:
		return true

	func capture_scene(bed: Node3D) -> void:
		snapshots += 1
		log.append("snapshot")
		super.capture_scene(bed)


## The per-act footstool: the case loan, the floor read and the one placement, recorded.
class StubStool extends STOOL:
	var reset_calls := 0
	var taken := 0
	var place_calls := 0
	var floor_calls := 0
	var last_target := Vector3.INF
	var last_yaw := 0.0
	var floor_before_place := false
	var lift := 0.0

	func _init() -> void:
		pass

	func reset() -> void:
		reset_calls += 1
		active = false
		lifted = false

	func needed_count() -> int:
		return 1

	func case_count() -> int:
		return 2

	func take_items(need: int) -> bool:
		taken = need
		active = true
		count = need
		return true

	func floor_y_at(_at: Vector3, _body: PLAYER_BODY) -> float:
		floor_calls += 1
		return FLOOR_Y

	func place(target: Vector3, yaw: float, floor: float) -> Vector3:
		place_calls += 1
		floor_before_place = floor_calls > 0
		last_target = target
		last_yaw = yaw
		lifted = true
		return Vector3(target.x, floor + lift, target.z)


## The standing placement, recorded: the probe replaces it to show where the start calls it.
class StubPlacement extends PLACEMENT:
	var log: Array[String] = []

	func place() -> bool:
		log.append("placement")
		return true

	func release() -> void:
		pass


## The anatomy stage's one player node, recording the pelvis reset a body change must issue.
class StubAnonNode extends ANON_NODE:
	var resets := 0

	func _init() -> void:
		pass

	func reset_pelvis() -> void:
		resets += 1


class StubStage extends STAGE:
	var anon_node := StubAnonNode.new()

	func _init() -> void:
		pass

	func anon() -> ANON_NODE:
		return anon_node


## The player's live form as the game reports it to the placement: a pony-form driver in the tree.
class PonyForm extends Node:
	var form := {"kind": "pony", "age": "adult"}


## Her authored neck line and the pose config the placement reads, without a pose engine.
class StubPose extends FAKE_POSE.FakePose:
	var neck := Vector3.INF
	var snapped := 0
	var placement: Variant = null
	var log: Array[String] = []

	func snapshot_bones() -> void:
		snapped += 1

	func stance_neck_point() -> Vector3:
		return neck

	func place() -> bool:
		log.append("placement")
		return placement.place() if placement != null else true

	func refit_placement() -> bool:
		log.append("placement")
		return placement.refit() if placement != null else true

	func release_placement() -> void:
		log.append("placement")
		if placement != null:
			placement.release()

	func request_pose(_target_id: String, _consent := "") -> PT.PoseResult:
		return PT.PoseResult.make("refused")


## The camera view, recorded: the act's entry clears the facing, the placement locks it and rebases
## the view onto the placed rig.
class FakeView extends CAMERA_VIEW:
	var order: Array[String] = []
	var facing := Transform3D.IDENTITY
	var facings := 0

	func reset() -> void:
		order.append("reset")
		super.reset()

	func begin_facing(transform: Transform3D) -> void:
		order.append("facing")
		facings += 1
		facing = transform
		super.begin_facing(transform)

	func prepare() -> void:
		order.append("prepare")

	func tick() -> void:
		order.append("tick")

	func mount() -> void:
		order.append("mount")


## The camera the act's parts read, recording the look the placement writes through its own typed
## entry instead of the removed host callback.
class RecordingCamera extends CAMERA:
	var looks: Array[Vector2] = []

	func note_look(yaw: float, pitch: float) -> void:
		super.note_look(yaw, pitch)
		looks.append(Vector2(yaw, pitch))


## Anon's rig in a suite: the eye fields the placement writes and the stand-up the setup calls.
class FakeRig extends CharacterBody3D:
	var log: Array[String] = []
	var camera: Camera3D = null
	var _stand_eye := 1.7
	var _eye_height := 1.7
	var _pitch := 0.0
	var eye_y := NAN
	var eye_report := 1.7

	func eye_height() -> float:
		return eye_report

	func _set_eye_y(y: float) -> void:
		eye_y = y

	func force_stand_up() -> void:
		log.append("stand_up")


## Her body in a suite: only an explicit reset moves her.
class FakeMare extends Node3D:
	var motions := 0
	var postures: Array[String] = []
	var sleeping := false
	var posture := "stand"

	func reset_motion(transform: Transform3D) -> void:
		motions += 1
		global_transform = transform

	func request_posture(name: String) -> void:
		postures.append(name)


## The start ledger, recorded: the scene steps run for real, and the pose build and presentation are
## replaced so the order reads without an act body. The presentation mode runs the real one.
class ProbeStart extends START:
	var log: Array[String] = []
	var full_presentation := false

	func _read_profile(_act: T.Act) -> void:
		log.append("profile")

	func _build_pose(_parts: T.Parts) -> bool:
		log.append("pose")
		return true

	func _run_setup(act: T.Act, parts: T.Parts) -> bool:
		log.append("setup")
		return super._run_setup(act, parts)

	func _begin_presentation(act: T.Act, parts: T.Parts) -> void:
		if full_presentation:
			super._begin_presentation(act, parts)
			return
		log.append("presentation")
		parts.pose.place()


var _world: Node
var _mare: FakeMare
var _rig: FakeRig
var _mares: StubMares
var _act: T.Act
var _parts: T.Parts
var _stool: StubStool
var _view: FakeView
var _pose: StubPose
var _hold: StubHold
## The process-scope stubs are Nodes: one pair for every case, freed with the suite.
var _hud: StubHud
var _dialogue: StubDialogue
## The one real placement a case drives; released at the next case and at teardown.
var _placement: PLACEMENT = null
## The bindings that placement holds, kept for the case because the placement holds them weakly.
var _placement_bindings: BINDINGS = null
var _stage: StubStage = null
## The camera the placement's typed look write lands on; its list is the case's look log.
var _camera: RecordingCamera = null
## The live player-form driver a pony-front case installs, or null for a human one.
var _pony_form_node: PonyForm = null
## The shared ledger order the fakes and the probe append to; one array, cleared per case.
var _log: Array[String] = []
var _looks: Array[Vector2] = []


func before() -> void:
	_pony_form(false)
	_world = Node.new()
	_world.name = "StartSuiteWorld"
	root.add_child(_world)
	_mare = FakeMare.new()
	root.add_child(_mare)
	_rig = FakeRig.new()
	root.add_child(_rig)
	_mares = StubMares.new()
	_act = T.Act.new()
	_parts = T.Parts.new()
	_hud = StubHud.new()
	_dialogue = StubDialogue.new()
	WORLD.bind_world(_world)
	WORLD.bind_player(_rig)


func teardown() -> void:
	_pony_form(false)
	_release_placement()
	if _stage != null and is_instance_valid(_stage.anon_node):
		_stage.anon_node.free()
	if _parts != null and _parts.body_session != null:
		_parts.body_session.release_graph()
		_parts.body_session = null
	WORLD.unbind()
	for node: Node in [_mare, _rig, _world, _mares, _hud, _dialogue]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_ledger_order()
	_check_hold_scene_restore()
	_check_cradle_placement()
	_check_standing_skips_snapshot()
	_check_stool_pose()
	_check_presentation_placement()
	_check_placement_writes()
	_check_refit()
	_check_refit_before_place()
	_check_placement_form()
	_check_start_placement_size()
	_check_eye_scale()
	_check_pose_in()
	_check_no_write_for_bed()
	_check_no_write_non_finite()
	_check_pony_front()
	_check_release_restores()
	_check_stand_trim()
	_check_stand_trim_restore()
	if failures == 0:
		print("ACT_START_PASS")
	finish()


## The one context every case reads: the request, the parts the ledger touches and the pose view the
## placement measures from.
func _context(pose: String, bed: Node3D = null, source := "bed_side") -> T.Parts:
	_log.clear()
	_stool = StubStool.new()
	_view = FakeView.new()
	_pose = StubPose.new()
	_pose.log = _log
	_pose.handle.family = "standing" if pose == CATALOG.STANDING else "bed"
	_pose.handle.pose_config = {"gaps": {"same height": 0.5, "canon": 0.3}}
	_pose.neck = Vector3(0.0, 1.9, 0.0)
	var placement := StubPlacement.new()
	placement.log = _log
	if _stage != null and is_instance_valid(_stage.anon_node):
		_stage.anon_node.free()
	_stage = StubStage.new()
	_rig.log = _log
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = _mare
	request.mare_id = MARE_ID
	request.pose = pose
	request.source = source
	request.bed = bed
	request.is_private = true
	var parts: T.Parts = _parts
	if parts.body_session != null:
		parts.body_session.release_graph()
		parts.body_session = null
	_act.request = request
	_act.mare = BODY.new(_mare, MARE_ID, null)
	_act.player = PLAYER_BODY.new(_rig, _rig)
	_hold = StubHold.new(_act.mare, _act.player)
	_hold.log = _log
	_act.mare_id = MARE_ID
	_act.metrics = Types.ActMetrics.new()
	_act.metrics.pony_id = MARE_ID
	parts.mares = _mares
	parts.pose = _pose
	parts.pose_view = _pose.view()
	parts.hold = _hold
	parts.stool = _stool
	parts.hands = HANDS.new(_act.mare, _act.player, _pose, {})
	parts.input = ACT_INPUT.new()
	parts.input.bind()
	_camera = RecordingCamera.new(_act.player, _act.mare, _pose, parts.pose_view, _view)
	parts.camera = _camera
	parts.hud = _hud
	parts.dialogue = _dialogue
	parts.body_session = SESSION.new(_session_bindings(parts), root)
	return parts


## The typed handles the pose package reads, as the Act node would fill them.
func _pose_bindings(parts: T.Parts) -> BINDINGS:
	var bindings := BINDINGS.new()
	bindings.body = _act.mare
	bindings.player = _act.player
	bindings.camera = parts.camera
	bindings.pose = parts.pose
	bindings.pose_view = parts.pose_view
	bindings.stool = parts.stool
	bindings.anatomy_stage = _stage
	bindings.readiness = parts.readiness
	bindings.input = parts.input
	bindings.dialogue = parts.dialogue
	bindings.mare_id = _act.mare_id
	bindings.request = _act.request
	bindings.physics_delta = 0.0
	return bindings


## The typed handles the body session drives, as the Act node would fill them.
func _session_bindings(parts: T.Parts) -> BODY_TYPES.BodyBindings:
	var bindings := BODY_TYPES.BodyBindings.new()
	bindings.pose = parts.pose
	bindings.camera = parts.camera
	bindings.hands = parts.hands
	bindings.anatomy_stage = _stage
	bindings.hold = parts.hold
	bindings.stool = parts.stool
	bindings.mare = _act.mare
	bindings.player = _act.player
	bindings.mare_id = _act.mare_id
	bindings.pose_id = _act.request.pose
	bindings.bed = _act.request.bed
	return bindings


## The player's live form as the base game reports it: a pony-form driver in the tree for the
## check, and none for the human cases.
func _pony_form(on: bool) -> void:
	if on and _pony_form_node == null:
		_pony_form_node = PonyForm.new()
		root.add_child(_pony_form_node)
		_pony_form_node.add_to_group("player_pony_form")
	elif not on and _pony_form_node != null:
		root.remove_child(_pony_form_node)
		_pony_form_node.free()
		_pony_form_node = null


## Every recorded value back to its starting state, and the callbacks the placement writes through.
func _prepare_rig() -> void:
	_log.clear()
	_looks.clear()
	_view.order.clear()
	_view.facings = 0
	_view.facing = Transform3D.IDENTITY
	_stool.reset_calls = 0
	_stool.taken = 0
	_stool.place_calls = 0
	_stool.floor_calls = 0
	_stool.last_target = Vector3.INF
	_stool.last_yaw = 0.0
	_stool.floor_before_place = false
	_stool.lift = 0.0
	_stool.active = false
	_mare.motions = 0
	_mare.global_transform = Transform3D.IDENTITY
	_rig.global_transform = Transform3D(Basis.IDENTITY, RIG_AT)
	_rig.rotation.y = 0.5
	_rig.velocity = Vector3.ZERO
	_rig._stand_eye = 1.65
	_rig._eye_height = 1.65
	_rig._pitch = 0.2
	_rig.eye_y = NAN
	_rig.eye_report = 1.65
	if _camera != null:
		_camera.looks.clear()
		_looks = _camera.looks


## The one real placement, bound to this case's typed handles. The previous one gives them back
## first, so the part's own reference never outlives the case.
func _new_placement(parts: T.Parts) -> PLACEMENT:
	_release_placement()
	_placement = PLACEMENT.new()
	_placement_bindings = _pose_bindings(parts)
	_placement.bind(_placement_bindings)
	return _placement


func _release_placement() -> void:
	if _placement != null:
		_placement.release()
	_placement = null


func _new_start(parts: T.Parts, full := false) -> ProbeStart:
	var start := ProbeStart.new()
	start.log = _log
	start.full_presentation = full
	if full and parts.body_session != null:
		parts.body_session.prepare_act(0.0)
	start.enter(_act, parts)
	return start


## A bed act: the stand-up the setup performs lands before the scene capture, which lands before
## the presentation, and the placement follows the camera's entry.
func _check_ledger_order() -> void:
	var bed := Node3D.new()
	root.add_child(bed)
	var ctx := _context(CATALOG.MISSIONARY, bed)
	_prepare_rig()
	_new_start(ctx)
	check_contains(_log, "setup", "the start runs the scene setup")
	check_contains(_log, "pose", "the start builds the pose")
	check_eq(_log.count("stand_up"), 1, "a bed setup stands Anon up once")
	check_eq(_log.count("snapshot"), 1, "a bed act captures the scene once")
	check(_log.find("snapshot") > _log.find("stand_up"), "the scene snapshot follows the stand-up")
	check(_log.find("snapshot") > _log.find("pose"), "the scene snapshot follows the pose build")
	check(_log.find("snapshot") < _log.find("presentation"),
		"the scene snapshot precedes the presentation")
	check(_log.find("placement") > _log.find("presentation"),
		"the placement follows the camera's entry")
	check_eq(_stool.taken, 0, "a bed pose takes no footstool")
	check_eq(_stool.reset_calls, 1, "the start resets the footstool part once")
	check_eq(_log.count("presentation"), 1, "the start enters the body presentation once")
	bed.queue_free()


## The cradle's placement: the carry goes, she is laid on the mattress by the setup itself, and the
## capture that follows records her placed.
func _check_cradle_placement() -> void:
	var bed := Node3D.new()
	bed.set_meta("mattress_top", 0.6)
	root.add_child(bed)
	var ctx := _context(CATALOG.MISSIONARY, bed, "cradle")
	_prepare_rig()
	var reach: Node = INTERACTOR.new()
	reach.set_physics_process(false)
	_rig.add_child(reach)
	reach.set("held", _mare)
	reach.set("cradled", true)
	_new_start(ctx)
	check_eq(_hold.carries, 1, "a cradle start frees the carry once")
	check_eq(_mare.motions, 1, "a cradle start lays her on the bed once")
	check(_mare.global_position.y > 0.5, "the placement lands her on the mattress")
	check_eq(_hold.snapshots, 1, "a cradle act still captures the scene once")
	check(_log.find("carry") < _log.find("snapshot"), "the carry is freed before the capture")
	check_eq(_hold.scene.pony, _mare.global_transform, "the capture records the placed pair")
	check_eq(_log.count("stand_up"), 1, "a cradle start still stands Anon up")
	_rig.remove_child(reach)
	reach.free()
	bed.queue_free()


## The lease's scene token: the start captures the pair the setup left, and the restore applies the
## bed's own move to them. The camera is the act view's give-back, so this token never writes it.
func _check_hold_scene_restore() -> void:
	var bed := Node3D.new()
	bed.set_meta("mattress_top", 0.6)
	root.add_child(bed)
	var camera := Camera3D.new()
	_rig.add_child(camera)
	camera.position = Vector3(0.0, 1.7, 0.0)
	camera.rotation = Vector3(0.1, 0.2, 0.0)
	_rig.camera = camera
	var ctx := _context(CATALOG.MISSIONARY, bed)
	_prepare_rig()
	_new_start(ctx)
	check(_hold.scene.saved, "a bed start captures the scene")
	check_eq(_hold.scene.pony, _mare.global_transform, "the token keeps her start spot")
	check_eq(_hold.scene.player, _rig.global_transform, "the token keeps his start spot")
	check_eq(_hold.scene.bed, bed.global_transform, "the token keeps the bed")
	# The bed moved under the pair: the restore carries them with it and leaves the camera alone.
	_mare.global_position = Vector3(9.0, 9.0, 9.0)
	_rig.global_position = Vector3(-9.0, 0.0, -9.0)
	bed.global_position = _hold.scene.bed.origin + Vector3(1.0, 0.0, 0.0)
	var camera_at := camera.transform
	_hold.restore_scene()
	check(_mare.global_position.is_equal_approx(_hold.scene.pony.origin + Vector3(1.0, 0.0, 0.0)),
		"the restore carries her with the bed")
	check(_rig.global_position.is_equal_approx(_hold.scene.player.origin + Vector3(1.0, 0.0, 0.0)),
		"the restore gives his spot back")
	check(camera.transform.is_equal_approx(camera_at),
		"the scene restore leaves the camera to the act view")
	_rig.remove_child(camera)
	camera.free()
	_rig.camera = null
	bed.queue_free()


## A standing act has no bed scene to give back, so the capture is skipped outright. It still
## stands him up first so a bed or couch rest cannot hand the placement a seated eye line.
func _check_standing_skips_snapshot() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	_new_start(ctx)
	check_contains(_log, "setup", "the standing setup runs")
	check_eq(_log.count("stand_up"), 1, "a standing setup stands Anon up once")
	check_eq(_log.count("snapshot"), 0, "a standing act captures no bed scene")
	check_eq(_hold.snapshots, 0, "a standing act never asks for a scene")


## The footstool is the standing pose's, and the stool part is only asked for it there.
func _check_stool_pose() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	_new_start(ctx)
	check_eq(_stool.taken, 1, "a standing pose takes the footstool it needs")
	check_eq(_stool.reset_calls, 1, "a standing start resets the footstool part first")


## The real presentation enters the camera first and the placement locks the facing and rebases the
## view after it.
func _check_presentation_placement() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	_pose.placement = _new_placement(ctx)
	_new_start(ctx, true)
	check_eq(_view.order, ["reset", "facing", "prepare", "tick"],
		"the camera's entry precedes the facing lock and the rebase")
	check_eq(_view.facings, 1, "the presentation locks the facing once")
	check(_rig.global_position.distance_to(RIG_AT) > 0.1, "the presentation places the rig")


## The placement reads the presented form from the handle: a revised entrance offset reaches the
## solved gap, so the act's own form store is not a second read.
func _check_placement_form() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	var ordinary: float = placement.call("_gap")
	var form := _act.mare.form()
	form.rig_id = "celestia"
	_act.mare._set_form(form)
	var revised: float = placement.call("_gap")
	check_approx(revised - ordinary,
		(BODY_RIG.rear_of("celestia").z - BODY_RIG.MARE_REAR_Z) * form.body_scale,
		"the placement reads the body's entrance offset", 0.001)


## The camera entry refreshes the configured size before the placement. A start therefore uses
## the pose's configured gap, not the camera part's default same-height fallback.
func _check_start_placement_size() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	var previous_size := C.pony_size
	C.pony_size = "canon"
	ctx.camera.enter(CATALOG.STANDING)
	check_eq(ctx.camera.size_name, "canon", "the camera entry carries the configured size")
	check(placement.place(), "the configured-size placement writes")
	var her := _mare.global_position
	var flat := Vector2(_rig.global_position.x - her.x, _rig.global_position.z - her.z).length()
	check_approx(flat, 0.3 + C.gap_offset_m,
		"the opening placement uses the configured canon gap", 0.001)
	C.pony_size = previous_size


## The standing eye line is Anon's own eye times the act's per-size debug value, and a presented
## royal body takes the royal value instead. Her live eye and the entrance never move it.
func _check_eye_scale() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	var previous_size := C.pony_size
	var canon := C.standing_anon_canon
	var mounting := C.standing_anon_mounting
	var same_height := C.standing_anon_same_height
	var hoers := C.standing_anon_hoers
	var royal := C.standing_anon_royal
	C._set_value("standing_anon_canon", 0.9)
	C._set_value("standing_anon_mounting", 1.1)
	C._set_value("standing_anon_same_height", 0.8)
	C._set_value("standing_anon_hoers", 1.2)
	C._set_value("standing_anon_royal", 1.05)
	var presets: Array[Array] = [
		["canon", 0.9],
		["mounting", 1.1],
		["same height", 0.8],
		["hoers", 1.2],
	]
	for row: Array in presets:
		var preset := str(row[0])
		var scale := float(row[1])
		C.pony_size = preset
		ctx.camera.enter(CATALOG.STANDING)
		check(placement.place(), "the %s placement writes" % preset)
		check_approx(_rig._stand_eye, 1.65 * scale,
			"the %s value scales Anon's own eye" % preset, 0.0001)
	var form := _act.mare.form()
	form.rig_id = "celestia"
	form.body_scale = 1.35
	_act.mare._set_form(form)
	C.pony_size = "canon"
	ctx.camera.enter(CATALOG.STANDING)
	check(placement.place(), "the royal placement writes")
	check_approx(_rig._stand_eye, 1.65 * 1.05,
		"a presented royal body takes the royal value", 0.0001)
	C._set_value("standing_anon_canon", canon)
	C._set_value("standing_anon_mounting", mounting)
	C._set_value("standing_anon_same_height", same_height)
	C._set_value("standing_anon_hoers", hoers)
	C._set_value("standing_anon_royal", royal)
	C.pony_size = previous_size


## The start's pose-in span is the shortened one: half the old entrance, so the act hands over
## after the pose settles without an extra hold.
func _check_pose_in() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var start := _new_start(ctx)
	check(start.update(0.05, _act, ctx) == null,
		"the shortened pose-in still holds at half its span")
	var next: Variant = start.update(0.06, _act, ctx)
	check(next != null and str(next.name()) == "Progress",
		"the start hands over after the shortened pose-in")


## The standing placement: his spot on her centreline, the stance, the stool, the look, the facing.
func _check_placement_writes() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	_stool.active = true
	_stool.lift = STOOL_LIFT
	# The placement runs after the camera's entry in the act; the entry is what takes the view.
	ctx.camera.camera_owned = true
	var her := _mare.global_position
	var forward := -_mare.global_basis.z
	forward.y = 0.0
	forward = forward.normalized()
	check(placement.place(), "the standing placement writes")
	check(_rig.global_basis.z.normalized().is_equal_approx(-forward),
		"his forward axis faces her way")
	var to_her := her - _rig.global_position
	to_her.y = 0.0
	check_approx(to_her.normalized().dot(forward), 1.0, "he stands on her centreline", 0.01)
	check(_rig.global_position.distance_to(RIG_AT) > 0.1, "he leaves the spot he arrived at")
	check_approx(_rig.global_position.y, FLOOR_Y + STOOL_LIFT, "the stool raises him onto its top", 0.01)
	check_eq(_stool.place_calls, 1, "the footstool is placed once")
	check(_stool.floor_before_place, "the floor is solved before the stool is placed")
	check(_stool.last_target.distance_to(RIG_AT) > 0.5, "the stool stands on the solved spot")
	check_eq(_stool.last_yaw, _rig.rotation.y, "the stool takes the solved yaw")
	check(_rig._stand_eye > 0.0, "the standing eye line is written")
	check_eq(_rig._eye_height, _rig._stand_eye, "his eye height matches the standing line")
	check_eq(_rig.eye_y, _rig._stand_eye, "his eye placement follows the standing line")
	check(_rig._pitch > 0.0, "the aim lifts to her neck above his eye")
	check_eq(_looks.size(), 1, "the look is written once")
	check_eq(_looks[0], Vector2(_rig.rotation.y, _rig._pitch), "the look carries his yaw and aim")
	check_eq(_parts.camera.eye_line, _rig._stand_eye,
		"the camera carries the standing eye line")
	check_eq(_parts.camera.look_yaw, _rig.rotation.y,
		"the camera's typed look entry carries his yaw")
	check_eq(_parts.camera.look_pitch, _rig._pitch,
		"the camera's typed look entry carries his aim")
	check_eq(_view.facings, 1, "the facing lock starts from the placement")
	check(_view.facing.origin.is_equal_approx(_rig.global_position),
		"the facing lock stands on the placed spot")
	check(_view.facing.basis.z.normalized().is_equal_approx(-forward),
		"the facing lock looks along her forward")
	check_eq(_view.order, ["facing", "prepare", "tick"],
		"the placement rebases the view onto the placed rig after the facing lock")
	var gap := _expected_gap(ctx)
	check(is_finite(gap), "the solved gap is finite")
	var flat := Vector2(_rig.global_position.x - her.x, _rig.global_position.z - her.z).length()
	check_approx(flat, gap, "his spot carries the configured gap offset", 0.001)


## A body change re-solves the presented form's eye line, aim and view but keeps the start's rig
## spot and yaw. The new form's entrance offset must never walk him forward; the taller neck still
## raises the aim from the new eye.
func _check_refit() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	ctx.camera.camera_owned = true
	check(placement.place(), "the placement writes before the body change")
	var eye := _rig._stand_eye
	var spot := _rig.global_position
	var yaw := _rig.rotation.y
	var first_pitch := _rig._pitch
	var facings := _view.facings
	_view.reset_facing()
	check(not _view._has_facing, "the suspension clears the facing latch")
	_pose.neck = Vector3(0.0, 2.4, 0.0)
	var form := _act.mare.form()
	form.body_scale = 1.2
	form.rig_id = "celestia"
	_act.mare._set_form(form)
	_stage.anon_node.resets = 0
	check(placement.refit(), "the body change re-solves the presented form")
	check_eq(_stage.anon_node.resets, 1,
		"the view-only refit clears the old body's pelvis handshake")
	check_eq(_view.facings, facings + 1, "the body change re-locks the new placed facing")
	check(_view.facing.origin.is_equal_approx(spot),
		"the facing lock stands on the kept spot")
	check(_rig.global_position.is_equal_approx(spot), "the body change keeps his spot")
	check(_rig.rotation.y == yaw, "the body change keeps his yaw")
	check(_rig._stand_eye > eye, "a royal body raises his eye scale")
	check(_rig._pitch > first_pitch, "the taller neck raises the aim from the new eye")
	check(_looks[_looks.size() - 1] == Vector2(_rig.rotation.y, _rig._pitch),
		"the refit writes the new aim on the kept yaw")
	var last := _view.order.size() - 1
	check_eq(_view.order[last - 2], "facing", "the refit re-locks before it re-reads its base")
	check_eq(_view.order[last - 1], "prepare", "the refit re-reads its base")
	check_eq(_view.order[last], "tick", "the refit re-applies the framing")


## A handover before the start placed anything leaves the start's own placement to run.
func _check_refit_before_place() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	check(not placement.refit(), "a refit before the placement does nothing")
	check_eq(_rig.global_position, RIG_AT, "a pre-placement refit leaves his spot alone")
	check_eq(_view.facings, 0, "a pre-placement refit locks no facing")


## A bed act writes nothing through the placement.
func _check_no_write_for_bed() -> void:
	var bed := Node3D.new()
	root.add_child(bed)
	var ctx := _context(CATALOG.MISSIONARY, bed)
	_prepare_rig()
	var placement := _new_placement(ctx)
	_stool.active = true
	var before := _rig.global_transform
	var yaw := _rig.rotation.y
	var pitch := _rig._pitch
	check(not placement.place(), "a bed act places nothing")
	check_eq(_rig.global_transform, before, "a bed act leaves his spot alone")
	check_eq(_rig.rotation.y, yaw, "a bed act leaves his yaw alone")
	check_eq(_rig._pitch, pitch, "a bed act leaves his aim alone")
	check_eq(_view.facings, 0, "a bed act locks no facing")
	check_eq(_stool.place_calls, 0, "a bed act raises no footstool")
	check_eq(_looks.size(), 0, "a bed act writes no look")
	bed.queue_free()


## A placement that cannot solve finite leaves the rig untouched instead of ending the act.
func _check_no_write_non_finite() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	_rig.eye_report = NAN
	_rig._stand_eye = NAN
	_rig._eye_height = NAN
	var before := _rig.global_transform
	check(not placement.place(), "an unsolvable eye line places nothing")
	check_eq(_rig.global_transform, before, "a non-finite solve leaves his spot alone")
	check_eq(_rig.rotation.y, 0.5, "a non-finite solve leaves his yaw alone")
	check_eq(_view.facings, 0, "a non-finite solve locks no facing")
	check_eq(_looks.size(), 0, "a non-finite solve writes no look")


## An AnonPony rig has her placed in front of it; the rig keeps the camera it arrived with.
func _check_pony_front() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	_pony_form(true)
	var placement := _new_placement(ctx)
	var before := _mare.global_transform
	check(placement.place(), "a player-pony act places her instead")
	check_ne(_mare.global_transform, before, "she moves in front of the rig")
	check(_mare.motions > 0, "her placement goes through her own reset")
	check_eq(_view.facings, 0, "a player-pony act locks no facing")
	check_eq(_stool.place_calls, 0, "a player-pony act raises no footstool")
	check(_rig.global_transform.origin.is_equal_approx(RIG_AT), "the rig itself stays put")
	_pony_form(false)


## Finish gives the eye line and the aim back, and leaves his facing where the act ended.
func _check_release_restores() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	check(placement.place(), "the placement writes before it releases")
	var yaw := _rig.rotation.y
	placement.release()
	check_eq(_rig._stand_eye, 1.65, "the standing eye line comes back")
	check_eq(_rig._eye_height, 1.65, "his eye height comes back")
	check_eq(_rig.eye_y, 1.65, "his eye placement comes back")
	check_eq(_rig._pitch, 0.2, "his aim comes back")
	check_eq(_rig.rotation.y, yaw, "his facing stays where the act ended")


## The standing alignment's stance trim: the placed eye line carries the downward ask at the
## policy's rate, caps at the deepest drop and ignores the deadband and any ask to rise. The ask a
## frame is the residual the stance has not taken yet, so the next step converges on the wanted
## drop rather than sinking past it.
func _check_stand_trim() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	check(placement.place(), "the placement writes before it trims")
	var base := _rig._stand_eye
	var wanted := -0.02
	var step := PLACEMENT.RATE_MPS * 0.1
	var delta := placement.trim_stand_eye(wanted, 0.1)
	check_approx(delta, -step, "the first trim moves by one rate step", 0.000001)
	check_approx(_rig._stand_eye, base - step, "the stand line carries the step", 0.000001)
	check_eq(_rig._eye_height, _rig._stand_eye, "his eye height moves with the stand line")
	check_eq(_rig.eye_y, _rig._stand_eye, "his eye placement moves with the stand line")
	wanted -= delta
	delta = placement.trim_stand_eye(wanted, 0.1)
	check_approx(delta, wanted, "the next step takes the rest of the asked drop", 0.000001)
	wanted -= delta
	check_eq(placement.trim_stand_eye(wanted, 0.1), 0.0, "a met alignment asks for nothing")
	check_approx(_rig._stand_eye, base - 0.02, "the trim converges on the wanted drop", 0.000001)
	placement.trim_stand_eye(-1.0, 10.0)
	check_approx(_rig._stand_eye, base - PLACEMENT.MAX_DROP_M,
		"the drop stops at the policy's deepest", 0.000001)
	check_eq(_rig._eye_height, _rig._stand_eye, "the capped line still moves his eye height")
	check_eq(_rig.eye_y, _rig._stand_eye, "the capped line still moves his eye placement")
	placement.reset_stand_eye()
	check_approx(_rig._stand_eye, base, "a reset puts the placed line back", 0.000001)
	check_eq(placement.trim_stand_eye(-PLACEMENT.DEADBAND_M, 1.0), 0.0,
		"an ask inside the deadband does not move the stance")
	check_eq(_rig._stand_eye, base, "an ask inside the deadband leaves the eye line alone")
	check_eq(placement.trim_stand_eye(0.05, 1.0), 0.0, "an upward ask never lifts the stance")
	check_eq(_rig._stand_eye, base, "an upward ask leaves the eye line alone")


## The trim's edges: a placement that never captured the rig refuses it and writes nothing, a live
## one relaxes and resets back to the placed line, and the release gives the pre-act eye back.
func _check_stand_trim_restore() -> void:
	var ctx := _context(CATALOG.STANDING, null, "desktop")
	_prepare_rig()
	var placement := _new_placement(ctx)
	check_eq(placement.trim_stand_eye(-0.05, 1.0), 0.0,
		"a placement that captured no rig refuses the trim")
	check_eq(_rig._stand_eye, 1.65, "a refused trim leaves the eye line alone")
	check(placement.place(), "the placement writes before it trims")
	var base := _rig._stand_eye
	placement.trim_stand_eye(-0.05, 1.0)
	check_approx(_rig._stand_eye, base - 0.05, "a full step takes the whole asked drop", 0.000001)
	placement.relax_stand_eye(1.0)
	check_approx(_rig._stand_eye, base, "a relax puts the placed line back", 0.000001)
	check_eq(_rig._eye_height, _rig._stand_eye, "the relax moves his eye height with it")
	check_eq(_rig.eye_y, _rig._stand_eye, "the relax moves his eye placement with it")
	placement.trim_stand_eye(-0.05, 1.0)
	placement.reset_stand_eye()
	check_approx(_rig._stand_eye, base, "a reset puts the placed line back from a trim", 0.000001)
	placement.trim_stand_eye(-0.05, 1.0)
	placement.release()
	check_eq(_rig._stand_eye, 1.65, "the release gives the pre-act eye line back after a trim")
	check_eq(_rig._eye_height, 1.65, "the release gives his pre-act eye height back")
	check_eq(_rig.eye_y, 1.65, "the release gives his pre-act eye placement back")
	check_eq(placement.trim_stand_eye(-0.05, 1.0), 0.0,
		"a released placement refuses the trim")


## The gap the fixture solves: the pose's size-row gap, his height scale for that preset and the
## configured placement offset. Both fixture rows are known here, so the expected value is the
## fixture's own arithmetic rather than a second copy of the shipped row.
func _expected_gap(parts: T.Parts) -> float:
	var size := parts.camera.size_name
	var gap := 0.3 if size == "canon" else 0.5
	if size == "same height":
		gap *= parts.camera.same_height_scale
	return gap + C.gap_offset_m
