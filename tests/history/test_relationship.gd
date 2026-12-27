extends "res://mods/unfplap/tests/support/suite.gd"
## The world's relationship view against the game's real bond store: the stable bond-state read,
## the completed-act note, and the call/event handshake in both bond modes. The game scripts are
## the doubles here; only the store and the runtime are real.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/history/test_relationship.gd

const HISTORY := preload("res://mods/unfplap/history/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const BOND := preload("res://world/relationships/bond_rules.gd")
const BONDS := preload("res://world/relationships/player_bonds.gd")
const RUNTIME := preload("res://world/relationships/relationship_runtime.gd")

const PONY := "rarity"
const GAME_ID := "charity"


## The world context: the mod state, the event journal and the two signals the store reads.
class FakeContext extends Node:
	signal event_recorded(event: Dictionary)
	var state: Dictionary = {}
	var impressions: Node = null
	var events: Array[Dictionary] = []
	var _read_only := false
	var saves := 0

	func _changed() -> void:
		saves += 1

	func valid_id(_id: String) -> bool:
		return true

	func record(kind: String, text: String, witnesses: Array = [], subjects: Array = [],
			event_id := "", place := "") -> String:
		for row: Dictionary in events:
			if str(row.get("id", "")) == event_id:
				return ""
		var event := {"id": event_id, "kind": kind, "text": text, "witnesses": witnesses,
			"subjects": subjects, "place": place}
		events.append(event)
		event_recorded.emit(event.duplicate(true))
		return event_id


## The game's impression store surface the bond store and history touch.
class FakeImpressions extends Node:
	const GRUDGE := {"prompt_at": 5.0}
	var rows: Array[Dictionary] = []
	var romance := 0
	var deeds: Array = []

	func commit(id: String, data: Dictionary, event_id: String) -> void:
		for row: Dictionary in rows:
			if str(row.get("event_id", "")) == event_id:
				return
		rows.append({"id": id, "event_id": event_id, "data": data})

	func profile(id: String) -> Dictionary:
		for row: Dictionary in rows:
			if str(row.get("id", "")) == id:
				var data: Dictionary = row.get("data", {})
				data["love"] = romance
				return data
		return {"mood": "neutral", "love": romance}

	func xp_for(_id: String) -> Dictionary:
		return {"friendship": 0, "romance": romance}

	func grudge(_id: String) -> float:
		return 0.0

	func heard_about(_id: String) -> String:
		return ""

	func note_deed(victim: String, kind: String, weight: float, _save := true) -> void:
		deeds.append([victim, kind, weight])


class FakeWorld extends Node:
	var world_context: Node = null
	var relationship_runtime: Node = null


class FakeDirector extends Node:
	pass


var _context: FakeContext
var _impressions: FakeImpressions
var _world: FakeWorld
var _director: FakeDirector
var _runtime: Variant
var _bonds: Variant
var _history: HISTORY


func before() -> void:
	_setup()


func teardown() -> void:
	_teardown_world()
	BOND.DYNAMIC = false


func run() -> void:
	_check_legacy()
	_check_dynamic()
	if failures == 0:
		print("HISTORY_RELATIONSHIP_PASS")
	finish()


func _setup() -> void:
	_context = FakeContext.new()
	_impressions = FakeImpressions.new()
	_context.impressions = _impressions
	_context.add_child(_impressions)
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_director = FakeDirector.new()
	_director.add_to_group("conversation_director")
	root.add_child(_director)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	_bonds = BONDS.new()
	root.add_child(_bonds)
	_bonds.bind(_context)
	_bonds.register(GAME_ID, true)
	_runtime = RUNTIME.new()
	_runtime.bonds = _bonds
	_runtime.name = "RelationshipRuntime"
	_world.relationship_runtime = _runtime
	_world.add_child(_runtime)
	WORLD.bind_world(_world)
	_history = HISTORY.new()


func _teardown_world() -> void:
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Variant in [_world, _bonds, _director, _history]:
		if is_instance_valid(node):
			(node as Node).free()
	_world = null
	_runtime = null
	_bonds = null
	_director = null
	_history = null


## The legacy/default store: a completed act is casual or committed, and only the completion path
## reports it. A stop or an early end changes no intimacy count.
func _check_legacy() -> void:
	var state := WORLD.relationship().bond_state(PONY)
	check(state.found and state.stage == "acquaintance", "the stable read answers a new record")
	check(not WORLD.relationship().friends_only(_bonds, PONY),
		"a fresh bond is not friendship-only")
	check(_bonds.choose_friendship(GAME_ID, true), "the player can choose friendship only")
	check(WORLD.relationship().friends_only(_bonds, PONY),
		"the relationship view reads the friendship-only choice")
	check(_bonds.choose_friendship(GAME_ID, false), "the player can reopen friendship")
	check(not WORLD.relationship().friends_only(_bonds, PONY),
		"the relationship view follows the reopened choice")
	var events_before := _context.events.size()
	_history.commit_summary(_summary("legacy_complete", Types.FinishReason.COMPLETED))
	var rows: int = (_states().get("player_bonds", {}) as Dictionary).get("records", {}).size()
	var row := _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), 1, "a completed legacy act counts as casual")
	check_eq(int(row.get("close", 0)), 0, "a casual legacy act is not committed")
	check_eq(int(row.get("rushed", 0)), 1, "an act before a crush is rushed")
	check(_impressions.rows.size() > 0, "the impression still commits")
	check(_context.events.size() > events_before, "the summary event still records")
	check_eq(_intimacy_events(), 0, "the summary records no intimacy event")
	var after_complete := int(row.get("casual", 0))

	_history.commit_summary(_summary("legacy_stopped", Types.FinishReason.STOPPED))
	_history.commit_summary(_summary("legacy_early", Types.FinishReason.EARLY))
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), after_complete,
		"a stopped or early act adds no legacy intimacy")

	var committed := _bonds.call("record_for", GAME_ID) as Dictionary
	committed["stage"] = "dating"
	_bonds.call("_save", GAME_ID, committed)
	var before_close := int((_bonds.call("record_for", GAME_ID) as Dictionary).get("close", 0))
	_history.commit_summary(_summary("legacy_committed", Types.FinishReason.COMPLETED))
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("close", 0)), before_close + 1,
		"a completed dating act counts as committed")
	check_eq(int(row.get("casual", 0)), after_complete,
		"a committed legacy act adds no casual count")
	check_eq(rows, _states().get("player_bonds", {}).get("records", {}).size(),
		"the legacy record stays one row")


## The dynamic store: the call path counts once, a later intimacy event for the same act is
## swallowed, and a separate event still counts its own act. Both the casual and committed rows
## follow her own bond state.
func _check_dynamic() -> void:
	_teardown_world()
	BOND.DYNAMIC = true
	_setup()
	var state := WORLD.relationship().bond_state(PONY)
	check(state.found and state.version == 3, "the dynamic store answers its own stable state")
	_history.commit_summary(_summary("dynamic_complete", Types.FinishReason.COMPLETED))
	var row := _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), 1, "a completed dynamic act counts as casual")
	check_eq(str((row[BOND.SAVE_KEY] as Dictionary).get("act_from", "")), "call",
		"the completed act leaves the call marker")
	var casual := int(row.get("casual", 0))

	_director_record_intimacy("dynamic_complete:act")
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(str((row[BOND.SAVE_KEY] as Dictionary).get("act_from", "")), "",
		"the matching world event consumes the call marker")
	check_eq(int(row.get("casual", 0)), casual,
		"the matching world event does not count the act twice")
	check("dynamic_complete" in (row[BOND.SAVE_KEY] as Dictionary).get("acts", []),
		"the matching stem is still remembered")

	_director_record_intimacy("external_act:summary")
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), casual + 1,
		"a world event without a call counts its own act")
	check_eq(str((row[BOND.SAVE_KEY] as Dictionary).get("act_from", "")), "record",
		"the world event leaves the record marker")
	_bonds.call("note_intimacy", GAME_ID, "intimacy")
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), casual + 1,
		"a call after the record marker does not count the act twice")
	check_eq(str((row[BOND.SAVE_KEY] as Dictionary).get("act_from", "")), "",
		"the later call consumes the record marker")

	var before_stop := int((_bonds.call("record_for", GAME_ID) as Dictionary).get("casual", 0))
	var events_before := _intimacy_events()
	_history.commit_summary(_summary("dynamic_stopped", Types.FinishReason.STOPPED))
	_history.commit_summary(_summary("dynamic_early", Types.FinishReason.EARLY))
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("casual", 0)), before_stop,
		"a stopped or early dynamic act adds no intimacy")
	check_eq(_intimacy_events(), events_before, "the dynamic summary records no intimacy event")

	row = _bonds.call("record_for", GAME_ID) as Dictionary
	row["stage"] = "dating"
	(row[BOND.SAVE_KEY] as Dictionary)["heart"] = "crush"
	_bonds.call("_put", GAME_ID, row)
	var before_close := int((_bonds.call("record_for", GAME_ID) as Dictionary).get("close", 0))
	_history.commit_summary(_summary("dynamic_committed", Types.FinishReason.COMPLETED))
	row = _bonds.call("record_for", GAME_ID) as Dictionary
	check_eq(int(row.get("close", 0)), before_close + 1,
		"a completed dynamic act with a crush counts as committed")
	check_eq(int(row.get("casual", 0)), before_stop,
		"a committed dynamic act adds no casual count")


## One external world intimacy event, the way another adult mod would report an act.
func _director_record_intimacy(event_id: String) -> void:
	_context.record("intimacy", "An act.", [GAME_ID, "player"], [GAME_ID, "player"], event_id)


func _intimacy_events() -> int:
	var count := 0
	for event: Dictionary in _context.events:
		if str(event.get("kind", "")) == "intimacy":
			count += 1
	return count


func _states() -> Dictionary:
	return _context.state


func _summary(event_id: String, ending: int) -> Types.ActSummary:
	var summary := Types.ActSummary.new()
	summary.pony_id = PONY
	summary.event_id = event_id
	summary.skipped = false
	summary.ending = ending
	summary.grade = "good" if ending == Types.FinishReason.COMPLETED else "bad"
	summary.positive = ending == Types.FinishReason.COMPLETED
	summary.mood = "happy" if summary.positive else "annoyed"
	summary.romance = 2 if summary.positive else -1
	summary.thought = "A thought."
	summary.text = "A sentence."
	return summary
