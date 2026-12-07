extends "res://mods/unfplap/tests/support/suite.gd"
## The act's camera part and the live view: the lean and its smoothing, the shot response, the free
## look, the standing offsets, the authored bed look path and the look clamp.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/camera/test_camera.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const GAME := preload("res://mods/unfplap/world/game.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const BODY_PROFILE := preload("res://mods/unfplap/shared/body_profile.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const MOTION := preload("res://mods/unfplap/shared/act_motion.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const CAMERA_CONFIG := preload("res://mods/unfplap/act/camera/config.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const BODY := preload("res://mods/unfplap/act/body/handle.gd")
const PLAYER_BODY := preload("res://mods/unfplap/act/body/player_body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")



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


class FakeHands extends HANDS:
	var calls: Array[String] = []
	var reach: HANDS.Side = HANDS.Side.NONE

	func set_actionable(actionable: bool) -> void:
		calls.append("tick:true" if actionable else "tick:false")

	func reset() -> void:
		reach = HANDS.Side.NONE
		calls.append("reset")

	func set_reach(side: HANDS.Side) -> void:
		reach = side
		calls.append("set_reach:" + _side_name(side))

	func reach_active() -> bool:
		return reach != HANDS.Side.NONE

	func _side_name(side: HANDS.Side) -> String:
		if side == HANDS.Side.LEFT:
			return "LEFT"
		if side == HANDS.Side.RIGHT:
			return "RIGHT"
		return "NONE"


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
	var clamps := 0

	func clamp_view() -> void:
		clamps += 1


## The act pose node: the standing head throw-back the glance writes.
class FakePose extends Node:
	var head_back := 0.0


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
	var ctx: T.Context = _ctx_of()
	ctx.metrics.player_pony = false
	var sway_previous := C.idle_camera_sway
	C._set_value("idle_camera_sway", false)
	_pose(ctx, "bed")
	var camera: CAMERA = CAMERA.new()
	var hands := FakeHands.new()
	var view := FakeView.new()
	camera.wire(ctx, hands, view)
	ctx.camera = camera
	ctx.camera.camera_owned = true
	return {
		"camera": camera, "ctx": ctx, "main": main, "player": player,
		"hands": hands, "view": view, "game": game, "sway_previous": sway_previous,
	}


## The act's typed context around one record: the parts take the context, the record is where this
## suite sets each value.
func _ctx_of() -> T.Context:
	var ctx := T.Context.new()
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
	C._set_value("idle_camera_sway", bool(made.get("sway_previous", true)))


## Fill the pose read model the camera reads.
func _pose(ctx: T.Context, family: String) -> void:
	var view: RefCounted = VIEW.new()
	view.family = family
	view.contact_kind = "opening"
	view.presentation = {"lean": "missionary" if family == "bed" else "standing"}
	view.camera = {
		"profile": "missionary_shots" if family == "bed" else "standing_procedural",
	}
	ctx.pose_view = view


func run() -> void:
	var bare := CAMERA.new(null)
	check(is_zero_approx(bare.lean_drop_m) and is_zero_approx(bare.lean_distance_m),
		"the kiss lean starts clear")
	_check_session()
	_check_kiss_release()
	_check_enter_refresh()
	_check_suspend_restore()
	_check_suspend_facing()
	_check_suspend_shot_phase()
	_check_shot()
	_check_bed_rig()
	_check_bed_eye()
	_check_bed_look_path()
	_check_accessors()
	_check_lean()
	_check_lean_hold()
	_check_blocked_lean_look()
	_check_oral_lean()
	_check_standing_shot_offsets()
	_check_lean_exit()
	_check_view_writes()
	_check_retarget()
	_check_eye_line()
	_check_entrance()
	_check_free_look()
	_check_motion()
	_check_neck()
	_check_standing_cache()
	_check_look_target()
	_check_rebase()

	if failures == 0:
		print("ACT_CAMERA_PASS")
	finish()


func _check_session() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	camera.configure(CAMERA_CONFIG.Config.from_dict({"surge": 0.5, "bob": 0.25}))
	check(near(camera.camera_surge, 0.5) and near(camera.camera_bob, 0.25),
		"the camera_thrust block reaches the part")
	camera.configure(CAMERA_CONFIG.Config.from_dict({"surge": 1.0, "bob": 0.35}))
	check(near(camera.camera_surge, 1.0) and near(camera.camera_bob, 0.35),
		"configure replaces the block")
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
	var ctx: T.Context = made["ctx"]
	_pose(ctx, "standing")
	var session := FakeKissSession.new(null, null, null)
	session.amount = 1.0
	session.live_shown = false
	session.side_value = 0.6
	ctx.body_session = session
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
	var ctx: T.Context = made["ctx"]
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
	var ctx: T.Context = made["ctx"]
	var view := CAMERA_VIEW.new(ctx)
	camera.wire(ctx, made["hands"] as HANDS, view)
	ctx.camera = camera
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
	check_eq(camera.shot, CAMERA.Shot.CLIMAX, "the fixture enters the climax shot")
	camera.suspend_act()
	check_eq(camera._suspended_shot, CAMERA.Shot.CLIMAX, "the release captures the climax shot")
	check_approx(camera._suspended_climax_seconds, 3.0, "the release captures the climax span")
	check_approx(camera._suspended_climax_elapsed, 0.5, "the release captures the elapsed climax")
	camera.shot = CAMERA.Shot.ACTIVE
	camera._climax_seconds = 0.0
	camera._climax_elapsed = 0.0
	camera.call("begin_act", "standing", false, false)
	camera.restore_shot()
	check_eq(camera.shot, CAMERA.Shot.CLIMAX, "the resume restores the climax shot")
	check_approx(camera._climax_seconds, 3.0, "the resume restores the climax span")
	check_approx(camera._climax_elapsed, 0.5, "the resume restores the elapsed climax")
	_free_fixture(made)


func _check_shot() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	camera.configure(CAMERA_CONFIG.Config.from_dict({"surge": 1.0, "bob": 1.0}))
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


## A bed act's camera is the authored path: his eye is the start shot's point, and the lean moves
## and turns it by the authored travel. The rig's yaw is not the shot's, so it is written globally.
func _check_bed_rig() -> void:
	var made := _fixture()
	var ctx: T.Context = made["ctx"]
	var player: FakePlayer = made["player"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	var view: RefCounted = CAMERA_VIEW.new(ctx)
	check(not view.has_method("mount") and not view.has_method("unmount")
		and not view.has_method("write_eye") and not view.has_method("view"),
		"the view owns no act camera")
	var asset: Variant = AUTHORED.shared()
	check(asset != null and bool(asset.get("has_shots")),
		"the authored missionary asset carries its look path")
	var frame := Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	var shots: Dictionary = asset.get("shots")
	ctx.pose_view.authored = asset
	ctx.pose_view.bed_frame = frame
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
	var ctx: T.Context = made["ctx"]
	var player: FakePlayer = made["player"]
	var game_view: Camera3D = (made["main"] as FakeMain).view
	var view: RefCounted = CAMERA_VIEW.new(ctx)
	ctx.camera.camera_owned = true
	ctx.camera.camera = game_view
	ctx.camera.free_camera_active = true
	ctx.camera.eye_line = 1.7
	player.global_position = Vector3(5.0, 0.0, 5.0)
	game_view.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, 1.7, 0.0))
	view.call("capture_base")
	var body := FakeActBody.new()
	root.add_child(body)
	ctx.host.missionary_anon = func() -> Variant: return body
	ctx.pose_view.camera = {"eye": "act_body"}
	body.eye = Transform3D(Basis.IDENTITY, Vector3(1.0, 0.9, 2.0))
	ctx.pose_view.pose_state = VIEW.TRANSITIONING
	view.call("tick")
	check(game_view.global_position.is_equal_approx(Vector3(5.0, 1.7, 5.0)),
		"an authored edge holds the source eye on the rig")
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
	ctx.host.missionary_anon = Callable()
	root.remove_child(body)
	body.free()
	_free_fixture(made)


## The authored look path against the pose's own bed space: the live frame's +Z carries her head, so
## every bed shot must look toward that side of the bed, not away down it.
func _check_bed_look_path() -> void:
	var asset: Variant = AUTHORED.shared()
	check(asset != null and bool(asset.get("has_shots")), "the look path is loaded")
	if asset == null:
		return
	var frame := Transform3D(Basis(Vector3.UP, 0.3), Vector3(1.0, 2.0, 3.0))
	var ctx: T.Context = _ctx_of()
	var shot_view: RefCounted = VIEW.new()
	shot_view.authored = asset
	shot_view.bed_frame = frame
	ctx.pose_view = shot_view
	ctx.camera = CAMERA.new(ctx)
	ctx.camera.camera_owned = true
	var view: RefCounted = CAMERA_VIEW.new(ctx)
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
	var ctx: T.Context = made["ctx"]
	var hands: FakeHands = made["hands"]
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	# Ownership is the part's act-live answer: the Act holds it only while it holds the shot.
	camera.camera_owned = false
	hands.calls.clear()
	camera.call("tick_lean", 0.1, false, false)
	check(hands.calls.has("tick:false"), "a released part drops the caress input")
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
	camera.call("tick_lean_action")
	check(not camera.lean_action_active, "below 75 percent fires no action")
	camera.lean_side = -0.75
	camera.call("tick_lean_action")
	check(camera.lean_action_active, "75 percent fires the action")
	check(camera.lean_action_kind == "", "missionary Q fires no pose action")
	camera.lean_side = -0.65
	camera.call("tick_lean_action")
	check(camera.lean_action_active, "the action holds above 60 percent")
	camera.lean_side = -0.60
	camera.call("tick_lean_action")
	check(not camera.lean_action_active, "the action releases at 60 percent")

	# Standing fires the shoulder reach with the glance hold and the hand.
	_pose(ctx, "standing")
	hands.calls.clear()
	var view: FakeView = made["view"]
	view.calls.clear()
	camera.lean_side = 0.8
	camera.call("tick_lean_action")
	check(camera.lean_action_active and camera.lean_action_kind == "reach",
		"standing fires the shoulder reach")
	check(hands.calls.has("set_reach:RIGHT"), "the reach starts on the lean side")
	check(view.calls.has("hold_glance"), "the reach holds the over-the-shoulder glance")
	camera.lean_side = 0.0
	camera.call("tick_lean_action")
	check(hands.calls.has("set_reach:NONE") and view.calls.has("clear_glance"),
		"releasing the reach clears the glance")

	# A smack that takes the reaching hand ends the hold and the action, and the reach does not
	# fire again until the lean leaves the release band.
	hands.calls.clear()
	view.calls.clear()
	camera.lean_side = 0.8
	camera.call("tick_lean_action")
	check(hands.calls.has("set_reach:RIGHT"), "a fresh lean starts the reach again")
	hands.reach = HANDS.Side.NONE
	camera.call("tick_lean_action")
	check(not camera.lean_action_active and hands.calls.has("set_reach:NONE")
		and view.calls.has("clear_glance"),
		"a taken reach hand ends the lean action and its glance")
	var reach_starts := hands.calls.count("set_reach:RIGHT")
	camera.call("tick_lean_action")
	check(not camera.lean_action_active
		and hands.calls.count("set_reach:RIGHT") == reach_starts,
		"a taken reach does not re-fire while the lean holds")
	camera.lean_side = 0.0
	camera.call("tick_lean_action")
	camera.lean_side = 0.8
	camera.call("tick_lean_action")
	check(hands.calls.count("set_reach:RIGHT") == reach_starts + 1,
		"leaving the release band re-arms the reach")

	# A fresh lean state drops the hands.
	hands.calls.clear()
	camera.lean_forward = 1.0
	camera.call("reset_lean_state")
	check(hands.calls.has("reset"), "the lean reset drops the hands")
	check(near(camera.lean_forward, 0.0), "the lean reset returns to rest")
	check(is_zero_approx(ctx.camera.lean_drop_m) and is_zero_approx(ctx.camera.lean_distance_m),
		"the lean reset clears the kiss lean")
	_free_fixture(made)


## A released lean keeps its position. The normal tick holds it, and the idle path (a menu, a
## visible cursor or a paused tree) holds it too; only the act's reset and exit return it.
func _check_lean_hold() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: T.Context = made["ctx"]
	_pose(ctx, "standing")
	var mouse_previous := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.standing_lean_scale = 1.0
	camera.lean_forward = 1.0
	camera.lean_view_forward = 1.0
	camera.lean_side = 0.8
	camera.lean_view_side = 0.8
	camera.call("tick_lean", 0.1, false, false)
	check_approx(camera.lean_forward, 1.0, "a released forward lean holds", 0.001)
	check_approx(camera.lean_view_forward, 1.0, "a released forward view holds", 0.001)
	check_approx(camera.lean_side, 0.8, "a released side lean holds", 0.001)
	check_approx(camera.lean_view_side, 0.8, "a released side view holds", 0.001)
	camera.lean_forward = 1.0
	camera.lean_view_forward = 0.9
	camera.lean_side = 0.8
	camera.lean_view_side = 0.7
	camera.lean_idle(0.1)
	check_approx(camera.lean_forward, 1.0, "an idle lean keeps the forward target", 0.001)
	check_approx(camera.lean_view_forward, 0.9, "an idle lean keeps the forward view", 0.001)
	check_approx(camera.lean_side, 0.8, "an idle lean keeps the side target", 0.001)
	check_approx(camera.lean_view_side, 0.7, "an idle lean keeps the side view", 0.001)
	Input.mouse_mode = mouse_previous
	_free_fixture(made)


## A blocked lean (the chat field's visible cursor) still writes the standing look: the same held
## lean reaches the rig and the camera from the view's one write, with no render clamp pitch to
## alternate against.
func _check_blocked_lean_look() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: T.Context = made["ctx"]
	var main: FakeMain = made["main"]
	var player: FakePlayer = made["player"]
	var hands: FakeHands = made["hands"]
	_pose(ctx, "standing")
	var view := CAMERA_VIEW.new(ctx)
	camera.wire(ctx, hands, view)
	camera.camera_owned = true
	camera.free_camera_active = true
	camera.camera = main.view
	camera.look_pitch = -0.7
	camera.standing_lean_scale = 1.0
	camera.lean_forward = 1.0
	camera.lean_view_forward = 0.9
	player._pitch = -0.9
	var pitch_previous := C.camera_pitch_deg
	var mouse_previous := Input.mouse_mode
	C._set_value("camera_pitch_deg", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	camera.call("tick_lean", 0.1, false, false)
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
	Input.mouse_mode = mouse_previous


## Oral locks the body: no lean and no Q/E reach, while the caress keeps running.
func _check_oral_lean() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: T.Context = made["ctx"]
	var hands: FakeHands = made["hands"]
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
	hands.calls.clear()
	view.calls.clear()
	camera.call("oral_lean_tick", 0.1)
	check(not camera.lean_action_active, "oral ends an active lean action")
	check(hands.calls.has("set_reach:NONE"), "oral releases an active shoulder reach")
	check(view.calls.has("clear_glance"), "oral clears the reach glance")
	check(camera.lean_forward < 0.7 and camera.lean_side > -0.6,
		"oral returns the lean toward rest")
	check(near(camera.lean_sway, 0.0), "oral zeroes the idle sway")
	check(not camera.side_return_armed, "oral drops the side return latch")
	check(hands.calls.has("tick:true"), "oral keeps ticking the caress hands")
	check(not hands.calls.has("tick:false"), "oral never stops the caress input")
	check(not view.calls.has("apply_lean_look"),
		"the oral tick leaves the standing look to the view's own tick")
	camera.call("apply_motion")
	check(view.calls.has("tick"), "the standing view still follows the oral tick")
	for _i in 200:
		camera.call("oral_lean_tick", 0.05)
	check(near(camera.lean_forward, 0.0) and near(camera.lean_side, 0.0)
		and near(camera.lean_view_forward, 0.0) and near(camera.lean_view_side, 0.0),
		"oral settles the lean at rest")
	_free_fixture(made)


## A pose change retargets the shot family and retires the old lean action, while the camera session
## itself and the captured look stay. A steady repeat is a no-op.
func _check_retarget() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var ctx: T.Context = made["ctx"]
	var view: RefCounted = ctx.pose_view
	camera.call("pose_changed", view)
	check(str(camera._hook_family) == "bed", "the hook caches the bed family")
	camera.lean_action_kind = "reach"
	camera.camera_basis_ready = true
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	_pose(ctx, "standing")
	camera.call("pose_changed", ctx.pose_view)
	check(camera.lean_action_kind == "", "a family change retires the old lean action")
	check(not camera.camera_basis_ready, "a family change re-aims the next shot")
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
	var ctx: T.Context = made["ctx"]
	var player := made["player"] as FakePlayer
	var main := made["main"] as FakeMain
	player.global_position = Vector3.ZERO
	var pony := FakePony.new()
	root.add_child(pony)
	var skeleton := Skeleton3D.new()
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	ctx.mare = BODY.new(pony, "", null)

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
	var ordinary := BODY_FORM.default_form(mare)
	check(CAMERA.entrance_offset_for(ordinary).is_equal_approx(Vector2.ZERO),
		"an ordinary form keeps the tuned entrance")
	check(CAMERA.entrance_offset_for(null).is_equal_approx(Vector2.ZERO),
		"no form has no entrance offset")
	mare.free()

	var celestia := FakePony.new()
	celestia.identity = {"id": "celestia"}
	var celestia_form := BODY_FORM.default_form(celestia)
	var cel := CAMERA.entrance_offset_for(celestia_form)
	check(near(cel.x, 0.312) and near(cel.y, 0.0368),
		"Celestia's entrance is higher and further back")
	celestia.body_scale = 1.5
	celestia_form.body_scale = 1.5
	check(near(CAMERA.entrance_offset_for(celestia_form).x, 0.312 * 1.5),
		"the entrance offset follows the form's body scale")
	celestia.free()

	var luna := FakePony.new()
	luna.identity = {"id": "luna"}
	var luna_form := BODY_FORM.default_form(luna)
	var lun := CAMERA.entrance_offset_for(luna_form)
	check(near(lun.x, 0.055) and near(lun.y, -0.0696),
		"Luna's entrance is lower and further forward")
	luna.free()

	# The offset follows the presented form: a copy on a princess body takes that body's
	# entrance, and a princess wearing an ordinary body takes the mare's.
	var copy := FakePony.new()
	copy.identity = {"id": "chrysalis", "character_id": "celestia"}
	var copy_form := BODY_FORM.default_form(copy)
	copy_form.rig = BODY_PROFILE.ordinary_rig()
	check(CAMERA.entrance_offset_for(copy_form).is_equal_approx(Vector2.ZERO),
		"a princess wearing an ordinary body uses the mare's entrance")
	copy_form.rig = BODY_PROFILE.rig_for_key("luna")
	check(near(CAMERA.entrance_offset_for(copy_form).x, 0.055),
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
	var ctx: T.Context = made["ctx"]
	var view: FakeView = made["view"]
	camera.camera_owned = false
	check(not bool(camera.call("motion_ready")), "a released part has no act view")
	camera.camera_owned = true
	camera.free_camera_active = false
	check(not bool(camera.call("motion_ready")), "no free camera has no act view")
	camera.free_camera_active = true
	camera.camera = (made["main"] as FakeMain).view
	check(bool(camera.call("motion_ready")), "an active free view owns the view")
	ctx.headset_view = true
	check(not bool(camera.call("motion_ready")), "a headset keeps the stock camera")
	ctx.headset_view = false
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
	var ctx: T.Context = made["ctx"]
	var main: FakeMain = made["main"]
	var player: FakePlayer = made["player"]
	var view: Camera3D = main.view
	_pose(ctx, "standing")
	var cam: CAMERA = CAMERA.new(ctx)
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
	var standing: RefCounted = CAMERA_VIEW.new(ctx)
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
	var ctx: T.Context = _ctx_of()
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
	ctx.camera = CAMERA.new(ctx)
	ctx.camera.camera_owned = true
	var standing: RefCounted = CAMERA_VIEW.new(ctx)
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
	view.id = CATALOG.STANDING_TEST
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
	var glance_previous := C.glance_back_speed
	C._set_value("glance_back_speed", 1.0)
	var early_ctx: T.Context = _ctx_of()
	early_ctx.pose_view = early_view
	var early_pony := FakePony.new()
	var early_secondary := FakeSecondary.new()
	early_pony.secondary = early_secondary
	root.add_child(early_pony)
	early_ctx.mare = BODY.new(early_pony, "", null)
	early_ctx.camera = CAMERA.new(early_ctx)
	ctx.camera.camera_owned = true
	early_ctx.camera.lean_forward = 1.0
	var early_camera: RefCounted = CAMERA_VIEW.new(early_ctx)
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
	C._set_value("glance_back_speed", glance_previous)


func _check_neck() -> void:
	var made := _fixture()
	var camera: Variant = made["camera"]
	var missing: Vector3 = camera.call("neck_midpoint")
	check(not missing.is_finite(), "a missing pony has no neck point")
	var pony := FakePony.new()
	root.add_child(pony)
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("pony_neck1")
	skeleton.add_bone("pony_neck2")
	pony.add_child(skeleton)
	skeleton.set_bone_pose_position(0, Vector3(0.0, 1.0, 0.0))
	skeleton.set_bone_pose_position(1, Vector3(0.0, 1.2, 0.0))
	pony.skeleton = skeleton
	(made["ctx"] as T.Context).mare = BODY.new(pony, "", null)
	var midpoint: Vector3 = camera.call("neck_midpoint")
	check(near(midpoint.y, 1.1), "the neck point is the midpoint of both neck bones")
	root.remove_child(pony)
	pony.free()
	_free_fixture(made)


## Every accessor the view reads: the live answer, and the typed zero when the member is gone.
func _check_accessors() -> void:
	var body := FakePlayer.new()
	root.add_child(body)
	check(near(GAME.pitch(body), 0.0), "the rig's pitch reads")
	GAME.set_pitch(body, 0.4)
	check(near(GAME.pitch(body), 0.4), "the pitch write lands")
	body._pitch = null
	check(not is_finite(GAME.pitch(body)), "a rig without a pitch answers NAN")
	GAME.set_pitch(body, 1.0)
	check(body._pitch == null, "a rig without a pitch takes no write")
	check(not is_finite(GAME.pitch(null)), "no rig has no pitch")

	var form := FakeForm.new()
	root.add_child(form)
	check(GAME.form_of(null) == null, "no rig has no form")
	check(GAME.form_of(body) == null, "a plain rig has no form driver")
	body.form_driver = form
	check(GAME.form_of(body) == form, "the rig's form driver reads")
	GAME.clamp_view(form)
	check(form.clamps == 1, "the form applies its own view limit")
	GAME.clamp_view(null)

	var pony := FakePony.new()
	root.add_child(pony)
	var nav := FakeNavigator.new()
	nav.name = "Navigator"
	pony.add_child(nav)
	GAME.clear_facing(pony)
	var face: Vector3 = nav.face_point
	check(not face.is_finite(), "the facing clear drops her stale face point")
	check(nav.conversation_clears == 1, "one facing clear drops her conversation aim too")

	var bare := FakePony.new()
	root.add_child(bare)
	var bare_nav := Node.new()
	bare_nav.name = "Navigator"
	bare.add_child(bare_nav)
	GAME.clear_facing(bare)
	check(bare_nav.get("face_point") == null, "a navigator without the member takes no write")
	var no_nav := FakePony.new()
	root.add_child(no_nav)
	GAME.clear_facing(no_nav)
	check(no_nav.get_child_count() == 0, "a body without a navigator takes both clears")

	var secondary := FakeSecondary.new()
	root.add_child(secondary)
	check(not GAME.look_toward(null, Vector3.ZERO, 0.4), "no gaze controller answers false")
	check(not GAME.look_toward(bare, Vector3.ZERO, 0.4), "a body without a gaze answers false")
	check(GAME.look_toward(secondary, Vector3(0.1, 0.2, 0.0), 0.4),
		"a gaze controller takes the turn")
	check(secondary.looks.size() == 1 and near(secondary.weight, 0.4),
		"the glance carries its angles and weight")

	var eyes := FakeEyes.new()
	root.add_child(eyes)
	GAME.aim_eyes(eyes, Vector3(1.0, 2.0, 3.0))
	check(eyes.target_world.is_equal_approx(Vector3(1.0, 2.0, 3.0))
		and near(eyes.target_weight, 1.0),
		"the eye aim writes the world target at full weight")
	var attention := FakeAttention.new()
	pony.eye_motion = eyes
	pony.attention = attention
	GAME.focus_eyes(pony, Vector3(3.0, 2.0, 1.0))
	check(eyes.target_world.is_equal_approx(Vector3(3.0, 2.0, 1.0))
		and near(eyes.target_weight, 1.0),
		"the glance focus writes the native eye target")
	check(attention.eye_target.is_equal_approx(Vector3(3.0, 2.0, 1.0))
		and near(attention.interest, 1.0),
		"the glance focus also feeds the game's attention")
	GAME.aim_eyes(null, Vector3.ZERO)
	GAME.focus_eyes(null, Vector3.ZERO)
	pony.attention = null
	pony.eye_motion = null

	pony.global_position = Vector3(1.0, 2.0, 3.0)
	check(GAME.listen_point(pony).is_equal_approx(Vector3(1.0, 3.0, 3.0)),
		"a body without a listen point answers above its root")
	check(not GAME.listen_point(null).is_finite(), "no body has no listen point")
	var listener := FakeListener.new()
	root.add_child(listener)
	check(GAME.listen_point(listener).is_equal_approx(Vector3(0.5, 1.5, 0.5)),
		"a body with an ear point answers it")

	var posed := FakeActBody.new()
	root.add_child(posed)
	var eye := Transform3D(Basis(Vector3.UP, 0.2), Vector3(1.0, 2.0, 3.0))
	posed.eye = eye
	check(GAME.eye_transform(posed).is_equal_approx(eye), "the act body's eye reads")
	posed.eye = null
	check(not GAME.eye_transform(posed).is_finite(), "an unposed act body answers a non-finite eye")
	check(not GAME.eye_transform(bare).is_finite(), "a body without an eye answers a non-finite eye")

	var boop := FakeBoop.new()
	root.add_child(boop)
	boop.skull = Vector3(1.0, 2.0, 3.0)
	boop.nose = Vector3(1.0, 2.0, 4.0)
	check(GAME.skull_world(boop).is_equal_approx(Vector3(1.0, 2.0, 3.0)), "her skull reads")
	check(GAME.nose_world(boop).is_equal_approx(Vector3(1.0, 2.0, 4.0)), "her nose reads")
	check(not GAME.nose_world(bare).is_finite(), "a body without head surfaces answers INF")
	check(not GAME.muzzle_world(null).is_finite(), "no body has no muzzle")

	for node: Node in [body, form, pony, bare, no_nav, secondary, eyes, listener, posed, boop]:
		node.free()


## The act's one camera give-back: the base recorded before the act's first write comes back for
## both families, rotation included.
func _check_lean_exit() -> void:
	var made := _fixture()
	var ctx: T.Context = made["ctx"]
	var view: Camera3D = (made["main"] as FakeMain).view
	_pose(ctx, "standing")
	var cam: CAMERA = CAMERA.new(ctx)
	ctx.camera = cam
	cam.camera_owned = true
	cam.camera = view
	cam.free_camera_active = true
	cam.eye_line = 1.7
	var base := Vector3(0.05, 0.2, 0.3)
	view.rotation = base
	var standing: RefCounted = CAMERA_VIEW.new(ctx)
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
	var bed_part: CAMERA = CAMERA.new(ctx)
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
## aim all reach the game through the accessors.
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
	var secondary := FakeSecondary.new()
	pony.secondary = secondary
	var form := FakeForm.new()
	root.add_child(form)
	var pose := FakePose.new()
	root.add_child(pose)

	var ctx: T.Context = _ctx_of()
	ctx.camera = CAMERA.new(ctx)
	ctx.camera.camera_owned = true
	ctx.camera.camera = main.view
	ctx.body_session = FakeKissSession.new(null, null, null)
	ctx.mare = BODY.new(pony, "", null)
	ctx.camera.free_camera_active = true
	ctx.camera.look_yaw = 0.0
	ctx.camera.look_pitch = 0.1
	ctx.camera.eye_line = 1.7
	var pitch_previous := C.camera_pitch_deg
	var glance_previous := C.glance_back_speed
	C._set_value("camera_pitch_deg", 0.0)
	C._set_value("glance_back_speed", 1.0)
	ctx.host.set_head_back = func(value: float) -> void: pose.head_back = value
	var pose_view: RefCounted = VIEW.new()
	pose_view.id = CATALOG.STANDING
	pose_view.family = "standing"
	pose_view.settings_group = "standing"
	pose_view.pose_state = VIEW.STEADY
	var config: Dictionary = _standing_config()
	pose_view.from_config = config
	pose_view.pose_config = config
	ctx.pose_view = pose_view
	var view: RefCounted = CAMERA_VIEW.new(ctx)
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
	player.form_driver = form
	view.call("clamp_look")
	check(form.clamps == 1, "the view asks the form for its own view limit")
	player.form_driver = null

	# The facing lock clears her navigator and holds the act's basis.
	view.call("begin_facing", Transform3D(Basis(Vector3.UP, 0.5), Vector3.ZERO))
	nav.face_point = Vector3.ZERO
	view.call("lock_facing")
	var face: Vector3 = nav.face_point
	check(not face.is_finite(), "the facing lock clears her face point")
	check(nav.conversation_clears == 1, "the facing lock clears her conversation aim")
	check(pony.global_basis.is_equal_approx(Basis(Vector3.UP, 0.5)),
		"the facing lock holds the act's facing")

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
	player.form_driver = form
	main.view.rotation.x = 0.0
	view.call("apply_lean_look")
	check(near(main.view.rotation.x, 0.0), "her form driver keeps the camera pitch")
	player.form_driver = null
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
	C._set_value("glance_back_speed", glance_previous)

	root.remove_child(pony)
	pony.free()
	root.remove_child(eyes)
	eyes.free()
	root.remove_child(secondary)
	secondary.free()
	root.remove_child(form)
	form.free()
	root.remove_child(pose)
	pose.free()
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
	var ctx: T.Context = made["ctx"]
	var aimed := {"point": Vector3.INF, "climax": false}
	ctx.host.aim_look = func(point: Vector3, climaxing: bool) -> void:
		aimed["point"] = point
		aimed["climax"] = climaxing
	_pose(ctx, "standing")
	camera.write_look_target()
	check((aimed["point"] as Vector3).is_equal_approx(
		(made["main"] as FakeMain).view.global_position),
		"the standing look target is the player camera")
	check(not bool(aimed["climax"]), "a kissless active frame writes no climax")
	camera.call("climax", 5.0)
	camera.write_look_target()
	check(bool(aimed["climax"]), "the climax frame marks the pose")
	_pose(ctx, "bed")
	camera.write_look_target()
	check(not (aimed["point"] as Vector3).is_finite(),
		"the bed gaze with no anatomy callback stays infinite")
	_free_fixture(made)


## The placement moves the rig after the view saved its standing base: the rebase re-reads the base
## and applies the framing, so the preset's camera lift or drop lands at the placement instead of
## popping on the first live frame.
func _check_rebase() -> void:
	var made := _fixture()
	var camera: CAMERA = made["camera"]
	var ctx: T.Context = made["ctx"]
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
