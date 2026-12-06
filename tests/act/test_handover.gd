extends "res://mods/unfplap/tests/support/suite.gd"
## The body-change part without a scene: the watcher's one action per tick, the ordered release and
## resume seams, the watchdog and the failed swap, the provider's next-body adoption, and the
## once-per-act form offer and reveal against a fake provider.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_handover.gd

const HANDOVER := preload("res://mods/unfplap/act/handover.gd")
const BODY := preload("res://mods/unfplap/act/body/handle.gd")
const PLAYER_BODY := preload("res://mods/unfplap/act/body/player_body.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_OPS := preload("res://mods/unfplap/act/body/ops.gd")
const HT := preload("res://mods/unfplap/act/handover/types.gd")
const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const BODY_CHANGE_POLICY := preload("res://mods/unfplap/shared/body_change_policy.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const BODY_CHANGE_SOURCE := preload("res://mods/unfplap/body_change/source.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const MARE_ID := "handover_mare"
const EVENT_ID := "act_handover"


## The act's six hooks, recorded so the release and resume order is one assert.
class FakeHooks extends HT.Hooks:
	var calls: Array[String] = []
	var adoptable: Node = null
	var adopt_result := false

	func release_carry() -> bool:
		calls.append("release_carry")
		return false

	func remember_auto() -> void:
		calls.append("remember_auto")

	func resume_auto() -> void:
		calls.append("resume_auto")

	func sync_hud() -> void:
		calls.append("sync_hud")

	func adopt_pending_body(body: Node) -> bool:
		calls.append("adopt_pending_body")
		adoptable = body
		return adopt_result

	func open_vr() -> void:
		calls.append("open_vr")


## The body part behind the session, recorded so the claim order is one assert.
class FakeOps extends BODY_OPS:
	var calls: Array[String] = []
	var suspend_ok := true
	var resume_ok := true

	func prepare(_climax_seconds: float) -> bool:
		calls.append("prepare")
		return true

	func enter() -> void:
		calls.append("enter")

	func suspend() -> bool:
		calls.append("suspend")
		return suspend_ok

	func resume(_form: BodyForm.BodyForm) -> bool:
		calls.append("resume")
		return resume_ok

	func refresh(_form: BodyForm.BodyForm, _previous_scale: float) -> void:
		calls.append("refresh")

	func release_parts() -> void:
		calls.append("release_parts")

	func release_end() -> void:
		calls.append("release_end")

	func release_graph() -> void:
		calls.append("release_graph")


## The typed provider behind a change: its own pack state, presented form and form policy.
class FakeSource extends BODY_CHANGE_SOURCE:
	var active := true
	var changing := false
	var shape := ""
	var named := ""
	var note := ""
	var asks := false
	var own: BODY_CHANGE_POLICY = null

	func is_active() -> bool:
		return active

	func change_in_progress() -> bool:
		return changing

	func presented_form_id(_body: Node3D) -> String:
		return shape

	func asks_form_change(_text: String) -> bool:
		return asks

	func named_form(_text: String) -> String:
		return named

	func named_form_note(_text: String) -> String:
		return note

	func policy() -> BODY_CHANGE_POLICY:
		return own


## The offer/reveal policy, scripted per case and counting the calls the part makes.
class FakePolicy extends BODY_CHANGE_POLICY:
	var offer := true
	var prompt := "She could wear another shape."
	var reveals := 0
	var accepts := 0
	var events: Array[int] = []
	var heat := 0.0
	var cue := ""
	var peak := 0.0
	var memory := ""

	func should_offer(_context: BODY_CHANGE_POLICY.BodyChangeActContext) -> bool:
		return offer

	func offer_prompt() -> String:
		return prompt

	func on_reveal(_context: BODY_CHANGE_POLICY.BodyChangeActContext) \
			-> BODY_CHANGE_POLICY.BodyChangeEffects:
		reveals += 1
		return _effects()

	func on_offer_accepted(_context: BODY_CHANGE_POLICY.BodyChangeActContext) \
			-> BODY_CHANGE_POLICY.BodyChangeEffects:
		accepts += 1
		return _effects()

	func on_act_event(event: BODY_CHANGE_POLICY.ActEvent,
			_context: BODY_CHANGE_POLICY.BodyChangeActContext) -> void:
		events.append(int(event))

	func _effects() -> BODY_CHANGE_POLICY.BodyChangeEffects:
		var out := BODY_CHANGE_POLICY.BodyChangeEffects.new()
		out.heat = heat
		out.cue = cue
		out.peak = peak
		out.memory_kind = memory
		return out


## The world service the part reads through: one provider, one live change, the form store.
class FakeService extends BODY_CHANGE_SERVICE:
	var source: FakeSource = null
	var live: BODY_CHANGE = null
	var form: BODY_FORM.BodyForm = null
	var requested_form := ""
	var requested_origin := -1
	var requested_own := false
	var accept := true

	func source_for(_body: Node3D) -> BODY_CHANGE_SOURCE:
		return source

	func policy_for(_body: Node3D) -> BODY_CHANGE_POLICY:
		if source == null:
			return null
		return source.policy()

	func active_change_for(_body: Node3D) -> BODY_CHANGE:
		return live

	func form_for(_body: Node3D) -> BODY_FORM.BodyForm:
		return form

	func request_form(_body: Node3D, form_id: String, origin: BODY_CHANGE.Origin) -> bool:
		requested_form = form_id
		requested_origin = int(origin)
		return accept

	func request_own_form(_body: Node3D, origin: BODY_CHANGE.Origin) -> bool:
		requested_own = true
		requested_origin = int(origin)
		return accept


## The act's line channel: the offer prompt and the note the part writes.
class FakeDialogue extends DIALOGUE:
	var reactions: Array[int] = []
	var keys: Array[String] = []

	func _init() -> void:
		pass

	func reaction_line(reaction: int, _event_id: String, _fallback: String,
			_valid: DIALOGUE.Validity) -> String:
		reactions.append(reaction)
		return "reaction_%d" % reactions.size()

	func note_reaction(key: String, _cue_text: String, _until: float) -> void:
		keys.append(key)


## The game's talk turn: one new turn carries one player line.
class FakeDirector extends Node:
	var _turn_id := 0
	var _player_text := ""


## History's reveal impression and peak, recorded instead of stored.
class StubHistory extends HISTORY:
	var impressions: Array = []
	var peaks: Array = []

	func _init() -> void:
		pass

	func commit(impression: HISTORY.Impression) -> void:
		impressions.append(impression)

	func record_peak(peak: HISTORY.Peak) -> void:
		peaks.append(peak)

	func form_reveal_impression(id: String, event_id: String) -> HISTORY.Impression:
		var out := HISTORY.Impression.new()
		out.id = id
		out.event_id = event_id
		return out

	func form_reveal_peak(id: String, event_id: String, score: float) -> HISTORY.Peak:
		var out := HISTORY.Peak.new()
		out.id = id
		out.event_id = event_id
		out.score = score
		return out


var _world: Node
var _pony: Node3D
var _new_pony: Node3D
var _source: FakeSource
var _policy: FakePolicy
var _service: FakeService
var _dialogue: FakeDialogue
var _director: FakeDirector
var _history: StubHistory
var _reads: HT.Reads
var _ops: FakeOps
var _hooks: FakeHooks
var _session: SESSION
var _part: HANDOVER
var _faces: Array[float] = []
var _heats: Array[float] = []
var _cues: Array[String] = []
var _statuses: Array[String] = []
var _talk_lines: Array[String] = []


func before() -> void:
	_world = Node.new()
	_world.name = "HandoverSuiteWorld"
	_pony = Node3D.new()
	_pony.name = "HandoverMare"
	_new_pony = Node3D.new()
	_new_pony.name = "HandoverNewMare"
	_source = FakeSource.new()
	_policy = FakePolicy.new()
	_service = FakeService.new()
	_dialogue = FakeDialogue.new()
	_director = FakeDirector.new()
	_history = StubHistory.new()
	for node: Node in [_world, _pony, _new_pony, _source, _service, _dialogue, _director,
			_history]:
		root.add_child(node)
	WORLD.bind_world(_world)


func teardown() -> void:
	if _part != null:
		_part.release_graph()
		_part = null
	WORLD.unbind()
	for node: Node in [_director, _dialogue, _history, _service, _source, _new_pony, _pony,
			_world]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_suspend()
	_check_resume()
	_check_failed_suspend()
	_check_refused_resume()
	_check_watchdog()
	_check_roster_adoption()
	_check_roster_failed_suspend()
	_check_prepare_adoption()
	_check_next_body_adoption()
	_check_fail()
	_check_end_restore()
	_check_form_offer()
	_check_named_form()
	_check_talk_score()
	_check_reveal()
	_check_offer_accepted()
	_check_no_provider()
	_check_release_graph()
	if failures == 0:
		print("HANDOVER_PASS")
	finish()


## One fresh reads/swap pair per case; the shared provider nodes are reset too.
func _fixture() -> HANDOVER:
	_reads = HT.Reads.new()
	_reads.mare_id = MARE_ID
	_reads.event_id = EVENT_ID
	_faces.clear()
	_heats.clear()
	_cues.clear()
	_statuses.clear()
	_reads.set_face = func(value: float) -> void: _faces.append(value)
	_reads.add_heat = func(value: float) -> void: _heats.append(value)
	_reads.set_cue = func(value: String) -> void: _cues.append(value)
	_reads.set_status = func(value: String) -> void: _statuses.append(value)
	_source.active = true
	_source.changing = false
	_source.shape = ""
	_source.named = ""
	_source.note = ""
	_source.asks = false
	_source.own = _policy
	_policy.offer = true
	_policy.prompt = "She could wear another shape."
	_policy.reveals = 0
	_policy.accepts = 0
	_policy.events.clear()
	_policy.heat = 0.0
	_policy.cue = ""
	_policy.peak = 0.0
	_policy.memory = ""
	_service.source = _source
	_service.live = null
	_service.form = null
	_service.requested_form = ""
	_service.requested_origin = -1
	_service.requested_own = false
	_service.accept = true
	_dialogue.reactions.clear()
	_dialogue.keys.clear()
	_history.impressions.clear()
	_history.peaks.clear()
	_ops = FakeOps.new()
	_hooks = FakeHooks.new()
	var body := BODY.new(_pony, MARE_ID, BODY_FORM.default_form(_pony))
	var player := PLAYER_BODY.new()
	_session = SESSION.new(body, player, _ops)
	_part = HANDOVER.new(_reads, _session, _hooks, _history, _service)
	return _part


func _change(previous: Node3D, target: String, origin := BODY_CHANGE.Origin.PROVIDER) \
		-> BODY_CHANGE:
	var change := BODY_CHANGE.new()
	change.source = _source
	change.origin = origin
	change.previous_body = previous
	change.target_form_id = target
	return change


## A provider reports a change on her live body: the watcher suspends once, the auto stroke stops
## before the claims go and the session runs the one release plan.
func _check_suspend() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.pony = _pony
	_reads.pose_id = "missionary"
	_reads.depth = 0.4
	_reads.climaxes = 1
	var change := _change(_pony, "shape_a")
	_source.changing = true
	_service.live = change
	check_eq(part.tick(0.01), HT.Action.SUSPEND, "a live change suspends the act")
	check_same(part.candidate, change, "the watcher hands the change to the Act")
	check(part.release(change), "the watched change is released once")
	check_eq(_hooks.calls, ["remember_auto"], "the release stops the auto stroke before the claims")
	check_eq(_ops.calls, ["suspend"], "the session runs the one release plan")
	check(part.suspended, "the part is suspended after the release")
	check_same(part.change, change, "the release keeps the change record")
	check_eq(part.pose, "missionary", "the release keeps the live pose id")
	check(not part.release(change), "a second release applies nothing")
	check_eq(part.tick(0.01), HT.Action.NONE, "a still-changing swap waits")


## The new body arrives and presents the requested shape: the session retargets once, rebuilds and
## reports the form settled, and the Act's HUD/auto/VR hooks follow.
func _check_resume() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.pony = _pony
	_reads.pose_id = "missionary"
	var change := _change(_pony, "shape_a")
	_source.changing = true
	_service.live = change
	check_eq(part.tick(0.01), HT.Action.SUSPEND, "the fixture suspends first")
	check(part.release(change), "the fixture releases the old body")
	part.adopt(_new_pony)
	_reads.pony = _new_pony
	_source.shape = "shape_a"
	_source.changing = false
	check_eq(part.tick(0.01), HT.Action.RESUME, "the adopted body is ready to resume")
	_hooks.calls.clear()
	_ops.calls.clear()
	check(part.resume(), "the resume applies")
	check_eq(_ops.calls, ["resume"], "the session retargets and rebuilds once")
	check_eq(_hooks.calls, ["sync_hud", "resume_auto", "open_vr"],
		"the Act's HUD, auto and VR hooks run after the claims")
	check(not part.suspended, "a resumed part is live again")
	check_null(part.change, "the resume drops the change record")
	check_eq(_policy.events, [BODY_CHANGE_POLICY.ActEvent.FORM_SETTLED],
		"the resumed form is reported settled once")
	check_same(_session.mare().node(), _new_pony, "the session retargets the handle once")


## A failed release plan is remembered, and the next watcher tick sends the act to its one exit
## instead of resuming half-released parts.
func _check_failed_suspend() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.pony = _pony
	var change := _change(_pony, "shape_a")
	_source.changing = true
	_service.live = change
	_ops.suspend_ok = false
	check(part.release(change), "a failed release plan still reports the release ran")
	check(part.suspend_failed, "the part remembers the failed plan")
	check(part.suspended, "the release record stays suspended for the one exit")
	check_eq(_hooks.calls, ["remember_auto", "resume_auto"],
		"a failed plan gives the auto stroke back")
	check_eq(part.tick(0.01), HT.Action.FAIL, "the failed suspend fails the change")
	part.abort()
	check(not part.suspend_failed, "the one exit clears the remembered plan")
	check(not part.suspended, "the one exit clears the release record")


## A resume whose rebuild is refused ends the change; the session stays suspended for the exit.
func _check_refused_resume() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.pony = _pony
	var change := _change(_pony, "")
	_source.changing = true
	check(part.release(change), "the fixture releases the old body")
	_ops.resume_ok = false
	check(not part.resume(), "a refused rebuild ends the resume")
	check(not part.suspended, "the refused resume clears the handover's suspension")


## A swap still in progress waits, and a change whose body survives the watchdog resumes anyway.
func _check_watchdog() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.pony = _pony
	var change := _change(_pony, "")
	_source.changing = true
	check(part.release(change), "the fixture releases the old body")
	check_eq(part.tick(0.1), HT.Action.NONE, "a changing swap before the watchdog waits")
	check_eq(part.tick(HANDOVER.BODY_SWAP_WATCHDOG_S), HT.Action.RESUME,
		"the watchdog resumes on a body that survived")
	check(part.resume(), "the watchdog resume applies")
	check(not part.suspended, "the watchdog resume clears the suspension")


## The roster fallback is Handover policy: a body with no provider record still releases and
## retargets through the session instead of a second Act bind.
func _check_roster_adoption() -> void:
	var part := _fixture()
	check(_session.prepare_act(5.0), "the fixture session builds its pose")
	_ops.calls.clear()
	_reads.live = true
	_reads.pony = _pony
	check(part.adopt_roster_body(_new_pony), "a roster replacement is adopted")
	check_eq(_hooks.calls, ["remember_auto", "sync_hud", "resume_auto", "open_vr"],
		"the roster adoption runs the same hooks after the claims")
	check_eq(_ops.calls, ["suspend", "resume"], "the roster adoption runs the release and resume")
	check_same(_session.mare().node(), _new_pony, "the roster adoption retargets the handle")


## A roster adoption whose release plan fails records the failure and runs no resume; the next tick
## is the Act's one exit, not a live retarget.
func _check_roster_failed_suspend() -> void:
	var part := _fixture()
	check(_session.prepare_act(5.0), "the failed-roster fixture prepares")
	_ops.calls.clear()
	_hooks.calls.clear()
	_ops.suspend_ok = false
	check(part.adopt_roster_body(_new_pony), "the roster adoption reports the release ran")
	check(part.suspend_failed, "the roster adoption remembers the failed plan")
	check_eq(_ops.calls, ["suspend"], "the failed roster adoption runs no resume")
	check_eq(_hooks.calls, ["remember_auto", "resume_auto"],
		"the failed plan gives the auto stroke back")
	check_same(_session.mare().node(), _pony, "the failed roster adoption keeps the old body")
	check_eq(part.tick(0.01), HT.Action.FAIL, "the failed roster adoption fails the change")
	part.abort()
	check(not part.suspend_failed, "the one exit clears the remembered failure")


## The graph break nulls every reference the part owns, so a finished act keeps none of the scene.
func _check_release_graph() -> void:
	var part := _fixture()
	var change := _change(_pony, "")
	part.begin(change)
	part.release_graph()
	check_null(part.body, "the graph break drops the session")
	check_null(part.hooks, "the graph break drops the Act hooks")
	check_null(part.change, "the graph break drops the change record")
	check_null(part.new_pony, "the graph break drops the pending body")
	check_null(part.reads, "the graph break drops the read record")
	check_null(part.history, "the graph break drops the history")
	check_null(part.body_change, "the graph break drops the form service")


## A body that changes before Start prepared has no pose to release: the handle binds and the
## Act's HUD notes the form; Start still builds the pose on the replacement.
func _check_prepare_adoption() -> void:
	var part := _fixture()
	check(not _session._is_live(), "the fixture session has not prepared")
	check(part.adopt_roster_body(_new_pony), "a pre-prepare replacement is adopted")
	check_same(_session.mare().node(), _new_pony, "the handle retargets without a pose rebuild")
	check_empty(_ops.calls, "a pre-prepare adoption runs no release plan")
	check_eq(_hooks.calls, ["sync_hud"], "a pre-prepare adoption still syncs the HUD")


## A reported next body is offered to the Act's roster check; a rejected one leaves the act on the
## body that survived.
func _check_next_body_adoption() -> void:
	var part := _fixture()
	_reads.pony = _pony
	var change := _change(_pony, "")
	change.next_body = _new_pony
	part.begin(change)
	_source.changing = false
	_hooks.adopt_result = true
	check_eq(part.tick(HANDOVER.BODY_SWAP_ADOPT_GRACE_S + 0.1), HT.Action.NONE,
		"a reported next body keeps the act suspended")
	check_same(_hooks.adoptable, _new_pony, "the part hands the reported body to the Act")
	check(part.suspended, "the pending body does not resume on the old one")
	_hooks.adopt_result = false
	check_eq(part.tick(0.1), HT.Action.RESUME,
		"a reported body the roster rejects resumes on the surviving one")


## A source that stops without a body fails with its own reason; the watchdog's own expiry names
## itself.
func _check_fail() -> void:
	var part := _fixture()
	_reads.pony = null
	part.begin(_change(null, ""))
	_source.changing = false
	check_eq(part.tick(0.1), HT.Action.FAIL,
		"a source that stops without a body fails the swap")
	check_eq(part.fail_reason, "the source stopped without a new body",
		"the failure names the stopped source")
	check(not part.suspended, "the failure clears the suspension")
	check_null(part.change, "the failure drops the change record")

	part = _fixture()
	_reads.pony = null
	part.begin(_change(null, ""))
	_source.changing = true
	check_eq(part.tick(HANDOVER.BODY_SWAP_WATCHDOG_S), HT.Action.FAIL,
		"the watchdog fails a swap with no body")
	check_eq(part.fail_reason, "watchdog expired with no body",
		"the failure names the watchdog")


## A change started while the act restores ends through the one exit instead of stranding it.
func _check_end_restore() -> void:
	var part := _fixture()
	_reads.restoring = true
	_reads.pony = _pony
	_source.changing = true
	_service.live = _change(_pony, "shape_a")
	check_eq(part.tick(0.016), HT.Action.END_RESTORE,
		"a change during the restore ends through the one exit")
	_service.live = null
	check_eq(part.tick(0.016), HT.Action.NONE, "a quiet restore ticks nothing")


## One offer per act: the provider's policy asks, its prompt goes to the line channel, and a
## repeated tick spends nothing more.
func _check_form_offer() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_reads.dialogue = _dialogue
	_source.own = _policy
	part.offer_tick()
	check(part.offer_done, "the offer is marked spent after one ask")
	check(part.offer_pending, "the offer waits for the player's line")
	check_eq(_dialogue.reactions, [HISTORY.Reaction.FORM_OFFER],
		"the offer writes the form-offer reaction once")
	check_eq(_dialogue.keys, ["reaction_1"], "the offer notes the line it queued")
	part.offer_tick()
	check_eq(_dialogue.reactions.size(), 1, "a second tick offers nothing")


## A player line that names a shape asks the provider through the act's one request path; a refusal
## keeps the offer standing.
func _check_named_form() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_reads.dialogue = _dialogue
	_source.named = "shape_b"
	part.offer_tick()
	_director._turn_id = 1
	_director._player_text = "wear the blue shape"
	part.player_line_tick(_director)
	check_eq(_service.requested_form, "shape_b", "the named shape reaches the provider")
	check_eq(_service.requested_origin, BODY_CHANGE.Origin.PLAYER,
		"the player's ask keeps its origin")
	check(not part.offer_pending, "a successful ask spends the offer")

	part = _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_reads.dialogue = _dialogue
	_source.named = "shape_c"
	_service.accept = false
	part.offer_tick()
	_director._turn_id = 1
	_director._player_text = "wear the red shape"
	part.player_line_tick(_director)
	check_eq(_service.requested_form, "shape_c", "the refused shape still reached the provider")
	check(part.offer_pending, "a refused ask keeps the offer standing")


## One finished player turn feeds the readiness meter's talk scoring, once per line and only for
## the turn's own text.
func _check_talk_score() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_talk_lines.clear()
	_reads.score_talk = func(text: String) -> void: _talk_lines.append(text)
	_director._turn_id = 1
	_director._player_text = "you look lovely"
	part.player_line_tick(_director)
	_director._player_text = "still lovely"
	part.player_line_tick(_director)
	check_eq(_talk_lines.size(), 1, "one player turn scores one line")
	_director._turn_id = 2
	part.player_line_tick(_director)
	check_eq(_talk_lines.size(), 2, "a fresh turn scores its line")
	check_eq(_talk_lines[1], "still lovely", "the score reads the player's words")
	_director._player_text = "   "
	_director._turn_id = 3
	part.player_line_tick(_director)
	check_eq(_talk_lines.size(), 2, "an empty turn scores nothing")


## The reveal: the player asks to see her own form, and the once-per-act resume commits the
## provider's effects through the face, the cue, the heat and the history.
func _check_reveal() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_reads.dialogue = _dialogue
	_source.own = _policy
	_source.shape = "borrowed"
	_source.asks = true
	_policy.offer = false
	_policy.heat = 5.0
	_policy.cue = "flush"
	_policy.peak = 0.7
	_policy.memory = HANDOVER.FORM_REVEAL_MEMORY
	_director._turn_id = 1
	_director._player_text = "show me the real you"
	part.player_line_tick(_director)
	check(_service.requested_own, "the ask requests her own form")
	check_eq(_service.requested_origin, BODY_CHANGE.Origin.PLAYER,
		"the reveal ask is the player's")
	var change := _change(_pony, "", BODY_CHANGE.Origin.PLAYER)
	_source.shape = ""
	part.complete_resume(change, true, true)
	check(part.reveal_done, "the reveal is marked used")
	check_eq(_policy.reveals, 1, "the provider's reveal policy runs once")
	check_eq(_policy.events, [BODY_CHANGE_POLICY.ActEvent.REVEALED],
		"the reveal milestone reaches the provider")
	check_eq(_faces, [0.85], "the reveal writes her face once")
	check_eq(_heats, [5.0], "the reveal adds the provider's heat")
	check_eq(_cues, ["flush"], "the reveal writes the provider's cue")
	check_eq(_history.impressions.size(), 1, "the reveal commits one impression")
	check_eq(_history.peaks.size(), 1, "the reveal records one peak")
	part.complete_resume(change, true, true)
	check_eq(_policy.reveals, 1, "a second resume reveals nothing")


## A player-named shape accepted on resume spends the offer and fires the accepted milestone.
func _check_offer_accepted() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_source.own = _policy
	_source.shape = "shape_b"
	part.offer_pending = true
	var change := _change(_pony, "shape_b", BODY_CHANGE.Origin.PLAYER)
	part.complete_resume(change, true, true)
	check_eq(_policy.accepts, 1, "an accepted named shape runs the offer policy once")
	check_eq(_policy.events, [BODY_CHANGE_POLICY.ActEvent.OFFER_ACCEPTED],
		"the accepted offer reaches the provider")
	check(not part.offer_pending, "the accepted shape spends the offer")


## No provider: the offer is spent for the act, a request is refused, and the form falls back to
## the identity's own typed default.
func _check_no_provider() -> void:
	var part := _fixture()
	_reads.live = true
	_reads.active = true
	_reads.pony = _pony
	_reads.dialogue = _dialogue
	part.body_change = null
	part.offer_tick()
	check(part.offer_done, "a pony with no provider stops asking for an offer")
	check_empty(_dialogue.reactions, "a lost provider writes no line")
	var answer := part.request(false, "shape_a", true)
	check(not answer.ok, "a request without a provider is refused")
	check_eq(answer.reason, "no shape-changing source", "the refusal names the lost source")
	check(part.form() != null and part.form().is_own(), "the form falls back to her own body")
