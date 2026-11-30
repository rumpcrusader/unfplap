extends "res://mods/unfplap/shared/service.gd"
## Scope: process
## The conversation surface: the bridge into the game's conversation director, the one bounded model
## transport and the channel that carries an act's own lines. It binds the live director on world
## ready and clears it on world close, owns the transport for the process, and binds one act's lines
## while that act lives.
##
## It owns no offer and no start. The only conversation facts it lends out are the mare the game's
## director is addressing and the latest thing the player said to her, both plain reads for the
## systems that decide what to do with an invitation.

const ACT_LIVE := preload("res://mods/unfplap/shared/act_live.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const PROMPTS := preload("res://mods/unfplap/dialogue/prompts.gd")
const UTTERANCE_SCHEDULER := preload("res://mods/unfplap/dialogue/utterance_scheduler.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const CONVERSATION := preload("res://mods/unfplap/dialogue/private/conversation.gd")
const TRANSPORT := preload("res://mods/unfplap/dialogue/private/transport.gd")
const ACT_LINES := preload("res://mods/unfplap/dialogue/private/act_lines.gd")
const REASONING := preload("res://mods/unfplap/dialogue/private/reasoning.gd")
const LINES := preload("res://mods/unfplap/dialogue/private/line_queue.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const MAX_REASON_RESULTS := 8


## The reasoning reply: whether she proposes, the pose and privacy she chose, and the line she says.
class Reply extends RefCounted:
	var proposes := false
	var pose := ""
	var line := ""
	var private := false
	## The parsed answer word for the two decision modes: accept, refuse or counter_offer.
	var answer := ""
	var option_index := -1
	## A clear offer whose option index lies beyond the list the caller sent.
	var out_of_range := false
	var failed := false


## The bounded decision call's typed request. The payload stays a dictionary because the
## transport and prompts are data; the public call still takes one typed record.
class ReasonRequest extends RefCounted:
	var payload: Dictionary = {}

	static func of(payload_in: Dictionary) -> ReasonRequest:
		var out := ReasonRequest.new()
		out.payload = payload_in
		return out


## One watched answer's sink: the target's next spoken line.
class Answer extends RefCounted:
	var done: Callable = Callable()

	static func of(handler: Callable) -> Answer:
		var out := Answer.new()
		out.done = handler
		return out


## One queued line's validity rule; the queue re-asks it when the line delivers.
class Validity extends RefCounted:
	var test: Callable = Callable()

	static func of(rule: Callable) -> Validity:
		var out := Validity.new()
		out.test = rule
		return out


## The seven cue-pacing values; the act start fills one.
class Pacing extends RefCounted:
	var base_stable := 0.0
	var override_stable := 0.0
	var utterance_gap := 0.0
	var demand_gap := 0.0
	var demand_repeat := 0.0
	var max_age := 0.0
	var release_hold := 0.0


## The act values one prompt note carries; the act view fills one instance per note.
class ActValues extends RefCounted:
	var state := "IDLE"
	var pony_id := ""
	var event_id := ""
	var warm := false
	var beat := ""
	var caressing := false
	var leaning := false
	var missionary := false
	var form_source := false
	var form_name := ""
	var form_borrowed := false


## The plain values one normal prompt note carries; the act view fills one per note.
class PromptValues extends RefCounted:
	var state := "IDLE"
	var warm := false
	var history := ""
	var beat := ""
	var relation := ""
	var caressing := false
	var leaning := false
	var missionary := false
	var form_source := false
	var form_name := ""
	var form_borrowed := false

	## The pure note's own shape; the wording stays in `dialogue/prompts.gd`.
	func to_dict() -> Dictionary:
		return {
			"state": state, "warm": warm, "history": history, "beat": beat,
			"relation": relation, "caressing": caressing, "leaning": leaning,
			"missionary": missionary, "form_source": form_source, "form_name": form_name,
			"form_borrowed": form_borrowed,
		}


## The director bridge: the quiet gate, the authored lines, the target read and the player's line.
var _conversation := CONVERSATION.new()
## The one bounded transport, a child node so it can own a timer and the client.
var _transport: TRANSPORT = null
## The act's line channel: one per live act, reset at every start.
var _lines := ACT_LINES.new()
## The history store the line channel and the reasoning read; the entry binds it once.
var _history: HISTORY = null
## The one reasoning call, its serial and the parsed decisions waiting to be collected by id.
var _reason_pending := false
var _reason_serial := 0
var _reason_call: TRANSPORT.Call = null
var _reason_results: Dictionary = {}
var _definitions: Dictionary = {}
## The last answer to `ask`, read and cleared by `answer()`.
var _answer := ""
var _ask_scope := ""


func _ready() -> void:
	_conversation.owner = self
	_conversation.hook()
	_transport = TRANSPORT.new()
	_transport.name = "UnfplapModelTransport"
	add_child(_transport)


func _process(delta: float) -> void:
	PERF.begin("dialogue_process")
	_conversation.process(delta)
	PERF.end("dialogue_process")


## The one process peer the service needs; the composition root calls it after history exists.
func wire(history: HISTORY) -> void:
	_history = history
	_lines.attach_history(history)


# ---------------------------------------------------------------------------------- lifecycle

## A world entered: the previous world's watches, calls and act lines are gone, then re-hook.
func on_world(_host: Node) -> void:
	on_world_closed()
	_conversation.hook()


## A world close: the watches and the hook go before the director node does, and no call, act line
## or held player line may outlive its world.
func on_world_closed() -> void:
	_conversation.reset()
	_conversation.unhook()
	_reset_reasoning()
	if is_instance_valid(_transport):
		_transport.reset()
	_answer = ""
	_ask_scope = ""
	_lines.clear()


## The entry is leaving: drop the transport and its client reference.
func shutdown() -> void:
	on_world_closed()
	if is_instance_valid(_transport):
		_transport.shutdown()
		_transport.queue_free()
	_transport = null
	_definitions.clear()


# ------------------------------------------------------------------------------------ the act

## Bind one live act's line channel: its facts, the history store and a fresh line state. The Act
## calls this once at Start; `configure` follows with the act's pacing values. An act taking the
## field ends every reasoning round that was still forming an offer.
func begin_act(live: ACT_LIVE, now: float, gap: float) -> void:
	_reset_reasoning()
	_lines.bind(live, _history, now, gap)


## Push the act's talk/cue pacing into the pure scheduler, after its reset. The facade otherwise
## reads the live settings at each reset, so this call is only for a caller-held pacing record.
func configure(pacing: Pacing) -> void:
	if pacing == null:
		return
	_lines.configure(pacing.base_stable, pacing.override_stable, pacing.utterance_gap,
		pacing.demand_gap, pacing.demand_repeat, pacing.max_age, pacing.release_hold)


## Start a fresh act's line state at `now`, with `gap` as the per-mare cue gap.
func reset(now: float, gap: float) -> void:
	_lines.reset(now, gap)


## The act's pure cue scheduler, for the act's debug reads and its tests.
func scheduler() -> UTTERANCE_SCHEDULER:
	return _lines.scheduler()


## One cue decision per tick. Returns the queued director key, or "".
func admit_cue(now: float) -> String:
	return _lines.admit_cue(now)


## Free, drop or expire the line that owns the shared slot.
func tick() -> void:
	_lines.tick()


## One bystander chance roll for the act.
func bystander_tick(delta: float) -> void:
	_lines.bystander_tick(delta)


## The idle history scan: the apology repair and the one pending reminder line.
func history_tick(delta: float, pony: Node3D, pony_id: String, event_id: String, now: float) -> void:
	_lines.history_tick(delta, pony, pony_id, event_id, now)


## Cancel the act's queued and generating lines; a line already speaking may finish.
func end_act(event_id: String, keep_speaking := true) -> void:
	_lines.end_act(event_id, keep_speaking)


## Queue one settings-driven reaction line. Returns the director key, or "" when it was not queued.
func reaction_line(reaction: int, event_id: String, fallback: String, valid: Validity) -> String:
	return _lines.reaction_line(reaction, event_id, fallback, _test(valid))


## Reserve the shared utterance slot for an already queued reaction.
func note_reaction(key: String, cue_text: String, until: float) -> void:
	_lines.note_reaction(key, cue_text, until)


## One generated climax line, or none when her mouth is busy or the roll is silent.
func climax_line(mouth_busy: bool, cue: String, act_id: String, count: int,
		max_age: float) -> String:
	return _lines.climax_line(mouth_busy, cue, act_id, count, max_age)


## Interrupt the director only if this mare owns its turn.
func stop_oral_turn(pony_id: String) -> void:
	_lines.stop_oral_turn(pony_id)


## The stored-history note for a hurt pony.
func history_note(pony_id: String) -> String:
	return _lines.history_note(pony_id)


## Short private relationship facts for normal dialogue. Empty outside a relationship runtime.
func relationship_note(pony_id: String, event_id: String) -> String:
	return _lines.relationship_note(pony_id, event_id)


## The private relationship facts for a cue prompt.
func cue_facts(pony_id: String, event_id: String) -> HISTORY.CueFacts:
	if _history == null:
		return HISTORY.CueFacts.new()
	return _history.cue_facts(pony_id, event_id)


## The facade entry for the pure note assembly; the wording and precedence stay in the prompts
## module.
func act_prompt(values: ActValues) -> String:
	var note := PromptValues.new()
	note.state = values.state
	note.warm = values.warm
	note.history = history_note(values.pony_id)
	note.beat = values.beat
	note.relation = relationship_note(values.pony_id, values.event_id)
	note.caressing = values.caressing
	note.leaning = values.leaning
	note.missionary = values.missionary
	note.form_source = values.form_source
	note.form_name = values.form_name
	note.form_borrowed = values.form_borrowed
	return prompt_note(note)


## The normal dialogue prompt note. Every value is plain data, supplied by the act view, so the
## wording and the precedence are testable without a scene.
func prompt_note(values: PromptValues) -> String:
	return PROMPTS.note(values.to_dict())


## Her recent spoken lines, newest last, from the director's character record.
func recent_lines() -> String:
	return _lines.recent_lines()


## The last line she actually spoke, or "".
func last_spoken_line() -> String:
	return _lines.last_spoken_line()


## When she last actually spoke, so a peak memory does not quote a pre-act line as an answer.
func last_spoken_at() -> float:
	return _lines.last_spoken_at()


## True while the director or the pony is talking.
func busy() -> bool:
	return _lines.busy()


## True when no mod line owns the slot and nobody is already speaking.
func channel_free() -> bool:
	return _lines.channel_free()


## The start's generated-vocal preparation: the director prepares her voice cache for the act.
func prepare_vocal(pony_id: String) -> void:
	_conversation.prepare_vocal(pony_id)


# -------------------------------------------------------------------------------- the bridge

## True when the automatic scan may begin now; the reason names are `quiet_reason`'s.
func quiet(chat_gap_s: float) -> bool:
	return _conversation.quiet(chat_gap_s)


## Why the automatic scan may not begin now, or "" when it may.
func quiet_reason(chat_gap_s: float) -> String:
	return _conversation.quiet_reason(chat_gap_s)


## True while the director is idle.
func idle() -> bool:
	return _conversation.idle()


## Open one authored greeting line; false when the director refuses it.
func begin_greeting(id: String, context: String) -> bool:
	return _conversation.begin_greeting(id, context)


## Queue one authored line with its validity rule; false when the director refuses it.
func queue(id: String, purpose: String, key: String, valid: Validity, priority: bool) -> bool:
	return _conversation.queue(id, purpose, key, _test(valid), priority)


## Record one situation event for the director's world context.
func record_situation(text: String, ids: Array[String], key: String) -> void:
	_conversation.record_situation(text, ids, key)


## Watch the target's next spoken line; the baseline is this service's job, not the caller's.
func await_answer(pony: Node, scope: String, sink: Answer) -> bool:
	if sink == null:
		return false
	return _conversation.await_answer(pony, scope, sink.done)


## Cancel one answer watch by its scope.
func cancel_scope(scope: String) -> void:
	if scope.is_empty():
		return
	_conversation.cancel_watch(scope)


## Cut the director's current line.
func interrupt() -> void:
	_conversation.interrupt()


## The mare whose conversation target is the player, or null when he is talking to nobody. The
## game's own target decides; this read never reroutes the director.
func target_mare() -> Node3D:
	return _conversation.target_mare()


## The freshest line he said to the mare the director is addressing, or "". Her own read is the only
## one that takes it: another pony gets "" and the text stays put, and text nobody is talking to is
## discarded.
func take_player_line(pony: Node3D) -> String:
	return _conversation.take_player_line(pony)


# --------------------------------------------------------------------------------- the words

## Speak a line as the pony.
func line(pony: Node, text: String) -> void:
	_speak(pony, text, true)


## Ask a question as the pony and watch for the player's answer. False when the conversation
## cannot be bound or the line is refused.
func ask(pony: Node, text: String) -> bool:
	if not is_instance_valid(pony) or text.strip_edges().is_empty():
		return false
	var id := PONY_ID.of(pony)
	if id.is_empty():
		return false
	if not _ask_scope.is_empty():
		_conversation.cancel_watch(_ask_scope)
		_ask_scope = ""
	_answer = ""
	var spoke := _conversation.begin_greeting(id, text)
	if not spoke:
		spoke = _speak(pony, text, true)
	if not spoke:
		return false
	var scope := "dialogue:ask:%s:%d" % [id, Time.get_ticks_usec()]
	if not _conversation.await_answer(pony, scope, Callable(self, "_on_answer")):
		return false
	_ask_scope = scope
	return true


## The answer to the pending ask, read once, or "".
func answer() -> String:
	var text := _answer
	_answer = ""
	return text


## The bounded reasoning call. The payload is the initiator's; the reply is the decision.
## `payload.id` and `payload.mode` are required. `options` is the initiator's option list and
## `ask` its ask facts. While a call is in flight this returns null; the caller asks again and the
## finished decision for its id is returned once.
func reason(request: ReasonRequest) -> Reply:
	if request == null or request.payload.is_empty():
		return null
	var payload := request.payload
	var mode := str(payload.get("mode", REASONING.MODE_MARE_OFFER))
	if not REASONING.valid_mode(mode):
		return null
	var scope := str(payload.get("scope", ""))
	if scope.is_empty():
		scope = "reason:%s:%s" % [mode, str(payload.get("id", ""))]
	if scope == "reason:%s:" % mode:
		return null
	if _reason_results.has(scope):
		var ready: Reply = _reason_results[scope]
		_reason_results.erase(scope)
		return ready
	if _reason_pending:
		return null
	var definition := _definition(mode)
	if definition == null or not is_instance_valid(_transport):
		return null
	_definitions[mode] = definition
	var count := _option_rows(payload).size()
	_reason_serial += 1
	var serial := _reason_serial
	_reason_pending = true
	_reason_call = _transport.run(definition, JSON.stringify(REASONING.payload(mode, payload)),
		TRANSPORT.Reply.of(func(reply: String, error: String) -> void:
			_on_reason(mode, scope, serial, payload, count, reply, error)))
	if _reason_call == null:
		_reason_pending = false
		return null
	return null


# --------------------------------------------------------------------------------- internals

## Drop the live reasoning call and every collected decision; a new act or a new world owns the
## field now, so no decision of the old one may start a route.
func _reset_reasoning() -> void:
	if _reason_call != null:
		_reason_call.cancel()
		_reason_call = null
	_reason_serial += 1
	_reason_pending = false
	_reason_results.clear()


func _speak(pony: Node, text: String, once: bool) -> bool:
	if not is_instance_valid(pony) or text.strip_edges().is_empty():
		return false
	var id := PONY_ID.of(pony)
	if id.is_empty():
		return false
	var key := LINES.key("dialogue", "say", "%s:%d" % [id, Time.get_ticks_usec()])
	return LINES.queue(id, text, key, _pony_valid(pony), Callable(), once)


func _pony_valid(pony: Node) -> Callable:
	return func() -> bool:
		return is_instance_valid(pony) and pony.is_inside_tree()


func _on_answer(text: String, error: String) -> void:
	if not error.is_empty():
		return
	_answer = text.strip_edges()


func _definition(mode: String) -> TRANSPORT.Definition:
	var cached: Variant = _definitions.get(mode)
	if cached is TRANSPORT.Definition:
		return cached
	var instruction := REASONING.instruction(mode)
	if instruction.is_empty():
		return null
	var out := TRANSPORT.Definition.new()
	out.id = "dialogue." + mode
	out.instruction = instruction
	return out


func _on_reason(mode: String, scope: String, serial: int, request: Dictionary, count: int,
		reply: String, error: String) -> void:
	if serial != _reason_serial:
		return
	_reason_pending = false
	_reason_call = null
	var parsed := REASONING.parse(mode, reply, error, count)
	var out := Reply.new()
	out.failed = bool(parsed.get("failed", false))
	out.answer = str(parsed.get("answer", ""))
	out.option_index = int(parsed.get("option_index", -1))
	out.out_of_range = bool(parsed.get("out_of_range", false))
	if mode in [REASONING.MODE_MARE_OFFER, REASONING.MODE_ANON_OFFER]:
		out.proposes = bool(parsed.get("offers", false)) and not out.failed
		out.answer = "accept" if (out.proposes or out.out_of_range) else "no_offer"
		if out.proposes:
			var row := _option_at(request, out.option_index)
			out.pose = str(row.get("pose", ""))
			out.private = bool(row.get("private", request.get("private", false)))
	else:
		out.proposes = out.answer == "accept"
		out.pose = str(request.get("pose", ""))
		out.private = bool(request.get("private", false))
	out.line = _proposal_line(request)
	if _reason_results.size() >= MAX_REASON_RESULTS:
		var oldest: Variant = _reason_results.keys()[0]
		_reason_results.erase(oldest)
	_reason_results[scope] = out


func _proposal_line(request: Dictionary) -> String:
	var text := str(request.get("line", "")).strip_edges()
	if not text.is_empty():
		return text
	var ask: Variant = request.get("ask", {})
	if ask is Dictionary and not (ask as Dictionary).is_empty():
		return REASONING.ask_line(ask)
	return ""


func _option_rows(request: Dictionary) -> Array:
	var rows: Variant = request.get("options", [])
	return rows if rows is Array else []


func _option_at(request: Dictionary, index: int) -> Dictionary:
	var rows := _option_rows(request)
	if index < 0 or index >= rows.size():
		return {}
	var row: Variant = rows[index]
	return row if row is Dictionary else {}


func _test(valid: Validity) -> Callable:
	return valid.test if valid != null else Callable()
