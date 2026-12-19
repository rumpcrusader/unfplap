extends "res://mods/unfplap/tests/support/suite.gd"
## The dialogue service's two director reads: the mare the game's own conversation targets and the
## player's next line, which only that mare's read takes.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/dialogue/test_dialogue.gd

const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const ACT_LIVE := preload("res://mods/unfplap/shared/act_live.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const LINE_QUEUE := preload("res://mods/unfplap/dialogue/private/line_queue.gd")

const DIRECTOR_GROUP := "conversation_director"


## The history facade as the act line channel reads it: only the current cue facts, so a stale
## method name on the private channel fails here instead of in a live act.
class FakeHistory extends HISTORY:
	func cue_facts(_id: String, _event_id: String) -> CueFacts:
		var facts := CueFacts.new()
		facts.friendship = "warm"
		facts.friendship_level = 2
		facts.love = "fond"
		facts.love_level = 2
		facts.mood = "quiet"
		return facts


## The game's director surface the dialogue bridges: turn ownership, the player's next line and the
## transcript signal.
class FakeDirector extends Node:
	signal transcript(text: String)
	signal reply(character_id: String, text: String)

	var state := "idle"
	var _player_text := ""
	var _held_text := ""
	var _current := ""
	var _turn_id := 0
	var floor := false
	var characters: Dictionary = {}
	var config: Variant = null
	var speech: Variant = null
	var player_approaches: Variant = null
	var group: Variant = null
	var interrupts := 0
	var busy_ids: Array[String] = []
	var queued: Array = []
	var cancelled: Array = []
	var accepts_queue := true
	var _authored_lines: Dictionary = {}
	var _authored_active := ""

	func interrupt() -> void:
		interrupts += 1

	func begin_player_greeting(_id: String, _context: String) -> bool:
		return true

	func queue_generated_intent(id: String, purpose: String, key: String, _valid: Callable,
			_finished: Callable, once := false, firm := false) -> bool:
		if not accepts_queue:
			return false
		queued.append({"id": id, "purpose": purpose, "key": key, "once": once, "firm": firm})
		_authored_lines[key] = {"started": false}
		return true

	func floor_held() -> bool:
		return floor

	func participant_busy(id: String) -> bool:
		busy_ids.append(id)
		return not _current.is_empty() and id == _current

	func cancel_authored_line(key: String) -> void:
		cancelled.append(key)
		_authored_lines.erase(key)

	func _now() -> float:
		return 42.0

	func _llm_section() -> Dictionary:
		return {}


## The world root the mares hang off; the game reads its `mares` property.
class FakeGame extends Node:
	var mares: Array = []
	var headset_view := false


class FakePlayer extends Node3D:
	pass


## One pony's body: her identity and the game's own conversation target.
class FakeMare extends Node3D:
	var identity: Dictionary = {}
	var conversation_target: Variant = null


var _game: FakeGame
var _player: FakePlayer
var _director: FakeDirector
var _far: FakeMare
var _near: FakeMare
var _dialogue: DIALOGUE


func before() -> void:
	_game = FakeGame.new()
	root.add_child(_game)
	_player = FakePlayer.new()
	root.add_child(_player)
	_near = _mare_node("near_mare", Vector3(2.0, 0.0, 0.0))
	_far = _mare_node("far_mare", Vector3(6.0, 0.0, 0.0))
	_game.mares = [_far, _near]
	_director = FakeDirector.new()
	_director.add_to_group(DIRECTOR_GROUP)
	root.add_child(_director)
	WORLD.bind_world(_game)
	WORLD.bind_player(_player)
	_dialogue = DIALOGUE.new()
	root.add_child(_dialogue)


func teardown() -> void:
	if is_instance_valid(_dialogue):
		if _dialogue.is_inside_tree():
			root.remove_child(_dialogue)
		_dialogue.free()
	WORLD.unbind()
	for node: Node in [_director, _near, _far, _player, _game]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_target()
	_check_line()
	_check_foreign()
	_check_stale()
	_check_act_reset()
	_check_act_clock()
	_check_stop_oral_turn()
	_check_act_note()
	_check_act_history()
	_check_conversation_surface()
	_check_authored_lines()
	_check_target_lost()
	_check_reason_open()
	if failures == 0:
		print("DIALOGUE_PASS")
	finish()


## The one call answers whether it can take a scope before a caller forms the payload: free or a
## waiting decision opens it, a call in flight leaves only that decision open.
func _check_reason_open() -> void:
	var scope := "reason:near_mare:1"
	check(_dialogue.reason_open(scope), "a free call opens the scope")
	check(not _dialogue.reason_open(""), "an empty scope is never open")
	_dialogue._reason_pending = true
	check(not _dialogue.reason_open(scope), "a call in flight closes another scope")
	var reply := DIALOGUE.Reply.new()
	_dialogue._reason_results[scope] = reply
	check(_dialogue.reason_open(scope), "a finished decision opens its own scope")
	_dialogue._reason_results.clear()
	_dialogue._reason_pending = false


## The game's own target decides which mare he is talking to, nearest first.
func _check_target() -> void:
	_near.conversation_target = _player
	_far.conversation_target = _player
	check_same(_dialogue.target_mare(), _near, "the nearest talking mare is the target")
	_near.conversation_target = null
	check_same(_dialogue.target_mare(), _far, "the other talking mare is the target")
	_far.conversation_target = null
	check_null(_dialogue.target_mare(), "no talking mare is no target")
	# The game binds his own body or one of its children, never a pony.
	var child := Node3D.new()
	_player.add_child(child)
	_far.conversation_target = child
	check_same(_dialogue.target_mare(), _far, "a child of his rig is him talking")
	_far.conversation_target = null
	_player.remove_child(child)
	child.free()


## His new line is hers to read once; nothing else takes it.
func _check_line() -> void:
	_near.conversation_target = _player
	_say("Come to bed with me.")
	check_eq(_dialogue.take_player_line(_near), "Come to bed with me.", "the target reads his line")
	check_eq(_dialogue.take_player_line(_near), "", "a second read is empty")


## Another pony reads nothing and leaves the line where it is.
func _check_foreign() -> void:
	_near.conversation_target = _player
	_say("Walk with me.")
	check_eq(_dialogue.take_player_line(_far), "", "another pony reads nothing")
	check_eq(_dialogue.take_player_line(null), "", "no pony reads nothing")
	check_eq(_dialogue.take_player_line(_near), "Walk with me.", "the line is still hers to take")


## A line with no live target is dropped instead of waiting for a later conversation.
func _check_stale() -> void:
	_near.conversation_target = null
	_far.conversation_target = null
	_say("Anyone there?")
	check_eq(_dialogue.take_player_line(_near), "", "a line said to nobody is not held")
	_near.conversation_target = _player
	_say("Stay with me.")
	_near.conversation_target = null
	check_eq(_dialogue.take_player_line(_near), "", "a line whose target is gone reads empty")
	_near.conversation_target = _player
	check_eq(_dialogue.take_player_line(_near), "", "the dropped line does not come back")


## An act binding its own line channel leaves the conversation read alone.
func _check_act_reset() -> void:
	_near.conversation_target = _player
	_say("Wait for me.")
	_dialogue.reset(0.0, 0.5)
	check_eq(_dialogue.take_player_line(_near), "Wait for me.", "an act line reset keeps his line")


## The live act note is a game prompt provider, not a stored world event: it names the pose for
## the act's pony only and disappears with the act.
func _check_act_note() -> void:
	var live := ACT_LIVE.new()
	live.state = "Progress"
	live.pony_id = "near_mare"
	var view := POSE_VIEW.new()
	view.id = CATALOG.MISSIONARY
	live.pose_view = view
	_dialogue.begin_act(live, 0.0, 0.5)
	var note: Node = _dialogue._act_note
	check(note != null and note.is_in_group("pony_prompt_notes"),
		"the act note joins the game's prompt-note group")
	check_eq(note.call("prompt_note", "near_mare"),
		"- You are on a bed with Anon, having sex; he is on top of you.",
		"the missionary act names Anon on top")
	check_eq(note.call("prompt_note", "far_mare"), "",
		"another pony reads no act note")
	view.id = CATALOG.BED_FACESIT
	check_eq(note.call("prompt_note", "near_mare"),
		"- You are on a bed with Anon, having sex; your hindquarters are on his face.",
		"the face-sit act names her seat on his face")
	view.id = CATALOG.COWGIRL
	check_eq(note.call("prompt_note", "near_mare"),
		"- You are on a bed with Anon, having sex; you are on top of him, riding him.",
		"the cowgirl act names her riding him")
	view.id = CATALOG.STANDING
	check_eq(note.call("prompt_note", "near_mare"), "",
		"a pose the note does not name adds no line")
	view.id = CATALOG.MISSIONARY
	live.state = "Afterglow"
	check_eq(note.call("prompt_note", "near_mare"), "",
		"the held afterglow drops the live pose note")
	live.state = "Progress"
	_dialogue.end_act("event")
	check_eq(note.call("prompt_note", "near_mare"), "",
		"the act end clears the live note")


## A bound act snapshot supplies the line channel's clock and director without host callables.
func _check_act_clock() -> void:
	var live := ACT_LIVE.new()
	live.state = "Progress"
	live.act_seconds = 12.5
	live.cue = "She likes that."
	_dialogue.begin_act(live, 10.0, 0.5)
	check(near(_dialogue._lines._now(), 12.5, 0.001),
		"the bound act snapshot supplies the processed clock")
	check(WORLD.director().present(), "the line channel reaches the bound director")
	_dialogue._lines.clear()


## The oral-turn guard converts the stable id before comparing it with the game director's own
## current spelling, and still leaves another mare's turn alone.
func _check_stop_oral_turn() -> void:
	_director.busy_ids.clear()
	_director.state = "speaking"
	_director._current = PONY_ID.game_id("fluttershy")
	_dialogue._lines.stop_oral_turn("fluttershy")
	check_eq(_director.interrupts, 1, "the game's spelling still names this mare's turn")
	check_eq(_director.busy_ids, [PONY_ID.game_id("fluttershy")],
		"the busy read asks the director in the game's spelling")
	check_eq(WORLD.director().turn_owner(), PONY_ID.game_id("fluttershy"),
		"the turn owner is read in the game's spelling")
	_director.busy_ids.clear()
	_director._current = PONY_ID.game_id("rarity")
	_dialogue._lines.stop_oral_turn("fluttershy")
	check_eq(_director.interrupts, 1, "another mare's turn is not interrupted")
	check_eq(_director.busy_ids, [PONY_ID.game_id("fluttershy")],
		"the guard still reads the target's game id")
	check_eq(WORLD.director().turn_owner(), PONY_ID.game_id("rarity"),
		"another turn owner is still read")
	_director.busy_ids.clear()
	_director.state = "idle"
	_director._current = ""


## The act line channel and the facade read the history's current `cue_facts`; a stale call name
## must not reach a live cue. The fake has no `cue_live`, so the old name would fail here.
func _check_act_history() -> void:
	var history := FakeHistory.new()
	_dialogue._history = history
	_dialogue._lines._history = history
	var facts := _dialogue.cue_facts("near_mare", "event")
	check_eq(facts.love, "fond", "the facade reads the current cue facts")
	var note := _dialogue.relationship_note("near_mare", "event")
	check(note.contains("love fond") and note.contains("friendship warm"),
		"the act line channel reads the current cue facts into the relationship note")
	var private_note := _dialogue._lines.relationship_note("near_mare", "event")
	check_eq(private_note, note, "the private channel and the facade agree on the note")
	_dialogue._lines.clear()
	_dialogue._history = null
	history.free()


## The conversation bridge uses the director view's public signals and private-field adapters: the
## transcript and reply connections, the held-line floor gate and the turn baseline.
func _check_conversation_surface() -> void:
	_near.conversation_target = _player
	_director.floor = false
	_director._player_text = ""
	_director._held_text = ""
	_director.state = "idle"
	_dialogue.on_world(_game)
	check_eq(_director.transcript.get_connections().size(), 1,
		"the bridge connects once to the public transcript signal")
	var replies: Array[String] = []
	var on_reply := func(character_id: String, text: String) -> void:
		replies.append(character_id + ":" + text)
	check(WORLD.director().connect_reply(on_reply), "the director's reply signal connects")
	_director.reply.emit("charity", "hello")
	check_eq(replies, ["charity:hello"], "the reply reaches its listener")
	WORLD.director().disconnect_reply(on_reply)
	_director.reply.emit("charity", "ignored")
	check_eq(replies, ["charity:hello"], "a disconnected reply listener hears no more")

	_director.transcript.emit("  hello to near  ")
	check(_dialogue._conversation.player_reacted(), "the transcript marks the player's reaction")
	check_eq(_dialogue._conversation.last_player_text(), "hello to near",
		"the transcript carries the stripped line")
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "hello to near",
		"the signaled line is held for the addressed mare")
	check(not _dialogue._conversation.player_reacted(), "the collected line is spent")
	_dialogue.on_world_closed()
	check(_director.transcript.get_connections().is_empty(),
		"close disconnects the transcript signal")

	_dialogue.on_world(_game)
	check_eq(_director.transcript.get_connections().size(), 1, "re-entry connects the signal again")
	_director._player_text = ""
	_director._held_text = ""
	_director.floor = false
	_dialogue.on_world(_game)
	_director._held_text = "wait here"
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "", "held words are ignored while the floor is free")
	check(not _dialogue._conversation.player_reacted(), "a free floor hides held words")
	_director.floor = true
	check(_dialogue._conversation.player_reacted(), "a held line on a firm floor marks a reaction")
	check_eq(_dialogue._conversation.last_player_text(), "wait here",
		"the held words are the fallback player line")
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "wait here",
		"the held words are collected when the floor is held")
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "",
		"unchanged held words are suppressed after the baseline")
	_director._held_text = "  more words  "
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "more words",
		"changed held words are collected on the held floor")
	_director.floor = false
	_director._held_text = "not for him"
	_dialogue._process(0.2)
	check_eq(_dialogue.take_player_line(_near), "",
		"a released floor drops the changed held words")
	_dialogue.on_world_closed()
	_director._player_text = ""
	_director._held_text = ""
	_director.floor = false
	_dialogue.on_world(_game)
	_dialogue._process(0.2)


## The authored-line queue and event keys, all delivery states, prefix cancellation and the two
## cancellation entry points that read the director through the world view.
func _check_authored_lines() -> void:
	_director._authored_lines.clear()
	_director._authored_active = ""
	_director.state = "idle"
	_director.queued.clear()
	_director.cancelled.clear()
	check_eq(LINE_QUEUE.state(""), HISTORY.LineState.UNKNOWN, "an empty key has unknown state")
	check_eq(LINE_QUEUE.state("unfplap:evt:line:missing"), HISTORY.LineState.ABSENT,
		"a missing key is absent")
	_director._authored_lines["unfplap:evt:line:queued"] = {"started": false}
	check_eq(LINE_QUEUE.state("unfplap:evt:line:queued"), HISTORY.LineState.QUEUED,
		"an unstarted held row is queued")
	_director._authored_lines["unfplap:evt:line:delivered"] = {"delivered": true}
	check_eq(LINE_QUEUE.state("unfplap:evt:line:delivered"), HISTORY.LineState.DELIVERED,
		"a delivered row is delivered")
	_director._authored_lines["unfplap:evt:line:speaking"] = {"started": true}
	_director._authored_active = "unfplap:evt:line:speaking"
	_director.state = "speaking"
	check_eq(LINE_QUEUE.state("unfplap:evt:line:speaking"), HISTORY.LineState.SPEAKING,
		"the active speaking row is speaking")
	_director._authored_lines["unfplap:evt:line:generating"] = {"started": true}
	_director._authored_active = "unfplap:evt:line:generating"
	_director.state = "rendering"
	check_eq(LINE_QUEUE.state("unfplap:evt:line:generating"), HISTORY.LineState.GENERATING,
		"the active rendering row is generating")

	_director._authored_lines.clear()
	_director._authored_active = ""
	_director.state = "idle"
	_director.queued.clear()
	var reaction := HISTORY.LineRequest.new()
	reaction.kind = HISTORY.LineKind.REACTION
	reaction.id = "fluttershy"
	reaction.event_id = "evt"
	reaction.reaction = HISTORY.Reaction.END_EARLY
	var reaction_line := LINE_QUEUE.request(reaction)
	check(reaction_line.queued and reaction_line.key == "unfplap:evt:reply:end_early",
		"a reaction line queues under its reply key")
	check_eq(str(_director.queued[0].get("id", "")), PONY_ID.game_id("fluttershy"),
		"the reaction line translates the stable id")
	check(not str(_director.queued[0].get("purpose", "")).is_empty(),
		"the reaction line has its fallback purpose")
	var no_reaction := HISTORY.LineRequest.new()
	no_reaction.kind = HISTORY.LineKind.REACTION
	no_reaction.id = "fluttershy"
	no_reaction.event_id = "evt"
	no_reaction.reaction = HISTORY.Reaction.NONE
	check(not LINE_QUEUE.request(no_reaction).queued, "a reaction with no kind queues nothing")
	check(not LINE_QUEUE.request(null).queued, "no request queues nothing")

	var bystander := HISTORY.LineRequest.new()
	bystander.kind = HISTORY.LineKind.BYSTANDER
	bystander.id = "applejack"
	bystander.event_id = "evt"
	bystander.purpose = "notice"
	_director.queued.clear()
	var bystander_line := LINE_QUEUE.request(bystander)
	check(bystander_line.queued and bystander_line.key == "unfplap:evt:bystander:applejack",
		"a bystander line queues under its bystander key")
	check_eq(str(_director.queued[0].get("id", "")), PONY_ID.game_id("applejack"),
		"the bystander line translates the stable id")

	var utterance := HISTORY.LineRequest.new()
	utterance.kind = HISTORY.LineKind.UTTERANCE
	utterance.id = "rarity"
	utterance.event_id = "evt"
	utterance.suffix = "cue:1"
	utterance.purpose = "say"
	_director.queued.clear()
	var utterance_line := LINE_QUEUE.request(utterance)
	check(utterance_line.queued and utterance_line.key == "unfplap:evt:line:cue:1",
		"an utterance line queues under its line key")
	check_eq(str(_director.queued[0].get("id", "")), PONY_ID.game_id("rarity"),
		"the utterance line translates the stable id")

	_director._authored_lines = {
		"unfplap:evt:line:queued": {"started": false},
		"unfplap:evt:line:delivered": {"delivered": true},
		"unfplap:evt:line:speaking": {"started": true},
		"unfplap:other:line:foreign": {"started": false},
	}
	_director._authored_active = "unfplap:evt:line:speaking"
	_director.state = "speaking"
	_director.cancelled.clear()
	_dialogue.end_act("evt", true)
	check(_director.cancelled.has("unfplap:evt:line:queued")
		and _director.cancelled.has("unfplap:evt:line:delivered")
		and _director.cancelled.size() == 2,
		"end_act cancels every non-speaking line under the event prefix")
	check(not _director.cancelled.has("unfplap:evt:line:speaking")
		and _director._authored_lines.has("unfplap:evt:line:speaking"),
		"a speaking line survives end_act with keep_speaking")
	check(not _director.cancelled.has("unfplap:other:line:foreign")
		and _director._authored_lines.has("unfplap:other:line:foreign"),
		"another event prefix is untouched")

	_director._authored_lines = {
		"unfplap:evt:line:generating": {"started": true},
		"unfplap:evt:reply:end_early": {"started": false},
	}
	_director._authored_active = "unfplap:evt:line:generating"
	_director.state = "rendering"
	_director.cancelled.clear()
	_dialogue.end_act("evt", true)
	check(_director.cancelled.has("unfplap:evt:line:generating")
		and _director.cancelled.has("unfplap:evt:reply:end_early")
		and _director.cancelled.size() == 2,
		"a generating line is cancelled even when a speaking line is kept")

	_director._authored_lines = {"unfplap:evt:line:speaking": {"started": true}}
	_director._authored_active = "unfplap:evt:line:speaking"
	_director.state = "speaking"
	_director.cancelled.clear()
	_dialogue.end_act("evt", false)
	check(_director.cancelled == ["unfplap:evt:line:speaking"],
		"keep_speaking false cancels the speaking line too")

	_director._authored_lines = {
		"unfplap:evt:line:cancel": {"started": false},
		"unfplap:evt:line:history": {"started": false},
	}
	_director.cancelled.clear()
	LINE_QUEUE.cancel("unfplap:evt:line:cancel")
	check(_director.cancelled == ["unfplap:evt:line:cancel"]
		and not _director._authored_lines.has("unfplap:evt:line:cancel"),
		"the queue cancel reaches the director through the world view")
	var history := HISTORY.new()
	history.cancel_line("unfplap:evt:line:history")
	history.free()
	check(_director.cancelled.has("unfplap:evt:line:history")
		and not _director._authored_lines.has("unfplap:evt:line:history"),
		"the history cancel reaches the director through the facade")
	_director._authored_lines.clear()
	_director._authored_active = ""
	_director.state = "idle"
	_director.queued.clear()
	_director.cancelled.clear()
	_dialogue.on_world(_game)


## A mare freed before her own read takes the held text with her.
func _check_target_lost() -> void:
	_near.conversation_target = _player
	_say("One more thing.")
	root.remove_child(_near)
	_near.free()
	check_eq(_dialogue.take_player_line(null), "", "a line whose mare was freed reads empty")


func _mare_node(id: String, at: Vector3) -> FakeMare:
	var node := FakeMare.new()
	node.name = id
	node.identity = {"id": id}
	node.position = at
	root.add_child(node)
	return node


## The director reports his line, then one poll frame collects it.
func _say(text: String) -> void:
	_director._player_text = text
	_dialogue._process(0.2)
