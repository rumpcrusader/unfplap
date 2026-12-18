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

	var state := "idle"
	var _player_text := ""
	var _held_text := ""
	var _current := ""
	var interrupts := 0

	func interrupt() -> void:
		interrupts += 1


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
	check_same(_dialogue._lines._director_node(), _director,
		"the director resolves through the world group when the snapshot carries none")
	_dialogue._lines.clear()


## The oral-turn guard converts the stable id before comparing it with the game director's own
## current spelling, and still leaves another mare's turn alone.
func _check_stop_oral_turn() -> void:
	_director.state = "speaking"
	_director._current = PONY_ID.game_id("fluttershy")
	_dialogue._lines.stop_oral_turn("fluttershy")
	check_eq(_director.interrupts, 1, "the game's spelling still names this mare's turn")
	_director._current = PONY_ID.game_id("rarity")
	_dialogue._lines.stop_oral_turn("fluttershy")
	check_eq(_director.interrupts, 1, "another mare's turn is not interrupted")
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
