extends RefCounted
## The act's body-change part: the swap record, the watcher decision and the form request. It owns
## the policy; `BodySession` owns the body claims and the Act supplies the six scene hooks. The part
## decides when, owns the record and the once-per-act form interaction; it never binds a body.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const BODY_CHANGE := preload("res://mods/unfplap/shared/body_change.gd")
const BODY_CHANGE_POLICY := preload("res://mods/unfplap/shared/body_change_policy.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const BODY_CHANGE_SOURCE := preload("res://mods/unfplap/body_change/source.gd")
const BODY_FORM := preload("res://mods/unfplap/shared/body_form.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const HT := preload("handover/types.gd")
const BODY_SESSION := preload("body/session.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/handover")

## Watcher cadence and the watchdog that gives up on a swap with no new body.
## The provider observes its own pack faster, so a longer wait means no body is coming.
const BODY_SWAP_POLL_S := 0.1
const BODY_SWAP_WATCHDOG_S := 8.0
## Grace after the source stops changing: a body it still reports is adopted by the Act.
const BODY_SWAP_ADOPT_GRACE_S := 0.5

## The debug log's form-state labels. They never reach the act's published values.
const FORM_HINT_ASK := "Say to her: ask to see the real her."
const FORM_HINT_SHAPE := "Say to her: name the pony she should wear."
## The effects memory kind the provider may carry for the reveal's impression.
const FORM_REVEAL_MEMORY := "form_reveal"
## The fixed lifetime of the form offer's reaction slot; no settings row produces it.
const REACTION_MAX_AGE_S := 30.0

var reads := HT.Reads.new()
## The act's body part: the one claim lifecycle the release and resume call.
var body: BODY_SESSION = null
## The Act's six scene and input hooks; null only in a part that has already been released.
var hooks: HT.Hooks = null
var history: HISTORY = null
## The world body-change service the form reads go through; null in a suite.
var body_change: BODY_CHANGE_SERVICE = null

var suspended := false
## The release plan ran but reported failure: the Act must end instead of resuming.
var suspend_failed := false
var change: BODY_CHANGE = null
var new_pony: Node = null
var pose := ""
var shape_confirmed := false
var elapsed := 0.0
var clock := 0.0
## The auto stroke's on/off state across a body swap. Its pace, band and shape stay in readiness.
var auto_on := false
## The change the watcher just found for the `SUSPEND` action.
var candidate: BODY_CHANGE = null
var fail_reason := ""
## The form interaction: one offer and one reveal per act, the reused policy context and the
## player's line turn.
var reveal_done := false
var offer_done := false
var offer_pending := false
var context: BODY_CHANGE_POLICY.BodyChangeActContext = \
	BODY_CHANGE_POLICY.BodyChangeActContext.new()
var talk_turn := -1
## The debug log's cached form label; an unchanged label is not logged again.
var form_hint_log := ""
## Debug mode: only then may the log name the form state.
var form_hint_debug := false


func _init(reads_in: HT.Reads, body_in: BODY_SESSION, hooks_in: HT.Hooks,
		history_in: HISTORY = null, body_change_in: BODY_CHANGE_SERVICE = null) -> void:
	reads = reads_in
	body = body_in
	hooks = hooks_in
	history = history_in
	body_change = body_change_in


## Break the Act <-> handover <-> session cycle once the act is done. Idempotent; the part is inert
## afterwards.
func release_graph() -> void:
	body = null
	hooks = null
	change = null
	new_pony = null
	reads = null
	history = null
	body_change = null


## One watcher or suspended-act tick; it only returns the action the Act applies.
func tick(delta: float) -> int:
	candidate = null
	if suspend_failed:
		return HT.Action.FAIL
	if reads.restoring:
		return _restore_tick()
	if suspended:
		return _suspended_tick(delta)
	if not reads.live:
		return HT.Action.NONE
	clock -= delta
	if clock > 0.0:
		return HT.Action.NONE
	clock = BODY_SWAP_POLL_S
	var body := reads.pony
	var live := active_change_for(body)
	if live == null or live.previous_body != body:
		return HT.Action.NONE
	if not change_changing(live):
		return HT.Action.NONE
	candidate = live
	return HT.Action.SUSPEND


## Record the change the Act is about to release the old body for. The Act keeps the release
## order; this record is what the adoption and the one resume read.
func begin(swap_change: BODY_CHANGE) -> void:
	if suspended or swap_change == null:
		return
	suspended = true
	suspend_failed = false
	change = swap_change
	new_pony = null
	shape_confirmed = false
	elapsed = 0.0
	pose = reads.pose_id


## Adopting the new body binds the record, not the act: the Act moves under the body and the
## resume stays the watcher's.
func adopt(swap_body: Node) -> void:
	if not suspended or not is_instance_valid(swap_body):
		return
	new_pony = swap_body


## Release the old body for a change; the act keeps its state.
## True only when this call released it: the Act applies one action, never a repeat. A release plan
## that fails sets `suspend_failed` and still returns true, because the act must end instead of
## running half-released.
func release(swap_change: BODY_CHANGE) -> bool:
	if suspended or not reads.live or swap_change == null or body == null \
			or body.mare() == null:
		return false
	var target := body.mare().node()
	if target == null or swap_change.previous_body != target:
		return false
	if not change_changing(swap_change):
		return false
	# Another system holding her would keep the old body as the act's owner. Release it before the
	# flame takes the body; a failed release is logged and the watchdog still decides.
	if body.mare().is_held() and (hooks == null or not hooks.release_carry()):
		L.debug("body swap: could not release the held body")
	begin(swap_change)
	var source := change_source(swap_change)
	L.debug("body swap suspend source=%s target=%s origin=%d form=%s pose=%s depth=%.3f climaxes=%d", [
		source.source_id() if source != null else "?", swap_change.target_form_id,
		int(swap_change.origin), change_form_id(swap_change), pose, reads.depth,
		reads.climaxes])
	# The auto stroke stops before the body claims go, so no move lands on the body being released.
	if hooks != null:
		hooks.remember_auto()
	if not body.suspend_for_swap():
		suspend_failed = true
		if hooks != null:
			hooks.resume_auto()
		return true
	return true


## Resume the same act on the adopted body, rebuilding the body-bound systems in order.
## State and history survive; a missing body or a refused pose returns false and ends through the
## one exit. The change record is captured before `finish()` clears it.
func resume() -> bool:
	if not suspended:
		return false
	var swap_change := change
	var changed := is_instance_valid(new_pony)
	var confirmed := shape_confirmed
	var target: Node3D = new_pony as Node3D if is_instance_valid(new_pony) else reads.pony
	if not is_instance_valid(target) or body == null:
		abort()
		return false
	# `new_pony` is set only by the Act's roster-checked adopt_pending_body hook.
	finish()
	if not body.resume_after_swap(target, _form_for(target)):
		abort()
		return false
	if hooks != null:
		hooks.sync_hud()
		hooks.resume_auto()
		hooks.open_vr()
	L.debug("body swap resumed form=%s pose=%s depth=%.3f climaxes=%d", [
		change_form_id(swap_change), pose, reads.depth, reads.climaxes])
	complete_resume(swap_change, changed, confirmed)
	if changed:
		dispatch_event(BODY_CHANGE_POLICY.ActEvent.FORM_SETTLED, swap_change)
	return true


## The roster fallback: a body changed without a provider record. This is still Handover policy,
## not a direct session call from the Act. The not-live path binds the handle only, so Start still
## builds the pose on the replacement body.
func adopt_roster_body(target: Node3D) -> bool:
	if not is_instance_valid(target):
		return false
	if suspended:
		adopt(target)
		return true
	if body == null:
		return false
	if not body._is_live():
		body._adopt_handle(target, _form_for(target))
		if hooks != null:
			hooks.sync_hud()
		return true
	if body.mare() != null and body.mare().is_held() \
			and (hooks == null or not hooks.release_carry()):
		L.debug("body swap: could not release the held body")
	if hooks != null:
		hooks.remember_auto()
	if not body.suspend_for_swap():
		suspend_failed = true
		if hooks != null:
			hooks.resume_auto()
		return true
	if not body.resume_after_swap(target, _form_for(target)):
		return false
	if hooks != null:
		hooks.sync_hud()
		hooks.resume_auto()
		hooks.open_vr()
	return true


## The form the presented body carries, through the body-change service; the handle is the one
## read, never the stale roster record.
func _form_for(target: Node3D) -> BODY_FORM.BodyForm:
	if is_instance_valid(body_change) and is_instance_valid(target):
		var form := body_change.form_for(target)
		if form != null:
			return form
	return BODY_FORM.default_form(target)


## The new body is ready and the Act resumes. The cadence restarts so the first live tick does not
## read the service again.
func finish() -> void:
	suspended = false
	suspend_failed = false
	change = null
	new_pony = null
	shape_confirmed = false
	elapsed = 0.0
	clock = BODY_SWAP_POLL_S


## The act ended through the one exit: drop the swap record and the pending marker.
func abort() -> void:
	suspended = false
	suspend_failed = false
	change = null
	new_pony = null
	shape_confirmed = false
	auto_on = false
	elapsed = 0.0


## The pending auto stroke state the resume restores. The Act reads the generator; the record
## keeps the value across the release.
func remember_auto(active: bool) -> void:
	auto_on = active


func clear_auto() -> void:
	auto_on = false


## Ask for a form change; it only starts one, the watcher suspends on a later tick.
## `by_player` marks the player's own ask, which is the only exceptional beat.
func request(true_form: bool, shape_id: String, by_player: bool) -> HT.Answer:
	if suspended:
		return _answer(false, "a form change is already in progress",
			"A form change is already in progress.")
	if not reads.live:
		return _answer(false, "no live act", "No live act.")
	var pony := reads.pony
	if pony == null or body == null or body.mare() == null:
		return _answer(false, "no body", "No body to change.")
	if body.mare().is_held():
		return _answer(false, "she is held", "She is being held right now.")
	var owner := service()
	if owner == null:
		return _answer(false, "no shape-changing source", "No shape-changing mare.")
	if active_change_for(pony) != null:
		return _answer(false, "the source is already changing", "She is already changing.")
	var origin := BODY_CHANGE.Origin.PLAYER if by_player else BODY_CHANGE.Origin.PROVIDER
	var started := false
	if true_form:
		started = owner.request_own_form(pony, origin)
	else:
		started = owner.request_form(pony, shape_id, origin)
	if not started:
		return _answer(false, "the source refused", "She cannot take that form now.")
	var label := "her true form" if true_form else C.char(shape_id).name
	L.debug("body swap requested target=%s form=%s origin=%d pose=%s depth=%.3f climaxes=%d", [
		shape_id if not shape_id.is_empty() else "self",
		"true" if true_form else "named", int(origin), pose, reads.depth, reads.climaxes])
	return _answer(true, "", "Changing to %s." % label)


## The presented body's form: the handle is the one read, never the roster record the Act filled.
func form() -> BODY_FORM.BodyForm:
	if body != null and body.mare() != null:
		return body.mare().form()
	return BODY_FORM.default_form(reads.pony if reads != null else null)


## The act pony's provider, through the body-change service's typed source lookup. The part knows
## the contract, not the installed pack.
func source() -> BODY_CHANGE_SOURCE:
	var owner := service()
	var body := reads.pony
	if owner == null or body == null:
		return null
	return owner.source_for(body)


## The world body-change service, or null in a part without it (a suite or a lab harness).
func service() -> BODY_CHANGE_SERVICE:
	if not is_instance_valid(WORLD.world_root()):
		return null
	return body_change if is_instance_valid(body_change) else null


## The active change for one presented body, through the service's typed per-body read.
func active_change_for(body: Node3D) -> BODY_CHANGE:
	var owner := service()
	if owner == null or not is_instance_valid(body):
		return null
	return owner.active_change_for(body)


## The typed provider behind a change, or null when the handle is not the source base.
func change_source(swap_change: BODY_CHANGE) -> BODY_CHANGE_SOURCE:
	if swap_change == null or not is_instance_valid(swap_change.source):
		return null
	if not swap_change.source is BODY_CHANGE_SOURCE:
		return null
	return swap_change.source


## True while the typed provider reports its own change in progress and its pack active.
func change_changing(swap_change: BODY_CHANGE) -> bool:
	var owner := change_source(swap_change)
	return owner != null and owner.is_active() and owner.change_in_progress()


func change_form_id(swap_change: BODY_CHANGE) -> String:
	if swap_change == null or swap_change.form == null:
		return ""
	return swap_change.form.form_id.strip_edges()


func _suspended_tick(delta: float) -> int:
	elapsed += delta
	var swap_change := change
	var changing := change_changing(swap_change)
	var body := reads.pony
	if is_instance_valid(new_pony):
		if _swap_ready(swap_change, changing):
			return HT.Action.RESUME
		if elapsed >= BODY_SWAP_WATCHDOG_S:
			L.debug("body swap watchdog; the new body never reported the shape, resuming")
			return HT.Action.RESUME
		return HT.Action.NONE
	if not changing:
		if _late_body_pending(swap_change):
			if is_instance_valid(new_pony) and _swap_ready(swap_change, changing):
				return HT.Action.RESUME
			return HT.Action.NONE
		# The read is the roster's current body, so a different live body is the replacement the
		# source already presented. Resuming on it is the adoption; only no body is a failure.
		if is_instance_valid(body):
			L.debug("body swap settled; resuming on the presented body pony=%s", [str(body.name)])
			return HT.Action.RESUME
		return _fail("the source stopped without a new body")
	if elapsed >= BODY_SWAP_WATCHDOG_S:
		if is_instance_valid(body):
			L.debug("body swap watchdog; a body survives, resuming")
			return HT.Action.RESUME
		return _fail("watchdog expired with no body")
	return HT.Action.NONE


## True when the new body is ready to resume the act: the shape it wears is the requested target,
## or the source has finished. A true-form target is empty, so an own body is ready at once.
func _swap_ready(swap_change: BODY_CHANGE, changing: bool) -> bool:
	var target := swap_change.target_form_id.strip_edges() if swap_change != null else ""
	var shape := _presented_shape(swap_change, new_pony)
	if target.is_empty():
		if shape.is_empty():
			shape_confirmed = true
			return true
		return not changing
	if shape == target:
		shape_confirmed = true
		return true
	return not changing


## The form the adopted body actually presents, through the typed provider hook.
func _presented_shape(swap_change: BODY_CHANGE, body: Node) -> String:
	var owner := change_source(swap_change)
	if owner == null or not is_instance_valid(body) or not body is Node3D:
		return ""
	return owner.presented_form_id(body).strip_edges()


## Keep the act suspended while the change still reports a new body: resuming the old body here
## would attach a second act to the new one.
func _late_body_pending(swap_change: BODY_CHANGE) -> bool:
	if swap_change == null:
		return false
	var newcomer := swap_change.next_body
	if not is_instance_valid(newcomer) or newcomer == swap_change.previous_body:
		return false
	if elapsed < BODY_SWAP_ADOPT_GRACE_S:
		return true
	return hooks != null and hooks.adopt_pending_body(newcomer)


## A change her AI starts inside the restore window can free the body under the act before the
## one exit has returned its state; finish the restore now, the act is already ending.
func _restore_tick() -> int:
	var body := reads.pony
	if body == null:
		return HT.Action.NONE
	var live := active_change_for(body)
	if live == null or live.previous_body != body:
		return HT.Action.NONE
	if not change_changing(live):
		return HT.Action.NONE
	L.debug("body swap during restore; ending through the one exit")
	return HT.Action.END_RESTORE


## Clear the swap and let the Act end through the one exit. A lost body is not an act to resume.
func _fail(reason: String) -> int:
	fail_reason = reason
	suspended = false
	suspend_failed = false
	change = null
	new_pony = null
	shape_confirmed = false
	auto_on = false
	return HT.Action.FAIL


func _answer(ok: bool, reason: String, message: String) -> HT.Answer:
	var out := HT.Answer.new()
	out.ok = ok
	out.reason = reason
	out.message = message
	return out

# ------------------------------------------------------------------------- form interaction


## Debug mode. The Act writes this once; the log probe reads it, and no other state depends on it.
func set_form_hint_debug(enabled: bool) -> void:
	form_hint_debug = enabled


## The act ended: drop the pending offer and the reused context. The debug label clears so the log
## never names an action the player can no longer take.
func end_act() -> void:
	offer_pending = false
	context.form = null
	context.change = null
	form_hint_log = ""


## The HUD's form hint. It is always empty: the reveal and the gift are for the player to
## discover, so the dialogue channel never becomes a HUD row.
func form_hint() -> String:
	return ""


## The game's talk turn is the one interaction channel: no new key and no picker. Readiness
## scores the same turn; this reads it for the source's own words.
func player_line_tick(director: Node) -> void:
	if not reads.active or suspended or director == null:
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
	if not reads.active or suspended:
		return
	var provider := source()
	if provider == null:
		return
	if offer_pending:
		var shape := _source_named_form(provider, text)
		if not shape.is_empty():
			var answer := request(false, shape, true)
			if answer.ok:
				offer_pending = false
				hint_tick()
				L.debug("form change named by player id=%s shape=%s", [reads.mare_id, shape])
				return
			L.debug("form change named by player refused id=%s shape=%s reason=%s", [
				reads.mare_id, shape, answer.reason])
		var note := _source_named_note(provider, text)
		if not note.is_empty():
			_status(note)
	if not _source_current_shape(provider).is_empty():
		if reveal_done or not _source_asks_form_change(provider, text):
			return
		var result := request(true, "", true)
		if result.ok:
			L.debug("form reveal requested id=%s", [reads.mare_id])
		else:
			L.debug("form reveal refused id=%s reason=%s", [reads.mare_id, result.reason])


## The once-per-act gate stays here, so a refusal before the provider's trigger spends nothing.
func offer_tick() -> void:
	if offer_done or suspended or not reads.active:
		return
	var provider := source()
	if provider == null:
		# This pony has no shape source, and one cannot join a live act; stop asking every tick.
		offer_done = true
		return
	var policy := _policy(provider)
	if policy == null:
		# A provider without a policy never offers; one cannot join a live act.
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
		return not suspended and reads.event_id == act_id and offer_pending)
	var key: String = reads.dialogue.reaction_line(HISTORY.Reaction.FORM_OFFER,
		"%s:form_offer" % act_id, prompt, valid)
	if key.is_empty():
		return
	reads.dialogue.note_reaction(key, reads.cue, reads.now + REACTION_MAX_AGE_S)
	L.debug("utterance kind=reaction key=%s", [key])


## The form state's debug label. It never reaches the act's published values: the HUD keeps no form row
## text in a release or a debug build. The cached label only stops the log repeating itself.
func hint_tick() -> void:
	var next := ""
	if form_hint_debug and reads.active and not suspended:
		var provider := source()
		if provider != null:
			if offer_pending:
				next = FORM_HINT_SHAPE
			elif not reveal_done and not _source_current_shape(provider).is_empty():
				next = FORM_HINT_ASK
	if next == form_hint_log:
		return
	form_hint_log = next
	if not next.is_empty():
		L.debug("form hint suppressed \"%s\"", [next])


## The new body is up; her own form at the player's ask is the exceptional beat.
## Only the player's own call spends the offer; a failed named change puts it back.
func complete_resume(swap_change: BODY_CHANGE, changed: bool, confirmed := false) -> void:
	var provider := change_source(swap_change)
	var target := swap_change.target_form_id.strip_edges() if swap_change != null else ""
	var by_player := swap_change != null and swap_change.origin == BODY_CHANGE.Origin.PLAYER
	if not changed:
		_restore_shape_offer(target, by_player)
		hint_tick()
		return
	var shape := _source_current_shape(provider)
	if shape.is_empty() and confirmed and swap_change != null and swap_change.form != null:
		shape = swap_change.form.form_id.strip_edges()
	if shape.is_empty() and not target.is_empty() and confirmed:
		shape = target
	if not target.is_empty() and shape != target:
		_restore_shape_offer(target, by_player)
		hint_tick()
		L.debug("form change failed id=%s target=%s shape=%s exceptional=false", [
			reads.mare_id, target, shape if not shape.is_empty() else "self"])
		return
	if by_player and target.is_empty() and shape.is_empty() and provider != null:
		if not reveal_done:
			_commit_form_reveal(swap_change)
		hint_tick()
		offer_tick()
		return
	if by_player and not shape.is_empty():
		offer_pending = false
		_apply_offer_accepted(swap_change)
	hint_tick()
	L.debug("form changed id=%s shape=%s exceptional=false", [
		reads.mare_id, shape if not shape.is_empty() else "self"])


## A failed player ask puts the shape offer back. An AI-started change neither spends nor restores
## it, so her own initiative leaves the player's pending offer standing.
func _restore_shape_offer(target: String, by_player: bool) -> void:
	if not by_player or target.is_empty():
		return
	if not offer_done or offer_pending:
		return
	offer_pending = true
	L.debug("form change failed; the shape offer stands again id=%s", [reads.mare_id])


## Once per act: the provider's typed effects become the readiness spike, cue and peak.
## The private thought names her, not the shape; the world event stays non-graphic.
func _commit_form_reveal(swap_change: BODY_CHANGE) -> void:
	var policy := _policy(change_source(swap_change))
	var effects: BODY_CHANGE_POLICY.BodyChangeEffects = null
	if policy != null:
		effects = policy.on_reveal(_form_context_for(form(), BODY_CHANGE.Origin.PLAYER, swap_change))
	reveal_done = true
	_face(0.85)
	_apply_form_effects(effects)
	dispatch_event(BODY_CHANGE_POLICY.ActEvent.REVEALED, swap_change)
	L.debug("form reveal id=%s event=%s readiness=%.0f", [
		reads.mare_id, reads.event_id, reads.satisfaction])


## A player-named shape is the provider's accepted offer. The changelings policy is neutral; a
## future provider may supply its own generic effects.
func _apply_offer_accepted(swap_change: BODY_CHANGE) -> void:
	var policy := _policy(change_source(swap_change))
	if policy == null:
		return
	_apply_form_effects(policy.on_offer_accepted(_form_context_for(form(),
		BODY_CHANGE.Origin.PLAYER, swap_change)))
	dispatch_event(BODY_CHANGE_POLICY.ActEvent.OFFER_ACCEPTED, swap_change)


## Execute one typed effect value. `0`/`""` means none, so a neutral value is a no-op.
func _apply_form_effects(effects: BODY_CHANGE_POLICY.BodyChangeEffects) -> void:
	if effects == null or effects.is_empty():
		return
	if reads.active:
		if effects.heat > 0.0:
			_heat(effects.heat)
		if not effects.cue.is_empty():
			_cue(effects.cue)
	if effects.memory_kind.is_empty() and effects.peak <= 0.0:
		return
	if not is_instance_valid(history):
		return
	if effects.memory_kind == FORM_REVEAL_MEMORY:
		history.commit(history.form_reveal_impression(reads.mare_id, reads.event_id))
	if effects.peak > 0.0:
		history.record_peak(history.form_reveal_peak(reads.mare_id, reads.event_id, effects.peak))


## The provider's typed offer/reveal policy, or null. The part knows the contract, not the
## installed pack.
func _policy(candidate: BODY_CHANGE_SOURCE = null) -> BODY_CHANGE_POLICY:
	var owner := service()
	if owner != null and is_instance_valid(reads.pony):
		var policy := owner.policy_for(reads.pony)
		if policy != null:
			return policy
	if candidate == null:
		candidate = source()
	if candidate == null:
		return null
	return candidate.policy()


## Fill the reused typed act context the provider policy reads. The offer tick runs every live
## frame, so this writes fields and never allocates.
func _form_context_for(form: BODY_FORM.BodyForm, origin: BODY_CHANGE.Origin,
		swap_change: BODY_CHANGE) -> BODY_CHANGE_POLICY.BodyChangeActContext:
	var value := context
	value.pony_id = reads.mare_id
	value.form = form
	value.change = swap_change
	value.origin = origin
	value.state = swap_change.state if swap_change != null else BODY_CHANGE.State.REQUESTED
	value.offer_pending = offer_pending
	value.reveal_used = reveal_done
	value.by_player = origin == BODY_CHANGE.Origin.PLAYER
	value.pony_climaxes = reads.climaxes
	value.max_climaxes = reads.max_climaxes
	value.act_active = reads.active and not suspended
	return value


## Dispatch one generic act milestone to the provider policy. The context is the reused act value;
## a provider that does not care keeps the base no-op.
func dispatch_event(event: BODY_CHANGE_POLICY.ActEvent, swap_change: BODY_CHANGE = null) -> void:
	var policy := _policy(change_source(swap_change))
	if policy == null:
		return
	var origin := swap_change.origin if swap_change != null else BODY_CHANGE.Origin.PROVIDER
	policy.on_act_event(event, _form_context_for(form(), origin, swap_change))


func _source_current_shape(provider: BODY_CHANGE_SOURCE) -> String:
	var body := reads.pony
	if provider == null or body == null:
		return ""
	return provider.presented_form_id(body).strip_edges()


func _source_asks_form_change(provider: BODY_CHANGE_SOURCE, text: String) -> bool:
	return provider != null and provider.asks_form_change(text)


func _source_named_form(provider: BODY_CHANGE_SOURCE, text: String) -> String:
	if provider == null:
		return ""
	return provider.named_form(text).strip_edges()


func _source_named_note(provider: BODY_CHANGE_SOURCE, text: String) -> String:
	if provider == null:
		return ""
	return provider.named_form_note(text).strip_edges()


func _face(smile: float) -> void:
	if reads.set_face.is_valid():
		reads.set_face.call(smile)


func _heat(amount: float) -> void:
	if reads.add_heat.is_valid():
		reads.add_heat.call(amount)


func _cue(text: String) -> void:
	if reads.set_cue.is_valid():
		reads.set_cue.call(text)


func _status(text: String) -> void:
	if reads.set_status.is_valid():
		reads.set_status.call(text)
