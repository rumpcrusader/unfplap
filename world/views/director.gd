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


## True while the director is doing anything but idling.
func speaking() -> bool:
	if not is_instance_valid(_director):
		return false
	return str(_director.get("state")) != "idle"


## Cut the director's current line; a director without the op is left alone.
func interrupt() -> void:
	if not is_instance_valid(_director) or not _director.has_method("interrupt"):
		return
	_director.call("interrupt")


## The director's own clock in seconds; NAN when it has none.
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
	if not is_instance_valid(_director):
		return
	var vocal: Variant = _director.get("vocal")
	if vocal is Node and is_instance_valid(vocal) and vocal.has_method("prepare"):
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
