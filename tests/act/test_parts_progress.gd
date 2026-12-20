extends "res://mods/unfplap/tests/support/suite.gd"
## The progress state's own act parts: the smack request it hands the hands, the hands' one-shot
## fan-out, the interruption rule and the kiss verbs it asks the body presentation and the camera
## view for.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_parts_progress.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const PRESENTATION := preload("res://mods/unfplap/act/body/presentation.gd")
const HANDS := preload("res://mods/unfplap/act/hands/hands.gd")
const HT := preload("res://mods/unfplap/act/hands/types.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const CAMERA_VIEW := preload("res://mods/unfplap/act/camera/view.gd")
const INTEGRATIONS := preload("res://mods/unfplap/act/integrations.gd")
const BODY_IMPACT := preload("res://mods/unfplap/act/body/types.gd").BodyImpact
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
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


## The body's presentation, recording the kiss and the reaction verbs the state asks for. The
## calls list keeps the order, so the impact fan-out is one assert.
class StubPresentation extends PRESENTATION:
	var calls: Array[String] = []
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

	func smack() -> void:
		calls.append("smack")

	func anatomy_react() -> void:
		calls.append("anatomy_react")

	func impact(_event: Variant) -> void:
		calls.append("impact")


## The integrations seam as the impact fan-out reaches it: only the thrust weight is recorded.
class StubIntegrations extends INTEGRATIONS:
	var weights: Array[float] = []

	func _init() -> void:
		pass

	func thrust(weight: float) -> void:
		weights.append(weight)
		calls.append("thrust(%.2f)" % weight)

	var calls: Array[String] = []


## The body session the progress state reads: the presentation it holds and no actions behind it.
class StubSession extends SESSION:
	var body_presentation: PRESENTATION = null

	func _init() -> void:
		pass

	func presentation() -> PRESENTATION:
		return body_presentation


## The camera view's glance, counted so the kiss end's clear is one assert.
class SpyView extends CAMERA_VIEW:
	var clears := 0

	func _init() -> void:
		pass

	func clear_glance() -> void:
		clears += 1


## The hands part the progress state ticks: the step counted, and the one-shot effects a real swing
## or caress would return.
class StubHands extends HANDS:
	var ticks := 0
	var impact := false
	var started := false
	var touch := ""

	func _init() -> void:
		pass

	func tick(_dt: float, _smack: bool) -> HT.Events:
		ticks += 1
		var out := HT.Events.new()
		out.impact = impact
		out.smack_started = started
		out.touch_kind = touch
		return out


func run() -> void:
	_check_smack_request()
	_check_camera_frame_fan_out()
	_check_impact_reaches_integrations()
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


## A smack take only becomes the hands' request; the hands answer it on their own tick, so the
## input route writes no meter touch and fires no body reaction itself.
func _check_smack_request() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	var hands := StubHands.new()
	var readiness := StubReadiness.new()
	var parts := T.Parts.new()
	parts.input = input
	parts.hands = hands
	parts.readiness = readiness
	var progress := PROGRESS.new()
	# The state reads its own meter field, which `enter` fills from the parts.
	progress.set("_readiness", readiness)
	check(input.event(_key(KEY_G)), "a running act consumes the smack key")
	check(bool(progress.call("_take_input", parts)), "a consumed smack becomes the hands' request")
	check_empty(readiness.touches, "the input route leaves the meter touch to the hands")
	check_eq(hands.ticks, 0, "the input route leaves the swing to the hands' tick")
	check(not bool(progress.call("_take_input", parts)), "a spent smack writes no second request")


## The hands' one-shot outputs are applied after the tick, in the order the body expects: the
## caress's credit is a meter touch, a landed smack is the body's reaction, and a started swing
## makes the anatomy mesh react.
func _check_camera_frame_fan_out() -> void:
	var readiness := StubReadiness.new()
	var presentation := StubPresentation.new()
	var session := StubSession.new()
	session.body_presentation = presentation
	var hands := StubHands.new()
	hands.impact = true
	hands.started = true
	hands.touch = "smack"
	var parts := T.Parts.new()
	parts.camera = CAMERA.new()
	parts.hands = hands
	parts.readiness = readiness
	parts.body_session = session
	var progress := PROGRESS.new()
	progress.set("_readiness", readiness)
	progress.call("_camera_frame", parts, 0.05)
	check_eq(hands.ticks, 1, "the state steps the hands with the step")
	check_eq(presentation.calls, ["smack", "anatomy_react"],
		"a landed smack reaches the body before the started swing's anatomy react")
	check_eq(readiness.touches, ["smack"], "a landed smack touches the meter once")
	hands.impact = false
	hands.started = false
	hands.touch = "caress"
	progress.call("_camera_frame", parts, 0.05)
	check_eq(readiness.touches, ["smack", "caress"], "the caress's credit reaches the meter")
	check_eq(presentation.calls.size(), 2, "a touch alone fires no body reaction")
	hands.touch = ""
	progress.call("_camera_frame", parts, 0.05)
	check_eq(presentation.calls.size(), 2, "a spent fan-out fires nothing on the next step")


## A non-quiet impact hands its jiggle to the integrations seam after the body impact; a quiet
## mouth or face contact skips it.
func _check_impact_reaches_integrations() -> void:
	var pose := FAKE_POSE.FakePose.new()
	pose.handle.contact_kind = "opening"
	var presentation := StubPresentation.new()
	var session := StubSession.new()
	session.body_presentation = presentation
	var integrations := StubIntegrations.new()
	var parts := T.Parts.new()
	parts.pose = pose
	parts.body_session = session
	parts.integrations = integrations
	var progress := PROGRESS.new()
	var event := BODY_IMPACT.new()
	event.jiggle = 0.7
	event.visual = 0.8
	progress.call("_impact", parts, event)
	check_eq(presentation.calls, ["impact"], "the body impact presents the impact")
	check_eq(integrations.weights, [0.7], "the non-quiet impact hands its jiggle to the seam")
	presentation.calls.clear()
	integrations.calls.clear()
	pose.handle.contact_kind = "face"
	progress.call("_impact", parts, event)
	check_eq(presentation.calls, ["impact"], "a quiet face contact still presents the body impact")
	check_empty(integrations.calls, "a quiet face contact skips the integrations seam")
	pose.handle.contact_kind = "mouth"
	progress.call("_impact", parts, event)
	check_empty(integrations.calls, "a quiet mouth contact skips the integrations seam")


## The interruption rule: a body with no stock affection at all is never an interruption, and a
## stock kiss interrupts only while the act's own kiss is not the one running.
func _check_progress_interrupted() -> void:
	var mare := InterruptBody.new()
	var act := T.Act.new()
	act.mare = mare
	var parts := T.Parts.new()
	var progress := PROGRESS.new()
	check(not bool(progress.call("_interrupted", act, parts)),
		"a body with no stock affection does not interrupt")
	mare.held = true
	check(bool(progress.call("_interrupted", act, parts)), "a body the game holds interrupts")
	mare.held = false
	mare.stock_kind = "pet"
	check(bool(progress.call("_interrupted", act, parts)),
		"a stock affection other than the kiss interrupts")
	mare.stock_kind = "kiss"
	check(bool(progress.call("_interrupted", act, parts)),
		"a stock kiss with no presentation of ours interrupts")
	var presentation := StubPresentation.new()
	presentation.active = true
	var session := StubSession.new()
	session.body_presentation = presentation
	parts.body_session = session
	check(not bool(progress.call("_interrupted", act, parts)),
		"the act's own kiss is not an interruption")
	presentation.active = false
	check(bool(progress.call("_interrupted", act, parts)),
		"a stock kiss left after ours ends interrupts")


## The kiss start/end are the body presentation's verbs; the Act keeps the meter touch, the
## anatomy react and the glance clear.
func _check_kiss_touch() -> void:
	var presentation := StubPresentation.new()
	var session := StubSession.new()
	session.body_presentation = presentation
	var parts := T.Parts.new()
	parts.body_session = session
	parts.camera = CAMERA.new()
	var view := SpyView.new()
	parts.camera.view = view
	var readiness := StubReadiness.new()
	parts.readiness = readiness
	var progress := PROGRESS.new()
	progress.set("_readiness", readiness)
	progress.call("_begin_kiss", parts, 0.4)
	check_eq(presentation.begins, 1, "the kiss start asks the body presentation")
	check_eq(readiness.touches, ["kiss"], "the kiss start touches the meter once")
	check_eq(presentation.calls, ["anatomy_react"], "the kiss start reacts the anatomy once")
	parts.camera.forced_glance = "left"
	progress.call("_end_kiss", parts)
	check_eq(presentation.ends, 1, "the kiss end asks the body presentation")
	check_eq(parts.camera.forced_glance, "", "the kiss end clears the forced glance")
	check_eq(view.clears, 1, "the kiss end clears the view glance")
	progress.call("_end_kiss", parts)
	check_eq(presentation.ends, 1, "a kiss that already ended asks nothing again")
	check_eq(view.clears, 1, "a kiss that already ended clears nothing again")
