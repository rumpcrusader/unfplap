extends "res://mods/unfplap/tests/support/suite.gd"
## The Act node's lifetime: Start runs on `_ready`, one state change per physics step, a lost body
## ends it with the right reason, `_exit_tree` is the one lock release, and a body swap re-binds
## without resetting the state.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_node.gd

const ACT := preload("res://mods/unfplap/act/node.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")

const MARE_ID := "node_mare"


## The roster's two predicates and the live body, scripted for the swap and the loss.
class StubMares extends MARES:
	var current: Node3D = null
	var swap_to: Node3D = null

	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func available(pony: Node) -> bool:
		return is_instance_valid(pony)

	func body(_id: String) -> Node3D:
		return swap_to if is_instance_valid(swap_to) else current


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

	func enter(_ctx: T.Context) -> void:
		pass

	func present(_dt: float, _ctx: T.Context) -> void:
		pass

	func update(_dt: float, _ctx: T.Context) -> T.State:
		return null

	func exit(_ctx: T.Context) -> void:
		pass


## A state that counts how often it is entered and hands the next step a fresh one.
class Counter extends T.State:
	static var enters := 0

	func name() -> String:
		return "Counter"

	func enter(_ctx: T.Context) -> void:
		enters += 1

	func present(_dt: float, _ctx: T.Context) -> void:
		pass

	func update(_dt: float, _ctx: T.Context) -> T.State:
		return Counter.new()

	func exit(_ctx: T.Context) -> void:
		pass


## The entry's factory stand-in: it builds the Act with the lock the request came through.
class Harness extends RefCounted:
	var lock: LOCK
	var mares: MARES
	var history: HISTORY
	var hud: HUD
	var dialogue: DIALOGUE
	var builds := 0

	func build(request: Types.ActStartRequest) -> Node:
		builds += 1
		return ACT.new(request, lock, mares, history, hud, dialogue, null, null, null)


## Anon's body under the player rig: it carries the desktop driver the Act's facts answer.
class FakeAnon extends Node3D:
	var desktop_pose_driver: Node = null


## The mare body the speech stop reads: the base game's speaking flag and its one stop verb.
class FakeMare extends Node3D:
	var speaking := false

	func is_speaking() -> bool:
		return speaking

	func stop_speaking() -> void:
		speaking = false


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


## The anatomy handle the kiss and smack reaction reaches: it counts its one verb, and records the
## viseme and mouth hold the oral edge owns.
class FakeAct extends ANATOMY_CORE.ActPresentation:
	var reacts := 0
	var visemes: Array[String] = []
	var holds := 0

	func _init() -> void:
		super(null, null, ANATOMY_CORE.PoseView.new(), Callable(), Callable())

	func react() -> void:
		reacts += 1

	func set_mouth_viseme(letter: String) -> void:
		visemes.append(letter)

	func hold_mouth() -> void:
		holds += 1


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
	_check_pose_driver()
	_check_presentation_bindings()
	_check_host_bindings()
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


func _request() -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = _mares.current
	request.mare_id = MARE_ID
	request.pose = CATALOG.MISSIONARY
	request.source = "bed_side"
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
	act.started.connect(func(pony: Node3D) -> void: announced.append(pony))
	root.add_child(act)
	check_eq(act.context().live.state, "Start", "the Act publishes the start on ready")
	check_eq(str(act._state.name()), "Start", "the first state is Start")
	check_eq(_harness.builds, 1, "one act is built per press")
	check_empty(announced, "a start held in Start announces nothing")
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "a failed start jumps once to Finish")
	check(not act.context().done, "the state enters on this step and finishes on the next")
	check_empty(announced, "an aborted start announces nothing")
	act._physics_process(0.016)
	check(act.context().done, "the aborted act is done")
	check(act.is_queued_for_deletion(), "a done act frees itself")
	_drop_act(act)
	check(not is_instance_valid(act), "a dropped act is gone")
	check(not _lock.locked(), "the dropped act released the lock")
	_mare = _ensure_mare()


## The published snapshot follows the running state's own name, not just the pose and the clock.
func _check_state_fact() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var ctx: T.Context = act.context()
	check_eq(ctx.live.state, "Start", "the snapshot carries the start name")
	act._state = Counter.new()
	act._physics_process(0.016)
	check_eq(ctx.live.state, "Counter", "the snapshot follows the state name")
	check(not ctx.live.climax, "a state without a climax phase reports none")
	act._state = NamedState.new("Progress")
	ctx.climax = true
	act._physics_process(0.016)
	check_eq(ctx.live.state, "Progress", "the live state keeps its own name")
	check(ctx.live.climax, "the snapshot carries the climax phase")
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
	check(act.context().done, "the exit ran the one teardown")
	_drop_act(act)


## A body that vanished before Progress ends the act as ABORTED and writes no history.
func _check_lost_body_at_start() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	_detach_body()
	var commits := _history.commits
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "a lost body at the start is an abort")
	check(act.context().done, "a lost body runs the teardown at once")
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
	check_eq(act.context().metrics.ending, Types.FinishReason.EARLY,
		"the metrics carry the early end")
	check(act.context().done, "the early end runs the teardown")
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
	check_eq(act.context().metrics.ending, Types.FinishReason.ABORTED,
		"a world-less exit stays ungraded")
	check_eq(_history.commits, commits, "a world-less exit writes no history")
	_drop_act(act)
	WORLD.bind_player(_player)


## A different live body re-binds every handle and keeps the pending state.
func _check_body_swap() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var before: T.Context = act.context()
	var swap := _new_mare()
	_mares.swap_to = swap
	act._physics_process(0.016)
	check_same(act.context(), before, "the act keeps its one context")
	check_same(act.context().mare, swap, "the act re-points at the new body")
	check(not act.context().suspended, "the act is not left suspended after the re-bind")
	check_eq(act.context().live.state, "Start", "the re-bind does not reset the state")
	check_eq(str(act._state.name()), "Start", "the state survives the body swap")
	act._physics_process(0.016)
	check_eq(str(act._state.name()), "Finish(ABORTED)", "the pending start still ends the act")
	_drop_act(act)
	swap.free()
	_mare = _ensure_mare()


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
		var ctx: T.Context = act.context()
		ctx.hold = HOLD.new(_player)
		ctx.hold.lock_player()
		check(player.controls_locked, "the act holds his controls while it lives")
		root.remove_child(act)
		check_eq(player.controls_locked, was_locked, "the aborted exit restores the game's value")
		check(str(act._state.name()) == "Finish(ABORTED)", "the removal ran the abort teardown")
		_drop_act(act)
	player.controls_locked = false


## The Act binds the player's live desktop driver on its facts, which is what the standing hands and
## the thrust wrapper install on. A bed act still builds the part and reads its act body instead.
func _check_pose_driver() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var ctx: T.Context = act.context()
	check(ctx.host.pose_driver() == _driver, "the Act binds the player's pose driver")
	check(ctx.anatomy_stage != null, "the Act builds its anatomy part")
	_drop_act(act)


## The bed view and the kiss lean read the parts the Act owns, and a kiss or a smack makes the live
## anatomy handle react once.
func _check_presentation_bindings() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var ctx: T.Context = act.context()
	check(ctx.host.missionary_anon.is_valid(), "the Act binds his act body for the bed view")
	check(ctx.host.missionary_body() != null, "the bed view reads the pose part's act body")
	check(ctx.host.missionary_face_point.is_valid(),
		"the Act binds her face point for the kiss lean")
	var face: Variant = ctx.host.missionary_face_point.call()
	check(face == Vector3.INF, "a start without a skeleton answers an infinite face point")
	var anatomy := FakeAct.new()
	ctx.anatomy_act = anatomy
	ctx.host.touch("kiss")
	check_eq(anatomy.reacts, 1, "a kiss makes the anatomy react")
	ctx.host.touch("smack")
	check_eq(anatomy.reacts, 2, "a smack makes the anatomy react")
	ctx.host.touch("caress")
	check_eq(anatomy.reacts, 2, "a caress leaves the anatomy alone")
	ctx.anatomy_act = null
	ctx.host.touch("kiss")
	check_eq(anatomy.reacts, 2, "a kiss without an anatomy handle is a no-op")
	_drop_act(act)


## The Host seams the presentation reads are bound on the live composition: the auto panel, the
## shared Beat holds, the mod gate, the authored viseme, the face clock and the close caress.
func _check_host_bindings() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var ctx: T.Context = act.context()
	check(ctx.host.auto_panel_open.is_valid(), "the Act binds the input's auto panel state")
	check(ctx.host.hold_excitement.is_valid() and ctx.host.release_excitement.is_valid(),
		"the Act binds the shared Beat holds")
	check(ctx.host.mod_enabled.is_valid(), "the Act binds the world's mod gate")
	check(ctx.host.on_act_started.is_valid(), "the Act binds the start announcement")
	var announced: Array = []
	act.started.connect(func(pony: Node3D) -> void: announced.append(pony))
	ctx.host.announce_started(_mare)
	check_eq(announced, [_mare], "the start announcement reaches the entry once")
	ctx.host.announce_started(_mare)
	check_eq(announced, [_mare, _mare], "each announcement forwards its own pony")
	check(ctx.host.set_mouth_viseme.is_valid(), "the Act binds the authored viseme write")
	var anatomy := FakeAct.new()
	ctx.anatomy_act = anatomy
	ctx.host.set_mouth_viseme.call("D")
	check_eq(anatomy.visemes, ["D"], "the authored viseme reaches the anatomy provider")
	ctx.host.set_mouth_viseme.call("")
	check_eq(anatomy.visemes, ["D", ""], "the empty viseme releases the mouth")
	var mare := _mare as FakeMare
	mare.speaking = true
	ctx.host.speech_stop.call()
	check_eq(_dialogue.stopped, 1, "the oral edge stops the shared director turn")
	check(not mare.speaking, "the oral edge stops her own voice")
	check_eq(anatomy.holds, 1, "the oral edge re-asserts her mouth shape")
	ctx.anatomy_act = null
	check(ctx.face.clock.is_valid(), "the face reads the act's processed clock")
	check(ctx.afterglow.caress_active.is_valid(), "the close window reads the hands' caress state")
	_drop_act(act)
