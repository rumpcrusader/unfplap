extends "res://mods/unfplap/tests/support/suite.gd"
## The progress state's own act parts: the smack hand swing, the interruption rule and the kiss
## verbs it asks the body session and the camera view for.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts_progress.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const POSES := preload("res://mods/unfplap/act/pose/session.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_parts_fixture.gd")

const StubReadiness := FIXTURE.StubReadiness


## Her body for the interruption rule: the held flag and the stock affection kind, scripted.
class InterruptBody extends BODY:
	var held := false
	var stock_kind := ""

	func _init() -> void:
		pass

	func is_held() -> bool:
		return held

	func affection_kind() -> String:
		return stock_kind


## The reactions part the progress input calls, counted rather than jiggling a scene.
## The body session the progress kiss calls: the start/end verbs counted, no actions behind them.
class KissSession extends SESSION:
	var begins := 0
	var ends := 0
	var active := false

	func _init() -> void:
		pass

	func kiss_active() -> bool:
		return active

	func kiss_begin(_side: float) -> bool:
		begins += 1
		return true

	func kiss_end() -> void:
		ends += 1


## The camera view's glance, counted so the kiss end's clear is one assert.
class SpyView extends CAMERA_VIEW:
	var clears := 0

	func _init() -> void:
		pass

	func clear_glance() -> void:
		clears += 1


## The body session the progress input calls: the smack verb counted, with no actions behind it.
class StubSession extends SESSION:
	var smacks := 0

	func _init() -> void:
		pass

	func smack() -> void:
		smacks += 1


## The hands part the progress input calls: the smack verb counted, with no controller behind it.
class StubHands extends HANDS:
	var smacks := 0

	func _init() -> void:
		pass

	func smack() -> void:
		smacks += 1


func run() -> void:
	_check_progress_smack_route()
	_check_progress_interrupted()
	_check_kiss_touch()
	if failures == 0:
		print("ACT_PARTS_PROGRESS_PASS")
	finish()


## One key press as the progress state's input reads it.
func _key(code: int) -> InputEventKey:
	return FIXTURE.key(code)


## One input part per case; the part is plain session state and frees with its local.
func _new_input() -> RefCounted:
	return FIXTURE.new_input()


## One smack take only presents the hand swing; the swing's own impact is the hands' fan-out, so
## the input route writes no meter touch and fires no body reaction itself.
func _check_progress_smack_route() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	var hands := StubHands.new()
	var readiness := StubReadiness.new()
	var session := StubSession.new()
	var ctx := T.Context.new()
	ctx.input = input
	ctx.hands = hands
	ctx.readiness = readiness
	ctx.body_session = session
	var progress := PROGRESS.new()
	# The state reads its own meter field, which `enter` fills from the context.
	progress.set("_readiness", readiness)
	check(input.event(_key(KEY_G)), "a running act consumes the smack key")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a consumed smack presents the hand swing")
	check_empty(readiness.touches, "the input route leaves the meter touch to the swing")
	check_eq(session.smacks, 0, "the input route leaves the body reaction to the swing")
	progress.call("_take_input", ctx)
	check_eq(hands.smacks, 1, "a smack is presented once per take")
	check_empty(readiness.touches, "a spent smack still writes no meter touch here")


## The interruption rule: a body with no stock affection at all is never an interruption, and a
## stock kiss interrupts only while the act's own kiss is not the one running.
func _check_progress_interrupted() -> void:
	var mare := InterruptBody.new()
	var ctx := T.Context.new()
	ctx.mare = mare
	var progress := PROGRESS.new()
	check(not bool(progress.call("_interrupted", ctx)),
		"a body with no stock affection does not interrupt")
	mare.held = true
	check(bool(progress.call("_interrupted", ctx)), "a body the game holds interrupts")
	mare.held = false
	mare.stock_kind = "pet"
	check(bool(progress.call("_interrupted", ctx)),
		"a stock affection other than the kiss interrupts")
	mare.stock_kind = "kiss"
	check(bool(progress.call("_interrupted", ctx)),
		"a stock kiss with no session of ours interrupts")
	var session := KissSession.new()
	session.active = true
	ctx.body_session = session
	check(not bool(progress.call("_interrupted", ctx)),
		"the act's own kiss is not an interruption")
	session.active = false
	check(bool(progress.call("_interrupted", ctx)),
		"a stock kiss left after ours ends interrupts")


## The kiss start/end are the body's verbs; the Act keeps the meter touch and the glance clear.
func _check_kiss_touch() -> void:
	var ctx := T.Context.new()
	var session := KissSession.new()
	ctx.body_session = session
	ctx.camera = CAMERA.new(ctx)
	var view := SpyView.new()
	ctx.camera.view = view
	ctx.pose = POSES.new(null, ctx)
	ctx.pose_view = ctx.pose.view()
	var touches: Array[String] = []
	var glances: Array[String] = []
	ctx.host.on_kiss = func() -> void: touches.append("kiss")
	ctx.host.set_forced_glance = func(side: String) -> void: glances.append(side)
	var progress := PROGRESS.new()
	progress.call("_begin_kiss", ctx, 0.4)
	check_eq(session.begins, 1, "the kiss start asks the body session")
	check_eq(touches, ["kiss"], "the kiss start touches the meter once")
	progress.call("_end_kiss", ctx)
	check_eq(session.ends, 1, "the kiss end asks the body session")
	check_eq(glances, [""], "the kiss end clears the forced glance")
	check_eq(view.clears, 1, "the kiss end clears the view glance")
	progress.call("_end_kiss", ctx)
	check_eq(session.ends, 1, "a kiss that already ended asks nothing again")
	ctx.pose.exit()
