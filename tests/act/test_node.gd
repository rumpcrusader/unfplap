extends "res://mods/unfplap/tests/support/suite.gd"
## The Act node's lifetime: Start runs on `_ready`, one state change per physics step, a lost body
## ends it with the right reason, `_exit_tree` is the one lock release, and a body swap re-binds
## without resetting the state.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_node.gd

const POSES := preload("res://mods/unfplap/poses/api.gd")
const STUB_POSES := preload("res://mods/unfplap/tests/support/fakes/stub_poses.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const WINGS := preload("res://mods/unfplap/act/body/wings.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const PRESENTATION := preload("res://mods/unfplap/act/body/presentation.gd")
const START := preload("res://mods/unfplap/act/states/start.gd")
const STOOL_SERVICE := preload("res://mods/unfplap/stool/api.gd")
const FAKE_MOUTH := preload("res://mods/unfplap/tests/support/fakes/fake_mouth.gd")
const FAKE_FACE_NODES := preload("res://mods/unfplap/tests/support/fakes/fake_face_nodes.gd")

const FakeMouth := FAKE_MOUTH
const FakeHead := FAKE_FACE_NODES.FakeHead
const FakeBoop := FAKE_FACE_NODES.FakeBoop

const MARE_ID := "node_mare"


## The roster's durable predicate and reconciled body, scripted for the swap and the loss.
class StubMares extends MARES:
	var current: Node3D = null
	var swap_to: Node3D = null

	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func reconciled(handle: BODY) -> bool:
		return swap_to == null or handle.presented_is(swap_to)


## The HUD calls the states make, recorded and harmless outside a canvas.
class StubHud extends HUD:
	var hints := 0
	var cards := 0
	var hidden := 0

	func _init() -> void:
		pass

	func hint(_text: String, _key_label: String) -> void:
		hints += 1

	func toast(_text: String, _seconds := 4.0) -> void:
		pass

	func act_inventory(_hidden: bool) -> void:
		pass

	func hide_prompt() -> void:
		pass

	func card(_facts: Variant) -> void:
		cards += 1

	func hide_act() -> void:
		hidden += 1

	func hide_all() -> void:
		pass


## The dialogue calls the states make, recorded and harmless without a director.
class StubDialogue extends DIALOGUE:
	var ended := 0
	var stopped := 0

	func _init() -> void:
		pass

	func reset(_now: float, _gap: float) -> void:
		pass

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func last_spoken_at() -> float:
		return 0.0

	func end_act(_event_id: String, _keep_speaking := true) -> void:
		ended += 1

	func stop_oral_turn(_pony_id: String) -> void:
		stopped += 1

	func history_note(_pony_id: String) -> String:
		return ""


## History's one write, counted so a skipped act can prove it wrote nothing.
class StubHistory extends HISTORY:
	var commits := 0

	func _init() -> void:
		pass

	func commit_summary(_summary: Types.ActSummary) -> void:
		commits += 1


## A state that only answers its name, for the published-state cases.
class NamedState extends T.State:
	var label := ""

	func _init(value: String) -> void:
		label = value

	func name() -> String:
		return label

	func enter(_act: T.Act, _parts: T.Parts) -> void:
		pass

	func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
		pass

	func update(_dt: float, _act: T.Act, _parts: T.Parts) -> T.State:
		return null

	func exit(_act: T.Act, _parts: T.Parts) -> void:
		pass


## A state that counts how often it is entered and hands the next step a fresh one.
class Counter extends T.State:
	static var enters := 0

	func name() -> String:
		return "Counter"

	func enter(_act: T.Act, _parts: T.Parts) -> void:
		enters += 1

	func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
		pass

	func update(_dt: float, _act: T.Act, _parts: T.Parts) -> T.State:
		return Counter.new()

	func exit(_act: T.Act, _parts: T.Parts) -> void:
		pass


## The entry's factory stand-in: it builds the Act with the lock the request came through.
class Harness extends RefCounted:
	var lock: LOCK
	var mares: MARES
	var history: HISTORY
	var hud: HUD
	var dialogue: DIALOGUE
	var stool_service: STOOL_SERVICE = null
	var poses := POSES.new()
	var builds := 0

	func build(request: Types.ActStartRequest) -> Node:
		builds += 1
		return ACT.new(request, lock, mares, history, hud, dialogue, null, stool_service, null, poses)


## Anon's body under the player rig: it carries the desktop driver the Act's facts answer.
class FakeAnon extends Node3D:
	var desktop_pose_driver: Node = null


## The mare body the speech stop reads: the base game's speaking flag, its one stop verb and the
## head, mouth and boop her body face writes the viseme and nose through.
class FakeMare extends Node3D:
	var speaking := false
	var skeleton: Variant = null
	var excitement: Variant = null
	var body_scale := 1.0
	var head: Variant = null
	var boop_node: Variant = null
	var mouth: FakeMouth = null

	func _init() -> void:
		mouth = FakeMouth.new()
		add_child(mouth)
		var head_node := FakeHead.new()
		head_node.mouth = mouth
		head = head_node
		add_child(head_node)
		var boop := FakeBoop.new()
		boop_node = boop
		add_child(boop)

	func is_speaking() -> bool:
		return speaking

	func stop_speaking() -> void:
		speaking = false


## The stool facade the Act builds its part from; the swap check only re-points the handle.
class FakeStoolService extends STOOL_SERVICE:
	func _init() -> void:
		pass


## The navigator the scene lease claims; plain fields the game's typed reads set.
class FakeNavigator extends Node:
	var command_owner := ""
	var reserved_by := ""
	var wander_enabled := true
	var face_point := Vector3.ZERO

	func stay() -> void:
		pass

	func set_conversation_target(_target: Variant, _turn: bool) -> void:
		pass


## The session whose release plan fails; the Act must route it to the one exit, not a resume.

## The wing controller's act verbs, recorded without a scene, so the swap smoke can count the
## release and the resume's re-arm.
class FakeWings extends WINGS:
	var resets := 0
	var releases := 0

	func _init() -> void:
		pass

	func reset() -> void:
		resets += 1

	func release() -> void:
		releases += 1


## A Start that settled its entrance, for the one started signal's gating.
class CommittedStart extends START:
	func _init() -> void:
		pass

	func enter(_act: T.Act, _parts: T.Parts) -> void:
		_committed = true


## A live state that counts its resume hook, so a failed suspend can prove it never ran.
class ResumeState extends NamedState:
	var resumes := 0

	func _init(value: String) -> void:
		super(value)

	func resume_body(_act: T.Act, _parts: T.Parts) -> void:
		resumes += 1


## Anon's rig with the controls flag the game's own inventory, fly and jump gates read.
class FakePlayer extends Node3D:
	var controls_locked := false


## The player's desktop driver, recorded so a hold is observable without a game body.
class FakeDriver extends Node:
	var holds: Array[String] = []

	func set_hold_target(side: String, _frame: Transform3D, _kind := "hold") -> void:
		holds.append(side)

	func clear_hold_target(_side: String) -> void:
		pass

	func hand_frame(_side: String) -> Transform3D:
		return Transform3D.IDENTITY


class FakeWorld extends Node:
	var world_context: Node = null


class FakeContext extends Node:
	var state: Dictionary = {}


## The mare node the kiss and smack reaction reaches: it counts its one verb.
class FakeReactMare extends MARE:
	var reacts := 0

	func _init() -> void:
		pass

	func react() -> void:
		reacts += 1


var _world: FakeWorld
var _context: FakeContext
var _player: Node3D
var _anon: FakeAnon
var _driver: FakeDriver
var _mare: Node3D
var _harness: Harness
var _mares: StubMares
var _hud: StubHud
var _dialogue: StubDialogue
var _history: StubHistory
var _lock: LOCK
## Bodies taken out of the tree by the lost-body checks; the suite frees them at the end.
var _detached: Array[Node3D] = []


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_player = FakePlayer.new()
	root.add_child(_player)
	_anon = FakeAnon.new()
	_anon.name = "AnonBody"
	_player.add_child(_anon)
	_driver = FakeDriver.new()
	_anon.add_child(_driver)
	_anon.desktop_pose_driver = _driver
	_mare = _new_mare()
	_mares = StubMares.new()
	_mares.current = _mare
	_hud = StubHud.new()
	_dialogue = StubDialogue.new()
	_history = StubHistory.new()
	_harness = Harness.new()
	root.add_child(_harness.poses)
	_harness.mares = _mares
	_harness.history = _history
	_harness.hud = _hud
	_harness.dialogue = _dialogue
	_lock = LOCK.new(_harness.build)
	_harness.lock = _lock
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	# The suite's own factory cycle: the lock holds a Callable into the harness and the harness
	# holds the lock.
	if is_instance_valid(_harness.poses):
		if _harness.poses.is_inside_tree():
			root.remove_child(_harness.poses)
		_harness.poses.free()
	_harness.lock = null
	_lock._act_factory = Callable()
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in _detached:
		if is_instance_valid(node):
			node.free()
	_detached.clear()
	for node: Node in [_mare, _player, _world, _mares, _hud, _dialogue, _history]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_ready_starts()
	_check_state_fact()
	_check_one_transition_per_step()
	_check_exit_tree_releases()
	_check_controls_restored_on_exit()
	_check_lost_body_at_start()
	_check_lost_body_live()
	_check_world_less_exit_aborts()
	_check_body_swap()
	_check_body_composition()
	_check_body_form_refresh()
	_check_prepare_adoption_caches()
	_check_live_swap()
	_check_consent_order()
	_check_pose_driver()
	_check_started_signal()
	_check_typed_handles()
	if failures == 0:
		print("ACT_NODE_PASS")
	finish()


## Release this fixture's act through its own exit. The teardown breaks the handover pair itself,
## so the harness's exit check sees a real free.
func _drop_act(act: Node) -> void:
	if not is_instance_valid(act):
		return
	if act.is_inside_tree():
		root.remove_child(act)
	act.free()


func _new_mare() -> Node3D:
	var mare := FakeMare.new()
	root.add_child(mare)
	return mare


func _request(mare: Node3D = null, bed: Node3D = null) -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = mare if mare != null else _mares.current
	request.mare_id = MARE_ID
	request.pose = CATALOG.MISSIONARY
	request.source = "bed_side"
	request.bed = bed
	request.is_private = true
	return request


## The entry's press: the lock builds the act, `_ready` runs Start, and the failed start ends on
## the first step. The freed act is the one lock release.
func _check_ready_starts() -> void:
	var request := _request()
	var act: Node = _lock.acquire(request)
	check_not_null(act, "the lock factory built the act")
	check(request.serial > 0, "the lock filled the request serial")
	check_same(_lock.active(), act, "the lock holds the act it built")
	var announced: Array = []
	act.started.connect(func(body: BODY) -> void: announced.append(body))
	root.add_child(act)
	check_eq(act._parts.live.state, "Start", "the Act publishes the start on ready")
	check_eq(str(act._state.name()), "Start", "the first state is Start")
	check_eq(_harness.builds, 1, "one act is built per press")
	check_empty(announced, "a start held in Start announces nothing")
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "a failed start jumps once to Finish")
	check(not act._act.done, "the state enters on this step and finishes on the next")
	check_empty(announced, "an aborted start announces nothing")
	act._physics_process(0.016)
	check(act._act.done, "the aborted act is done")
	check(act.is_queued_for_deletion(), "a done act frees itself")
	_drop_act(act)
	check(not is_instance_valid(act), "a dropped act is gone")
	check(not _lock.locked(), "the dropped act released the lock")
	_mare = _ensure_mare()


## The published snapshot follows the running state's own name, not just the pose and the clock.
func _check_state_fact() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check_eq(parts.live.state, "Start", "the snapshot carries the start name")
	act._state = Counter.new()
	act._physics_process(0.016)
	act._process(0.016)
	check_eq(parts.live.state, "Counter", "the snapshot follows the state name")
	check(not parts.live.climax, "a state without a climax phase reports none")
	act._state = NamedState.new("Progress")
	data.climax = true
	act._physics_process(0.016)
	act._process(0.016)
	check_eq(parts.live.state, "Progress", "the live state keeps its own name")
	check(parts.live.climax, "the snapshot carries the climax phase")
	_drop_act(act)


## One state change per physics step, never two.
func _check_one_transition_per_step() -> void:
	Counter.enters = 0
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	act._state = Counter.new()
	for _i in 3:
		act._physics_process(0.016)
	check_eq(Counter.enters, 3, "one state change per physics step")
	check_eq(str(act._state.name()), "Counter", "the act runs the state it was given")
	_drop_act(act)
	check(not _lock.locked(), "a removed act releases the lock")


## `_exit_tree` is the one release, and it still runs the teardown for an unfinished act.
func _check_exit_tree_releases() -> void:
	var act: Node = _lock.acquire(_request())
	check_not_null(act, "the lock built the act")
	root.add_child(act)
	root.remove_child(act)
	check(not _lock.locked(), "removing the act released the lock")
	check_eq(str(act._state.name()), "Finish(ABORTED)", "an unfinished start exits as aborted")
	check(act._act.done, "the exit ran the one teardown")
	_drop_act(act)


## A body that vanished before Progress ends the act as ABORTED and writes no history.
func _check_lost_body_at_start() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	_detach_body()
	var commits := _history.commits
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "a lost body at the start is an abort")
	check(act._act.done, "a lost body runs the teardown at once")
	check_eq(_history.commits, commits, "an aborted start writes no history")
	_drop_act(act)
	_mare = _ensure_mare()


## A body that vanished during a live state ends the act EARLY, and the short act writes nothing.
func _check_lost_body_live() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	act._state = Counter.new()
	_detach_body()
	var commits := _history.commits
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(EARLY)", "a lost body mid-act is an early end")
	check_eq(act._act.metrics.ending, Types.FinishReason.EARLY,
		"the metrics carry the early end")
	check(act._act.done, "the early end runs the teardown")
	check_eq(_history.commits, commits, "a too-short act writes no history")
	_drop_act(act)
	_mare = _ensure_mare()


## A live act whose world is gone exits as ABORTED: nothing is graded or written.
func _check_world_less_exit_aborts() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	act._state = NamedState.new("Progress")
	var commits := _history.commits
	WORLD.bind_player(null)
	check(not WORLD.ready(), "the facade is not ready without its rig")
	root.remove_child(act)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "a world-less exit aborts")
	check_eq(act._act.metrics.ending, Types.FinishReason.ABORTED,
		"a world-less exit stays ungraded")
	check_eq(_history.commits, commits, "a world-less exit writes no history")
	_drop_act(act)
	WORLD.bind_player(_player)


## A different live body re-binds every handle and keeps the pending state.
func _check_body_swap() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var before: T.Parts = act._parts
	var handle: BODY = act._act.mare
	var swap := _new_mare()
	_mares.swap_to = swap
	handle.begin_transform()
	handle.commit_transform(swap, BODY_FORM.default_form(swap))
	act._physics_process(0.016)
	check_same(act._parts, before, "the act keeps its one context")
	check_same(act._act.mare, handle, "the body handle is stable across the retarget")
	check_same(act._act.mare.node(), swap, "the act re-points at the new body")
	check(not act._act.suspended, "the act is not left suspended after the re-bind")
	check_eq(act._parts.live.state, "Start", "the re-bind does not reset the state")
	check_eq(str(act._state.name()), "Start", "the state survives the body swap")
	check_same(act._parts.body_session.mare(), handle,
		"the session keeps the one stable handle")
	check_eq(act._act.metrics.forms, [MARE_ID],
		"a retarget onto the same own form does not repeat the sequence")
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "the pending start still ends the act")
	_drop_act(act)
	swap.free()
	_mare = _ensure_mare()


## The Act's body composition: the session owns the claims, consent and the afterglow read it, the
## shape conversation reads the same handle, and the body presentation is the one typed surface the
## states drive.
func _check_body_composition() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check_not_null(parts.body_session, "the Act builds its one body session")
	check_not_null(parts.body_session.presentation(), "the session owns one presentation")
	check_same(parts.body_session.presentation()._mare, data.mare,
		"the presentation writes the act's stable body")
	check_same(parts.consent.session, parts.body_session, "consent holds the act's session")
	check_same(parts.afterglow.session, parts.body_session, "the afterglow holds the act's session")
	check_not_null(parts.shape_talk, "the Act builds its shape conversation")
	check_same(parts.shape_talk.body, data.mare, "the shape conversation reads the act's handle")
	var anatomy := FakeReactMare.new()
	act._anatomy_stage._mare = anatomy
	parts.body_session.presentation().anatomy_react()
	check_eq(anatomy.reacts, 1, "the presentation's anatomy react reaches the stage once")
	act._anatomy_stage._mare = null
	anatomy.free()
	_drop_act(act)


## A form revision reaches the Act as one form sequence entry: the session's signal is the Act's
## one note, and a repeat of the same form does not extend the sequence.
func _check_body_form_refresh() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	var session: T.BodySession = parts.body_session
	var form := BODY_FORM.default_form(_mares.current)
	form.form_id = "shape_b"
	form.revision = 1
	data.mare.apply_form(form)
	session.refresh_after_form()
	check_eq(data.metrics.form_id, "shape_b", "the Act notes the adopted form")
	check_eq(data.metrics.forms.size(), 2, "the adopted form extends the sequence once")
	data.mare.apply_form(form)
	session.refresh_after_form()
	check_eq(data.metrics.forms.size(), 2, "the same form does not repeat the sequence")
	_drop_act(act)


## A replacement body with the parts the body-bound caches read: a pose skeleton, a navigator, a
## flank and the shared excitement Beat.
func _live_mare(name: String, with_nav := false) -> FakeMare:
	var mare := FakeMare.new()
	mare.name = name
	root.add_child(mare)
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	mare.add_child(skeleton)
	mare.skeleton = skeleton
	if with_nav:
		var navigator := FakeNavigator.new()
		navigator.name = "Navigator"
		mare.add_child(navigator)
	var flank := Node.new()
	flank.name = "FlankTouch"
	mare.add_child(flank)
	var excitement := Node.new()
	excitement.name = "Excitement"
	mare.add_child(excitement)
	var beat := Timer.new()
	beat.name = "Beat"
	excitement.add_child(beat)
	mare.excitement = excitement
	return mare


## The shared excitement Beat a hold resolves from a body.
func _beat_of(mare: FakeMare) -> Timer:
	return mare.excitement.get_node("Beat") as Timer


## The act's body presentation, where the module caches a body change re-points live; a suite
## reaches it to swap one stub in and to read those caches.
func _presentation(parts: T.Parts) -> PRESENTATION:
	return parts.body_session.presentation()


## A body adopted before Start prepares has no pose yet: Start still builds it on the replacement,
## and the pose build rebinds every body-bound cache first.
func _check_prepare_adoption_caches() -> void:
	var bed := Node3D.new()
	bed.name = "AdoptionBed"
	root.add_child(bed)
	var old := _mare
	var swap := _live_mare("AdoptedMare")
	var act: Node = _lock.acquire(_request(old, bed))
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	_mares.swap_to = swap
	data.mare.begin_transform()
	data.mare.commit_transform(swap, BODY_FORM.default_form(swap))
	act._take_body_change(0.016)
	check(data.mare.presented_is(swap), "the handle retargets before the pose build")
	check_same(_presentation(parts)._kiss.body, data.mare, "the kiss keeps the stable body handle")
	check(parts.hold.body.node() == swap, "the hold follows the retargeted handle before prepare")
	check(_presentation(parts)._reactions.body.node() == swap,
		"the reaction surfaces read the retargeted handle")
	check(parts.body_session.prepare_act(5.0), "the adopted body builds its pose")
	check(parts.pose._engine._started, "the pose starts on the adopted body")
	check(parts.pose._engine._pose_node.get_parent() == swap.skeleton,
		"the pose node lands under the adopted skeleton")
	check_same(parts.pose._engine._saved_skeleton, swap.skeleton,
		"the adopted body has its own bone snapshot")
	check(_presentation(parts)._kiss.body.presented_is(swap), "prepare re-points the kiss at the adopted body")
	check(_presentation(parts)._face.body.node() == swap, "prepare re-points the face at the adopted body")
	check(_presentation(parts)._reactions.body.node() == swap,
		"prepare re-points the reactions at the adopted body")
	check(parts.hold.body.node() == swap, "prepare re-points the hold at the adopted body")
	parts.hands.present()
	check(data.mare.presented_is(swap), "prepare re-points the act body at the adopted body")
	_drop_act(act)
	_mares.swap_to = null
	swap.free()
	root.remove_child(bed)
	bed.free()


## A live roster fallback: the pose is rebuilt and snapshotted on the replacement, every body-bound
## cache follows, the camera keeps its climax shot, the hold keeps its Beat holder, and the per-act
## anatomy climax flag survives.
func _check_live_swap() -> void:
	var bed := Node3D.new()
	bed.name = "SwapBed"
	root.add_child(bed)
	var old := _live_mare("LiveOldMare")
	var swap := _live_mare("LiveNewMare", true)
	var service := FakeStoolService.new()
	_harness.stool_service = service
	var act: Node = _lock.acquire(_request(old, bed))
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	_presentation(parts)._wings = FakeWings.new()
	check(parts.body_session.prepare_act(5.0), "the swap fixture builds its pose")
	check_not_null(parts.stool, "the swap fixture builds the stool handle")
	check(parts.stool.body.node() == old, "the stool starts on the old body")
	var old_beat := _beat_of(old)
	parts.hold.hold_beat("test")
	check(old_beat.paused, "the hold pauses the old body's Beat")
	var kisser := Node.new()
	kisser.name = "SwapKisser"
	root.add_child(kisser)
	kisser.set_physics_process(false)
	parts.hold.kisser = kisser
	parts.hold.kisser_processing = true
	act._anatomy_stage._climax_fired = true
	parts.camera.climax(3.0)
	parts.camera.view.begin_facing(Transform3D.IDENTITY)
	check(parts.camera.view._has_facing, "the swap fixture sets the facing latch")
	_mares.swap_to = swap
	data.mare.begin_transform()
	data.mare.commit_transform(swap, BODY_FORM.default_form(swap))
	act._take_body_change(0.016)
	check(data.mare.presented_is(swap), "the live handle retargets once")
	check(not data.suspended, "the live roster fallback is not left suspended")
	check(parts.body_session._is_live(), "the session stays live after the resume")
	check(parts.pose._engine._started, "the pose rebuilds on the new body")
	check(parts.pose._engine._pose_node.get_parent() == swap.skeleton,
		"the rebuilt pose node lands under the new skeleton")
	check_same(parts.pose._engine._saved_skeleton, swap.skeleton,
		"the new body's snapshot is taken before the rebuild")
	check(_presentation(parts)._kiss.body.presented_is(swap), "the kiss follows the new body")
	check(_presentation(parts)._face.body.node() == swap, "the face follows the new body")
	check(_presentation(parts)._reactions.body.node() == swap, "the reactions follow the new body")
	check(parts.hold.body.node() == swap, "the hold follows the new body")
	parts.hands.present()
	check(data.mare.presented_is(swap), "the act body is the new body's own handle")
	check(parts.stool.body.node() == swap, "the stool follows the new body")
	check_same(parts.consent.session, parts.body_session, "consent keeps the one session")
	check(parts.consent.session.mare().node() == swap, "consent reads the new body through it")
	check(parts.consent.live, "the resume reopens consent")
	check(act._anatomy_stage._climax_fired, "the per-act climax flag survives the swap")
	check_eq((_presentation(parts)._wings as FakeWings).releases, 1, "the swap releases the wings once")
	check_eq((_presentation(parts)._wings as FakeWings).resets, 1, "the resume re-arms the wings once")
	check(not parts.camera.view._has_facing, "the swap release cleared the old facing latch")
	check_eq(parts.camera.shot, CAMERA.Shot.CLIMAX, "the resume restores the climax shot")
	check_eq(data.metrics.forms, [MARE_ID], "a same-form swap does not repeat the sequence")
	check(not old_beat.paused, "the old Beat gets its save state back")
	check(kisser.is_physics_processing(), "the old kisser's processing is restored")
	check_null(parts.hold.kisser, "the release forgets the old kisser")
	check_same(parts.hold._beat, _beat_of(swap), "the hold resolves the new body's Beat")
	check(_beat_of(swap).paused, "the surviving hold pauses the new Beat")
	_drop_act(act)
	_mares.swap_to = null
	_harness.stool_service = null
	service.free()
	root.remove_child(kisser)
	kisser.free()
	swap.free()
	old.free()
	root.remove_child(bed)
	bed.free()


## A despawned body leaves the tree before it is freed: the roster no longer lists it and the Act
## still holds a live node, which is the lost-body row.
func _detach_body() -> void:
	var body := _mares.current
	_mares.current = null
	_mares.swap_to = null
	if is_instance_valid(body):
		root.remove_child(body)
		_detached.append(body)
	_mare = null


## The suite's shared mare is freed by the loss checks; a fresh one keeps the later cases real.
func _ensure_mare() -> Node3D:
	if is_instance_valid(_mare):
		return _mare
	var mare := _new_mare()
	_mares.current = mare
	_mares.swap_to = null
	return mare


## The scene lease's controls hold outlives no exit: the act's removal gives the game back exactly
## the value it had, whether the game already held his controls or not.
func _check_controls_restored_on_exit() -> void:
	var player: FakePlayer = _player
	for was_locked: bool in [false, true]:
		player.controls_locked = was_locked
		var act: Node = _lock.acquire(_request())
		root.add_child(act)
		var data: T.Act = act._act
		var parts: T.Parts = act._parts
		parts.hold = HOLD.new(data.mare, data.player)
		parts.hold.lock_player()
		check(player.controls_locked, "the act holds his controls while it lives")
		root.remove_child(act)
		check_eq(player.controls_locked, was_locked, "the aborted exit restores the game's value")
		check(str(act._state.name()) == "Finish(ABORTED)", "the removal ran the abort teardown")
		_drop_act(act)
	player.controls_locked = false


## The body change's consent order: the Act closes the part before the body session releases the
## old body, and reopens it only after the new body's parts are back.
func _check_consent_order() -> void:
	var bed := Node3D.new()
	bed.name = "ConsentBed"
	root.add_child(bed)
	var old := _live_mare("ConsentOldMare")
	var swap := _live_mare("ConsentNewMare")
	var act: Node = _lock.acquire(_request(old, bed))
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check(parts.body_session.prepare_act(5.0), "the consent fixture builds its pose")
	parts.consent.start("normal")
	check(parts.consent.live, "the live phase opens consent")
	act.call("_suspend_for_body_change")
	check(not parts.consent.live, "the body change closes consent before the parts are released")
	check(data.suspended, "the body change suspends the act")
	_mares.swap_to = swap
	data.mare.begin_transform()
	data.mare.commit_transform(swap, BODY_FORM.default_form(swap))
	check(act.call("_resume_body"), "the new body's parts come back")
	check(parts.consent.live, "the resume reopens consent after the body parts are back")
	_drop_act(act)
	_mares.swap_to = null
	swap.free()
	old.free()
	root.remove_child(bed)
	bed.free()


## The player handle answers the live desktop driver, which is what the standing hands and the
## thrust wrapper install on. A bed act still builds the part and reads its act body instead.
func _check_pose_driver() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check(data.player.pose_driver() == _driver, "the player handle reads the rig's pose driver")
	check(act._anatomy_stage != null, "the Act builds its anatomy part")
	_drop_act(act)


## The Act announces its one successful start: an aborted Start has no committed entrance and
## announces nothing, while a settled one emits the mare's stable handle.
func _check_started_signal() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var announced: Array = []
	act.started.connect(func(body: BODY) -> void: announced.append(body))
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	act._emit_started()
	check_empty(announced, "a failed start announces nothing")
	act._state = CommittedStart.new()
	act._state.enter(act._act, act._parts)
	act._emit_started()
	check_eq(announced, [data.mare], "a committed start announces the mare's stable body")
	_drop_act(act)


## The Act's one composition: every part is a typed handle on the context, the body presentation
## binds the stable mare handle, and the typed reads (the camera view, the pose view, the input
## readout, the close caress) are all live from the first frame.
func _check_typed_handles() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check_not_null(parts.pose, "the Act builds its pose part")
	check_same(parts.pose_view, parts.pose.view(), "the context carries the pose's one read model")
	check_not_null(parts.camera, "the Act builds its camera part")
	check_not_null(parts.camera.view_controller(), "the camera owns the act view")
	check_not_null(parts.hands, "the Act builds its hands part")
	check_not_null(parts.hold, "the Act builds its scene lease")
	check_same(parts.hold.body, data.mare, "the scene lease reads the act's stable body")
	check_not_null(parts.input, "the Act builds its input part")
	check_not_null(parts.input.auto_readout(), "the input part owns its live auto readout")
	check_not_null(parts.readiness, "the Act builds its readiness part")
	check_not_null(act._anatomy_stage, "the Act builds its anatomy stage")
	check_not_null(parts.dialogue, "the Act keeps the dialogue handle")
	check_not_null(parts.hud, "the Act keeps the HUD handle")
	check_not_null(parts.afterglow, "the Act builds its afterglow presentation")
	check(parts.afterglow.caress_active.is_valid(), "the close window reads the hands' caress state")
	check(parts.camera.pose_family() == "", "a start before the pose build reports no family")
	var body := _presentation(parts)
	check_same(body._mare, data.mare, "the presentation writes the act's stable body")
	check_same(body._face.body, data.mare, "the face is bound to the stable body")
	check_same(body._kiss.body, data.mare, "the kiss is bound to the stable body")
	check_same(body._reactions.body, data.mare, "the reaction surfaces are bound to the stable body")
	check(body._face.clock.is_valid(), "the face reads the act's processed clock")
	check(not parts.body_session.kiss_shown(), "the kiss shown latch starts clear")
	_drop_act(act)
