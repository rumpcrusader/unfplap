extends "res://mods/unfplap/tests/support/suite.gd"
## The act's external-control half: extension hold/face polling, signed hold depths, the progress
## hold drive, input parking, the transient climax face, the stage's live-record getters, the
## router hand-off in the input shield and the Act's live record.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_control.gd

const EXT := preload("res://mods/unfplap/extensions/api.gd")
const CONTROL := preload("res://mods/unfplap/shared/act_control.gd")
const EXTERNAL := preload("res://mods/unfplap/act/external.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const THRUST_STATE := preload("res://mods/unfplap/act/readiness/thrust_state.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const PROGRESS := preload("res://mods/unfplap/act/states/progress.gd")
const INPUT := preload("res://mods/unfplap/act/input.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const FACE := preload("res://mods/unfplap/act/body/face.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_parts_fixture.gd")
const FAKE_ANATOMY := preload("res://mods/unfplap/tests/support/fakes/fake_anatomy.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
const FAKE_MOUTH := preload("res://mods/unfplap/tests/support/fakes/fake_mouth.gd")
const FAKE_FACE_NODES := preload("res://mods/unfplap/tests/support/fakes/fake_face_nodes.gd")
const STUB_POSES := preload("res://mods/unfplap/tests/support/fakes/stub_poses.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const GameExpressions := preload("res://world/characters/hybrid_mare/hybrid_expressions.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const FakeHead := FAKE_FACE_NODES.FakeHead


## The game's expression controller as the face writes it: touch sources, stares, line faces.
class FakeExpressions extends GameExpressions:
	var touches: Array[String] = []
	var releases: Array[String] = []
	var stares: Array[String] = []
	var dialogue_set: Array[String] = []
	var dialogue_end: Array[float] = []
	var clears := 0

	func touch(source: String, _smile: float, _lids: float) -> void:
		touches.append(source)

	func release_touch(source: String) -> void:
		releases.append(source)

	func stare(on: bool, lids := NAN) -> void:
		stares.append("%s:%.2f" % [str(on), lids])

	func set_dialogue(face: String) -> void:
		dialogue_face = face
		dialogue_set.append(face)

	func finish_dialogue(seconds: float = 3.0) -> void:
		dialogue_end.append(seconds)

	func clear_dialogue() -> void:
		dialogue_face = ""
		clears += 1


## The body the face reads its controller and head through.
class FakePony extends Node3D:
	var expressions: Variant = null
	var head: Variant = null


## The game's mods registry host the input shield routes claimed keys through.
class FakeModsHost extends Node:
	var routed: Array = []
	var route_result := false

	func route_input(event: InputEvent) -> bool:
		routed.append(event)
		return route_result


## Sees any synthetic key release the shield parses back into the input stream.
class KeyProbe extends Node:
	var releases: Array[int] = []

	func _input(event: InputEvent) -> void:
		if event is InputEventKey and not (event as InputEventKey).pressed:
			releases.append((event as InputEventKey).physical_keycode)


## The roster stub the Act's constructor needs.
class StubMares extends MARES:
	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func reconciled(_handle: BODY) -> bool:
		return true


## The HUD calls the Act's states make without a canvas.
class StubHud extends HUD:
	func _init() -> void:
		pass

	func hint(_text: String, _key_label: String) -> void:
		pass

	func toast(_text: String, _seconds := 4.0) -> void:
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


## The dialogue calls a live act makes without a director.
class StubDialogue extends DIALOGUE:
	func _init() -> void:
		pass

	func reset(_now: float, _gap: float) -> void:
		pass

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func last_spoken_at() -> float:
		return 0.0

	func end_act(_event_id: String, _keep_speaking := true) -> void:
		pass

	func history_note(_pony_id: String) -> String:
		return ""


## History's one write; an unfinished test act writes none.
class StubHistory extends HISTORY:
	func _init() -> void:
		pass

	func commit_summary(_summary: Types.ActSummary) -> void:
		pass


var _face_pony: FakePony
var _face_expressions: FakeExpressions
var _face_mouth: FAKE_MOUTH
var _face_head: FakeHead
var _face_clock_now := 12.5


func before() -> void:
	_face_pony = FakePony.new()
	_face_pony.name = "ControlFaceMare"
	root.add_child(_face_pony)
	_face_expressions = FakeExpressions.new()
	_face_pony.expressions = _face_expressions
	_face_mouth = FAKE_MOUTH.new()
	_face_head = FakeHead.new()
	_face_head.mouth = _face_mouth
	_face_pony.head = _face_head
	root.add_child(_face_head)
	root.add_child(_face_mouth)


func teardown() -> void:
	for node: Node in [_face_mouth, _face_head, _face_pony]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_external_part()
	_check_thrust_hold_clamp()
	_check_readiness_hold()
	_check_progress_hold()
	_check_input_depth_hold()
	_check_face_play_climax()
	_check_stage_api()
	await _check_input_router()
	_check_act_live_record()
	if failures == 0:
		print("ACT_CONTROL_PASS")
	finish()


func _new_input() -> RefCounted:
	return FIXTURE.new_input()


func _face_clock() -> float:
	return _face_clock_now


func _new_face() -> FACE:
	var pose := FAKE_POSE.FakePose.new()
	pose.pose = "missionary"
	pose.handle.family = "bed"
	pose.handle.glance_face = 0.0
	return FACE.new(BODY.new(_face_pony, "control_face_mare", null), root, null, pose,
		Callable(self, "_face_clock"))


## The external part reads the registry's hold and face request for its act and consumes each once.
func _check_external_part() -> void:
	var ext := EXT.new()
	root.add_child(ext)
	var owner := Node.new()
	root.add_child(owner)
	var part := EXTERNAL.new(ext, 42)
	var unbound := EXTERNAL.new()
	unbound.poll()
	check(is_nan(unbound.hold_target) and not unbound.has_hold()
		and is_zero_approx(unbound.take_face_hold()),
		"an unbound external part reads no control")
	part.poll()
	check(is_nan(part.hold_target) and not part.has_hold(),
		"an unheld act has no depth hold")
	check(ext.hold_depth(owner, 42, -0.015).ok,
		"the registry holds the act depth")
	check(ext.request_climax_face(42, 1.25).ok,
		"the registry queues a face hold")
	part.poll()
	check(part.has_hold() and near(part.hold_target, -0.015),
		"the poll reads the signed target")
	check(near(part.take_face_hold(), 1.25), "the poll takes the queued face hold")
	check(is_zero_approx(part.take_face_hold()), "the face hold is consumed once")
	ext.request_climax_face(43, 2.0)
	part.poll()
	check(is_zero_approx(part.take_face_hold()), "another act's face request is not taken")
	check(near(ext.take_climax_face(43), 2.0), "the other act's request stays queued")
	ext.clear_act(42)
	part.poll()
	check(not part.has_hold() and is_nan(part.hold_target),
		"a cleared act reports no hold")
	root.remove_child(owner)
	owner.free()
	ext.shutdown()
	root.remove_child(ext)
	ext.free()


## The hold tracker clamps to the signed standoff and reach while the public depth stays at zero
## behind her lips.
func _check_thrust_hold_clamp() -> void:
	var thrust := THRUST_STATE.new()
	thrust.frame(0.2, "")
	var events: Array = thrust.set_hold_penetration(-1.0, 0.0, -0.025)
	check(events.is_empty(), "the first held standoff emits no stroke")
	check_approx(thrust.penetration_m, -0.025, "the hold clamps at the signed standoff")
	check_approx(thrust.depth, 0.0, "the public depth stays at zero behind her lips")
	events = thrust.set_hold_penetration(0.9, 0.1, -0.025)
	check_approx(thrust.penetration_m, 0.2, "the hold clamps at the reach")
	check_approx(thrust.depth, 1.0, "the held reach maps to full depth")
	events = thrust.set_hold_penetration(-0.1, 0.2, 0.05)
	check_approx(thrust.penetration_m, 0.0, "a positive minimum floor never goes below zero")
	check_approx(thrust.depth, 0.0, "the clamp follows the signed depth")
	var regular := THRUST_STATE.new()
	regular.frame(0.2, "")
	regular.set_penetration(-0.1, 0.0)
	check_approx(regular.penetration_m, 0.0, "the ordinary penetration path still clamps to zero")


## Readiness holds the signed physical depth without a later depth sync overwriting it.
func _check_readiness_hold() -> void:
	var readiness := READINESS.new()
	readiness.start("control_mare", Types.ActMetrics.new())
	var events: Array = readiness.set_hold_penetration(-0.02)
	check(events.is_empty() and is_zero_approx(readiness.penetration_m()),
		"an inactive meter refuses a hold")
	readiness.activate()
	readiness.tick(0.0, 0.2, "", false)
	readiness.set_penetration(0.1)
	check_approx(readiness.penetration_m(), 0.1, "the ordinary penetration lands")
	readiness.set_hold_penetration(-0.02)
	check_approx(readiness.penetration_m(), -0.02, "the held negative standoff stays signed")
	check_approx(readiness.depth(), 0.0, "the public depth is zero at the standoff")
	readiness.set_hold_penetration(-1.0)
	check_approx(readiness.penetration_m(), -CONTROL.STANDOFF_M,
		"the held standoff clamps to the shared bound")
	readiness.set_hold_penetration(1.0)
	check_approx(readiness.penetration_m(), readiness.reach_m(),
		"the held depth clamps to the live reach")


## Progress drives a held depth at the shared rate, clamps to the standoff and reach, and clears a
## stale queued stroke.
func _check_progress_hold() -> void:
	var ext := EXT.new()
	root.add_child(ext)
	var owner := Node.new()
	root.add_child(owner)
	var readiness := READINESS.new()
	readiness.start("control_mare", Types.ActMetrics.new())
	readiness.activate()
	readiness.tick(0.0, 0.2, "", false)
	var input := INPUT.new()
	input.bind()
	input.set_phase("Progress")
	var parts := T.Parts.new()
	parts.pose = FAKE_POSE.FakePose.new()
	parts.input = input
	parts.readiness = readiness
	parts.external = EXTERNAL.new(ext, 7)
	var progress := PROGRESS.new()
	progress.set("_readiness", readiness)
	input._move = 0.05
	check(not bool(progress.call("_take_input", parts, 0.05)), "no hold reads no smack")
	check(readiness.penetration_m() > 0.0, "no hold applies the queued stroke")
	ext.hold_depth(owner, 7, -1.0)
	parts.external.poll()
	check(parts.external.has_hold(), "the extension hold reaches the part")
	input._move = 0.25
	var before := readiness.penetration_m()
	progress.call("_take_input", parts, 0.05)
	check(is_zero_approx(input.take_stroke()), "the hold discards stale input")
	check(readiness.penetration_m() < before, "the hold moves the depth toward the target")
	check(readiness.penetration_m() >= -minf(CONTROL.STANDOFF_M, readiness.reach_m()) - 0.0001,
		"the hold never passes the shared standoff")
	for _i in 60:
		progress.call("_take_input", parts, 0.05)
	check_approx(readiness.penetration_m(), -minf(CONTROL.STANDOFF_M, readiness.reach_m()),
		"the hold settles at the clamped standoff", 0.0005)
	ext.hold_depth(owner, 7, 10.0)
	parts.external.poll()
	for _i in 80:
		progress.call("_take_input", parts, 0.05)
	check_approx(readiness.penetration_m(), readiness.reach_m(),
		"the hold settles at the live reach", 0.0005)
	input._smack = true
	check(bool(progress.call("_take_input", parts, 0.05)), "the smack still reads while held")
	ext.request_climax_face(7, 0.75)
	parts.external.poll()
	check(near(parts.external.take_face_hold(), 0.75), "the face hold reaches the part")
	ext.clear_act(7)
	root.remove_child(owner)
	owner.free()
	ext.shutdown()
	root.remove_child(ext)
	ext.free()


## A depth hold parks auto with its phase untouched and suppresses the mouse until released.
func _check_input_depth_hold() -> void:
	var input := _new_input()
	input.set_phase("Progress")
	input.toggle_auto()
	check(input.auto_readout().on and input.auto_readout().active,
		"auto is on and active after the toggle")
	input.step(0.05, false, 0.0, "")
	input.take_stroke()
	var phase_before: float = input._generator._phase
	check(phase_before > 0.0, "auto advances its phase while unheld")
	input.set_depth_hold(true)
	var stroke_while_held := 0.0
	for _i in 20:
		input.step(0.05, false, 0.0, "")
		stroke_while_held += absf(input.take_stroke())
	check_approx(input._generator._phase, phase_before, "the hold parks the auto phase")
	check_approx(stroke_while_held, 0.0, "the hold emits no auto stroke")
	check(input.auto_readout().on and input.auto_readout().active,
		"the hold keeps auto on and active")
	input.set_depth_hold(false)
	input.step(0.05, false, 0.0, "")
	check(input._generator._phase > phase_before, "releasing the hold resumes the auto phase")
	check(not is_zero_approx(input.take_stroke()), "releasing the hold resumes the stroke")
	input.toggle_auto()
	check(not input.auto_readout().on and not input.auto_readout().active,
		"the toggle still turns auto off")
	input.set_depth_hold(true)
	input._mouse_thrust(-12.0)
	check(is_zero_approx(input.take_stroke()), "the hold suppresses the mouse thrust")
	input.set_depth_hold(false)
	input._mouse_thrust(-12.0)
	check(not is_zero_approx(input.take_stroke()), "releasing the hold restores the mouse thrust")


## The transient climax face keeps the climax look for its span, restores the phase face on
## expiry and yields to a real climax.
func _check_face_play_climax() -> void:
	_face_expressions.dialogue_face = ""
	_face_expressions.dialogue_set.clear()
	_face_expressions.stares.clear()
	_face_clock_now = 12.5
	var face := _new_face()
	face.enter()
	check_eq(face.phase, FACE.Phase.ACTIVE, "the face starts active")
	check_eq(face.act_face, "affectionate", "the missionary face holds the resting face")
	var stares_before := _face_expressions.stares.size()
	face.play_climax(0.0)
	face.play_climax(-1.0)
	face.play_climax(NAN)
	check_eq(_face_expressions.stares.size(), stares_before,
		"zero, negative and non-finite holds are ignored")
	check(face._forced_climax_until < 0.0, "ignored holds arm no forced face")
	_face_expressions.dialogue_face = "happy"
	face.play_climax(1.0)
	check(face._forced_climax_until >= 0.0, "a positive hold arms the transient face")
	check_eq(_face_expressions.dialogue_face, "happy", "the spoken line face survives")
	check_eq(face.act_face, "", "the act face drops for the transient look")
	check_eq(_face_expressions.stares.back(), "true:0.00", "the climax lids apply")
	var sets_before := _face_expressions.dialogue_set.size()
	face.pose.handle.glance_face = 1.0
	face.update(0.016)
	check_eq(_face_expressions.stares.back(), "true:0.00", "the forced update keeps climax lids")
	check_eq(_face_expressions.dialogue_set.size(), sets_before,
		"the forced update skips the glance and resting face")
	face.pose.handle.glance_face = 0.0
	_face_expressions.dialogue_face = ""
	_face_clock_now = 13.6
	face.update(0.016)
	check(face._forced_climax_until < 0.0, "the span expiry clears the forced face")
	check_eq(face.act_face, "affectionate", "the resting face returns after expiry")
	check_eq(_face_expressions.stares.back(), "true:0.45", "the active lids return after expiry")
	face.afterglow(false)
	face.play_climax(0.5)
	face.update(0.016)
	check_eq(_face_expressions.stares.back(), "true:0.00",
		"the transient climax applies inside the afterglow")
	_face_clock_now = 14.2
	face.update(0.016)
	check_eq(_face_expressions.stares.back(), "true:0.90", "the afterglow lids return after expiry")
	face.enter()
	face.play_climax(5.0)
	face.climax()
	check_eq(face.phase, FACE.Phase.CLIMAX, "the real climax sets its phase")
	check(face._forced_climax_until < 0.0, "the real climax clears the forced span")
	var climax_stares := _face_expressions.stares.size()
	face.play_climax(1.0)
	check_eq(_face_expressions.stares.size(), climax_stares,
		"a real climax ignores a transient request")
	_face_clock_now = 30.0
	face.update(0.016)
	check_eq(_face_expressions.stares.back(), "true:0.00", "the real climax keeps its lids")
	face.enter()
	face.play_climax(5.0)
	face.enter()
	check(face._forced_climax_until < 0.0, "enter clears the forced face")
	face.play_climax(5.0)
	face.reset_act_face()
	check(face._forced_climax_until < 0.0, "the retarget reset clears the forced face")
	face.play_climax(5.0)
	face.exit()
	check(face._forced_climax_until < 0.0, "exit clears the forced face")


## The stage's purpose-neutral live-record getters for the vulva, anus, face and mouth contacts.
func _check_stage_api() -> void:
	var mare := FAKE_ANATOMY.FakeMare.new()
	var anon := FAKE_ANATOMY.FakeAnon.new()
	var anatomy := FAKE_ANATOMY.FakeAnatomy.new()
	anatomy.mare_value = mare
	anatomy.player_value = anon
	var pony := Node3D.new()
	root.add_child(pony)
	var body := BODY.new(pony, "control_stage_mare", null)
	var stage := STAGE.new()
	stage.bind_anatomy(anatomy)
	stage.bind_act(body, PLAYER_BODY.new(), null, null, null, null, null, null)
	check_eq(stage.api_in_use(), "none", "an unentered stage reports no opening")
	check(stage.api_vulva_point() == Vector3.INF and stage.api_anus_point() == Vector3.INF
		and stage.api_mouth_point() == Vector3.INF, "an unentered stage reports INF points")
	stage.enter("standing")
	var view := STAGE.PoseView.new()
	view.family = "standing"
	view.frame = "standing"
	view.contact_kind = "body"
	view.contact_target = Vector3(0.5, 0.0, 0.25)
	stage.step(0.02, view, "Progress", false)
	check_eq(stage.api_in_use(), "vulva", "a body contact reports the vulva")
	check(stage.api_vulva_point().is_equal_approx(mare.vulva_now),
		"the vulva point is her live point")
	check(stage.api_anus_point().is_equal_approx(mare.anus_now),
		"the anus point is her live point")
	check(stage.api_mouth_point() == Vector3.INF, "no mouth contact reports no mouth point")
	mare.vulva_now = Vector3.INF
	check(stage.api_vulva_point() == Vector3.INF, "a non-finite vulva point reports INF")
	mare.vulva_now = Vector3(7.0, 8.0, 9.0)
	stage._target = STAGE.Target.ANUS
	check_eq(stage.api_in_use(), "anus", "the anus target reports anus")
	stage._target = STAGE.Target.VULVA
	var face_view := STAGE.PoseView.new()
	face_view.family = "bed"
	face_view.frame = "bed"
	face_view.contact_kind = "face"
	face_view.contact_target = Vector3(0.4, 0.5, 0.6)
	stage.pose(face_view)
	check_eq(stage.api_in_use(), "anus", "a face contact reports anus")
	check(stage.api_anus_point().is_equal_approx(mare.anus_now),
		"the face contact keeps her live anus point")
	var mouth_view := STAGE.PoseView.new()
	mouth_view.family = "standing"
	mouth_view.frame = "standing"
	mouth_view.contact_kind = "mouth"
	mouth_view.contact_target = Vector3(0.3, 0.9, 1.1)
	stage.pose(mouth_view)
	check_eq(stage.api_in_use(), "mouth", "a mouth contact reports mouth")
	check(stage.api_mouth_point().is_equal_approx(Vector3(0.3, 0.9, 1.1)),
		"the mouth point is the pose anchor")
	mouth_view.contact_target = Vector3.INF
	stage.pose(mouth_view)
	check(stage.api_mouth_point() == Vector3.INF, "a non-finite mouth anchor reports INF")
	mare.anus_now = Vector3.INF
	check(stage.api_anus_point() == Vector3.INF, "a non-finite anus point reports INF")
	stage.step(0.02, mouth_view, "Afterglow", false)
	check_eq(stage.api_in_use(), "none", "afterglow reports no opening")
	stage.exit(true)
	check_eq(stage.api_in_use(), "none", "an exited stage reports no opening")
	check(stage.api_vulva_point() == Vector3.INF and stage.api_anus_point() == Vector3.INF,
		"an exited stage reports INF points")
	root.remove_child(pony)
	pony.free()
	mare.free()
	anon.free()
	anatomy.free()


## The input shield hands a claimed non-protected key to the game's router unmodified, never
## routes the act's own or protected keys, and keeps the existing unclaimed release behavior.
func _check_input_router() -> void:
	var existing: Node = root.get_node_or_null("Mods")
	if existing != null:
		existing.name = "ModsTestHidden"
	var host := FakeModsHost.new()
	host.name = "Mods"
	root.add_child(host)
	var probe := KeyProbe.new()
	root.add_child(probe)
	var was_shield: bool = C.act_input_shield
	C._set_value("act_input_shield", true)
	var input := _new_input()
	input.set_phase("Progress")
	var claimed := FIXTURE.key(KEY_K)
	host.route_result = true
	check(input.event(claimed), "a claimed non-protected key is consumed by the act")
	check(host.routed.size() == 1 and host.routed[0] == claimed,
		"the claimed key reaches the registry router once")
	await process_frame
	check_empty(probe.releases, "a routed key injects no synthetic release")
	var act_key := FIXTURE.key(int(C.act_key))
	check(input.event(act_key), "the act key is still consumed")
	check_eq(host.routed.size(), 1, "the act key never reaches the router")
	check(input.event(FIXTURE.key(KEY_Z)), "a protected hostile key is still consumed")
	check_eq(host.routed.size(), 1, "a protected key never reaches the router")
	check(not input.event(FIXTURE.key(KEY_ESCAPE)), "a pass key stays live")
	check_eq(host.routed.size(), 1, "a pass key never reaches the router")
	host.route_result = false
	check(input.event(FIXTURE.key(KEY_Y)), "an unclaimed key is consumed by the shield")
	await process_frame
	check_eq(probe.releases.size(), 1, "the unclaimed key injects its synthetic release")
	if probe.releases.size() == 1:
		check_eq(probe.releases[0], KEY_Y, "the synthetic release carries the key")
	check_eq(host.routed.size(), 2, "the unclaimed key was offered to the router")
	C._set_value("act_input_shield", was_shield)
	root.remove_child(probe)
	probe.free()
	root.remove_child(host)
	host.free()
	if existing != null and is_instance_valid(existing):
		existing.name = "Mods"


## The Act builds the external part, polls it in the fixed prelude, reports the live record and
## clears its act claims on exit.
func _check_act_live_record() -> void:
	var ext := EXT.new()
	root.add_child(ext)
	var owner := Node.new()
	root.add_child(owner)
	var mare_node := Node3D.new()
	mare_node.name = "ControlMare"
	root.add_child(mare_node)
	var fake_mare := FAKE_ANATOMY.FakeMare.new()
	var fake_anon := FAKE_ANATOMY.FakeAnon.new()
	var anatomy := FAKE_ANATOMY.FakeAnatomy.new()
	anatomy.mare_value = fake_mare
	anatomy.player_value = fake_anon
	var mares := StubMares.new()
	var history := StubHistory.new()
	var hud := StubHud.new()
	var dialogue := StubDialogue.new()
	var poses := STUB_POSES.new()
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = mare_node
	request.mare_id = "control_act_mare"
	request.pose = CATALOG.MISSIONARY
	request.source = "bed_side"
	request.is_private = true
	request.serial = 99
	var act: Node = ACT.new(request, null, mares, history, hud, dialogue, null, null, anatomy, poses,
		ext)
	root.add_child(act)
	check_eq(act.serial(), 99, "the Act answers its request serial")
	var initial: Dictionary = act.api_live_record()
	check_eq(int(initial.get("act_id", 0)), 99, "the live record carries the act serial")
	var openings: Dictionary = initial.get("openings", {})
	check_eq(str(openings.get("in_use", "")), "none", "an unentered act reports no opening")
	check(openings.get("vulva", Vector3.ZERO) == Vector3.INF
		and openings.get("anus", Vector3.ZERO) == Vector3.INF
		and openings.get("mouth", Vector3.ZERO) == Vector3.INF,
		"an unentered act reports INF points")
	var member: Dictionary = initial.get("member", {})
	check(not bool(member.get("shown", true)) and member.get("base", Vector3.ZERO) == Vector3.INF
		and member.get("tip", Vector3.ZERO) == Vector3.INF
		and near(float(member.get("depth_m", 0.0)), 0.0)
		and near(float(member.get("min_depth_m", 0.0)), 0.0)
		and near(float(member.get("max_depth_m", 0.0)), 0.0),
		"an unentered act reports an absent member and zero depths")
	var readiness: READINESS = act._parts.readiness
	readiness.start(request.mare_id, act._act.metrics)
	readiness.activate()
	readiness.tick(0.0, 0.2, "", false)
	readiness.set_hold_penetration(-CONTROL.STANDOFF_M)
	act._anatomy_stage.enter("standing")
	var view := STAGE.PoseView.new()
	view.family = "standing"
	view.frame = "standing"
	view.contact_kind = "body"
	view.contact_target = Vector3(0.5, 0.0, 0.25)
	act._anatomy_stage.step(0.02, view, "Progress", false)
	var live: Dictionary = act.api_live_record()
	openings = live.get("openings", {})
	member = live.get("member", {})
	check_eq(str(openings.get("in_use", "")), "vulva", "the live record reports the vulva")
	check((openings.get("vulva", Vector3.ZERO) as Vector3).is_equal_approx(fake_mare.vulva_now),
		"the live record reads her vulva point")
	check((openings.get("anus", Vector3.ZERO) as Vector3).is_equal_approx(fake_mare.anus_now),
		"the live record reads her anus point")
	check(openings.get("mouth", Vector3.ZERO) == Vector3.INF, "a vulva act has no mouth point")
	check(bool(member.get("shown", false)), "the live member is shown")
	check((member.get("base", Vector3.ZERO) as Vector3).is_equal_approx(fake_anon.root),
		"the live member base is his root")
	check((member.get("tip", Vector3.ZERO) as Vector3).is_equal_approx(fake_anon.tip),
		"the live member tip is his tip")
	check_approx(float(member.get("depth_m", 0.0)), -CONTROL.STANDOFF_M,
		"the live member depth keeps the signed standoff")
	check_approx(float(member.get("min_depth_m", 0.0)),
		-minf(CONTROL.STANDOFF_M, float(member.get("max_depth_m", 0.0))),
		"the live member minimum is the shared standoff bounded by reach")
	check_approx(float(member.get("max_depth_m", 0.0)), 0.2,
		"the live member maximum is the live reach")
	var mouth_view := STAGE.PoseView.new()
	mouth_view.family = "standing"
	mouth_view.frame = "standing"
	mouth_view.contact_kind = "mouth"
	mouth_view.contact_target = Vector3(0.3, 0.9, 1.1)
	act._anatomy_stage.pose(mouth_view)
	openings = (act.api_live_record() as Dictionary).get("openings", {})
	check_eq(str(openings.get("in_use", "")), "mouth", "the live record reports a mouth contact")
	check((openings.get("mouth", Vector3.ZERO) as Vector3).is_equal_approx(
		Vector3(0.3, 0.9, 1.1)), "the live record reads the mouth anchor")
	check(ext.hold_depth(owner, 99, 0.04).ok,
		"the act's serial accepts a hold")
	ext.request_climax_face(99, 0.5)
	act._physics_process(0.016)
	check(act._parts.external.has_hold() and near(act._parts.external.hold_target, 0.04),
		"the fixed prelude polls the external hold")
	check(act._parts.input._depth_hold, "the fixed prelude parks input on a hold")
	check(near(act._parts.external.take_face_hold(), 0.5),
		"the fixed prelude reads the pending face hold")
	check(ext.release_depth(owner, 99).ok, "the hold releases")
	act._physics_process(0.016)
	check(not act._parts.input._depth_hold, "a released hold unparks input")
	ext.hold_depth(owner, 99, 0.02)
	root.remove_child(act)
	check(is_nan(ext.held_depth(99)), "the exit clears the act's hold claim")
	act.free()
	for node: Node in [fake_mare, fake_anon, anatomy, mares, history, hud, dialogue, poses]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()
	root.remove_child(mare_node)
	mare_node.free()
	root.remove_child(owner)
	owner.free()
	ext.shutdown()
	root.remove_child(ext)
	ext.free()
