extends "res://mods/unfplap/tests/support/suite.gd"
## History's one write: the lasting row, her impression, the world event and the peak.
## The event id is the game stores' dedupe key; the row is one per committed act.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/history/test_commit.gd

const HISTORY := preload("res://mods/unfplap/history/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const STORE := preload("res://mods/unfplap/history/store.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const PONY := "test_mare"
const REPEAT := "test_repeat"


## The game's impression store: one committed row per event id, as the game refuses a repeat.
class FakeImpressions extends Node:
	var rows: Array[Dictionary] = []

	func commit(id: String, data: Dictionary, event_id: String) -> void:
		for row: Dictionary in rows:
			if str(row.get("event_id", "")) == event_id:
				return
		rows.append({"id": id, "event_id": event_id, "data": data})

	func profile(id: String) -> Dictionary:
		for row: Dictionary in rows:
			if str(row.get("id", "")) == id:
				return row.get("data", {})
		return {}


## The world context: the mod state section and the event journal, both refusing a repeat id.
class FakeContext extends Node:
	var state: Dictionary = {}
	var impressions: Node = null
	var events: Array[Dictionary] = []
	var saves := 0

	func _changed() -> void:
		saves += 1

	func record(kind: String, text: String, witnesses: Array, subjects: Array,
			event_id: String) -> void:
		for row: Dictionary in events:
			if str(row.get("event_id", "")) == event_id:
				return
		events.append({"kind": kind, "text": text, "witnesses": witnesses,
			"subjects": subjects, "event_id": event_id})


## The game's stable relationship read and note op: one row per id, one intimacy call per act.
class FakeRelationRuntime extends Node:
	var states: Dictionary = {}
	var intimacy_calls: Array = []

	func bond_state(id: String) -> Dictionary:
		return states.get(id, {})

	func note_intimacy(id: String, kind := "intimacy") -> Dictionary:
		intimacy_calls.append([id, kind])
		return bond_state(id)


class FakeWorld extends Node:
	var world_context: Node = null
	var relationship_runtime: Node = null


## The scene director the history reads through; only its group membership matters.
class FakeDirector extends Node:
	pass


var _context: FakeContext
var _world: FakeWorld
var _director: FakeDirector
var _runtime: FakeRelationRuntime
var _history: HISTORY


func before() -> void:
	_context = FakeContext.new()
	_context.impressions = FakeImpressions.new()
	_context.add_child(_context.impressions)
	_runtime = FakeRelationRuntime.new()
	_runtime.states[PONY] = {"stage": "acquaintance", "love_level": -1}
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.relationship_runtime = _runtime
	_world.add_child(_context)
	_world.add_child(_runtime)
	root.add_child(_world)
	_director = FakeDirector.new()
	_director.add_to_group("conversation_director")
	root.add_child(_director)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	_history = HISTORY.new()


func teardown() -> void:
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Variant in [_world, _director, _history]:
		if is_instance_valid(node):
			(node as Node).free()


func run() -> void:
	_check_complete_act()
	_check_skipped_act()
	_check_repeated_event_id()
	_check_early_end()
	_check_mood_reaches_impression()
	_check_apology_note()
	if failures == 0:
		print("HISTORY_COMMIT_PASS")
	finish()


func _state() -> Dictionary:
	return WORLD.mods().state(ACT_HISTORY.MOD_ID).rows


func _impressions() -> FakeImpressions:
	return _context.impressions as FakeImpressions


func _row(id: String) -> Dictionary:
	var rows: Variant = _state().get(ACT_HISTORY.KEY, {})
	return (rows as Dictionary).get(id, {}) if rows is Dictionary else {}


## One good completed act: the row, the impression with its event, and the peak.
func _check_complete_act() -> void:
	var summary := _summary("act_complete", "great", true)
	summary.quality = 0.91
	summary.mood = "happy"
	summary.romance = 2
	summary.thought = "That was lovely."
	summary.text = "She enjoyed it."
	summary.wants = "More of the same."
	summary.peak_text = "Anon made you feel completely wanted."
	summary.peak_score = 0.8
	var saves_before := _context.saves
	_history.commit_summary(summary)

	var row := _row(PONY)
	check_eq(int(row.get("acts", 0)), 1, "the row counts the act")
	check_eq(str(row.get("last_grade", "")), "great", "the row keeps the grade")
	check_approx(float(row.get("last_quality", 0.0)), 0.91, "the row keeps the quality")
	check_eq(str(row.get("last_text", "")), "She enjoyed it.", "the row keeps the wording")
	check_eq(str(row.get("last_wants", "")), "More of the same.", "the row keeps the wants")
	check(not str(row.get("last_at", "")).is_empty(), "the row is stamped")

	var impressions := _impressions().rows
	check_eq(impressions.size(), 1, "one impression is written")
	check_eq(str(impressions[0].get("event_id", "")), "act_complete:gain",
		"the impression event id is the slot's")
	var data: Dictionary = impressions[0].get("data", {})
	check_eq(str(data.get("mood", "")), "happy", "the impression keeps the mood")
	check_eq(int(data.get("romance", 0)), 2, "the impression keeps the romance")
	check_eq(str(data.get("thought", "")), "That was lovely.", "the impression keeps the thought")

	check_eq(_context.events.size(), 1, "one world event is written")
	check_eq(str(_context.events[0].get("event_id", "")), "act_complete:summary",
		"the world event id is the summary's")
	check_eq(str(_context.events[0].get("kind", "")), "relationship", "the event kind is the row's")
	check_eq(_context.events[0].get("subjects", []), [PONY, "player"],
		"the event names both of them")
	check_eq(_runtime.intimacy_calls, [[PONY, "intimacy"]],
		"a completed act reports intimacy once")
	var intimacy_events := 0
	for event: Dictionary in _context.events:
		if str(event.get("kind", "")) == "intimacy":
			intimacy_events += 1
	check_eq(intimacy_events, 0, "the summary emits no duplicate intimacy event")

	var peak := STORE.peak(PONY)
	check_eq(str(peak.get("text", "")), "Anon made you feel completely wanted.",
		"the peak keeps its exchange")
	check_approx(float(peak.get("score", 0.0)), 0.8, "the peak keeps its score")
	check_eq(str(peak.get("event_id", "")), "act_complete", "the peak names the act")
	check(_context.saves > saves_before, "a committed act saves its state")


## A skipped act writes nothing: no row, no impression, no event, no peak.
func _check_skipped_act() -> void:
	var before_rows := _state().duplicate(true)
	var before_impressions := _impressions().rows.size()
	var before_events := _context.events.size()
	var before_peak := STORE.peak(PONY)
	var before_calls := _runtime.intimacy_calls.size()
	var summary := _summary("act_skipped", "neutral", false)
	summary.skipped = true
	summary.peak_score = 0.9
	summary.peak_text = "never"
	_history.commit_summary(summary)
	check_eq(_state(), before_rows, "a skipped act leaves the stored state alone")
	check_eq(_impressions().rows.size(), before_impressions, "a skipped act writes no impression")
	check_eq(_context.events.size(), before_events, "a skipped act writes no event")
	check_eq(STORE.peak(PONY), before_peak, "a skipped act keeps no peak")
	check_eq(_runtime.intimacy_calls.size(), before_calls, "a skipped act reports no intimacy")


## The same event id twice reaches neither store twice, and never lowers the peak.
func _check_repeated_event_id() -> void:
	var summary := _summary("act_repeat", "good", true, REPEAT)
	summary.quality = 0.7
	summary.peak_text = "First exchange."
	summary.peak_score = 0.6
	_history.commit_summary(summary)
	var score := float(STORE.peak(REPEAT).get("score", 0.0))
	check_eq(str(STORE.peak(REPEAT).get("text", "")), "First exchange.",
		"the first clean act keeps its peak")
	check_approx(score, 0.6, "the first clean act keeps its score")

	var again := _summary("act_repeat", "good", true, REPEAT)
	again.quality = 0.7
	again.peak_text = "Second exchange."
	again.peak_score = 0.2
	_history.commit_summary(again)
	check_approx(float(STORE.peak(REPEAT).get("score", 0.0)), score,
		"a weaker repeat never lowers the peak")
	check_eq(str(STORE.peak(REPEAT).get("text", "")), "First exchange.",
		"a weaker repeat leaves the peak text")


## An early end keeps the early slot, which is its own impression suffix.
func _check_early_end() -> void:
	var before_calls := _runtime.intimacy_calls.size()
	var summary := _summary("act_early_end", "neutral", false)
	summary.ending = Types.FinishReason.EARLY
	summary.quality = 0.2
	_history.commit_summary(summary)
	var found := false
	for row: Dictionary in _impressions().rows:
		if str(row.get("event_id", "")) == "act_early_end:summary":
			found = true
	check(found, "an early end writes the early slot's impression id")
	check(bool(_row(PONY).get("last_quality", -1.0) < 0.5), "the early end keeps its quality")
	check_eq(_runtime.intimacy_calls.size(), before_calls, "an early end reports no intimacy")


## Her lasting mood is the base game's: the summary's mood and romance reach the impression commit
## in the slot the ending owns, and the mod writes no anger of its own.
func _check_mood_reaches_impression() -> void:
	var early := _summary("act_mood_early", "bad", false)
	early.ending = Types.FinishReason.EARLY
	early.quality = 0.1
	early.mood = "sad"
	_history.commit_summary(early)
	var early_row := _impression("act_mood_early:summary")
	check(not early_row.is_empty(), "an early end commits her impression")
	check_eq(str(early_row.get("mood", "")), "sad",
		"the early end's sad mood reaches the impression")
	check(not early_row.has("anger"), "the mod writes no anger of its own")

	var before_calls := _runtime.intimacy_calls.size()
	var stopped := _summary("act_mood_stopped", "bad", false)
	stopped.ending = Types.FinishReason.STOPPED
	stopped.quality = 0.0
	stopped.mood = "annoyed"
	stopped.romance = -1
	_history.commit_summary(stopped)
	check_eq(_runtime.intimacy_calls.size(), before_calls, "a stopped act reports no intimacy")
	var stopped_row := _impression("act_mood_stopped:summary")
	check(not stopped_row.is_empty(), "a forced stop commits her impression")
	check_eq(str(stopped_row.get("mood", "")), "annoyed",
		"the forced stop's annoyed mood reaches the impression")
	check_eq(int(stopped_row.get("romance", 0)), -1,
		"the forced stop's lost romance reaches the impression")


## The apology note still writes its relationship event; the retired end-state values stay for old
## callers but write nothing, so no intimacy event can be counted as an act.
func _check_apology_note() -> void:
	check(HISTORY.NoteKind.has("CANCELLED") and HISTORY.NoteKind.has("CLIMAXED")
		and HISTORY.NoteKind.has("STOPPED"), "the end-state values stay for older callers")
	check(HISTORY.NoteKind.has("APOLOGY"), "the apology note stays")
	for kind: int in [HISTORY.NoteKind.CANCELLED, HISTORY.NoteKind.CLIMAXED,
			HISTORY.NoteKind.STOPPED]:
		var retired_before := _context.events.size()
		_history.note(kind, PONY, "act_retired", 1)
		check_eq(_context.events.size(), retired_before, "a retired end-state note writes nothing")
	var before := _context.events.size()
	_history.note(HISTORY.NoteKind.APOLOGY, PONY, "act_apology")
	check_eq(_context.events.size(), before + 1, "the apology writes one world event")
	var event: Dictionary = _context.events[_context.events.size() - 1]
	check_eq(str(event.get("kind", "")), "relationship", "the apology is a relationship event")
	check(str(event.get("event_id", "")).begins_with("apology:"),
		"the apology keeps its own event id")


## One impression's data for an event id, or empty.
func _impression(event_id: String) -> Dictionary:
	for row: Dictionary in _impressions().rows:
		if str(row.get("event_id", "")) == event_id:
			return row.get("data", {})
	return {}


func _summary(event_id: String, grade: String, positive: bool, id := PONY) -> Types.ActSummary:
	var summary := Types.ActSummary.new()
	summary.pony_id = id
	summary.event_id = event_id
	summary.skipped = false
	summary.grade = grade
	summary.positive = positive
	summary.ending = Types.FinishReason.COMPLETED
	summary.mood = "relaxed" if not positive else "happy"
	summary.romance = 1 if positive else 0
	summary.thought = "A thought."
	summary.text = "A sentence."
	return summary
