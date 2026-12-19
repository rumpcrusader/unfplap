extends "res://mods/unfplap/tests/support/suite.gd"
## The act's camera part and the live view: the lean and its smoothing, the shot response, the free
## look, the standing offsets, the authored bed look path and the look clamp.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/camera/test_camera.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HYBRID := preload("res://world/characters/hybrid_mare/hybrid_mare.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_TYPES := preload("res://mods/unfplap/act/body/types.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const HANDS_SUPPORT := preload("res://mods/unfplap/tests/support/fakes/fake_hands_frame.gd")


## The camera's own case bag: the stable handles and the view it reads, without the state machine.
class Fixture extends RefCounted:
	var player: PLAYER_BODY = null
	var mare: BODY = null
	var pose: Variant = null
	var pose_view: VIEW = null
	var camera: CAMERA = null
	var metrics: T.Types.ActMetrics = T.Types.ActMetrics.new()
	var body_session: SESSION = null
	var input_stub: HANDS_SUPPORT.StubInput = null
	var hands_stub: HANDS_SUPPORT.StubHands = null



class FakeMain extends Node:
	var player: Variant = null
	var view: Camera3D = null

	func camera() -> Camera3D:
		return view


class FakeGame extends Node:
	var headset_view := false


## Her head surfaces, in world space: the skull sphere and the muzzle capsule.
class FakeBoop extends Node:
	var skull := Vector3.ZERO
	var nose := Vector3.ZERO
	var muzzle := Vector3.ZERO

	func skull_world() -> Vector3:
		return skull

	func nose_world() -> Vector3:
		return nose

	func muzzle_world() -> Vector3:
		return muzzle


## The posed Anon body's eye: the transform `missionary_anon.gd` caches for the frame.
class FakeActBody extends Node:
	var eye: Variant = Transform3D.IDENTITY
	var alive := true

	func live() -> bool:
		return alive

	func eye_transform() -> Variant:
		return eye


## The anatomy target the camera reads only during face contact; the old vulva read is gone.
class FakeAnatomy extends RefCounted:
	var point := Vector3(1.0, 2.0, 3.0)
	var axis := Vector3(0.0, 0.0, 1.0)
	var anus_calls := 0
	var axis_calls := 0
	var vulva_calls := 0

	func anus_point() -> Vector3:
		anus_calls += 1
		return point

	func anus_axis() -> Vector3:
		axis_calls += 1
		return axis

	func vulva_point() -> Vector3:
		vulva_calls += 1
		return Vector3.ZERO


class FakePlayer extends Node3D:
	var camera: Variant = null
	var _stand_eye: Variant = 1.7
	var _eye_height: Variant = 1.7
	var _pitch: Variant = 0.0
	var controls_locked := false
	var mouse_sensitivity := 0.0022
	var invert_y := false
	var headset_view := false
	var seat: Variant = null
	var form_driver: Variant = null

	func eye_height() -> float:
		return float(_stand_eye)


class FakeView extends CAMERA_VIEW:
	var calls: Array[String] = []

	func apply_lean_look() -> void:
		calls.append("apply_lean_look")

	func hold_glance() -> void:
		calls.append("hold_glance")

	func clear_glance() -> void:
		calls.append("clear_glance")

	func tick() -> void:
		calls.append("tick")

	func restore() -> void:
		calls.append("restore")

	func reset() -> void:
		calls.append("reset")

	func prepare() -> void:
		calls.append("prepare")

	func begin_facing(_transform: Transform3D) -> void:
		calls.append("begin_facing")

	func reset_facing() -> void:
		calls.append("reset_facing")


class FakePony extends Node3D:
	var skeleton: Variant = null
	var secondary: Variant = null
	var identity: Variant = null
	var boop_node: Variant = null
	var eye_motion: Variant = null
	var attention: Variant = null
	var attention_target: Node3D = null
	var body_scale := 1.0


## The game's attention record: the glance now feeds its eye point and interest too.
class FakeAttention extends RefCounted:
	var eye_target := Vector3.ZERO
	var interest := 0.0


class FakeSecondary extends Node:
	var looks: Array[Vector3] = []
	var weight := 0.0

	func look_toward(angles: Vector3, seconds: float) -> void:
		looks.append(angles)
		weight = seconds


## Her navigator: the stale face point and the conversation aim the facing lock clears.
class FakeNavigator extends Node:
	var face_point: Vector3 = Vector3.ZERO
	var conversation_clears := 0

	func set_conversation_target(_target: Variant, _turn: bool) -> void:
		conversation_clears += 1


## The native eye modifier: the pupil target the glance writes.
class FakeEyes extends Node:
	var target_world := Vector3.ZERO
	var target_weight := 0.0


## The kiss's live reads, without a body session's parts: the amount, shown latch and side.
class FakeKissSession extends SESSION:
	var amount := 0.0
	var live_shown := false
	var side_value := 0.0

	## Only the camera's kiss reads are used here; the session's per-body parts stay unbuilt.
	func _init() -> void:
		super(BODY_TYPES.BodyBindings.new(), null)

	func kiss_amount() -> float:
		return amount

	func kiss_shown() -> bool:
		return live_shown

	func kiss_side() -> float:
		return side_value

	func kiss_set_amount(value: float) -> void:
		amount = value


## A form driver with its own view limit.
class FakeForm extends Node:
	var rig: Variant = null
	var clamps := 0

	func clamp_view() -> void:
		clamps += 1


## The act pose part the camera reads: the standing head throw-back the glance writes, the look
## target the frame aims, and the posed Anon body the bed eye comes from.
class FakePosePart extends FAKE_POSE.FakePose:
	var head_back := 0.0
	var aimed := Vector3.INF
	var aimed_climax := false
	var body: PT.PoseActBody = null

	func set_head_back(value: float) -> void:
		head_back = value

	func aim_look(point: Vector3, climaxing: bool) -> void:
		aimed = point
		aimed_climax = climaxing

	func act_body() -> PT.PoseActBody:
		return body


## A body with its own ear point.
class FakeListener extends Node3D:
	func listen_point() -> Vector3:
		return Vector3(0.5, 1.5, 0.5)

func _fixture() -> Dictionary:
	var main := FakeMain.new()
	var player := FakePlayer.new()
	main.add_child(player)
	main.player = player
	WORLD.bind_player(main.player)
	main.view = Camera3D.new()
	main.add_child(main.view)
	player.camera = main.view
	root.add_child(main)
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var ctx: Fixture = _ctx_of()
	ctx.metrics.player_pony = false
	_pose(ctx, "bed")
	var view := FakeView.new()
	var camera: CAMERA = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view, view)
	ctx.input_stub = HANDS_SUPPORT.StubInput.new()
	ctx.hands_stub = HANDS_SUPPORT.StubHands.new()
	camera.bind_frame(ctx.hands_stub, ctx.input_stub, HANDS_SUPPORT.StubReadiness.new(), null)
	ctx.camera = camera
	ctx.camera.camera_owned = true
	return {
		"camera": camera, "ctx": ctx, "main": main, "player": player,
		"view": view, "game": game,
	}


## The act's typed context around one record: the parts take the context, the record is where this
## suite sets each value.
func _ctx_of() -> Fixture:
	var ctx := Fixture.new()
	ctx.metrics = T.Types.ActMetrics.new()
	ctx.player = PLAYER_BODY.new(WORLD.player_rig(), WORLD.player_body())
	return ctx


## Release a `_fixture()` scene: the two act parts are RefCounted and drop with the fixture, so only
## the player rig and the game are freed here.
func _free_fixture(made: Dictionary) -> void:
	var main: FakeMain = made["main"]
	var player: FakePlayer = made["player"]
	var game: FakeGame = made["game"]
	WORLD.unbind()
	root.remove_child(game)
	game.free()
	main.remove_child(player)
	main.remove_child(main.view)
	player.free()
	(main.view as Camera3D).free()
	main.free()


## Fill the pose read model the camera reads, and re-point the act's camera when one is built: a
## scenario that swaps the view's family swaps the handles the part reads.
func _pose(ctx: Fixture, family: String) -> void:
	var view: RefCounted = VIEW.new()
	view.family = family
	view.contact_kind = "opening"
	view.presentation = {"lean": "missionary" if family == "bed" else "standing"}
	view.camera = {
		"profile": "missionary_shots" if family == "bed" else "standing_procedural",
	}
	ctx.pose_view = view
	if ctx.camera != null:
		ctx.camera.bind(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)


func run() -> void:
	var bare := CAMERA.new()
	check(is_zero_approx(bare.lean_drop_m) and is_zero_approx(bare.lean_distance_m),
		"the kiss lean starts clear")
	_check_session()
	_check_kiss_release()
	_check_enter_refresh()
	_check_suspend_restore()
	_check_suspend_facing()
	_check_suspend_shot_phase()
	_check_shot()
	_check_tick()
	_check_face_anatomy()
	_check_bed_rig()
	_check_bed_eye()
	_check_bed_look_path()
	_check_face_shots()
	_check_facing_clear()
	_check_lean()
	_check_lean_hold()
	_check_blocked_lean_look()
	_check_oral_lean()
	_check_lean_locked()
	_check_forward_lean()
	_check_standing_shot_offsets()
	_check_lean_exit()
	_check_view_writes()
	_check_retarget()
	_check_eye_line()
	_check_entrance()
	_check_free_look()
	_check_motion()
	_check_standing_cache()
	_check_look_target()
	_check_attention_pin()
	_check_rebase()
	_check_base_once()

	if failures == 0:
		print("ACT_CAMERA_PASS")
	finish()


func _check_session() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	camera.lean = 0.2
	camera.bob = 0.2
	camera.back = 0.2
	check(not bool(camera.call("begin_act", "bed", false, false)),
		"a desktop bed act opens the view")
	check(camera.camera_owned and camera.free_camera_active, "the act takes its view")
	check(camera.camera == (made["main"] as FakeMain).view,
		"the act grabs the player camera")
	check(near(camera.lean, 0.0) and near(camera.bob, 0.0) and near(camera.back, 0.0),
		"the act starts the shot from rest")
	camera.lean_view_forward = 0.8
	camera.call("begin_act", "bed", false, false)
	check(near(camera.lean_view_forward, 0.0), "opening the act resets the lean")
	camera.call("finish_act")
	check(not bool(camera.call("begin_act", "standing", false, false)),
		"a desktop standing act opens the view")
	check((made["view"] as FakeView).calls.has("prepare"),
		"a standing act prepares the player camera")
	camera.call("finish_act")
	check(not camera.camera_owned and camera.camera == null,
		"finishing the act drops the camera")
	check((made["view"] as FakeView).calls.has("restore"),
		"finishing the act restores the view")
	camera.call("finish_act")
	check(not camera.camera_owned, "a second finish is a no-op")
	# A headset standing act asks the anatomy bridge to start VR; AnonPony keeps the stock view.
	check(bool(camera.call("begin_act", "standing", false, true)),
		"a headset standing act starts VR")
	check(not bool(camera.call("begin_act", "standing", true, false)),
		"a player-pony act takes no camera")
	camera.call("finish_act")
	_free_fixture(made)


## The kiss path fades from the act's own latch, keeps the latched side through the stock pose
## release, and leaves the base Q/E lean exactly where the player held it.
func _check_kiss_release() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "standing")
	var session := FakeKissSession.new()
	session.amount = 1.0
	session.live_shown = false
	session.side_value = 0.6
	ctx.body_session = session
	camera.bind_session(session)
	var lean_previous := C.lean_forward
	C._set_value("lean_forward", 0.12)
	camera.lean_forward = 0.8
	camera.lean_view_forward = 0.8
	camera.call("_kiss_ramp", 0.05)
	check(session.amount < 1.0 and session.amount > 0.0,
		"the kiss path fades as soon as the act latch ends")
	check(is_equal_approx(session.side_value, 0.6), "the latched kiss side survives the fade")
	check(is_equal_approx(camera.lean_forward, 0.8),
		"the base lean holds through the kiss release")
	check(camera.lean_distance_m > 0.0 and camera.lean_distance_m < 0.12,
		"the fading kiss travel is below its full value")
	session.amount = 0.0
	session.live_shown = true
	camera.call("_kiss_ramp", 0.05)
	check(session.amount > 0.0, "a new kiss eases the path back in")
	C._set_value("lean_forward", lean_previous)
	_free_fixture(made)


## The start placement reads the camera's live size, eye and torso values. The entry fills them
## before the placement, so the opening stance is not the part's defaults.
func _check_enter_refresh() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "standing")
	var previous_size := C.pony_size
	var previous_height := C.anon_height_scale
	C.pony_size = "mounting"
	C.anon_height_scale = 1.0
	camera.enter("standing")
	check_eq(camera.size_name, "mounting", "the entry refreshes the configured pony size")
	check_approx(camera.size_scale, 0.80, "the entry refreshes the size scale", 0.001)
	check_approx(camera.same_height_scale, 1.0, "the entry refreshes the height scale", 0.001)
	check_approx(camera.palm_scale_factor, C.missionary_size().palm_scale,
		"the entry refreshes the palm scale", 0.001)
	check(camera.eye_line > 0.0, "the entry refreshes the player eye line")
	check(camera.torso_forward > 0.0, "the entry refreshes the standing torso hinge")
	_free_fixture(made)
	C.pony_size = previous_size
	C.anon_height_scale = previous_height


## A body change captures the shot before the view is given back, and the resume reopens the camera
## and restores it. A revised form resets the smoothed shot and the standing facing.
func _check_suspend_restore() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var view: FakeView = made["view"]
	camera.call("begin_act", "standing", false, false)
	camera.shot = CAMERA.Shot.AFTERGLOW
	camera.bob = 0.2
	camera.lean_forward = 0.8
	camera.lean_side = -0.6
	camera.lean_view_forward = 0.7
	camera.lean_view_side = -0.5
	camera.lean_sway = 0.02
	camera.hold_rock_clock = 2.0
	camera.suspend_act()
	check(not camera.camera_owned, "a swap release gives the camera back")
	check(view.calls.has("restore"), "a swap release restores the view")
	check_approx(camera._suspended_lean_forward, 0.8, "the release captures the forward lean", 0.001)
	check_approx(camera._suspended_lean_side, -0.6, "the release captures the side lean", 0.001)
	camera.call("begin_act", "standing", false, false)
	camera.restore_shot()
	camera.restore_lean()
	check_eq(camera.shot, CAMERA.Shot.AFTERGLOW, "the resume restores the captured shot")
	check_approx(camera.lean_forward, 0.8, "the resume restores the forward lean", 0.001)
	check_approx(camera.lean_side, -0.6, "the resume restores the side lean", 0.001)
	check_approx(camera.lean_view_forward, 0.7, "the resume restores the forward view", 0.001)
	check_approx(camera.lean_view_side, -0.5, "the resume restores the side view", 0.001)
	camera.bob = 0.2
	camera.lean = 0.2
	view.calls.clear()
	camera.reset_visual_for_form()
	check(near(camera.bob, 0.0) and near(camera.lean, 0.0),
		"a form reset clears the smoothed shot")
	check(view.calls.has("reset_facing"), "a form reset clears the standing facing")
	_free_fixture(made)


## The real view's facing latch is what the standing placement sets; the swap release clears it so
## the resume cannot re-derive the old look from the old body.
func _check_suspend_facing() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	var view := CAMERA_VIEW.new(camera, ctx.pose_view, ctx.player, ctx.pose, ctx.mare)
	camera.view = view
	camera.camera_owned = true
	camera.camera = (made["main"] as FakeMain).view
	camera.free_camera_active = true
	view.begin_facing(Transform3D(Basis(Vector3.UP, 0.4), Vector3.ZERO))
	check(view._has_facing, "the standing placement sets the facing latch")
	camera.suspend_act()
	check(not view._has_facing, "the swap release clears the facing latch")
	check(not camera.camera_owned, "the swap release gives the camera back again")
	_free_fixture(made)


## The captured climax shot and its elapsed span survive the reopened camera.
func _check_suspend_shot_phase() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	camera.call("begin_act", "standing", false, false)
	camera.climax(3.0)
	camera.present(0.5)
	check_approx(camera._climax_elapsed, 0.5,
		"the render delta moves the climax span", 0.001)
	camera.present(0.25)
	check_approx(camera._climax_elapsed, 0.75,
		"the next render delta adds to the span", 0.001)
	check_eq(camera.shot, CAMERA.Shot.CLIMAX, "the fixture enters the climax shot")
	camera.suspend_act()
	check_eq(camera._suspended_shot, CAMERA.Shot.CLIMAX, "the release captures the climax shot")
	check_approx(camera._suspended_climax_seconds, 3.0, "the release captures the climax span")
	check_approx(camera._suspended_climax_elapsed, 0.75, "the release captures the elapsed climax")
	camera.shot = CAMERA.Shot.ACTIVE
	camera._climax_seconds = 0.0
	camera._climax_elapsed = 0.0
	camera.call("begin_act", "standing", false, false)
	camera.restore_shot()
	check_eq(camera.shot, CAMERA.Shot.CLIMAX, "the resume restores the climax shot")
	check_approx(camera._climax_seconds, 3.0, "the resume restores the climax span")
	check_approx(camera._climax_elapsed, 0.75, "the resume restores the elapsed climax")
	_free_fixture(made)


func _check_shot() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	camera.camera_surge = 1.0
	camera.camera_bob = 1.0
	for i in 200:
		camera.call("tick_shot", 0.02, CAMERA.Shot.ACTIVE, 4.0, 0.0)
	check(near(camera.lean, CAMERA.CAM_SURGE_M, 0.002),
		"a full-speed stroke reaches the authored surge")
	check(near(camera.bob, -CAMERA.CAM_BOB_M, 0.002),
		"a full-speed stroke dips the camera toward her")
	for i in 200:
		camera.call("tick_shot", 0.02, CAMERA.Shot.ACTIVE, -4.0, 0.0)
	check(near(camera.lean, -CAMERA.CAM_SURGE_M * CAMERA.CAM_BACK_RATIO, 0.002),
		"an outward stroke moves half the travel back")
	camera.back_target = 0.2
	for i in 60:
		camera.call("tick_shot", 0.02, CAMERA.Shot.ACTIVE, 0.0, 0.0)
	check(near(camera.back, 0.2, 0.0001), "the afterglow back-off eases out")
	camera.back_target = 0.0
	for i in 60:
		camera.call("tick_shot", 0.02, CAMERA.Shot.ACTIVE, 0.0, 0.0)
	check(near(camera.back, 0.0, 0.0001), "the restore releases the back-off")
	for i in 200:
		camera.call("tick_shot", 0.02, CAMERA.Shot.AFTERGLOW, 0.0, 0.0)
	check(near(camera.lean, 0.0, 0.0001), "the shot settles when the stroke stops")
	for i in 20:
		camera.call("tick_shot", 0.02, CAMERA.Shot.CLIMAX, 0.0, 0.125)
	check(absf(camera.lean) > 0.0, "the climax wave moves the shot")
	camera.lean_sway = 0.02
	camera.lean_view_forward = 0.5
	check(near(camera.call("_shot_lean_now"), 0.52), "the shot adds the idle sway once")
	camera.lean_view_forward = 1.0
	camera.lean_sway = 0.5
	check(near(camera.call("_shot_lean_now"), 1.0), "the shot lean clamps at one")
	_free_fixture(made)


## The Act's fixed step: the camera's `tick` runs the update and publishes its own group into the
## frame, so the pose, face and hands read the values the same step computed.
func _check_tick() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "standing")
	camera.lean_side = 0.4
	camera.lean_view_side = 0.3
	camera.tick(0.05)
	check_eq(camera.shot, CAMERA.Shot.ACTIVE, "the fixed step keeps the live shot")
	check_approx(camera.lean_side, 0.4, "the fixed step keeps the side lean")
	check_approx(camera.lean_view_side, camera.lean_view_side,
		"the fixed step keeps the smoothed side lean")
	check(is_finite(camera.size_scale), "the fixed step keeps the size scale")
	check(is_finite(camera.palm_scale_factor), "the fixed step keeps the palm scale")
	_free_fixture(made)


## The face-sit anus target is read only while the pose contact is the face; every other step
## clears it without asking the anatomy, and the unused vulva point is never read.
func _check_face_anatomy() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	var anatomy := FakeAnatomy.new()
	camera.bind_frame(ctx.hands_stub, ctx.input_stub, HANDS_SUPPORT.StubReadiness.new(), anatomy)
	camera.camera_owned = false
	ctx.pose_view.contact_kind = "opening"
	camera.anatomy_anus = Vector3(9.0, 9.0, 9.0)
	camera.anatomy_axis = Vector3(9.0, 0.0, 0.0)
	camera.tick(0.05)
	check_eq(anatomy.anus_calls, 0, "a non-face step does not read the anus point")
	check_eq(anatomy.axis_calls, 0, "a non-face step does not read the anus axis")
	check_eq(anatomy.vulva_calls, 0, "the camera never reads the unused vulva point")
	check(camera.anatomy_anus == Vector3.ZERO and camera.anatomy_axis == Vector3.ZERO,
		"a non-face step clears the stale face target")
	ctx.pose_view.contact_kind = "face"
	camera.tick(0.05)
	check_eq(anatomy.anus_calls, 1, "a face step reads the anus point")
	check_eq(anatomy.axis_calls, 1, "a face step reads the anus axis")
	check(camera.anatomy_anus == anatomy.point and camera.anatomy_axis == anatomy.axis,
		"a face step keeps the live anus target and axis")
	ctx.pose_view.contact_kind = "mouth"
	camera.tick(0.05)
	check_eq(anatomy.anus_calls, 1, "a later non-face step stops asking the anatomy")
	check(camera.anatomy_anus == Vector3.ZERO and camera.anatomy_axis == Vector3.ZERO,
		"leaving face contact clears the target")
	_free_fixture(made)


## A bed act's camera is the authored path: his eye is the start shot's point, and the lean moves
## and turns it by the authored travel. The rig's yaw is not the shot's, so it is written globally.
func _check_bed_rig() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var player: FakePlayer = made["player"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	var asset: Variant = AUTHORED.shared()
	check(asset != null and bool(asset.get("has_shots")),
		"the authored missionary asset carries its look path")
	var frame := Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	var shots: Dictionary = asset.get("shots")
	ctx.pose_view.authored = asset
	ctx.pose_view.bed_frame = frame
	ctx.pose_view.contact_kind = "opening"
	ctx.camera.camera_owned = true
	ctx.camera.camera = game_view
	ctx.camera.free_camera_active = true
	ctx.camera.eye_line = 1.7
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	ctx.camera.bob = 0.0
	player.rotation.y = 0.0
	game_view.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 0.0))
	view.call("capture_base")
	var eye := game_view.global_position
	var start: Transform3D = shots["start"]
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "start")),
		"the bed look starts at the authored start basis")
	check(game_view.global_position.is_equal_approx(eye),
		"the authored start shot leaves the camera at his eye")
	ctx.camera.shot_lean = 1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "front")),
		"a forward lean takes the authored front look")
	check(game_view.global_position.is_equal_approx(
		eye + frame.basis * ((shots["front"] as Transform3D).origin - start.origin)),
		"a forward lean takes the authored front travel")
	ctx.camera.shot_lean = -1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "back")),
		"a backward lean takes the authored back look")
	check(game_view.global_position.is_equal_approx(
		eye + frame.basis * ((shots["back"] as Transform3D).origin - start.origin)),
		"a backward lean takes the authored back travel")
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "left")),
		"a side lean takes the authored left look")
	check(game_view.global_position.is_equal_approx(
		eye + frame.basis * ((shots["left"] as Transform3D).origin - start.origin)),
		"a side lean takes the authored left travel")
	ctx.camera.lean_view_side = -1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "right")),
		"the other side takes the authored right look")
	check(game_view.global_position.is_equal_approx(
		eye + frame.basis * ((shots["right"] as Transform3D).origin - start.origin)),
		"the other side takes the authored right travel")
	# The thrust bob dips the shot along its own up and leaves the travel alone.
	ctx.camera.lean_view_side = 0.0
	ctx.camera.bob = 0.05
	view.call("tick")
	var rest_basis: Basis = _shot_world(frame, shots, "start")
	check(game_view.global_position.is_equal_approx(
		eye + rest_basis.y.normalized() * 0.05),
		"the thrust bob dips the bed camera along the shot's up")
	ctx.camera.bob = 0.0
	view.call("tick")
	check(game_view.global_position.is_equal_approx(eye),
		"the bed camera returns to his eye when the bob settles")
	# The shot rows are live data: a moved row lands on the next tick, never a cached copy.
	var front_was: Transform3D = shots["front"]
	var front_moved := front_was
	front_moved.origin += Vector3(0.0, 0.0, 0.18)
	shots["front"] = front_moved
	ctx.camera.shot_lean = 1.0
	view.call("tick")
	check(game_view.global_position.is_equal_approx(
		eye + frame.basis * (front_moved.origin - start.origin)),
		"a moved authored shot lands on the next tick")
	shots["front"] = front_was
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	var kept := game_view.global_basis
	ctx.pose_view.authored = null
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(kept),
		"a missing authored path keeps the current aim")
	# The bed path owns the camera orientation: the standing clamp must not write it back.
	ctx.camera.look_pitch = -0.2
	ctx.camera.look_yaw = 0.3
	player._pitch = 1.4
	player.rotation.y = 2.0
	view.call("clamp_look")
	check(near(float(player._pitch), 1.4) and near(player.rotation.y, 2.0),
		"the bed clamp leaves the rig look alone")
	check(game_view.global_basis.is_equal_approx(kept),
		"the bed clamp leaves the authored look alone")
	_free_fixture(made)


## A pose switch moves his authored act body while the frozen rig stays put: the bed camera reads
## the live act body's eye, not the rig spot the act started on.
func _check_bed_eye() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var player: FakePlayer = made["player"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	ctx.camera.camera_owned = true
	ctx.camera.camera = game_view
	ctx.camera.free_camera_active = true
	ctx.camera.eye_line = 1.7
	player.global_position = Vector3(5.0, 0.0, 5.0)
	game_view.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 0.0))
	view.call("capture_base")
	var body := FakeActBody.new()
	root.add_child(body)
	var pose := FakePosePart.new()
	pose.body = PT.PoseActBody.new(body)
	ctx.pose = pose
	view.call("bind", ctx.camera, ctx.pose_view, ctx.player, pose, ctx.mare)
	ctx.pose_view.camera = {"eye": "rig"}
	body.eye = Transform3D(Basis.IDENTITY, Vector3(1.0, 0.9, 2.0))
	ctx.pose_view.pose_state = VIEW.TRANSITIONING
	view.call("tick")
	check(game_view.global_position.is_equal_approx(Vector3(5.0, 1.7, 5.0)),
		"an authored edge holds the source rig eye")
	ctx.pose_view.camera = {"eye": "act_body"}
	ctx.pose_view.pose_state = VIEW.STEADY
	view.call("tick")
	check(game_view.global_position.is_equal_approx(body.eye.origin),
		"a settled face-sit reads the live act body's eye")
	body.eye = Transform3D(Basis.IDENTITY, Vector3(-0.5, 0.6, -1.0))
	view.call("tick")
	check(game_view.global_position.is_equal_approx(body.eye.origin),
		"a pose switch moves the face-sit camera to the new act body eye")
	ctx.pose_view.camera = {"eye": "rig"}
	view.call("tick")
	check(game_view.global_position.is_equal_approx(Vector3(5.0, 1.7, 5.0)),
		"a rig-eye row keeps the placed rig base")
	body.alive = false
	view.call("tick")
	check(game_view.global_position.is_equal_approx(Vector3(5.0, 1.7, 5.0)),
		"a released act body falls back to the placed rig eye")
	ctx.pose = null
	root.remove_child(body)
	body.free()
	_free_fixture(made)


## The face-sit uses the authored shot path too: the blended shot point places the camera and its
## basis aims it, independent of the live act-body eye. Identical shot points therefore keep the
## camera still while the lean still follows the authored bases.
func _check_face_shots() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var player: FakePlayer = made["player"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	var asset: Variant = AUTHORED.shared("res://mods/unfplap/poses/defs/bed_facesit_pose.json")
	check(asset != null and bool(asset.get("has_shots")),
		"the face-sit asset carries its authored shots")
	if asset == null:
		_free_fixture(made)
		return
	var frame := Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	var shots: Dictionary = asset.get("shots")
	var start_at: Vector3 = asset.call("place_origin",
		frame * (shots["start"] as Transform3D).origin, frame, 1.0)
	ctx.pose_view.authored = asset
	ctx.pose_view.bed_frame = frame
	ctx.pose_view.contact_kind = "face"
	ctx.pose_view.camera = {"eye": "act_body"}
	ctx.pose_view.pose_state = VIEW.STEADY
	ctx.camera.camera_owned = true
	ctx.camera.camera = game_view
	ctx.camera.free_camera_active = true
	ctx.camera.eye_line = 1.7
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	ctx.camera.bob = 0.0
	player.rotation.y = 0.0
	game_view.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 0.0))
	view.call("capture_base")
	var body := FakeActBody.new()
	root.add_child(body)
	body.eye = Transform3D(Basis.IDENTITY, Vector3(1.0, 0.9, 2.0))
	var pose := FakePosePart.new()
	pose.body = PT.PoseActBody.new(body)
	ctx.pose = pose
	view.call("bind", ctx.camera, ctx.pose_view, ctx.player, pose, ctx.mare)
	ctx.pose_view.pose_state = VIEW.STEADY
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "start")),
		"the face-sit camera uses the authored start shot")
	check(game_view.global_position.is_equal_approx(start_at),
		"the face-sit camera sits on the authored start point, not the live eye")
	# The live act body moves as Anon leans; the authored shot point must not follow it.
	body.eye = Transform3D(Basis.IDENTITY, Vector3(-0.5, 0.6, -1.0))
	view.call("tick")
	check(game_view.global_position.is_equal_approx(start_at),
		"a moving live Anon eye does not drag the face-sit camera")
	ctx.camera.shot_lean = 1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "front")),
		"the face-sit forward lean takes the authored front shot")
	check(game_view.global_position.is_equal_approx(start_at),
		"identical shot origins leave the face-sit camera still on the forward lean")
	ctx.camera.shot_lean = -1.0
	view.call("tick")
	check(game_view.global_basis.is_equal_approx(_shot_world(frame, shots, "back")),
		"the face-sit backward lean takes the authored back shot")
	check(game_view.global_position.is_equal_approx(start_at),
		"identical shot origins leave the face-sit camera still on the backward lean")
	ctx.camera.anatomy_anus = Vector3(2.0, 0.5, -1.0)
	ctx.camera.anatomy_axis = Vector3(0.0, 0.0, 1.0)
	var kiss_at := Vector3(2.0, 0.52, -1.02)
	check((view.call("_kiss_target") as Vector3).is_equal_approx(kiss_at),
		"the face-sit kiss aims past her anus, deeper and higher")
	body.eye = Transform3D(Basis.IDENTITY, Vector3(3.0, 0.2, 0.4))
	check((view.call("_kiss_target") as Vector3).is_equal_approx(kiss_at),
		"the face-sit kiss target does not follow the live eye")
	# A face-sit easing out to a non-face target must use the live eye, not the authored face point.
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	ctx.pose_view.contact = {"kind": "opening"}
	body.eye = Transform3D(Basis.IDENTITY, Vector3(-1.0, 0.5, -2.0))
	view.call("tick")
	check(game_view.global_position.is_equal_approx(body.eye.origin),
		"a face-sit edge to a non-face target uses the live eye")
	ctx.pose_view.contact = {}
	body.eye = Transform3D(Basis.IDENTITY, Vector3(3.0, 0.2, 0.4))
	# The face-sit thrust is a licking motion: slightly up and forward with an upward pitch.
	ctx.camera.shot_lean = 0.0
	ctx.camera.lean_view_side = 0.0
	ctx.camera._meter_depth = 1.0
	view.call("tick")
	var licked_at := game_view.global_position
	var nudge := licked_at - start_at
	check(nudge.length() > 0.001 and nudge.length() < 0.05,
		"a thrust gives the face-sit camera a slight licking nudge: %.3f m" % nudge.length())
	check(nudge.dot(-_shot_world(frame, shots, "start").z) > 0.0,
		"the face-sit licking nudge moves forward")
	check(nudge.y > 0.0, "the face-sit licking nudge rises")
	check((-game_view.global_basis.z).y > (-_shot_world(frame, shots, "start").z).y,
		"the face-sit thrust pitches the view up")
	ctx.camera._meter_depth = 0.0
	view.call("tick")
	check(game_view.global_position.is_equal_approx(start_at),
		"the face-sit camera returns to the authored point on the pullback")
	# An edge keeps the source face rule: a face-sit leaving for a bed pose does not adopt the
	# target opening path before the cut, and a bed pose entering the face-sit does not pre-flip.
	ctx.pose_view.pose_state = VIEW.TRANSITIONING
	ctx.pose_view.from_contact_kind = "face"
	ctx.pose_view.contact_kind = "opening"
	ctx.pose_view.contact = {"kind": "opening"}
	check(bool(view.call("_face_contact")),
		"a face-sit edge holds its source face camera rule")
	ctx.pose_view.from_contact_kind = "opening"
	ctx.pose_view.contact_kind = "face"
	ctx.pose_view.contact = {"kind": "face"}
	check(not bool(view.call("_face_contact")),
		"a bed edge holds its source non-face camera rule")
	ctx.pose_view.pose_state = VIEW.STEADY
	check(bool(view.call("_face_contact")),
		"the cut adopts the target face contact")
	ctx.pose = null
	root.remove_child(body)
	body.free()
	_free_fixture(made)


# The authored look path against the pose's own bed space: the live frame's +Z carries her head, so
## every bed shot must look toward that side of the bed, not away down it.
func _check_bed_look_path() -> void:
	var asset: Variant = AUTHORED.shared()
	check(asset != null and bool(asset.get("has_shots")), "the look path is loaded")
	if asset == null:
		return
	var frame := Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	var ctx: Fixture = _ctx_of()
	var shot_view: RefCounted = VIEW.new()
	shot_view.authored = asset
	shot_view.bed_frame = frame
	ctx.pose_view = shot_view
	ctx.camera = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera.camera_owned = true
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	var head_axis: Vector3 = frame.basis.z
	for id: String in ["start", "front", "left", "right"]:
		ctx.camera.shot_lean = 0.0
		ctx.camera.lean_view_side = 0.0
		match id:
			"front":
				ctx.camera.shot_lean = 1.0
			"left":
				ctx.camera.lean_view_side = 1.0
			"right":
				ctx.camera.lean_view_side = -1.0
		var basis: Basis = view.call("_shot_basis", Vector3.ZERO, Basis.IDENTITY)
		var forward := -basis.z.normalized()
		check(forward.dot(head_axis) > 0.3,
			"the %s look carries her head side: %.2f" % [id, forward.dot(head_axis)])


static func _shot_world(frame: Transform3D, shots: Dictionary, id: String) -> Basis:
	var shot: Transform3D = shots[id]
	return (frame.basis * shot.basis).orthonormalized()


func _check_lean() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	# Ownership is the part's act-live answer: the Act holds it only while it holds the shot.
	camera.camera_owned = false
	camera.tick_lean(0.02)
	check(near(camera.lean_view_forward, 0.0) and near(camera.lean_view_side, 0.0),
		"a released part holds the lean at rest")
	check(not bool(camera.call("at_actions_allowed")), "a released part allows no act actions")
	camera.camera_owned = true
	check(bool(camera.call("at_actions_allowed")), "an owned part allows the lean")
	camera.call("afterglow")
	check(bool(camera.call("at_actions_allowed")), "afterglow keeps the lean live")

	# The pose action latch: 75 percent fires, 60 percent releases.
	_pose(ctx, "bed")
	camera.lean_side = 0.74
	camera.tick_lean_action()
	check(not camera.lean_action_active, "below 75 percent fires no action")
	camera.lean_side = -0.75
	camera.tick_lean_action()
	check(camera.lean_action_active, "75 percent fires the action")
	check(camera.lean_action_kind == "", "missionary Q fires no pose action")
	camera.lean_side = -0.65
	camera.tick_lean_action()
	check(camera.lean_action_active, "the action holds above 60 percent")
	camera.lean_side = -0.60
	camera.tick_lean_action()
	check(not camera.lean_action_active, "the action releases at 60 percent")

	# Standing fires the shoulder reach with the glance hold; the frame's latch is what the hands
	# read, so the side and the release are the camera's own group.
	_pose(ctx, "standing")
	var view: FakeView = made["view"]
	view.calls.clear()
	ctx.hands_stub.reach = true
	camera.lean_side = 0.8
	camera.tick_lean_action()
	check(camera.lean_action_active and camera.lean_action_kind == "reach",
		"standing fires the shoulder reach")
	check(camera.lean_action_side > 0.0, "the reach starts on the lean side")
	check(view.calls.has("hold_glance"), "the reach holds the over-the-shoulder glance")
	camera.lean_side = 0.0
	camera.tick_lean_action()
	check(camera.lean_action_kind == "" and view.calls.has("clear_glance"),
		"releasing the reach clears the glance")

	# A smack that takes the reaching hand ends the hold and the action, and the reach does not
	# fire again until the lean leaves the release band.
	view.calls.clear()
	camera.lean_side = 0.8
	camera.tick_lean_action()
	check(camera.lean_action_active, "a fresh lean starts the reach again")
	ctx.hands_stub.reach = false
	camera.tick_lean_action()
	check(not camera.lean_action_active and view.calls.has("clear_glance"),
		"a taken reach hand ends the lean action and its glance")
	camera.tick_lean_action()
	check(not camera.lean_action_active,
		"a taken reach does not re-fire while the lean holds")
	ctx.hands_stub.reach = true
	camera.lean_side = 0.0
	camera.tick_lean_action()
	camera.lean_side = 0.8
	camera.tick_lean_action()
	check(camera.lean_action_active, "leaving the release band re-arms the reach")

	# A fresh lean state returns the lean to rest and clears the kiss lean.
	camera.lean_forward = 1.0
	camera.call("reset_lean_state")
	check(near(camera.lean_forward, 0.0), "the lean reset returns to rest")
	check(is_zero_approx(ctx.camera.lean_drop_m) and is_zero_approx(ctx.camera.lean_distance_m),
		"the lean reset clears the kiss lean")
	_free_fixture(made)


## A released lean keeps its position. The normal tick holds it, and the idle path (a menu, a
## visible cursor or a paused tree) holds it too; only the act's reset and exit return it.
func _check_lean_hold() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "standing")
	ctx.input_stub.captured = true
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.standing_lean_scale = 1.0
	camera.lean_forward = 1.0
	camera.lean_view_forward = 1.0
	camera.lean_side = 0.8
	camera.lean_view_side = 0.8
	camera.tick_lean(0.1)
	check_approx(camera.lean_forward, 1.0, "a released forward lean holds", 0.001)
	check_approx(camera.lean_view_forward, 1.0, "a released forward view holds", 0.001)
	check_approx(camera.lean_side, 0.8, "a released side lean holds", 0.001)
	check_approx(camera.lean_view_side, 0.8, "a released side view holds", 0.001)
	camera.lean_forward = 1.0
	camera.lean_view_forward = 0.9
	camera.lean_side = 0.8
	camera.lean_view_side = 0.7
	camera.lean_idle()
	check_approx(camera.lean_forward, 1.0, "an idle lean keeps the forward target", 0.001)
	check_approx(camera.lean_view_forward, 0.9, "an idle lean keeps the forward view", 0.001)
	check_approx(camera.lean_side, 0.8, "an idle lean keeps the side target", 0.001)
	check_approx(camera.lean_view_side, 0.7, "an idle lean keeps the side view", 0.001)
	_free_fixture(made)


## A blocked lean (the chat field's visible cursor) still writes the standing look: the same held
## lean reaches the rig and the camera from the view's one write, with no render clamp pitch to
## alternate against.
func _check_blocked_lean_look() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	var main: FakeMain = made["main"]
	var player: FakePlayer = made["player"]
	_pose(ctx, "standing")
	var view := CAMERA_VIEW.new(camera, ctx.pose_view, ctx.player, ctx.pose, ctx.mare)
	camera.view = view
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.camera = main.view
	camera.look_pitch = -0.7
	camera.standing_lean_scale = 1.0
	camera.lean_forward = 1.0
	camera.lean_view_forward = 0.9
	player._pitch = -0.9
	var pitch_previous := C.camera_pitch_deg
	C._set_value("camera_pitch_deg", 0.0)
	camera.tick_lean(0.1)
	camera.call("apply_motion")
	var expected := camera.look_pitch \
		- deg_to_rad(MOTION.LEAN_PITCH_DEG) * absf(camera.lean_view_forward) * camera.standing_lean_scale
	check_approx(camera.lean_view_forward, 0.9, "a blocked lean keeps its position", 0.001)
	check(near(float(player.get("_pitch")), expected, 0.0001),
		"a blocked lean writes his held look pitch")
	check(near((main.view as Camera3D).rotation.x, expected, 0.0001),
		"a blocked lean writes the same camera pitch")
	_free_fixture(made)
	C._set_value("camera_pitch_deg", pitch_previous)


## Oral locks the body: no lean and no Q/E reach. The Act's state keeps ticking the caress hands.
func _check_oral_lean() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	var view: FakeView = made["view"]
	_pose(ctx, "standing")
	ctx.pose_view.contact_kind = "mouth"
	camera.lean_forward = 0.7
	camera.lean_side = -0.6
	camera.lean_view_forward = 0.7
	camera.lean_view_side = -0.6
	camera.lean_sway = 0.02
	camera.side_return_armed = true
	camera.lean_action_active = true
	camera.lean_action_kind = "reach"
	camera.lean_action_side = 0.8
	view.calls.clear()
	camera.call("neutral_lean_tick", 0.1)
	check(not camera.lean_action_active and camera.lean_action_kind == "",
		"oral ends an active lean action and its shoulder reach")
	check(view.calls.has("clear_glance"), "oral clears the reach glance")
	check(camera.lean_forward < 0.7 and camera.lean_side > -0.6,
		"oral returns the lean toward rest")
	check(near(camera.lean_sway, 0.0), "oral zeroes the idle sway")
	check(not camera.side_return_armed, "oral drops the side return latch")
	check(not view.calls.has("apply_lean_look"),
		"the oral tick leaves the standing look to the view's own tick")
	camera.call("apply_motion")
	check(view.calls.has("tick"), "the standing view still follows the oral tick")
	for _i in 200:
		camera.call("neutral_lean_tick", 0.05)
	check(near(camera.lean_forward, 0.0) and near(camera.lean_side, 0.0)
		and near(camera.lean_view_forward, 0.0) and near(camera.lean_view_side, 0.0),
		"oral settles the lean at rest")
	_free_fixture(made)


## A pose with no lean profile keeps the shot neutral: W/S/Q/E do not move the camera or his body,
## so the ride is the only body motion on the pair and a centered kiss is the only leaned action
## left. The shipped cowgirl now uses the forward profile; this pins the `none` path too.
func _check_lean_locked() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "bed")
	ctx.pose_view.id = CATALOG.MISSIONARY
	ctx.pose_view.presentation = {"lean": "none"}
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.lean_forward = 0.7
	camera.lean_view_forward = 0.7
	camera.lean_side = 0.6
	camera.lean_view_side = 0.6
	camera.lean_sway = 0.02
	camera.side_return_armed = true
	camera.lean_action_active = true
	camera.lean_action_kind = "reach"
	camera.lean_action_side = 0.6
	check(camera.lean_profile() == "none", "the test view presents no lean profile")
	ctx.input_stub.captured = true
	ctx.input_stub.lean_keys = Vector2(1.0, -1.0)
	camera.tick_lean(0.1)
	check(camera.lean_forward < 0.7 and camera.lean_side < 0.6,
		"a lean-locked pose ignores W/S/Q/E instead of taking the input")
	check(near(camera.lean_sway, 0.0), "a lean-locked pose zeroes the idle sway")
	check(not camera.lean_action_active and camera.lean_action_kind == "",
		"a lean-locked pose ends an active reach")
	for _i in 200:
		camera.call("neutral_lean_tick", 0.05)
	check(near(camera.lean_forward, 0.0) and near(camera.lean_side, 0.0)
		and near(camera.lean_view_forward, 0.0) and near(camera.lean_view_side, 0.0),
		"the locked lean settles at rest")
	_free_fixture(made)


## The forward profile (face-sit and cowgirl) takes the full W/S press and drops Q/E.
func _check_forward_lean() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	_pose(ctx, "bed")
	ctx.pose_view.id = CATALOG.COWGIRL
	ctx.pose_view.presentation = {"lean": "forward"}
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.lean_forward = 0.0
	camera.lean_view_forward = 0.0
	camera.lean_side = 0.6
	camera.lean_view_side = 0.6
	check(camera.lean_profile() == "forward", "the cowgirl presents the forward lean")
	ctx.input_stub.captured = true
	ctx.input_stub.lean_keys = Vector2(1.0, -1.0)
	camera.tick_lean(0.1)
	check(camera.lean_forward > 0.0, "the cowgirl takes W")
	check(camera.lean_side < 0.6 and camera.lean_view_side < 0.6,
		"the cowgirl drops the held side lean")
	ctx.input_stub.lean_keys = Vector2(0.0, 1.0)
	for _i: int in 10:
		camera.tick_lean(0.1)
	check(camera.lean_forward < 0.0, "the cowgirl takes S as a backward lean")

	ctx.pose_view.id = CATALOG.BED_FACESIT
	ctx.pose_view.presentation = {"lean": "forward"}
	check(camera.lean_profile() == "forward", "the face-sit presents the forward lean")
	camera.lean_forward = 0.4
	camera.lean_view_forward = 0.4
	ctx.input_stub.lean_keys = Vector2(0.0, 1.0)
	for _i: int in 10:
		camera.tick_lean(0.1)
	check(camera.lean_forward < 0.0, "the face-sit takes S as a backward lean")
	_free_fixture(made)


## A pose change retargets the shot family and retires the old lean action, while the camera session
## itself and the captured look stay. A steady repeat is a no-op.
func _check_retarget() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	var view: RefCounted = ctx.pose_view
	camera.call("pose_changed", view)
	check(str(camera._hook_family) == "bed", "the hook caches the bed family")
	camera.lean_action_kind = "reach"
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	_pose(ctx, "standing")
	camera.call("pose_changed", ctx.pose_view)
	check(camera.lean_action_kind == "", "a family change retires the old lean action")
	check(camera.free_camera_active and camera.camera != null,
		"the camera keeps its session through the retarget")
	camera.lean_action_kind = "reach"
	camera.call("pose_changed", ctx.pose_view)
	check(camera.lean_action_kind == "reach", "a steady repeat does not retarget again")
	check(not is_same(ctx.pose_view, view) and str(camera._hook_family) == "standing",
		"the hook follows the live view")
	_free_fixture(made)


## Her live rest head line is read relative to the player root, from the global rest pose. The
## frame's stance target is the one that raises or caps it.
func _check_eye_line() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	var player := made["player"] as FakePlayer
	var main := made["main"] as FakeMain
	player.global_position = Vector3.ZERO
	var pony := FakePony.new()
	root.add_child(pony)
	var skeleton := Skeleton3D.new()
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	ctx.mare = BODY.new(pony, "", null)
	camera.bind(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)

	var base: float = camera.eye_line
	var preset: float = base * float(camera.size_scale)
	check(not is_finite(float(camera.call("pony_eye_height"))),
		"a skeleton without her head bone has no eye line")

	var head := skeleton.add_bone("pony_head")
	for line: float in [minf(preset, base) - 0.5, (preset + base) * 0.5, base + 0.5]:
		skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, line, 0.0)))
		check(near(float(camera.call("pony_eye_height")), line),
			"her eye line is the global rest head height above his root")

	# The same line from a raised player root is measured above that root, not in world space.
	player.global_position.y = 0.4
	var raised := base + 0.5
	skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, raised + 0.4, 0.0)))
	check(near(float(camera.call("pony_eye_height")), raised),
		"the live eye line is relative to the raised player root")

	# A head parented under the neck reads its rest line in skeleton space: the neck's rest offset
	# is part of the line, so a pose that moves the neck carries the eye with it.
	player.global_position.y = 0.0
	skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.4, 0.0)))
	var local_eye: float = camera.call("pony_eye_height")
	var neck := skeleton.add_bone("pony_neck1")
	skeleton.set_bone_parent(head, neck)
	skeleton.set_bone_rest(neck, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.2, 0.0)))
	var parented_eye: float = camera.call("pony_eye_height")
	check(near(parented_eye - local_eye, 1.2, 0.001),
		"a parented head measures its global rest line")

	root.remove_child(pony)
	pony.free()
	_free_fixture(made)


## A princess body's entrance sits higher or lower and further back than the mare's, and the
## offset follows the body she is wearing and her live scale.
func _check_entrance() -> void:
	var mare := FakePony.new()
	mare.identity = {"id": "an_ordinary_mare"}
	var ordinary := BODY.for_id("an_ordinary_mare", mare)
	check(CAMERA.entrance_offset_for(ordinary).is_equal_approx(Vector2.ZERO),
		"an ordinary body keeps the tuned entrance")
	check(CAMERA.entrance_offset_for(null).is_equal_approx(Vector2.ZERO),
		"no body has no entrance offset")
	mare.free()

	var celestia := FakePony.new()
	celestia.identity = {"id": "celestia"}
	var cel := CAMERA.entrance_offset_for(BODY.for_id("celestia", celestia))
	check(near(cel.x, 0.312) and near(cel.y, 0.0368),
		"Celestia's entrance is higher and further back")
	var celestia_form := BODY_FORM.default_form(celestia)
	celestia_form.body_scale = 1.5
	var scaled := BODY.for_id("celestia", celestia, celestia_form)
	check(near(CAMERA.entrance_offset_for(scaled).x, 0.312 * 1.5),
		"the entrance offset follows the form's body scale")
	celestia.free()

	var luna := FakePony.new()
	luna.identity = {"id": "luna"}
	var lun := CAMERA.entrance_offset_for(BODY.for_id("luna", luna))
	check(near(lun.x, 0.055) and near(lun.y, -0.0696),
		"Luna's entrance is lower and further forward")
	luna.free()

	# The offset follows the body she wears: a copy on a princess body takes that body's
	# entrance, and a princess wearing an ordinary body takes the mare's.
	var copy := FakePony.new()
	copy.identity = {"id": "chrysalis", "character_id": "celestia"}
	var copy_form := BODY_FORM.default_form(copy)
	copy_form.rig_id = ""
	check(CAMERA.entrance_offset_for(BODY.for_id("chrysalis", copy, copy_form))
		.is_equal_approx(Vector2.ZERO),
		"a princess wearing an ordinary body uses the mare's entrance")
	copy_form.rig_id = "luna"
	check(near(CAMERA.entrance_offset_for(BODY.for_id("chrysalis", copy, copy_form)).x, 0.055),
		"a copy on a princess body uses that body's entrance")
	copy.free()


func _check_free_look() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var player := made["player"] as FakePlayer
	camera.call("look_input", Vector2(20.0, -10.0))
	check(near(camera.free_look_yaw, -20.0 * player.mouse_sensitivity),
		"free look yaw follows the mouse")
	check(near(camera.free_look_pitch, 10.0 * player.mouse_sensitivity),
		"free look pitch follows the mouse")
	var rotation: Vector3 = camera.call("free_look_rotation")
	check(near(rotation.y, camera.free_look_yaw) and near(rotation.x, camera.free_look_pitch),
		"the free-look rotation reports pitch and yaw")
	camera.free_look_was = true
	camera.call("tick_free_look")
	check(near(camera.free_look_yaw, 0.0) and near(camera.free_look_pitch, 0.0),
		"switching free look resets the rotation")
	C._set_value("free_look", true)
	var view_camera: Camera3D = (made["main"] as FakeMain).view
	camera.camera = view_camera
	view_camera.global_transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 0.0))
	camera.call("tick_free_look")
	camera.call("look_input", Vector2(20.0, 0.0))
	camera.call("apply_motion")
	check(not view_camera.global_basis.is_equal_approx(Basis.IDENTITY),
		"free look turns the player camera")
	C._set_value("free_look", false)
	camera.call("tick_free_look")
	_free_fixture(made)


func _check_motion() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	var view: FakeView = made["view"]
	camera.camera_owned = false
	check(not bool(camera.call("motion_ready")), "a released part has no act view")
	camera.camera_owned = true
	camera.free_camera_active = false
	check(not bool(camera.call("motion_ready")), "no free camera has no act view")
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	check(bool(camera.call("motion_ready")), "an active free view owns the view")
	camera.headset = true
	check(not bool(camera.call("motion_ready")), "a headset keeps the stock camera")
	camera.headset = false
	_pose(ctx, "bed")
	camera.call("apply_motion")
	check(view.calls.has("tick"), "the bed dispatches the rig camera's lean")
	_pose(ctx, "standing")
	camera.call("apply_motion")
	check(view.calls.has("tick"), "standing dispatches the player-camera view")
	_free_fixture(made)


## The shipped standing config with the test overrides, so the camera reads the same complete
## block the act provides.
func _standing_config(overrides := {}) -> Dictionary:
	var config: Dictionary = CATALOG.defaults(CATALOG.STANDING).duplicate(true)
	config.merge(overrides, true)
	return config


## The live shot moves the player camera with the thrust: the surge is a forward offset and the
## bob a vertical one, on top of the base local position.
func _check_standing_shot_offsets() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var main: FakeMain = made["main"]
	var player: FakePlayer = made["player"]
	var view: Camera3D = main.view
	_pose(ctx, "standing")
	var cam: CAMERA = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera = cam
	cam.camera_owned = true
	cam.camera = view
	cam.free_camera_active = true
	cam.eye_line = 1.7
	var size_previous := C.pony_size
	C._set_value("pony_size", "same height")
	var forward_previous := C.camera_forward_m
	var pitch_previous := C.camera_pitch_deg
	C._set_value("camera_forward_m", 0.0)
	C._set_value("camera_pitch_deg", 0.0)
	view.position = Vector3(0.0, 1.7, 0.0)
	var standing: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	standing.call("prepare")
	var base: Vector3 = view.position
	cam.lean = 0.06
	cam.bob = 0.02
	standing.call("tick")
	check(not view.position.is_equal_approx(base), "the live shot moves the camera")
	check(near(view.position.z, base.z - 0.06),
		"the thrust surge moves the camera forward")
	check(near(view.position.y, base.y + 0.02),
		"the thrust bob moves the camera vertically")
	check(near(view.position.x, base.x), "no side lean keeps the camera on its line")
	_free_fixture(made)
	C._set_value("camera_forward_m", forward_previous)
	C._set_value("camera_pitch_deg", pitch_previous)
	C._set_value("pony_size", size_previous)


## The standing camera re-reads the view's config only on a settings-group or pose-id change, so the
## standing debug edge holds the live config and its glance/tail values do not snap. An unrelated
## config never wins over the view's.
func _check_standing_cache() -> void:
	var ctx: Fixture = _ctx_of()
	var view: RefCounted = VIEW.new()
	view.id = CATALOG.STANDING
	view.family = "standing"
	view.settings_group = "standing"
	ctx.pose_view = view
	var stale: Dictionary = _standing_config({"glance_min": 1.0})
	var config_a: Dictionary = _standing_config({"glance_min": 5.0})
	var config_b: Dictionary = _standing_config({"glance_min": 7.0})
	var config_c: Dictionary = _standing_config({"glance_min": 9.0})
	view.from_config = config_a
	view.pose_config = config_a
	ctx.camera = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera.camera_owned = true
	var standing: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player,
		ctx.pose, ctx.mare)
	standing.call("_sync")
	check(is_same(standing._pose_cfg, config_a), "the standing camera reads the view config")
	check(not is_same(standing._pose_cfg, stale),
		"an unrelated config never wins")
	view.from_config = config_b
	view.pose_config = config_b
	standing.call("_sync")
	check(is_same(standing._pose_cfg, config_a),
		"an unchanged group and pose keep the cached config")
	view.from_config = config_c
	view.pose_config = config_c
	view.id = CATALOG.STANDING_ORAL
	standing.call("_sync")
	check(is_same(standing._pose_cfg, config_c), "a pose change re-reads the view config")
	view.from_config = config_a
	view.pose_config = config_a
	standing.call("_sync")
	check(is_same(standing._pose_cfg, config_c),
		"a second sync with the new pose keeps the cached config")
	view.from_config = {}
	view.pose_config = config_b
	view.settings_group = "missionary"
	standing.call("_sync")
	check(is_same(standing._pose_cfg, config_b),
		"an empty from_config falls back to the view's pose_config, not the alias")
	check(not is_same(standing._pose_cfg, stale),
		"the fallback never reads an unrelated config")
	# A bed pose has no glance keys; ending a bed kiss still clears the standing glance timer.
	view.id = CATALOG.MISSIONARY
	view.settings_group = "missionary"
	view.from_config = {"eye": 1.0}
	view.pose_config = view.from_config
	standing.call("_sync")
	standing.call("clear_glance")
	check_eq(standing._glance_wait, -1.0,
		"a bed pose clears the glance without reading standing keys")
	view.family = "bed"
	check(standing.call("_pose_family") == "bed",
		"a bed view is outside the standing controller")
	view.family = "standing"
	check(standing.call("_pose_family") == "standing",
		"the standing family still gates the controller")
	view.facing = Basis(Vector3.UP, 1.0)
	view.facing_amount = 0.75
	standing.call("sync_view_facing")
	check(standing._facing_override_on
		and standing._facing_override.is_equal_approx(Basis(Vector3.UP, 1.0)),
		"the standing camera follows the pose view's facing")
	view.facing_amount = 0.0
	standing.call("sync_view_facing")
	check(not standing._facing_override_on,
		"a zero facing amount returns the normal facing lock")

	# The standing start calls begin_facing before the pose session builds. The empty config must
	# not be read; the first drive tick arms the wait once the pose config exists.
	var early_view: RefCounted = VIEW.new()
	early_view.id = CATALOG.STANDING
	early_view.family = "standing"
	early_view.settings_group = "standing"
	var early_ctx: Fixture = _ctx_of()
	early_ctx.pose_view = early_view
	var early_pony := FakePony.new()
	var early_secondary := FakeSecondary.new()
	early_pony.secondary = early_secondary
	root.add_child(early_pony)
	early_ctx.mare = BODY.new(early_pony, "", null)
	early_ctx.camera = CAMERA.new(early_ctx.player, early_ctx.mare, early_ctx.pose,
		early_ctx.pose_view)
	early_ctx.camera.camera_owned = true
	early_ctx.camera.lean_forward = 1.0
	var early_camera: RefCounted = CAMERA_VIEW.new(early_ctx.camera, early_ctx.pose_view,
		early_ctx.player, early_ctx.pose, early_ctx.mare)
	early_camera.call("begin_facing", Transform3D.IDENTITY)
	check(float(early_camera._glance_wait) < 0.0,
		"a start before the pose config arms its first glance later")
	early_camera.call("drive_glance", 0.1)
	check(not early_camera._glance_back,
		"an empty pose config does not arm the lean glance")
	check(float(early_camera._glance_wait) < 0.0,
		"the first wait stays armed until the pose config exists")
	early_pony.free()
	early_secondary.free()


## The facing clear the view writes: the live answer and the typed zero when the member is gone.
func _check_facing_clear() -> void:
	var pony := FakePony.new()
	root.add_child(pony)
	var nav := FakeNavigator.new()
	nav.name = "Navigator"
	pony.add_child(nav)
	WORLD.navigator(pony).clear_facing()
	var face: Vector3 = nav.face_point
	check(not face.is_finite(), "the facing clear drops her stale face point")
	check(nav.conversation_clears == 1, "one facing clear drops her conversation aim too")

	var bare := FakePony.new()
	root.add_child(bare)
	var bare_nav := Node.new()
	bare_nav.name = "Navigator"
	bare.add_child(bare_nav)
	WORLD.navigator(bare).clear_facing()
	check(bare_nav.get("face_point") == null, "a navigator without the member takes no write")
	var no_nav := FakePony.new()
	root.add_child(no_nav)
	WORLD.navigator(no_nav).clear_facing()
	check(no_nav.get_child_count() == 0, "a body without a navigator takes both clears")

	for node: Node in [pony, bare, no_nav]:
		node.free()


## The act's one camera give-back: the base recorded before the act's first write comes back for
## both families, rotation included.
func _check_lean_exit() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var view: Camera3D = (made["main"] as FakeMain).view
	_pose(ctx, "standing")
	var cam: CAMERA = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera = cam
	cam.camera_owned = true
	cam.camera = view
	cam.free_camera_active = true
	cam.eye_line = 1.7
	var base := Vector3(0.05, 0.2, 0.3)
	view.rotation = base
	var standing: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	standing.call("prepare")
	ctx.camera.lean_view_forward = 1.0
	ctx.camera.lean_view_side = 1.0
	ctx.camera.look_pitch = 0.4
	standing.call("tick")
	check(not view.rotation.is_equal_approx(base), "a lean writes the camera's rotation")
	standing.call("restore")
	check(view.rotation.is_equal_approx(base),
		"the standing restore gives the camera's rotation back")
	check(not standing._base_rotation_saved, "the restore clears the rotation token")

	# A bed act writes the shot basis and the eye every tick; the same give-back restores the local
	# transform the act found.
	_pose(ctx, "bed")
	view.rotation = base
	view.position = Vector3(0.0, 1.7, 0.0)
	var bed_part: CAMERA = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera = bed_part
	check(not bool(bed_part.begin_act("bed", false, false)), "a desktop bed act opens the view")
	view.rotation = Vector3(0.6, 0.3, -0.2)
	view.position = Vector3(0.0, 1.55, -0.1)
	bed_part.bob = 0.02
	bed_part.finish_act()
	check(view.rotation.is_equal_approx(base),
		"the bed restore gives the camera's rotation back")
	check(view.position.is_equal_approx(Vector3(0.0, 1.7, 0.0)),
		"the bed restore gives the camera's position back")
	_free_fixture(made)


## The standing view's writes: the look cone, the facing clear, the glance weights and the camera
## aim all reach the game through the world facade.
func _check_view_writes() -> void:
	var main := FakeMain.new()
	var player := FakePlayer.new()
	main.add_child(player)
	main.player = player
	WORLD.bind_player(main.player)
	main.view = Camera3D.new()
	main.add_child(main.view)
	main.view.position = Vector3(0.0, 1.6, -0.4)
	player.camera = main.view
	root.add_child(main)
	var game := FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var pony := FakePony.new()
	root.add_child(pony)
	var nav := FakeNavigator.new()
	nav.name = "Navigator"
	pony.add_child(nav)
	var eyes := FakeEyes.new()
	pony.eye_motion = eyes
	var attention := FakeAttention.new()
	pony.attention = attention
	var secondary := FakeSecondary.new()
	pony.secondary = secondary
	var form := FakeForm.new()
	form.rig = player
	root.add_child(form)
	var pose := FakePosePart.new()

	var ctx: Fixture = _ctx_of()
	ctx.camera = CAMERA.new(ctx.player, ctx.mare, ctx.pose, ctx.pose_view)
	ctx.camera.camera_owned = true
	ctx.camera.camera = main.view
	ctx.body_session = FakeKissSession.new()
	ctx.camera.bind_session(ctx.body_session)
	ctx.mare = BODY.new(pony, "", null)
	ctx.camera.free_camera_active = true
	ctx.camera.look_yaw = 0.0
	ctx.camera.look_pitch = 0.1
	ctx.camera.eye_line = 1.7
	var pitch_previous := C.camera_pitch_deg
	C._set_value("camera_pitch_deg", 0.0)
	ctx.pose = pose
	var pose_view: RefCounted = VIEW.new()
	pose_view.id = CATALOG.STANDING
	pose_view.family = "standing"
	pose_view.settings_group = "standing"
	pose_view.pose_state = VIEW.STEADY
	var config: Dictionary = _standing_config()
	pose_view.from_config = config
	pose_view.pose_config = config
	ctx.pose_view = pose_view
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	view.call("_sync")

	# The standing look owns the pitch: the free-look clamp never rewrites it.
	player._pitch = 1.2
	view.call("clamp_look")
	check(near(float(player._pitch), 1.2), "the standing clamp leaves the view's pitch alone")
	game.headset_view = true
	player._pitch = 1.2
	view.call("clamp_look")
	check(near(float(player._pitch), 1.2), "a headset keeps the look pitch")
	game.headset_view = false
	player._pitch = null
	view.call("clamp_look")
	check(player._pitch == null, "a rig without a pitch takes no look clamp")
	player._pitch = 0.0
	form.add_to_group("player_pony_form")
	view.call("clamp_look")
	check(form.clamps == 1, "the view asks the form for its own view limit")
	form.remove_from_group("player_pony_form")

	# The facing lock clears her navigator and holds the act's basis.
	view.call("begin_facing", Transform3D(Basis(Vector3.UP, 0.5), Vector3.ZERO))
	nav.face_point = Vector3.ZERO
	view.call("lock_facing")
	var face: Vector3 = nav.face_point
	check(not face.is_finite(), "the facing lock clears her face point")
	check(nav.conversation_clears == 1, "the facing lock clears her conversation aim")
	check(pony.global_basis.is_equal_approx(Basis(Vector3.UP, 0.5)),
		"the facing lock holds the act's facing")

	# The bed pose holds her pupils on Anon between glances; the standing pose only does it for a
	# glance.
	pose_view.family = "bed"
	pose_view.pose_state = VIEW.STEADY
	eyes.target_world = Vector3.ZERO
	eyes.target_weight = 0.0
	attention.eye_target = Vector3.ZERO
	attention.interest = 0.0
	view.call("focus_act_eyes")
	check(eyes.target_world.is_equal_approx(main.view.global_position),
		"the bed pose aims her pupils at Anon's camera")
	check(near(eyes.target_weight, 1.0), "the bed pose holds the pupil weight")
	check(attention.eye_target.is_equal_approx(main.view.global_position),
		"the bed pose aims the game attention at Anon")
	check(near(attention.interest, 1.0), "the bed pose holds the attention interest")
	pose_view.family = "standing"
	eyes.target_world = Vector3.ONE
	attention.eye_target = Vector3.ONE
	view.call("focus_act_eyes")
	check(eyes.target_world.is_equal_approx(Vector3.ONE),
		"a standing pose without a glance leaves the pupils alone")
	check(attention.eye_target.is_equal_approx(Vector3.ONE),
		"a standing pose without a glance leaves the attention alone")
	# The glance: the forced look and the lean-up look carry their own weights, and the pupils
	# follow Anon's camera.
	ctx.camera.forced_glance = "L"
	view.call("drive_glance", 0.1)
	check(secondary.looks.size() == 1 and near(secondary.weight, 0.4),
		"the forced glance turns her gaze at 0.4")
	check(eyes.target_weight > 0.0
		and eyes.target_world.is_equal_approx(main.view.global_position),
		"the glance aims her pupils at Anon's camera")
	check(pose.head_back > 0.0, "the glance eases the head throw-back")
	ctx.camera.forced_glance = ""
	ctx.camera.lean_forward = 1.0
	ctx.camera.lean_side = 0.0
	view.call("drive_glance", 0.1)
	check(secondary.looks.size() == 2 and near(secondary.weight, 0.3),
		"a full forward lean turns her gaze at 0.3")
	pony.eye_motion = null
	ctx.camera.forced_glance = "R"
	view.call("drive_glance", 0.1)
	check(secondary.looks.size() == 3, "the glance turns without an eye controller")

	# The torso share follows the glance side, eases to rest and holds still on the mouth contact.
	ctx.camera.lean_forward = 0.0
	ctx.camera.forced_glance = "L"
	for _i: int in 4:
		view.call("drive_glance", 0.2)
	check(pose_view.glance_turn > 0.5, "a forced glance turns the torso toward her side")
	check(pose_view.glance_face > 0.5, "a look-back glance softens her face")
	ctx.camera.forced_glance = "R"
	for _i: int in 6:
		view.call("drive_glance", 0.2)
	check(pose_view.glance_turn < -0.5, "the opposite glance turns the torso the other way")
	# A normal side glance carries most of the shoulder turn and throws the head back, but it does
	# not keep the look-back face.
	ctx.camera.forced_glance = ""
	pose.head_back = 0.0
	view._glance_left = 1.0
	view._glance_back = false
	view._glance_sign_set = true
	view._glance_sign = 1.0
	for _i: int in 4:
		view.call("drive_glance", 0.2)
	check(pose_view.glance_turn > 0.4, "a normal side glance carries most of the torso turn")
	check(pose.head_back > 0.6 and pose.head_back < 0.9,
		"a normal side glance takes most of the throw-back")
	check(pose_view.glance_face > 0.5,
		"a normal side glance also wears the affectionate face")
	view.clear_glance()
	for _i: int in 6:
		view.call("drive_glance", 0.2)
	check(absf(pose_view.glance_turn) < 0.05, "an ended glance eases the torso back")
	check(absf(pose_view.glance_face) < 0.05, "an ended glance returns her face")
	pose_view.contact_kind = "mouth"
	ctx.camera.forced_glance = "L"
	for _i: int in 4:
		view.call("drive_glance", 0.2)
	check(absf(pose_view.glance_turn) < 0.05,
		"the mouth contact holds the torso glance still")
	check(absf(pose_view.glance_face) < 0.05,
		"the mouth contact holds the glance face still")
	pose_view.contact_kind = "opening"
	view.call("begin_facing", Transform3D.IDENTITY)
	check(is_zero_approx(pose_view.glance_turn), "a new facing clears the torso glance")
	check(is_zero_approx(pose_view.glance_face), "a new facing clears the glance face")

	# The standing lean look: the rig pitch and, for a plain rig, the player camera.
	ctx.camera.forced_glance = ""
	ctx.camera.lean_forward = 0.0
	ctx.camera.look_pitch = 0.1
	player._pitch = 0.0
	player.rotation.y = 0.0
	main.view.rotation.x = 0.0
	view.call("apply_lean_look")
	check(near(player.rotation.y, 0.0) and near(float(player._pitch), 0.1),
		"the standing lean writes the rig pitch")
	check(near(main.view.rotation.x, 0.1), "a plain rig aims the player camera")
	main.view.rotation.x = 0.0
	form.add_to_group("player_pony_form")
	view.call("apply_lean_look")
	check(near(main.view.rotation.x, 0.0), "her form driver keeps the camera pitch")
	form.remove_from_group("player_pony_form")
	# A standing kiss keeps the pose's own pitch, as in v0.7.2: the view does not tilt to follow
	# her mouth, and the render clamp never puts a second pitch on the rig or the camera.
	var session: FakeKissSession = ctx.body_session
	session.amount = 1.0
	ctx.camera.lean_view_forward = 0.0
	main.view.rotation.x = 0.0
	player._pitch = 0.0
	view.call("apply_lean_look")
	check(near(float(player._pitch), 0.1, 0.0001),
		"a kiss keeps the standing pitch on the rig")
	check(near(main.view.rotation.x, 0.1, 0.0001),
		"a kiss keeps the standing pitch on the camera")
	view.call("clamp_look")
	check(near(float(player._pitch), 0.1, 0.0001),
		"the standing clamp leaves the standing pitch on the rig")
	check(near(main.view.rotation.x, 0.1, 0.0001),
		"the standing clamp leaves the standing pitch on the camera")
	view.prepare()
	view.call("tick")
	check(near(float(player._pitch), main.view.rotation.x, 0.0001),
		"the view tick writes one pitch to the rig and the camera")
	session.amount = 0.0
	view.call("apply_lean_look")
	check(near(float(player._pitch), 0.1, 0.0001),
		"no kiss keeps the standing look pitch")
	C._set_value("camera_pitch_deg", pitch_previous)
	root.remove_child(pony)
	pony.free()
	eyes.free()
	secondary.free()
	root.remove_child(form)
	form.free()
	ctx.pose = null
	WORLD.unbind()
	main.remove_child(player)
	main.remove_child(main.view)
	player.free()
	(main.view as Camera3D).free()
	main.free()
	root.remove_child(game)
	game.free()


## The camera's rendered look write lands on the typed pose node: the standing look goes to the
## player camera, and the climax flag follows the frame's state.
func _check_look_target() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: Fixture = made["ctx"]
	var pose := FakePosePart.new()
	ctx.pose = pose
	_pose(ctx, "standing")
	camera.write_look_target()
	check(pose.aimed.is_equal_approx(
		(made["main"] as FakeMain).view.global_position),
		"the standing look target is the player camera")
	check(not pose.aimed_climax, "a kissless active frame writes no climax")
	camera.call("climax", 5.0)
	camera.write_look_target()
	check(pose.aimed_climax, "the climax frame marks the pose")
	_pose(ctx, "bed")
	camera.write_look_target()
	check(not pose.aimed.is_finite(),
		"the bed gaze with no anatomy callback stays infinite")
	_free_fixture(made)


## The game's own attention listener is pinned to Anon for the bed act and put back on the give-back,
## so its secondary head look cannot chase the navigator point while the pose gaze owns the neck.
func _check_attention_pin() -> void:
	var hybrid := HYBRID.new()
	hybrid.name = "AttentionHybrid"
	hybrid.attention = FakeAttention.new()
	var old_target := Node3D.new()
	old_target.name = "OldAttention"
	hybrid.attention_target = old_target
	var body := BODY.new(hybrid, "", null)
	var new_target := Node3D.new()
	new_target.name = "AnonCamera"
	check(body.pin_attention(new_target), "the body pins the game attention listener")
	check(hybrid.attention_target == new_target,
		"the pinned listener is the act's Anon target")
	body.restore_attention()
	check(hybrid.attention_target == old_target,
		"the body give-back restores the pre-act attention target")
	hybrid.free()
	old_target.free()
	new_target.free()


## The placement moves the rig after the view saved its standing base: the rebase re-reads the base
## and applies the framing, so the preset's camera lift or drop lands at the placement instead of
## popping on the first live frame.
func _check_rebase() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: Fixture = made["ctx"]
	var view: FakeView = made["view"]
	_pose(ctx, "standing")
	camera.camera_owned = true
	view.calls.clear()
	camera.rebase_view()
	check_eq(view.calls, ["prepare", "tick"], "the rebase re-reads the base, then frames the shot")
	camera.camera_owned = false
	view.calls.clear()
	camera.rebase_view()
	check_empty(view.calls, "a part that does not own the view rebases nothing")
	_free_fixture(made)


## A swap re-enters the view on the same camera. The start's local base is the one restore puts
## back, not the already-offset position a previous refit left on the camera.
func _check_base_once() -> void:
	var made := _fixture()
	var ctx: Fixture = made["ctx"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	ctx.camera.camera = game_view
	ctx.camera.camera_owned = true
	ctx.camera.free_camera_active = false
	ctx.camera.eye_line = 1.7
	game_view.position = Vector3(0.2, 1.6, -0.4)
	var view: RefCounted = CAMERA_VIEW.new(ctx.camera, ctx.pose_view, ctx.player, ctx.pose,
		ctx.mare)
	view.call("capture_base")
	game_view.position = Vector3(0.9, 1.6, 0.8)
	view.call("prepare")
	view.call("restore")
	check(game_view.position.is_equal_approx(Vector3(0.2, 1.7, -0.4)),
		"a swap resume keeps the start's camera base")
	_free_fixture(made)
