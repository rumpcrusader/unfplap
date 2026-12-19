extends RefCounted
## The scene's conversation director and its world context: TTS, voice, impressions and the lines.

const AI_CONFIG := preload("res://world/ai/ai_config.gd")
const CHATTER := preload("res://world/ai/chatter_voice.gd")
const LLM_CLIENT := preload("res://world/ai/llm_client.gd")
const VOICE := preload("res://mods/unfplap/shared/voice_status.gd")
const PONY_ID := preload("../../shared/pony_id.gd")

var _director: Node
## The scene the director belongs to: the world context and its impressions are that scene's reads.
var _world: Node


## One AI profile's live voice routing: the profile the director holds and the game's own answers
## for its mode, server and chatter choice.
class VoiceRoute:
	var profile: Dictionary = {}
	var mode := "ponese"
	var server := false
	var ponese := true
	var chatter := false


## The director's authored-line host: the greeting, the generated-intent queue and the cancel.
class DirectorLines:
	var director: Node = null

	## Greet in the director's own opening line; false when it refuses or has no op.
	func greet(id: String, context: String) -> bool:
		if not is_instance_valid(director) or not director.has_method("begin_player_greeting"):
			return false
		return bool(director.call("begin_player_greeting", PONY_ID.game_id(id), context))

	## Queue one authored line with the game's own validity callback; false when it refuses.
	func queue(id: String, purpose: String, key: String, valid: Callable,
			priority: bool) -> bool:
		if not is_instance_valid(director) or not director.has_method("queue_generated_intent"):
			return false
		return bool(director.call("queue_generated_intent", PONY_ID.game_id(id), purpose, key,
			valid, Callable(), priority))

	## Queue one authored line that also reports when it finishes; false when it refuses.
	func queue_finished(id: String, purpose: String, key: String, valid: Callable,
			finished: Callable, once: bool, firm: bool) -> bool:
		if not is_instance_valid(director) or not director.has_method("queue_generated_intent"):
			return false
		return bool(director.call("queue_generated_intent", PONY_ID.game_id(id), purpose, key,
			valid, finished, once, firm))

	## Cancel one authored line the queue still holds; false when it has no op.
	func cancel(key: String) -> bool:
		if not is_instance_valid(director) or not director.has_method("cancel_authored_line"):
			return false
		director.call("cancel_authored_line", key)
		return true


## One director's live model configuration: the section a client configures from and its status.
class LlmConfig:
	var section: Dictionary = {}
	var status_path := ""
	## The game's AI gate allows a model call and the director can hand over its section.
	var enabled := false


func _init(director: Node, world: Node) -> void:
	_director = director
	_world = world


func _bound() -> Node:
	return _director


## True while a live director node is bound.
func present() -> bool:
	return is_instance_valid(_director)


## True while the director is idle; a missing director is not idle.
func idle() -> bool:
	return is_instance_valid(_director) and str(_director.get("state")) == "idle"


## True while the director is doing anything but idling.
func speaking() -> bool:
	return is_instance_valid(_director) and str(_director.get("state")) != "idle"


## True when the director has its own greeting-line entry point.
func can_greet() -> bool:
	return is_instance_valid(_director) and _director.has_method("begin_player_greeting")


## True while a firm authored line holds the floor and the player's words wait for its end.
func floor_held() -> bool:
	if not is_instance_valid(_director) or not _director.has_method("floor_held"):
		return false
	return bool(_director.call("floor_held"))


## True while the director reports this stable id busy in the current turn or group exchange.
func participant_busy(id: String) -> bool:
	if id.is_empty() or not is_instance_valid(_director) \
			or not _director.has_method("participant_busy"):
		return false
	return bool(_director.call("participant_busy", PONY_ID.game_id(id)))


## True while the director reports this stable id engaged with the player.
func engaged(id: String) -> bool:
	if id.is_empty() or not is_instance_valid(_director) \
			or not _director.has_method("engaged"):
		return false
	return bool(_director.call("engaged", PONY_ID.game_id(id)))


## True while the director reports a committed spoken line in progress.
func speech_committed() -> bool:
	if not is_instance_valid(_director) or not _director.has_method("speech_committed"):
		return false
	return bool(_director.call("speech_committed"))


## True while an approach subsystem reports itself active on the live director.
func approach_active() -> bool:
	if not is_instance_valid(_director):
		return false
	return subsystem_active(_director.get("player_approaches"))


## True while a group exchange reports itself active on the live director.
func group_active() -> bool:
	if not is_instance_valid(_director):
		return false
	return subsystem_active(_director.get("group"))


## True while the director's speech input is hearing the player.
func hearing() -> bool:
	if not is_instance_valid(_director):
		return false
	var speech: Variant = _director.get("speech")
	return is_instance_valid(speech) and str(speech.get("state")) == "hearing"


## True while the game's background-AI policy allows a model call; an absent config is allowed.
func ai_usage_allowed() -> bool:
	if not is_instance_valid(_director):
		return false
	var config: Variant = _director.get("config")
	return config == null or AI_CONFIG.background_allowed(config)


## True while any character's recent chat is inside the pacing window.
func chat_recent(gap_s: float) -> bool:
	if not is_instance_valid(_director):
		return false
	var characters: Variant = _director.get("characters")
	if not characters is Dictionary:
		return false
	var now := clock()
	for entry: Variant in (characters as Dictionary).values():
		if entry is Dictionary \
				and now - float((entry as Dictionary).get("chat_last", -1e9)) < gap_s:
			return true
	return false


## Connect a callable to the director's public transcript signal; false without the signal.
func connect_transcript(callback: Callable) -> bool:
	return _connect_signal(&"transcript", callback)


## Disconnect a callable from the director's public transcript signal.
func disconnect_transcript(callback: Callable) -> void:
	_disconnect_signal(&"transcript", callback)


## Connect a callable to the director's public reply signal; false without the signal.
func connect_reply(callback: Callable) -> bool:
	return _connect_signal(&"reply", callback)


## Disconnect a callable from the director's public reply signal.
func disconnect_reply(callback: Callable) -> void:
	_disconnect_signal(&"reply", callback)


func _connect_signal(signal_name: StringName, callback: Callable) -> bool:
	if not is_instance_valid(_director) or not callback.is_valid() \
			or not _director.has_signal(signal_name):
		return false
	if not _director.is_connected(signal_name, callback):
		_director.connect(signal_name, callback)
	return true


func _disconnect_signal(signal_name: StringName, callback: Callable) -> void:
	if not is_instance_valid(_director) or not callback.is_valid():
		return
	if _director.is_connected(signal_name, callback):
		_director.disconnect(signal_name, callback)


## Cut the director's current line; a director without the op is left alone.
func interrupt() -> void:
	if not is_instance_valid(_director) or not _director.has_method("interrupt"):
		return
	_director.call("interrupt")


## The director's own clock in seconds; NAN when it has none. The base exposes no public clock.
func clock() -> float:
	if not is_instance_valid(_director) or not _director.has_method("_now"):
		return NAN
	return float(_director.call("_now"))


## Whether an approach or a group exchange reports itself active; the subsystem is not the receiver.
func subsystem_active(node: Object) -> bool:
	if not is_instance_valid(node) or not node.has_method("active"):
		return false
	return bool(node.call("active"))


## The director's authored-line host: the greeting, the queue and the cancel.
func lines() -> DirectorLines:
	var out := DirectorLines.new()
	out.director = _director
	return out


## A fresh model client for the classifier to name, configure and parent.
func new_llm() -> Node:
	return LLM_CLIENT.new()


## Whether the game's own configuration allows a background model request.
func background_allowed(config: Variant) -> bool:
	return AI_CONFIG.background_allowed(config)


## The director's live model configuration, typed for the classifier's own setup.
func llm_config() -> LlmConfig:
	var out := LlmConfig.new()
	if not is_instance_valid(_director):
		return out
	var config: Variant = _director.get("config")
	if config == null or not AI_CONFIG.ai_enabled(config):
		return out
	if not _director.has_method("_llm_section"):
		return out
	out.enabled = true
	var section: Variant = _director.call("_llm_section")
	if section is Dictionary:
		out.section = section
	var llm: Variant = _director.get("llm")
	if is_instance_valid(llm):
		out.status_path = str(llm.get("status_path"))
	return out


## Prepare her generated voice cache for the act; absent when the director has no voice loop.
func prepare_vocal(pony_id: String) -> void:
	var vocal := self.vocal()
	if vocal != null and vocal.has_method("prepare"):
		vocal.call("prepare", PONY_ID.game_id(pony_id))


## Record one world-context event with its kind and text; `place` is empty for an unwitnessed one.
func record_event(kind: String, text: String, witnesses: Array[String], subjects: Array[String],
		event_id: String, place: String = "") -> void:
	var context := world_context()
	if not is_instance_valid(context) or not context.has_method("record"):
		return
	var game_witnesses := _game_ids(witnesses)
	var game_subjects := _game_ids(subjects)
	if place.is_empty():
		context.call("record", kind, text, game_witnesses, game_subjects, event_id)
	else:
		context.call("record", kind, text, game_witnesses, game_subjects, event_id, place)


## Record one replaceable situation event; `ids` is the subject list and `key` the event key.
func record_situation(text: String, ids: Array[String], key: String) -> void:
	var context := world_context()
	if not is_instance_valid(context) or not context.has_method("record"):
		return
	var game_ids := _game_ids(ids)
	context.call("record", "situation", text, game_ids, game_ids, key)


## The director's generated-vocal node; null when it has none.
func vocal() -> Node:
	if not is_instance_valid(_director):
		return null
	var node: Variant = _director.get("vocal")
	return node as Node if node is Node and is_instance_valid(node) else null


## The director's TTS node; null when it has none.
func tts() -> Node:
	if not is_instance_valid(_director):
		return null
	var tts: Variant = _director.get("tts")
	return tts as Node if is_instance_valid(tts) else null


## True while this TTS node reports a running speech server; the node is not the receiver.
func tts_running(tts: Node) -> bool:
	if not is_instance_valid(tts) or not tts.has_method("has_server"):
		return false
	return bool(tts.call("has_server"))


## Play one line through the game's own vocal node; false without the op.
func play_vocal(vocal: Node, id: String, gender: String, pony: Node3D, db: float) -> bool:
	if not is_instance_valid(vocal) or not vocal.has_method("play"):
		return false
	return bool(vocal.call("play", PONY_ID.game_id(id), gender, pony, db))


## One kiss sound through her own boop node; false without the op.
func play_kiss(boop: Node, db: float, loop: bool) -> bool:
	if not is_instance_valid(boop) or not boop.has_method("play_kiss"):
		return false
	# The game's op returns void, so the cast would fail on its null answer.
	boop.call("play_kiss", db, loop)
	return true


## The scene's world-context node; null outside a world.
func world_context() -> Node:
	if not is_instance_valid(_world):
		return null
	var context: Variant = _world.get("world_context")
	if context is Node and is_instance_valid(context):
		return context
	return null


## The world context's impressions store; null when it has none.
func impressions() -> Node:
	var context := world_context()
	if not is_instance_valid(context):
		return null
	var impressions: Variant = context.get("impressions")
	if impressions is Node and is_instance_valid(impressions):
		return impressions
	return null


## One pony's committed mood; `absent` when the store has a profile without a mood.
func impression_mood(id: String, absent: String = "neutral") -> String:
	var store := impressions()
	if not is_instance_valid(store) or not store.has_method("profile"):
		return ""
	var profile: Variant = store.call("profile", PONY_ID.game_id(id))
	if not profile is Dictionary:
		return ""
	return str((profile as Dictionary).get("mood", absent))


## Write one mood change; false without a store or a commit op.
func set_impression_mood(id: String, mood: String, key: String) -> bool:
	var store := impressions()
	if not is_instance_valid(store) or not store.has_method("commit"):
		return false
	store.call("commit", PONY_ID.game_id(id), {"mood": mood}, key)
	return true


## Commit one impression row through the store's own writer; false without the op.
func commit_impression(id: String, mood: String, romance: int, thought: String,
		event_id: String) -> bool:
	var store := impressions()
	if not is_instance_valid(store) or not store.has_method("commit"):
		return false
	var data := {}
	if not mood.is_empty():
		data["mood"] = mood
	if romance != 0:
		data["romance"] = romance
	if not thought.is_empty():
		data["thought"] = thought.left(240)
	store.call("commit", PONY_ID.game_id(id), data, event_id)
	return true


## The store's one-line standing note; empty without the op.
func standing_line(id: String) -> String:
	var store := impressions()
	if not is_instance_valid(store) or not store.has_method("standing_line"):
		return ""
	return str(store.call("standing_line", PONY_ID.game_id(id)))


## The voice mode the TTS node reports; an absent node answers the Ponese default.
func _voice_mode(tts: Node) -> String:
	if not is_instance_valid(tts):
		return "ponese"
	return str(tts.get("voice_mode"))


# --------------------------------------------------------------- private director reads
# The game exposes no public getters yet for the polled director fields read here (the player's
# last line and held words, authored-line delivery state, turn serial and current speaker, clock,
# model section, subsystem, speech and chat state, and per-name spoken records). Every such poll
# lives here; callers use the methods above and never read the director's fields directly.

## The player's latest line, stripped; empty without a live director.
func player_text() -> String:
	if not is_instance_valid(_director):
		return ""
	var value: Variant = _director.get("_player_text")
	return str(value).strip_edges() if value != null else ""


## The player's line held during a firm authored floor, stripped; empty without one.
func held_text() -> String:
	if not is_instance_valid(_director):
		return ""
	var value: Variant = _director.get("_held_text")
	return str(value).strip_edges() if value != null else ""


## The director's turn serial, or -1 when it has none.
func turn_id() -> int:
	if not is_instance_valid(_director):
		return -1
	var value: Variant = _director.get("_turn_id")
	return int(value) if value is int or value is float else -1


## The character id whose turn the director currently owns, in the game's spelling.
func turn_owner() -> String:
	if not is_instance_valid(_director):
		return ""
	var value: Variant = _director.get("_current")
	return str(value) if value != null else ""


## True while the director has the public authored-line cancellation op.
func authored_supported() -> bool:
	return is_instance_valid(_director) and _director.has_method("cancel_authored_line")


## The authored line currently active, or "" when none is.
func authored_active() -> String:
	if not is_instance_valid(_director):
		return ""
	var value: Variant = _director.get("_authored_active")
	return str(value) if value != null else ""


## The authored-line keys the director currently holds.
func authored_keys() -> Array[String]:
	var out: Array[String] = []
	if not is_instance_valid(_director):
		return out
	var raw: Variant = _director.get("_authored_lines")
	if not raw is Dictionary:
		return out
	for key: Variant in (raw as Dictionary).keys():
		out.append(str(key))
	return out


## One authored line's delivery state: unknown, absent, delivered, queued, speaking or generating.
func authored_state(key_value: String) -> String:
	if key_value.is_empty() or not authored_supported():
		return "unknown"
	var raw: Variant = _director.get("_authored_lines")
	if not raw is Dictionary:
		return "unknown"
	var lines: Dictionary = raw
	if not lines.has(key_value):
		return "absent"
	var value: Variant = lines[key_value]
	if not value is Dictionary:
		return "absent"
	var row: Dictionary = value
	if bool(row.get("delivered", false)):
		return "delivered"
	if not bool(row.get("started", false)):
		return "queued"
	if authored_active() != key_value:
		return "queued"
	var current := str(_director.get("state"))
	if current == "speaking":
		return "speaking"
	var heard: Variant = row.get("heard", [])
	if heard is Array and not (heard as Array).is_empty() and current == "rendering":
		# A multi-sentence line between beats: it already played audio, so do not cut the rest.
		return "speaking"
	return "generating"


## Her last `limit` spoken lines from the director's character record, oldest first.
func spoken_lines(id: String, limit: int) -> Array[String]:
	var out: Array[String] = []
	if limit <= 0 or id.is_empty() or not is_instance_valid(_director):
		return out
	var characters: Variant = _director.get("characters")
	var key := PONY_ID.game_id(id)
	if not characters is Dictionary or not (characters as Dictionary).has(key):
		return out
	var entry: Variant = (characters as Dictionary)[key]
	if not entry is Dictionary:
		return out
	var spoken: Variant = (entry as Dictionary).get("spoken", [])
	if not spoken is Array:
		return out
	var rows: Array = spoken
	var start := maxi(0, rows.size() - limit)
	for index in range(start, rows.size()):
		out.append(str(rows[index]))
	return out


## When she last actually spoke, so a peak memory does not quote a pre-act line as an answer.
func last_spoken_at(id: String) -> float:
	if id.is_empty() or not is_instance_valid(_director):
		return -1e9
	var characters: Variant = _director.get("characters")
	var key := PONY_ID.game_id(id)
	if not characters is Dictionary or not (characters as Dictionary).has(key):
		return -1e9
	var entry: Variant = (characters as Dictionary)[key]
	if not entry is Dictionary:
		return -1e9
	return float((entry as Dictionary).get("last_spoken_at", -1e9))


## The director's turn serial for an action commit; zero when it has none.
func action_turn() -> int:
	if not is_instance_valid(_director):
		return 0
	var value: Variant = _director.get("_turn_id")
	return int(value) if value is int or value is float else 0


func _action_coordinator() -> Node:
	if not is_instance_valid(_director):
		return null
	var coordinator: Variant = _director.get("actions")
	return coordinator as Node if coordinator is Node and is_instance_valid(coordinator) else null


## True when the director's action coordinator can commit for this actor id.
func has_action_executor(id: String) -> bool:
	var coordinator := _action_coordinator()
	if coordinator == null or id.is_empty() or not coordinator.has_method("commit"):
		return false
	var executors: Variant = coordinator.get("executors")
	return executors is Dictionary and (executors as Dictionary).has(PONY_ID.game_id(id))


## Commit one action list through the director's own coordinator; empty on success or an error word.
func commit_action(id: String, actions: Array, turn: int) -> String:
	var coordinator := _action_coordinator()
	if coordinator == null or id.is_empty() or not coordinator.has_method("commit"):
		return "action unavailable"
	return str(coordinator.call("commit", PONY_ID.game_id(id), actions, {}, turn))


## The routing the game applies to one pony's profile; every answer defaults as if absent.
func _voice_route(id: String) -> VoiceRoute:
	var out := VoiceRoute.new()
	if not is_instance_valid(_director):
		return out
	var characters: Variant = _director.get("characters")
	var key := PONY_ID.game_id(id)
	if not characters is Dictionary or not (characters as Dictionary).has(key):
		return out
	var entry: Variant = (characters as Dictionary)[key]
	if not entry is Dictionary:
		return out
	var profile: Variant = (entry as Dictionary).get("profile", {})
	if not profile is Dictionary:
		return out
	var tts_node := tts()
	out.profile = profile
	out.mode = _voice_mode(tts_node)
	out.server = tts_running(tts_node)
	out.ponese = CHATTER.is_ponese_mode(out.mode)
	out.chatter = CHATTER.use_chatter(out.profile, out.mode)
	return out


## The live voice routing facts for one stable id, so the classifier itself reads no game node.
func voice_facts(id: String, tts_enabled: bool) -> VOICE.Facts:
	var out := VOICE.Facts.new()
	var route := _voice_route(id)
	out.profile = route.profile
	out.global_mode = route.mode
	out.server = route.server
	out.tts_enabled = tts_enabled
	out.ponese = route.ponese
	out.chatter = route.chatter
	return out


## Stable ids in the game's spelling, preserving order and unknown values.
static func _game_ids(ids: Array[String]) -> Array[String]:
	var out: Array[String] = []
	for id: String in ids:
		out.append(PONY_ID.game_id(id))
	return out
