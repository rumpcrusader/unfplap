extends RefCounted
## The act's shape conversation: the one offer and one reveal per act, the player line that names a
## form, and the typed policy effects. It asks the body's shape gateway; it never sees a provider,
## a source or the change record the service keeps.
##
## The act fills one reused `Reads` record per step. The body change itself belongs to the service
## and the body component; this part only talks about shapes.

const BODY_CHANGE := preload("../shared/body_change.gd")
const BODY_CHANGE_POLICY := preload("../shared/body_change_policy.gd")
const BODY_FORM := preload("../body/form.gd")
const BODY_HANDLE := preload("../body/body.gd")
const BODY_SHAPE := preload("../body/shape.gd")
const DIALOGUE := preload("../dialogue/api.gd")
const HISTORY := preload("../history/api.gd")
const WORLD := preload("../world/api.gd")
static var L := preload("../shared/log.gd").L("act/shape_talk")
static var C := preload("../config/api.gd").CFG

const FORM_HINT_SHAPE := "her shape is offered"
const FORM_HINT_ASK := "she can be asked for her own form"
const FORM_REVEAL_MEMORY := "form_reveal"
const REACTION_MAX_AGE_S := 6.0
const FORM_REVEAL_FACE := 0.85


## The live values the Act fills before it asks this part for a tick.
class Reads extends RefCounted:
	var mare_id := ""
	var event_id := ""
	## The act is in the ACTIVE phase, the only one the form interaction runs in.
	var active := true
	var climaxes := 0
	var max_climaxes := 0
	var satisfaction := 0.0
	var cue := ""
	var now := 0.0
	## The form beat's writes; missing callables are no-ops.
	var set_face := Callable()
	var add_heat := Callable()
	var set_cue := Callable()
	var set_status := Callable()
	## One finished player line, for the readiness meter's talk scoring.
	var score_talk := Callable()
	## The act's dialogue channel.
	var dialogue: DIALOGUE = null
	var history: HISTORY = null


## One form request's typed answer.
class Answer extends RefCounted:
	var ok := false
	var reason := ""
	var message := ""


var body: BODY_HANDLE = null
var reads: Reads = null
var reveal_done := false
var offer_done := false
var offer_pending := false
var talk_turn := -1
var form_hint_log := ""
var form_hint_debug := false
var _context := BODY_CHANGE_POLICY.BodyChangeActContext.new()
var _pending_target := ""
var _pending_own := false
var _pending_by_player := false
var _pending_change: BODY_CHANGE = null


func _init(body_in: BODY_HANDLE, reads_in: Reads) -> void:
	body = body_in
	reads = reads_in


## Debug mode. The Act writes this once; the log probe reads it, and no other state depends on it.
func set_form_hint_debug(enabled: bool) -> void:
	form_hint_debug = enabled


## The act ended: drop the pending offer and the reused context. The debug label clears so the log
## never names an action the player can no longer take.
func end_act() -> void:
	offer_pending = false
	_context.form = null
	_context.change = null
	form_hint_log = ""
	_pending_change = null
	_pending_target = ""
	_pending_by_player = false
	_pending_own = false


## The HUD's form hint. It is always empty: the reveal and the gift are for the player to
## discover, so the dialogue channel never becomes a HUD row.
func form_hint() -> String:
	return ""


## The game's talk turn is the one interaction channel: no new key and no picker. Readiness
## scores the same turn; this reads it for the source's own words.
func player_line_tick(director: Node) -> void:
	if not reads.active or director == null:
		return
	var turn := _talk_turn(director)
	if turn == talk_turn:
		return
	talk_turn = turn
	var text := str(director.get("_player_text")).strip_edges()
	if text.is_empty():
		return
	if reads.score_talk.is_valid():
		reads.score_talk.call(text)
	_on_player_line(text)


func _talk_turn(director: Node) -> int:
	if director == null:
		return -1
	var value: Variant = director.get("_turn_id")
	return int(value) if value != null else -1


## One player line during a live act. A pending shape offer consumes a named adult mare; a
## source wearing another shape consumes a reveal ask. Everything else is ordinary talk.
func _on_player_line(text: String) -> void:
	if not reads.active:
		return
	var shape := _shape()
	if shape == null:
		return
	if offer_pending:
		var form := shape.named_form(text)
		if not form.is_empty():
			var answer := request(false, form, true)
			if answer.ok:
				offer_pending = false
				hint_tick()
				L.debug("form change named by player id=%s shape=%s", [reads.mare_id, form])
				return
			L.debug("form change named by player refused id=%s shape=%s reason=%s", [
				reads.mare_id, form, answer.reason])
		var note := shape.named_form_note(text)
		if not note.is_empty():
			_status(note)
	if not shape.presented_form_id().is_empty():
		if reveal_done or not shape.asks_form_change(text):
			return
		var result := request(true, "", true)
		if result.ok:
			L.debug("form reveal requested id=%s", [reads.mare_id])
		else:
			L.debug("form reveal refused id=%s reason=%s", [reads.mare_id, result.reason])


## The once-per-act gate stays here, so a refusal before the provider's trigger spends nothing.
func offer_tick() -> void:
	if offer_done or not reads.active:
		return
	var shape := _shape()
	if shape == null:
		offer_done = true
		return
	var policy := shape.policy()
	if policy == null:
		offer_done = true
		return
	if not policy.should_offer(_form_context_for(form(), BODY_CHANGE.Origin.PROVIDER, null)):
		return
	var prompt := policy.offer_prompt().strip_edges()
	if prompt.is_empty():
		offer_done = true
		return
	offer_done = true
	offer_pending = true
	hint_tick()
	L.debug("form shape offer id=%s climaxes=%d", [reads.mare_id, reads.climaxes])
	if not is_instance_valid(WORLD.world_root()) or not is_instance_valid(reads.dialogue):
		return
	var act_id := reads.event_id
	var valid := DIALOGUE.Validity.of(func() -> bool:
		return reads.event_id == act_id and offer_pending)
	var key: String = reads.dialogue.reaction_line(HISTORY.Reaction.FORM_OFFER,
		"%s:form_offer" % act_id, prompt, valid)
	if key.is_empty():
		return
	reads.dialogue.note_reaction(key, reads.cue, reads.now + REACTION_MAX_AGE_S)
	L.debug("utterance kind=reaction key=%s", [key])


## The form state's debug label. It never reaches the act's published values: the HUD keeps no form
## row text in a release or a debug build. The cached label only stops the log repeating itself.
func hint_tick() -> void:
	var next := ""
	if form_hint_debug and reads.active:
		var shape := _shape()
		if shape != null:
			if offer_pending:
				next = FORM_HINT_SHAPE
			elif not reveal_done and not shape.presented_form_id().is_empty():
				next = FORM_HINT_ASK
	if next == form_hint_log:
		return
	form_hint_log = next
	if not next.is_empty():
		L.debug("form hint suppressed \"%s\"", [next])


## Ask for a form change; the body's gateway forwards it. `by_player` marks the player's own ask,
## which is the only exceptional beat and the only one that spends the offer.
func request(true_form: bool, shape_id: String, by_player: bool) -> Answer:
	if not reads.active:
		return _answer(false, "no live act", "No live act.")
	var shape := _shape()
	if shape == null or not shape.active():
		return _answer(false, "no shape-changing source", "No shape-changing mare.")
	if body == null or not body.live():
		return _answer(false, "no body", "No body to change.")
	if body.is_held():
		return _answer(false, "she is held", "She is being held right now.")
	if shape.change() != null:
		return _answer(false, "the source is already changing", "She is already changing.")
	var started := shape.request_own_form(by_player) if true_form \
		else shape.request_form(shape_id, by_player)
	if not started:
		return _answer(false, "the source refused", "She cannot take that form now.")
	_pending_target = shape_id
	_pending_own = true_form
	_pending_by_player = by_player
	_pending_change = shape.change()
	var label := "her true form" if true_form else C.char(shape_id).name
	L.debug("body swap requested target=%s form=%s origin=%d", [
		shape_id if not shape_id.is_empty() else "self",
		"true" if true_form else "named",
		int(BODY_CHANGE.Origin.PLAYER if by_player else BODY_CHANGE.Origin.PROVIDER)])
	return _answer(true, "", "Changing to %s." % label)


## The presented body's form, through the one handle.
func form() -> BODY_FORM.BodyForm:
	return body.form() if body != null else null


## The new body is up; her own form at the player's ask is the exceptional beat. Only the player's
## own call spends the offer; a failed named change puts it back.
func complete_change() -> void:
	var change := _pending_change
	if change == null:
		var shape := _shape()
		if shape != null:
			change = shape.change()
	var target := _pending_target.strip_edges()
	var by_player := _pending_by_player
	var own := _pending_own
	var presented := _shape().presented_form_id() if _shape() != null else ""
	var form := form()
	if presented.is_empty() and form != null and not form.form_id.strip_edges().is_empty():
		presented = form.form_id.strip_edges()
	if not target.is_empty() and presented != target:
		_restore_shape_offer(target, by_player)
		hint_tick()
		L.debug("form change failed id=%s target=%s shape=%s exceptional=false", [
			reads.mare_id, target, presented if not presented.is_empty() else "self"])
		_clear_pending()
		return
	if by_player and own and presented.is_empty():
		if not reveal_done:
			_commit_form_reveal(change)
		hint_tick()
		offer_tick()
		_clear_pending()
		return
	if by_player and not presented.is_empty():
		offer_pending = false
		_apply_offer_accepted(change)
	hint_tick()
	L.debug("form changed id=%s shape=%s exceptional=false", [
		reads.mare_id, presented if not presented.is_empty() else "self"])
	_clear_pending()


## A failed player ask puts the shape offer back. An AI-started change neither spends nor restores
## it, so her own initiative leaves the player's pending offer standing.
func abort_change() -> void:
	var target := _pending_target.strip_edges()
	if _pending_by_player and not target.is_empty():
		_restore_shape_offer(target, true)
	_clear_pending()


func _clear_pending() -> void:
	_pending_target = ""
	_pending_own = false
	_pending_by_player = false
	_pending_change = null


## A failed player ask puts the shape offer back.
func _restore_shape_offer(target: String, by_player: bool) -> void:
	if not by_player or target.is_empty():
		return
	if not offer_done or offer_pending:
		return
	offer_pending = true
	L.debug("form change failed; the shape offer stands again id=%s", [reads.mare_id])


## Once per act: the provider's typed effects become the readiness spike, cue and peak.
## The private thought names her, not the shape; the world event stays non-graphic.
func _commit_form_reveal(change: BODY_CHANGE) -> void:
	var policy := _policy(change)
	var effects: BODY_CHANGE_POLICY.BodyChangeEffects = null
	if policy != null:
		effects = policy.on_reveal(_form_context_for(form(), BODY_CHANGE.Origin.PLAYER, change))
	reveal_done = true
	_face(FORM_REVEAL_FACE)
	_apply_form_effects(effects)
	dispatch_event(BODY_CHANGE_POLICY.ActEvent.REVEALED, change)
	L.debug("form reveal id=%s event=%s readiness=%.0f", [
		reads.mare_id, reads.event_id, reads.satisfaction])


## A player-named shape is the provider's accepted offer. The changelings policy is neutral; a
## future provider may supply its own generic effects.
func _apply_offer_accepted(change: BODY_CHANGE) -> void:
	var policy := _policy(change)
	if policy == null:
		return
	_apply_form_effects(policy.on_offer_accepted(_form_context_for(form(),
		BODY_CHANGE.Origin.PLAYER, change)))
	dispatch_event(BODY_CHANGE_POLICY.ActEvent.OFFER_ACCEPTED, change)


## Execute one typed effect value. `0`/`""` means none, so a neutral value is a no-op.
func _apply_form_effects(effects: BODY_CHANGE_POLICY.BodyChangeEffects) -> void:
	if effects == null or effects.is_empty():
		return
	if reads.active:
		if effects.heat > 0.0 and reads.add_heat.is_valid():
			reads.add_heat.call(effects.heat)
		if not effects.cue.is_empty() and reads.set_cue.is_valid():
			reads.set_cue.call(effects.cue)
	if effects.memory_kind.is_empty() and effects.peak <= 0.0:
		return
	if reads.history == null:
		return
	if effects.memory_kind == FORM_REVEAL_MEMORY:
		reads.history.commit(reads.history.form_reveal_impression(reads.mare_id, reads.event_id))
	if effects.peak > 0.0:
		reads.history.record_peak(reads.history.form_reveal_peak(
			reads.mare_id, reads.event_id, effects.peak))


## The provider's typed offer/reveal policy, or null. The gateway owns the provider lookup.
func _policy(_change: BODY_CHANGE = null) -> BODY_CHANGE_POLICY:
	var shape := _shape()
	return shape.policy() if shape != null else null


## Fill the reused typed act context the provider policy reads. The offer tick runs every live
## frame, so this writes fields and never allocates.
func _form_context_for(form: BODY_FORM.BodyForm, origin: BODY_CHANGE.Origin,
		change: BODY_CHANGE) -> BODY_CHANGE_POLICY.BodyChangeActContext:
	var value := _context
	value.pony_id = reads.mare_id
	value.form = form
	value.change = change
	value.origin = origin
	value.state = change.state if change != null else BODY_CHANGE.State.REQUESTED
	value.offer_pending = offer_pending
	value.reveal_used = reveal_done
	value.by_player = origin == BODY_CHANGE.Origin.PLAYER
	value.pony_climaxes = reads.climaxes
	value.max_climaxes = reads.max_climaxes
	value.act_active = reads.active
	return value


## Dispatch one generic act milestone to the provider policy. The context is the reused act value;
## a provider that does not care keeps the base no-op.
func dispatch_event(event: BODY_CHANGE_POLICY.ActEvent, change: BODY_CHANGE = null) -> void:
	var policy := _policy(change)
	if policy == null:
		return
	var origin := change.origin if change != null else BODY_CHANGE.Origin.PROVIDER
	policy.on_act_event(event, _form_context_for(form(), origin, change))


func _shape() -> BODY_SHAPE:
	return body.shape() if body != null else null


func _face(smile: float) -> void:
	if reads.set_face.is_valid():
		reads.set_face.call(smile)


func _status(text: String) -> void:
	if reads.set_status.is_valid():
		reads.set_status.call(text)


func _answer(ok: bool, reason: String, message: String) -> Answer:
	var out := Answer.new()
	out.ok = ok
	out.reason = reason
	out.message = message
	return out
