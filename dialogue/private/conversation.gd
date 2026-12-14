extends RefCounted
## The live game-conversation reads and the player's line watch. The dialogue service owns this
## module and gives it the node whose tree it reads.

const WORLD := preload("res://mods/unfplap/world/api.gd")

## The dialogue service: the tree, the inside-tree test and the scene read's owner.
var owner: Node = null
## The director's player-line fields when the watch began, and the newest line seen since: an old
## line left there is not the answer to this request.
var _baseline_text := ""
var _baseline_held := ""
var _last_text := ""
var _seen := false
## The one live answer watch: `{scope, done, pony}`. Empty when nothing is waiting.
var _watch: Dictionary = {}
## True while the player-line watch is armed for the live world.
var _watching := false
## The newest line he said and the mare the director was talking to when he said it: only her read
## takes both, so a line said to one pony cannot become an invitation from another.
var _player_line := ""
var _player_line_target: Node3D = null
## The line watch reads the director at 10 Hz, not per frame; the transcript signal still marks the
## reaction immediately.
var _line_clock := 0.0


## One engine frame: the player-line poll, then the answer watch's first new line. A live answer
## watch owns his next line, so an answer to her own question never forms an invitation.
func process(delta: float) -> void:
	if _watching and _watch.is_empty():
		_line_clock += delta
		if _line_clock >= 0.1:
			_line_clock = 0.0
			_poll_player_line()
	if _watch.is_empty():
		return
	if not player_reacted():
		return
	var text := last_player_text()
	if text.is_empty():
		return
	var watch := _watch
	_watch = {}
	# The answered line is spent: it must not come back as the player's invitation next poll.
	begin_turn()
	var done: Callable = watch.get("done", Callable())
	if done.is_valid():
		done.call(text, "")


func director() -> Node:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return null
	return owner.get_tree().get_first_node_in_group("conversation_director")


func hook() -> void:
	watch_player()
	var node := director()
	if node == null or not node.has_signal("transcript"):
		return
	if not node.transcript.is_connected(_relay_transcript):
		node.transcript.connect(_relay_transcript)


func unhook() -> void:
	var node := director()
	if node == null or not node.has_signal("transcript"):
		return
	if node.transcript.is_connected(_relay_transcript):
		node.transcript.disconnect(_relay_transcript)


## A world close or enter: no watch, no held line and no baseline of the world that is gone.
func reset() -> void:
	_watch = {}
	unwatch_player()
	_baseline_text = ""
	_baseline_held = ""
	_last_text = ""
	_seen = false


func _relay_transcript(text: String) -> void:
	_last_text = text.strip_edges()
	_seen = true


func idle() -> bool:
	var node := director()
	return node != null and str(node.get("state")) == "idle"


## The scan's quiet gate: not paused, no menu, captured input, a free player, an idle director with
## no group exchange or hearing, AI allowed and no recent chat. `chat_gap_s` is the pacing window.
## The AI check is the game's own background policy, never a mod setting.
func quiet(chat_gap_s: float) -> bool:
	return quiet_reason(chat_gap_s) == ""


## Why the automatic scan may not begin now, or "" when it may. The strings are the debug log's
## stable reason names and follow the same order as the gate itself.
func quiet_reason(chat_gap_s: float) -> String:
	if not is_instance_valid(owner) or not owner.is_inside_tree():
		return "unavailable"
	if owner.get_tree().paused:
		return "paused"
	if DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return "mouse"
	var player: Variant = WORLD.player_rig()
	if not is_instance_valid(player):
		return "no_player"
	if player.get("controls_locked") == true:
		return "controls"
	if player.get("flying") == true:
		return "flying"
	if bool(player.get_meta("knocked_down", false)):
		return "knocked"
	if WORLD.menu_panel_open():
		return "menu"
	var node := director()
	if node == null:
		return "director_missing"
	if not node.has_method("begin_player_greeting"):
		return "director_api"
	if str(node.get("state")) != "idle":
		return "director_state"
	var approaches: Variant = node.get("player_approaches")
	if approaches != null and approaches.has_method("active") \
			and WORLD.director().subsystem_active(approaches):
		return "approach"
	var group: Variant = node.get("group")
	if group != null and group.has_method("active") \
			and WORLD.director().subsystem_active(group):
		return "group"
	var speech: Variant = node.get("speech")
	if speech != null and is_instance_valid(speech) and str(speech.get("state")) == "hearing":
		return "hearing"
	var config: Variant = node.get("config")
	if config != null and not WORLD.director().background_allowed(config):
		return "ai_usage"
	var now := WORLD.director().clock()
	var characters: Variant = node.get("characters")
	if characters is Dictionary:
		for entry: Variant in (characters as Dictionary).values():
			if entry is Dictionary \
					and now - float((entry as Dictionary).get("chat_last", -1e9)) < chat_gap_s:
				return "chat"
	return ""


## Reset the turn baseline when an answer watch starts: the fallback queue path leaves an old line
## in place, so a stale line must not pass as the answer.
func begin_turn() -> void:
	_baseline_text = ""
	_baseline_held = ""
	_last_text = ""
	_seen = false
	var node := director()
	if node == null:
		return
	_baseline_text = str(node.get("_player_text")).strip_edges()
	_baseline_held = str(node.get("_held_text")).strip_edges()


## True once a new player line has arrived: the transcript signal, or a changed director field
## since the turn baseline. The old polling fields alone are not an answer.
func player_reacted() -> bool:
	if _seen:
		return true
	return not _changed_text().is_empty() or not _changed_held().is_empty()


func last_player_text() -> String:
	if not _last_text.is_empty():
		return _last_text
	var changed := _changed_text()
	if not changed.is_empty():
		return changed
	return _changed_held()


func _changed_text() -> String:
	var node := director()
	if node == null:
		return ""
	var text := str(node.get("_player_text")).strip_edges()
	return "" if text == _baseline_text else text


func _changed_held() -> String:
	var node := director()
	if node == null:
		return ""
	var text := str(node.get("_held_text")).strip_edges()
	return "" if text == _baseline_held else text


func begin_greeting(id: String, context: String) -> bool:
	return WORLD.director().lines().greet(id, context)


## Queue one authored line with a validity callback. False when the director is missing or the
## queue refuses it. `once` marks a notice, not a story beat.
func queue(id: String, purpose: String, key: String, valid: Callable, once := true) -> bool:
	return WORLD.director().lines().queue(id, purpose, key, valid, once)


## Record a situation event for the director's world context: `ids` is the subject list and `key`
## the replaceable event key.
func record_situation(text: String, ids: Array[String], key: String) -> void:
	if not is_instance_valid(WORLD.world_root()):
		return
	WORLD.director().record_situation(text, ids, key)


## Arm the watch whose poll keeps the latest player line. It runs from world entry, so a line said
## right after a load is caught instead of waiting for a second one.
func watch_player() -> void:
	_watching = true
	_line_clock = 0.0
	_player_line = ""
	_player_line_target = null
	begin_turn()


## Disarm the watch and drop the held line, so no line of a closed world outlives it.
func unwatch_player() -> void:
	_watching = false
	_line_clock = 0.0
	_player_line = ""
	_player_line_target = null


## Hand the held text to the mare it was said to, and to nobody else: a mismatched caller leaves it
## in place, so a later frame of the same conversation can still use it, while text whose mare has
## left the conversation is thrown away here.
func take_player_line(pony: Node3D) -> String:
	if _player_line.is_empty():
		return ""
	# The mare it was said to can vanish before her own read; the text dies with her.
	if not is_instance_valid(_player_line_target):
		_player_line = ""
		_player_line_target = null
		return ""
	var target := target_mare()
	if not is_instance_valid(target):
		_player_line = ""
		_player_line_target = null
		return ""
	if target != pony or target != _player_line_target:
		return ""
	var text := _player_line
	_player_line = ""
	_player_line_target = null
	return text


## The mare whose conversation target is Anon, nearest first. The game's own target decides which
## pony he is talking to; nothing here reroutes the director or walks a different candidate.
func target_mare() -> Node3D:
	var rig := WORLD.player_rig()
	var avatar := WORLD.player_body()
	if not is_instance_valid(rig) and not is_instance_valid(avatar):
		return null
	var best: Node3D = null
	var best_distance := INF
	for node: Variant in WORLD.mares():
		if not is_instance_valid(node):
			continue
		var target: Variant = node.get("conversation_target")
		if not is_instance_valid(target) or not _binds(target, rig, avatar):
			continue
		var actor := node as Node3D
		var distance := 0.0
		if is_instance_valid(rig):
			distance = actor.global_position.distance_to(rig.global_position)
		if distance < best_distance:
			best_distance = distance
			best = actor
	return best


## The game's target is Anon himself or one of his descendants (a held avatar, a body child).
func _binds(target: Variant, rig: Node3D, avatar: Node3D) -> bool:
	if target == rig or target == avatar:
		return true
	return is_instance_valid(rig) and target is Node and rig.is_ancestor_of(target as Node)


## One poll of the line watch: the first new player text since the last baseline replaces the held
## text along with whoever the director was addressing at that moment. Text said with no addressee
## is not held at all, since it could only be misread later.
func _poll_player_line() -> void:
	if not player_reacted():
		return
	var text := last_player_text()
	if text.is_empty():
		return
	begin_turn()
	var target := target_mare()
	_player_line = text if is_instance_valid(target) else ""
	_player_line_target = target if is_instance_valid(target) else null


## Watch the target's next spoken line; the turn baseline is this bridge's job, not the caller's.
func await_answer(pony: Node, scope: String, done: Callable) -> bool:
	if not is_instance_valid(pony) or scope.is_empty() or not done.is_valid():
		return false
	begin_turn()
	_watch = {"scope": scope, "done": done, "pony": pony}
	return true


## Drop the answer watch that belongs to one scope.
func cancel_watch(scope: String) -> void:
	if not _watch.is_empty() and str(_watch.get("scope", "")) == scope:
		_watch = {}


## Prepare her voice cache for the act; the director owns the cache.
func prepare_vocal(pony_id: String) -> void:
	if pony_id.is_empty() or not is_instance_valid(WORLD.world_root()):
		return
	WORLD.director().prepare_vocal(pony_id)


## Cut the director's current line; a director without the op is left alone.
func interrupt() -> void:
	if not is_instance_valid(WORLD.world_root()):
		return
	WORLD.director().interrupt()
