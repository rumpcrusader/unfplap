extends RefCounted
## The mod's authored-line queue: the one place a line reaches the game's conversation director,
## the one key format the act owns, and the one live-state read. No scene read of its own; the
## director answers through the world facade.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const ACT_FACE := preload("res://mods/unfplap/shared/act_face.gd")
const PROMPTS_DATA := preload("res://mods/unfplap/shared/prompts_data.gd")
const PROMPT_TEXT := preload("res://mods/unfplap/shared/prompt_text.gd")

const PREFIX := "unfplap"


## One mod-owned director key. Every key is prefixed so the act owns its lines.
static func key(event_id: String, kind: String, suffix: String) -> String:
	return "%s:%s:%s:%s" % [PREFIX, event_id, kind, suffix]


static func key_prefix(event_id: String) -> String:
	return "%s:%s:" % [PREFIX, event_id]


## Queue one line and report whether the director accepted it. The completion callback is optional.
## `once` marks a notice rather than a story beat, so an interruption ends it; `firm` keeps the
## player's words from cutting it off.
static func queue(id: String, purpose: String, key_value: String, valid: Callable,
		finished: Callable, once := true, firm := false) -> bool:
	if id.is_empty() or key_value.is_empty():
		return false
	if not _world_ready():
		return false
	return WORLD.director().lines().queue_finished(id, purpose, key_value, valid, finished,
		once, firm)


static func cancel(key_value: String) -> void:
	if key_value.is_empty() or not _world_ready():
		return
	if WORLD.director().authored_supported():
		WORLD.director().lines().cancel(key_value)


## What the director currently holds for one mod-owned key, as a `HISTORY.LineState` value.
static func state(key_value: String) -> int:
	if key_value.is_empty():
		return HISTORY.LineState.UNKNOWN
	match WORLD.director().authored_state(key_value):
		"absent":
			return HISTORY.LineState.ABSENT
		"delivered":
			return HISTORY.LineState.DELIVERED
		"queued":
			return HISTORY.LineState.QUEUED
		"speaking":
			return HISTORY.LineState.SPEAKING
		"generating":
			return HISTORY.LineState.GENERATING
		_:
			return HISTORY.LineState.UNKNOWN


## Cancel every mod-owned line under one prefix, keeping a line that has started speaking.
static func cancel_prefix(prefix: String, keep_speaking: bool) -> int:
	if prefix.is_empty() or not _world_ready():
		return 0
	var director := WORLD.director()
	if not director.authored_supported():
		return 0
	var active := director.authored_active()
	var cancelled := 0
	for key_value: String in director.authored_keys():
		if not key_value.begins_with(prefix):
			continue
		if _keep_active(state(key_value), key_value, active, keep_speaking):
			continue
		director.lines().cancel(key_value)
		cancelled += 1
	return cancelled


## Assemble and queue one typed line request. The request carries its own kind, purpose and guards.
static func request(request: HISTORY.LineRequest) -> HISTORY.Line:
	var out := HISTORY.Line.new()
	if request == null or request.id.is_empty():
		return out
	if not _world_ready():
		return out
	match request.kind:
		HISTORY.LineKind.REACTION:
			if request.reaction == HISTORY.Reaction.NONE:
				return out
			var name := reaction_name(request.reaction)
			var purpose := request.purpose
			if purpose.strip_edges().is_empty():
				purpose = _reaction_base(request.reaction)
			if not purpose.contains("[face"):
				purpose += ACT_FACE.prompt_note(name)
			out.key = key(request.event_id, "reply", name)
			out.queued = queue(request.id, purpose, out.key, request.valid, Callable())
		HISTORY.LineKind.BYSTANDER:
			out.key = key(request.event_id, "bystander", request.id)
			out.queued = queue(request.id, request.purpose, out.key, request.valid, Callable())
		_:
			out.key = key(request.event_id, "line", request.suffix)
			var line_key := out.key
			var finished := Callable()
			if request.finished.is_valid():
				finished = func() -> void: request.finished.call(line_key)
			out.queued = queue(request.id, request.purpose, line_key, request.valid, finished)
	return out


## The line-key and face-note name for one reaction.
static func reaction_name(reaction: int) -> String:
	match reaction:
		HISTORY.Reaction.END_EARLY:
			return "end_early"
		HISTORY.Reaction.HISTORY_REFUSAL:
			return "history_refusal"
		HISTORY.Reaction.HISTORY_REMINDER:
			return "history_reminder"
		HISTORY.Reaction.HISTORY_COMPLAINT:
			return "history_complaint"
		HISTORY.Reaction.TOLERANCE_WARNING:
			return "tolerance_warning"
		HISTORY.Reaction.TOLERANCE_STOP:
			return "tolerance_stop"
		HISTORY.Reaction.FORM_OFFER:
			return "form_offer"
		_:
			return "none"


## Keep only a line that has actually started speaking. A queued or generating row must not
## outlive the act.
static func _keep_active(state: int, key_value: String, active: String,
		keep_speaking: bool) -> bool:
	return keep_speaking and state == HISTORY.LineState.SPEAKING \
		and not key_value.is_empty() and key_value == active


## Fallback text for the early-end reaction.
static func _reaction_base(reaction: int) -> String:
	match reaction:
		HISTORY.Reaction.END_EARLY:
			var row: Dictionary = PROMPTS_DATA.prompts_block("act.end_early")
			return PROMPT_TEXT.render(str(row.get("normal", "")), {})
	return ""


static func _world_ready() -> bool:
	var game: Node = WORLD.world_root()
	return is_instance_valid(game) and game.is_inside_tree()
