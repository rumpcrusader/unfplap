extends "res://mods/unfplap/tests/support/suite.gd"
## The body presentation: the per-frame face/reaction/kiss/wing order, the impact fan-out and its
## quiet contact, the kiss verbs and their standing refusal, the face moments, the session plan and
## the voice and debug edges. The modules behind the handle are recording stubs; the handle is the
## real one.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/body/test_presentation.gd

const PRESENTATION := preload("res://mods/unfplap/act/body/presentation.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const BODY_IMPACT := preload("res://mods/unfplap/act/body/types.gd").BodyImpact
const FACE := preload("res://mods/unfplap/act/body/face.gd")
const REACTIONS := preload("res://mods/unfplap/act/body/reactions.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY_ID := "presentation_mare"


class FakeFace extends FACE:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func bind(_body: BODY, _host: Node) -> void:
		log.append("face.bind")
	func set_smile(smile: float) -> void:
		log.append("face.smile(%.2f)" % smile)
	func enter() -> void:
		log.append("face.enter")
	func reset_act_face() -> void:
		log.append("face.reset_act_face")
	func climax() -> void:
		log.append("face.climax")
	func play_climax(hold_s: float) -> void:
		log.append("face.climax_hold(%.2f)" % hold_s)
	func afterglow(close_rewarded := false) -> void:
		log.append("face.afterglow(%s)" % str(close_rewarded))
	func warning_face(tolerance: String) -> void:
		log.append("face.warning(%s)" % tolerance)
	func start_upset(mood: String) -> void:
		log.append("face.upset(%s)" % mood)
	func start_post_act(_summary: Types.ActSummary, _tolerance: String, _stopped: bool,
			_satisfied: float, _aftercare_min: float) -> void:
		log.append("face.post_act")
	func update(_dt: float) -> void:
		log.append("face.update")
	func exit() -> void:
		log.append("face.exit")
	func debug_rows() -> Array[String]:
		return ["calm", "happy"]
	func debug_force_face(face: String) -> bool:
		log.append("face.force(%s)" % face)
		return face == "happy"


class FakeReactions extends REACTIONS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func bind_body(body: BODY) -> void:
		log.append("reactions.bind(%s)" % str(body != null))
	func enter(family: String, span: float) -> void:
		log.append("reactions.enter(%s,%.1f)" % [family, span])
	func update(_dt: float) -> void:
		log.append("reactions.update")
	func blush_tick(_dt: float) -> void:
		log.append("reactions.blush_tick")
	func thrust(weight: float) -> void:
		log.append("reactions.thrust(%.2f)" % weight)
	func tail_thrust(weight: float) -> void:
		log.append("reactions.tail_thrust(%.2f)" % weight)
	func add_blush(impact: float) -> void:
		log.append("reactions.add_blush(%.2f)" % impact)
	func smack() -> void:
		log.append("reactions.smack")
	func schedule_hearts() -> void:
		log.append("reactions.schedule_hearts")
	func hearts_burst_at(origin: Vector3) -> void:
		log.append("reactions.hearts_burst_at(%s)" % str(origin))
	func hearts_burst() -> void:
		log.append("reactions.hearts_burst")
	func bind_tail(_tail: Variant) -> void:
		log.append("reactions.bind_tail")
	func end_act() -> void:
		log.append("reactions.end_act")
	func exit() -> void:
		log.append("reactions.exit")


class FakeKiss extends KISS:
	var log: Array[String] = []
	var shown_value := false
	var active_value := false
	var amount_value := 0.0
	var side_value := 0.0
	var start_ok := true

	func _init() -> void:
		pass
	func bind_body(body: BODY) -> void:
		log.append("kiss.bind(%s)" % str(body != null))
	func reset() -> void:
		log.append("kiss.reset")
		shown_value = false
	func start(side: float) -> bool:
		log.append("kiss.start(%.2f)" % side)
		active_value = start_ok
		return start_ok
	func stop() -> void:
		log.append("kiss.stop")
		active_value = false
	func tick(_dt: float) -> void:
		log.append("kiss.tick")
	func shown() -> bool:
		return shown_value
	func set_shown(value: bool) -> void:
		shown_value = value
	func active() -> bool:
		return active_value
	func amount() -> float:
		return amount_value
	func set_amount(value: float) -> void:
		amount_value = value
	func side() -> float:
		return side_value
	func set_side(value: float) -> void:
		side_value = value
	func apply_reads(_live: bool, _camera: Camera3D, _lean_side: float, _height_scale: float,
			_lean_scale: float) -> void:
		log.append("kiss.reads")


class FakeWings extends WINGS:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func reset() -> void:
		log.append("wings.reset")
	func release() -> void:
		log.append("wings.release")
	func tick(_dt: float, family: String, satisfaction: float, seconds: float,
			lean_side: float) -> void:
		log.append("wings.tick(%s,%.2f,%.0f,%.2f)" % [
			family, satisfaction, seconds, lean_side])
	func afterglow_tick(_dt: float) -> void:
		log.append("wings.afterglow_tick")
	func begin_afterglow() -> void:
		log.append("wings.begin_afterglow")
	func on_thrust(impact: float) -> void:
		log.append("wings.on_thrust(%.2f)" % impact)


class FakeStage extends STAGE:
	var reacts := 0

	func _init() -> void:
		pass
	func react() -> void:
		reacts += 1


class FakeAudio extends AUDIO.ActAudio:
	var log: Array[String] = []

	func _init() -> void:
		pass
	func impact(tier: String, strength: float, _rump: Vector3, gap: float,
			slap: bool) -> void:
		log.append("audio.impact(%s,%.2f,%.2f,%s)" % [tier, strength, gap, str(slap)])
	func vocal() -> void:
		log.append("audio.vocal")
	func tick(_delta: float, state: String, rate: float, climax := false) -> void:
		log.append("audio.tick(%s,%.2f,%s)" % [state, rate, str(climax)])
	func climax() -> void:
		log.append("audio.climax")
	func mouth_kiss() -> void:
		log.append("audio.mouth_kiss")


var _mare_node: Node3D
var _mare: BODY
var _player: PLAYER_BODY
var _pose: PT.Pose
var _stage: FakeStage
var _audio: FakeAudio
var _presentation: PRESENTATION
var _face: FakeFace
var _reactions: FakeReactions
var _kiss: FakeKiss
var _wings: FakeWings
var _log: Array[String] = []


func before() -> void:
	_mare_node = Node3D.new()
	_mare_node.name = "PresentationMare"
	root.add_child(_mare_node)


func teardown() -> void:
	for node: Node in [_mare_node]:
		if is_instance_valid(node):
			if node.get_parent() != null:
				node.get_parent().remove_child(node)
			node.free()


func run() -> void:
	_check_tick()
	_check_impact()
	_check_reactions()
	_check_kiss()
	_check_face_moments()
	_check_session_plan()
	_check_voice_and_debug()
	_check_null_body()
	if failures == 0:
		print("ACT_BODY_PRESENTATION_PASS")
	finish()


## A fresh presentation over recording modules. Each module's log is the one ordered stream.
func _fixture(family := "bed") -> PRESENTATION:
	_mare = BODY.new(_mare_node, PONY_ID, null)
	_player = PLAYER_BODY.new()
	_pose = FAKE_POSE.FakePose.new()
	_pose.set("family_name", family)
	_pose.set("pose", "missionary" if family == "bed" else "standing")
	_stage = FakeStage.new()
	_audio = FakeAudio.new()
	_log.clear()
	_face = FakeFace.new()
	_reactions = FakeReactions.new()
	_kiss = FakeKiss.new()
	_wings = FakeWings.new()
	for part: Variant in [_face, _reactions, _kiss, _wings]:
		part.log = _log
	_audio.log = _log
	_presentation = PRESENTATION.new(_mare, _player, _pose, null, root, _audio, _stage,
		PONY_ID, family)
	_presentation._face = _face
	_presentation._reactions = _reactions
	_presentation._kiss = _kiss
	_presentation._wings = _wings
	return _presentation


## One fixed step at the suite's known values.
func _step(body: PRESENTATION, family := "", afterglow := false) -> void:
	body.tick(0.016, 4.0, afterglow, family, 40.0, 0.25)


## The live step keeps the reaction, kiss and wing order; the held close decays the blush and
## skips the wings, and the family falls back to the live pose before the request's own.
func _check_tick() -> void:
	var body := _fixture("bed")
	_step(body)
	check_eq(_log, ["reactions.update", "kiss.tick", "wings.tick(bed,40.00,4,0.25)"],
		"the live tick runs the reaction, kiss and wing order")
	_log.clear()
	_step(body, "standing", true)
	check_eq(_log, ["reactions.blush_tick", "kiss.tick"],
		"the held close decays the blush, ticks the kiss and skips the wings")
	_log.clear()
	_pose.set("family_name", "")
	_step(body)
	check_eq(_log.size(), 3, "an empty live family still ticks the presentation")
	check_contains(_log[2], "wings.tick(bed,", "an empty live family falls back to the act's request")
	_log.clear()
	body.present(0.016, 4.0)
	check_eq(_log, ["face.update"], "the render frame writes the face once")


## The impact keeps the thrust/tail, blush, wing and voice order; a quiet contact keeps the
## reaction's blush and the voice but skips the rump and tail. An absent body writes nothing.
func _check_impact() -> void:
	var body := _fixture()
	var event := BODY_IMPACT.new()
	event.jiggle = 0.6
	event.visual = 0.8
	event.tier = "deep"
	event.strength = 0.9
	event.gap = 0.02
	body.impact(event)
	check_eq(_log, ["reactions.thrust(0.60)", "reactions.tail_thrust(0.60)",
		"reactions.add_blush(0.80)", "wings.on_thrust(0.80)",
		"audio.impact(deep,0.90,0.02,true)", "audio.vocal"],
		"the impact runs the live fan-out's order")
	_log.clear()
	event.quiet = true
	body.impact(event)
	check_eq(_log, ["reactions.add_blush(0.80)", "wings.on_thrust(0.80)",
		"audio.impact(deep,0.90,0.02,false)", "audio.vocal"],
		"a quiet contact skips the rump and tail but keeps the blush, wings and voice")
	_log.clear()
	body.impact(null)
	check_empty(_log, "a null impact writes nothing")
	_log.clear()
	body.impact(BODY_IMPACT.new())
	check_eq(_log.size(), 6, "an empty impact still fans out its zeroes")
	var debug_before := C.debug_mode
	C._set_value("debug_mode", true)
	event.quiet = false
	event.contact = "opening"
	event.end_depth = 1.0
	event.gap = 0.0
	event.impact_speed = 3.0
	event.tier = "firm"
	event.plap = true
	body.impact(event)
	var rows: Array[String] = body.debug_impact_rows()
	check(rows.size() == 1 and rows[0].contains("contact=opening")
		and rows[0].contains("depth=1.000") and rows[0].contains("plap=true")
		and rows[0].contains("tier=firm"),
		"the debug row carries the stroke's contact, depth, tier and plap verdict")
	C._set_value("debug_mode", debug_before)


## The smack, the climax hearts and the close burst each reach their own reaction verb and drop
## the old body's tail point.
func _check_reactions() -> void:
	var body := _fixture()
	body.smack()
	body.reactions_climax()
	body.reactions_hearts_burst()
	check_eq(_log, ["reactions.smack", "reactions.schedule_hearts", "reactions.hearts_burst_at(%s)"
		% str(_mare.tail().dock_point()), "reactions.hearts_burst"],
		"the reaction moments reach the body's own reaction surface")
	_log.clear()
	body.begin_act("standing", 6.0)
	body.bind_tail()
	check_eq(_log, ["reactions.enter(standing,6.0)", "reactions.bind_tail"],
		"the act start tunes the reactions and takes the posed tail")


## The kiss start is the stock standing kiss; a bed kiss is the face layer alone, and a refused
## stock kiss leaves the shown latch clear.
func _check_kiss() -> void:
	var standing := _fixture("standing")
	check(standing.kiss_begin(0.4), "a standing kiss starts")
	check(standing.kiss_shown(), "the shown latch follows the start")
	check_approx(standing.kiss_side(), 0.4, "the raw side latches")
	standing.kiss_end()
	check(not standing.kiss_shown(), "the end drops the shown latch")
	check_contains(_log, "kiss.stop", "the end stops the stock kiss")
	_log.clear()
	_kiss.start_ok = false
	check(not standing.kiss_begin(-0.3), "a refused stock kiss reports false")
	check(not standing.kiss_shown(), "a refused kiss leaves the latch clear")
	_log.clear()
	var bed := _fixture("bed")
	check(bed.kiss_begin(0.5), "a bed kiss applies without the stock kiss")
	check(not _log.has("kiss.start(0.50)"), "the bed kiss never starts the stock kiss")
	check(not _log.has("kiss.reads"), "the start does not write the per-frame reads")
	bed.kiss_reads(true, null, 0.2, 1.0, 0.8)
	check_contains(_log, "kiss.reads", "the frame feed reaches the body's kiss")
	_kiss.amount_value = 0.7
	_kiss.active_value = true
	check_approx(bed.kiss_amount(), 0.7, "the amount reads the kiss")
	check(bed.kiss_active(), "the active read follows the stock release")
	bed.kiss_set_shown(false)
	check(not bed.kiss_shown(), "the shown write reaches the kiss")
	bed.kiss_set_amount(0.3)
	check_approx(_kiss.amount_value, 0.3, "the amount write reaches the kiss")


## The face moments each name the module's own verb; the lobes and the warning keep their value.
func _check_face_moments() -> void:
	var body := _fixture()
	body.face_form(0.5)
	body.face_enter()
	body.face_climax()
	body.face_climax_hold(1.5)
	body.face_afterglow(true)
	body.face_warning("strict")
	body.face_upset("annoyed")
	body.face_post_act(null, "normal", true, 55.0, 10.0)
	check_eq(_log, ["face.smile(0.50)", "face.enter", "face.climax", "face.climax_hold(1.50)",
		"face.afterglow(true)", "face.warning(strict)", "face.upset(annoyed)", "face.post_act"],
		"the face moments reach the module in the act's order")
	_log.clear()
	body.rebind_act()
	check_eq(_log, ["face.bind", "kiss.bind(true)", "reactions.bind(true)"],
		"the retarget binds the presented body to every module")
	_log.clear()
	body.refresh_act()
	check_eq(_log, ["reactions.bind(true)"], "a same-body refresh re-points the reaction surfaces")
	_log.clear()
	body.reset_face()
	body.reset_wings()
	check_eq(_log, ["face.reset_act_face", "wings.reset"],
		"the retarget face and the wing re-arm each reach their module")


## The session plan's suspend/release order keeps the kiss and the wings before the reaction
## surfaces, and the face on exit before the kiss and the wings.
func _check_session_plan() -> void:
	var body := _fixture()
	body.suspend_act()
	check_eq(_log, ["kiss.reset", "wings.release", "reactions.end_act"],
		"the suspend stops the kiss, folds the wings and ends the reaction surfaces")
	_log.clear()
	body.release_modules()
	check_eq(_log, ["face.exit", "kiss.reset", "wings.release", "reactions.exit"],
		"the release drops the act's face before the kiss, the wings and the reaction surfaces")


## The voice edges are the per-act audio handle's; the anatomy react is the stage's one verb.
func _check_voice_and_debug() -> void:
	var body := _fixture()
	body.voice_tick(0.016, "Progress", 1.2, true)
	body.voice_climax()
	body.mouth_kiss()
	body.wings_afterglow_tick(0.016)
	body.wings_begin_afterglow()
	body.anatomy_react()
	check_eq(_log, ["audio.tick(Progress,1.20,true)", "audio.climax", "audio.mouth_kiss",
		"wings.afterglow_tick", "wings.begin_afterglow"],
		"the voice and the wing close reach the voice handle and the wing controller")
	check_eq(_stage.reacts, 1, "the readiness react reaches the anatomy stage once")
	check_eq(body.debug_face_rows(), ["calm", "happy"], "the debug rows are the face's")
	check(body.debug_face_force("happy"), "the debug force answers the face")
	check(not body.debug_face_force("angry"), "a refused debug face reports false")


## A presentation built without a body is inert: the live modules are never written, and the kiss
## handle still holds the act's latch because the request's family is the bed layer.
func _check_null_body() -> void:
	_log.clear()
	_audio = FakeAudio.new()
	_stage = FakeStage.new()
	var body := PRESENTATION.new(null, null, null, null, root, _audio, _stage, PONY_ID, "bed")
	_step(body)
	body.present(0.016, 4.0)
	body.impact(BODY_IMPACT.new())
	body.smack()
	body.reactions_climax()
	body.rebind_act()
	body.release_modules()
	check(body.kiss_begin(0.5), "a body-less bed kiss still records the act's request")
	check(body.kiss_shown(), "the shown latch is the act's, not the body's")
	check_approx(body.kiss_side(), 0.5, "the latched side needs no body")
	body.kiss_end()
	check(not body.kiss_shown(), "the end clears the latch")
	check_empty(_log, "a body-less presentation writes no recording module")
	check_eq(_stage.reacts, 0, "a body-less anatomy react is a no-op")
