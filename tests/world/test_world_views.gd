extends "res://mods/unfplap/tests/support/suite.gd"
## The world facade's cached views: the kisser, navigator, director, story,
## relationship, mods and affection reads the act consumes.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/world/test_world_views.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const VOICE := preload("res://mods/unfplap/shared/voice_status.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_world_fixture.gd")


## The game's pony kisser: one latch per kiss.
class FakeKisser extends Node:
	var _active: Variant = "pony"
	var _her_kiss := true
	var _used_hold := true
	var begins := 0
	var accepts := true

	func begin_from_pony(_pony: Node) -> bool:
		begins += 1
		return accepts


## The stock affection the act temporarily feeds.
class FakeAffection extends Node:
	var kind := "kiss"
	var amount := 0.4
	var target := Vector3.ZERO
	var eye := Vector3.ZERO
	var face := Basis.IDENTITY
	var ended := 0
	var cancelled := 0
	var mouth := Vector3(1.0, 1.0, 1.0)
	var begins := 0
	var accepts := true

	func begin(value: String, point: Vector3, by_her := false) -> bool:
		begins += 1
		if not accepts:
			return false
		kind = value
		target = point
		return true

	func end() -> void:
		ended += 1

	func cancel_afterglow() -> void:
		cancelled += 1

	func mouth_point() -> Vector3:
		return mouth


## The stock kiss pose's own side latch.
class FakeKissPose extends SkeletonModifier3D:
	var _side: Variant = null
	var _side_now := 0.0
	var _side_wait := 0.0


## The same modifier before it grew the side latch.
class BareKissPose extends SkeletonModifier3D:
	pass


## The excitement Beat's own hold field.
class FakeExcitement extends Node:
	var _until := 3.0


## The navigator the standing invitation turns with: the face point, the stay and the facing clear.
class FakeNavigator extends Node:
	var face_point := Vector3.INF
	var conversation_target: Variant = null
	var conversation_hold := true
	var command_owner := ""
	var reserved_by := ""
	var wander_enabled := true
	var command_speed_limit := NAN
	var command_pace_target := NAN
	var _has_target := false
	var stays := 0

	func stay() -> void:
		stays += 1

	func set_conversation_target(who: Variant, hold := true) -> void:
		conversation_target = who
		conversation_hold = hold


## The director's model config: the game's own AI gate reads its usage mode.
class FakeConfig extends Node:
	var values: Dictionary = {}

	func get_value(key: String, fallback: Variant = null) -> Variant:
		return values.get(key, fallback)


## The director's model client: the status path the classifier shows.
class FakeLlm extends Node:
	var status_path := ""


## The director's TTS node: its mode and its server answer.
class FakeTts extends Node:
	var voice_mode := "auto"
	var live := true

	func has_server() -> bool:
		return live


## An approach or group exchange the director reports.
class FakeSubsystem extends RefCounted:
	var live := false

	func active() -> bool:
		return live


## The director's speech input: whether it is hearing the player.
class FakeSpeech extends RefCounted:
	var state := "idle"


## The director's action coordinator: one executor per game id and the commit record.
class FakeActionCoordinator extends Node:
	var executors: Dictionary = {}
	var commits: Array = []
	var answer := ""

	func commit(id: String, actions: Array, targets: Dictionary, turn: int) -> String:
		commits.append({"id": id, "actions": actions, "targets": targets, "turn": turn})
		return answer


## A listener for the director's public transcript and reply signals.
class SignalSink extends RefCounted:
	var transcripts: Array[String] = []
	var replies: Array[String] = []

	func on_transcript(text: String) -> void:
		transcripts.append(text)

	func on_reply(character_id: String, text: String) -> void:
		replies.append(character_id + ":" + text)


## Her generated vocal node: the cache prepare and the play.
class FakeVocal extends Node:
	var prepared: Array = []

	func prepare(id: String) -> void:
		prepared.append(id)

	func play(_id: String, _gender: String, _pony: Variant, _db: float) -> bool:
		return true


## Her boop node's kiss op.
class FakeKissBoop extends Node:
	var kisses := 0

	func play_kiss(_db: float, _loop: bool) -> void:
		kisses += 1


## The conversation director: the live routing fields and the authored-line host.
class FakeDirector extends Node:
	signal transcript(text: String)
	signal reply(character_id: String, text: String)

	var state := "idle"
	var characters: Dictionary = {}
	var tts: Variant = null
	var vocal: Variant = null
	var config: Variant = null
	var llm: Variant = null
	var actions: Variant = null
	var player_approaches: Variant = null
	var group: Variant = null
	var speech: Variant = null
	var interrupts := 0
	var cancelled: Array = []
	var _section: Dictionary = {}
	var _player_text := ""
	var _held_text := ""
	var _turn_id := 0
	var _current := ""
	var _authored_lines: Dictionary = {}
	var _authored_active := ""
	var floor := false
	var busy_ids: Array[String] = []
	var busy_seen: Array[String] = []
	var engaged_ids: Array[String] = []
	var engaged_seen: Array[String] = []
	var speech_committed_now := false

	func interrupt() -> void:
		interrupts += 1

	func _now() -> float:
		return 42.0

	func _llm_section() -> Dictionary:
		return _section

	func begin_player_greeting(_id: String, _context: String) -> bool:
		return true

	func queue_generated_intent(_id: String, _purpose: String, _key: String, _valid: Callable,
			_finished: Callable, _once := false, _firm := false) -> bool:
		return true

	func cancel_authored_line(key: String) -> void:
		cancelled.append(key)
		_authored_lines.erase(key)

	func floor_held() -> bool:
		return floor

	func participant_busy(id: String) -> bool:
		busy_seen.append(id)
		return busy_ids.has(id)

	func engaged(id: String) -> bool:
		engaged_seen.append(id)
		return engaged_ids.has(id)

	func speech_committed() -> bool:
		return speech_committed_now


## The world context: the story journal, the impressions store and the event list.
class FakeContext extends Node:
	var story: Variant = null
	var impressions: Variant = null
	var events: Array = []
	var records: Array = []
	var state: Dictionary = {}

	func record(kind: String, text: String, witnesses: Array, subjects: Array, event_id: String,
			place := "") -> void:
		records.append({"kind": kind, "text": text, "witnesses": witnesses,
			"subjects": subjects, "id": event_id, "place": place})

	func events_for(_id: String, limit: int) -> Array:
		return events.slice(0, limit)


## The impressions store: one profile per mare and the commit key.
class FakeImpressions extends Node:
	var profiles: Dictionary = {}
	var commits: Array = []

	func profile(id: String) -> Dictionary:
		return profiles.get(id, {})

	func commit(id: String, data: Dictionary, key: String) -> void:
		commits.append({"id": id, "data": data, "key": key})

	func standing_line(_id: String) -> String:
		return "steady"


## The story journal: its store, its open flag and its line wording.
class FakeStory extends RefCounted:
	var store: Variant = null
	var live := true

	func is_open() -> bool:
		return live

	func line_text(row: Variant, pony: String, with_day: bool) -> String:
		return "%s:%s:%s" % [row.id, pony, str(with_day)]


## The story line store: the newest id, the word search and the witnessed lines.
class FakeStoryStore extends RefCounted:
	var rows: Array = []
	var seen: Array = []
	var last := 7

	func last_line_id() -> int:
		return last

	func search(_pony: String, _words: Array, _before: int, limit: int) -> Array:
		return rows.slice(0, limit)

	func witnessed(_pony: String, limit: int, _before: int, _kinds: Array) -> Array:
		return seen.slice(0, limit)


## The scene's relationship runtime: one bond store, one ladder row and one stable state per pony.
class FakeRelationRuntime extends Node:
	var bonds: Variant = null
	var ladders: Dictionary = {}
	var states: Dictionary = {}
	var intimacy_calls: Array = []

	func ladder(id: String) -> Dictionary:
		return ladders.get(id, {})

	func bond_state(id: String) -> Dictionary:
		return states.get(id, {})

	func note_intimacy(id: String, kind := "intimacy") -> Dictionary:
		intimacy_calls.append([id, kind])
		return bond_state(id)


## The bond store: the record, the romance test, the welcome, the day and the two writes.
class FakeBonds extends RefCounted:
	var rows: Dictionary = {}
	var met: Array = []
	var spaces: Array = []
	var romance := true
	var day_now := 12.5
	var anger_now := 0.0

	func record_for(id: String) -> Dictionary:
		return rows.get(id, {})

	func anger(_id: String) -> float:
		return anger_now

	func eligible_for_romance(_id: String) -> bool:
		return romance

	func welcomes(_id: String, kind: String) -> bool:
		return kind == "kiss"

	func day() -> float:
		return day_now

	func mark_met(id: String) -> void:
		met.append(id)

	func request_space(id: String) -> void:
		spaces.append(id)


## The game's mods registry autoload: one live section per mod, the pack rows and the save call.
class FakeModsHost extends Node:
	var data: Dictionary = {}
	var rows: Array = []
	var pack_data: Array[Dictionary] = []
	var active_ids: Array = ["dance_mod"]
	var api := 1
	var claims: Array = []
	var releases: Array = []
	var routed: Array = []
	var route_result := false
	var saves := 0

	func state(id: String) -> Dictionary:
		if not data.has(id):
			data[id] = {}
		return data[id]

	func is_active(id: String) -> bool:
		return active_ids.has(id)

	func save_changed() -> void:
		saves += 1

	func list() -> Array:
		return rows

	func pack_rows() -> Array[Dictionary]:
		return pack_data

	func api_of(id: String) -> int:
		return api if id == "unfplap" else 0

	func claim_input(mod_id: String, input: String, callback: Callable,
			priority: int = 0, reason := "") -> void:
		claims.append([mod_id, input, callback, priority, reason])

	func release_input(mod_id: String, input: String) -> void:
		releases.append([mod_id, input])

	func route_input(event: InputEvent) -> bool:
		routed.append(event)
		return route_result


## The stock cuddle session the act ends before it takes the pose.
class FakeCuddle extends Node:
	var ended := 0

	func end(_force: bool) -> void:
		ended += 1


## Her hoof hold's active flag.
class FakeHoof extends RefCounted:
	func active() -> bool:
		return true


## The reach that carries a pony, with its desktop actions node.
class FakeReach extends Node:
	var held: Variant = null
	var cradled := false
	var desktop_actions: Variant = null


## The desktop actions that hear the carried pony was released.
class FakeActions extends Node:
	var released := 0

	func pony_released() -> void:
		released += 1


## A body that owns her own hold interaction.
class FakeEndPony extends Node3D:
	var endings := 0

	func end_interaction() -> void:
		endings += 1


func run() -> void:
	_check_kiss_and_settings()
	_check_views()
	_check_director_and_story()
	_check_relationship_mods_affection()
	if failures == 0:
		print("WORLD_VIEWS_PASS")
	finish()


## The kiss bridge and the rig readers: every member's live answer and its typed zero.
func _check_kiss_and_settings() -> void:
	var plain := Node.new()
	root.add_child(plain)

	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	check(WORLD.affection().kisser() == null, "a scene without a kisser answers null")
	var kisser := FakeKisser.new()
	root.add_child(kisser)
	game.kisser = kisser
	check(WORLD.affection().kisser() == kisser, "the scene's kisser is read")
	var pony := FIXTURE.FakeMare.new()
	root.add_child(pony)
	check(WORLD.affection().begin_from_pony(pony), "the kisser starts the stock kiss")
	check(kisser.begins == 1, "the kiss call reaches the kisser")
	game.kisser = null
	WORLD.bind_world(game)
	check(not WORLD.affection().begin_from_pony(pony), "no kisser starts no kiss")
	game.kisser = plain
	WORLD.bind_world(game)
	check(not WORLD.affection().begin_from_pony(pony), "a node without the op starts no kiss")
	game.kisser = kisser
	kisser.accepts = false
	check(not WORLD.affection().begin_from_pony(pony), "a refusing kisser answers false")
	WORLD.affection().clear_kisser()
	check(kisser._active == null and not kisser._her_kiss and not kisser._used_hold,
		"the kisser latch is cleared")
	game.kisser = null
	WORLD.affection().clear_kisser()

	var affection := FakeAffection.new()
	root.add_child(affection)
	WORLD.affection().feed(affection, Vector3.ONE, Vector3.UP, Basis.IDENTITY)
	check(affection.target == Vector3.ONE and affection.eye == Vector3.UP,
		"the affection takes Anon's live mouth and eye")
	check(affection.face.is_equal_approx(Basis.IDENTITY), "the affection takes the face basis")
	WORLD.affection().feed(null, Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY)
	# The act's own kiss starts at its placed pair, without the player kisser's walk-up reach.
	affection.kind = ""
	check(WORLD.affection().begin_kiss(kisser, affection, Vector3.FORWARD, Vector3.UP,
			Basis.IDENTITY), "the act's stock kiss starts at its placed pair")
	check(affection.begins == 1 and affection.kind == "kiss"
		and affection.target == Vector3.FORWARD,
		"the stock affection takes the act's mouth")
	check(affection.eye == Vector3.UP, "the act's kiss sets his live eye")
	check(kisser._active == affection and kisser._her_kiss and kisser._used_hold,
		"the act's kiss claims the player kisser")
	affection.accepts = false
	check(not WORLD.affection().begin_kiss(kisser, affection, Vector3.ZERO, Vector3.ZERO,
			Basis.IDENTITY), "a refusing affection answers false")
	check(not WORLD.affection().begin_kiss(kisser, null, Vector3.ZERO, Vector3.ZERO,
			Basis.IDENTITY), "no affection starts no kiss")
	check(not WORLD.affection().begin_kiss(kisser, plain, Vector3.ZERO, Vector3.ZERO,
			Basis.IDENTITY), "a node without the op starts no kiss")
	WORLD.affection().end(affection)
	WORLD.affection().cancel_afterglow(affection)
	check(affection.ended == 1 and affection.cancelled == 1, "the kiss release reaches the affection")
	WORLD.affection().end(null)
	WORLD.affection().cancel_afterglow(plain)

	var pose := FakeKissPose.new()
	root.add_child(pose)
	check(not WORLD.affection().side_known(pose), "an unpinned kiss pose has no side")
	WORLD.affection().pin_side(pose, 1.0, 9999.0)
	check(WORLD.affection().side_known(pose) and is_equal_approx(pose._side_now, 1.0) and is_equal_approx(pose._side_wait, 9999.0),
		"the kiss pose side is pinned and held")
	WORLD.affection().release_side(pose)
	check(is_equal_approx(pose._side_wait, 0.0), "the kiss pose side hold is released")
	WORLD.affection().pin_side(null, 1.0, 1.0)
	WORLD.affection().release_side(null)
	var bare_pose := BareKissPose.new()
	root.add_child(bare_pose)
	check(not WORLD.affection().side_known(bare_pose), "a pose without the member has no side")
	WORLD.affection().pin_side(bare_pose, 1.0, 9999.0)
	WORLD.affection().release_side(bare_pose)

	var excitement := FakeExcitement.new()
	root.add_child(excitement)
	WORLD.affection().settle_excitement(excitement)
	check(is_equal_approx(excitement._until, 0.0), "the excitement hold is settled")
	WORLD.affection().settle_excitement(null)
	WORLD.unbind()


## The bound views: one cached handle per node, the direct answer on the live node, the typed
## zero on an absent one, and the cache dropped by every bind.
func _check_views() -> void:
	WORLD.unbind()
	var pony := FIXTURE.FakeBody.new()
	root.add_child(pony)

	var nav := FakeNavigator.new()
	nav.name = "Navigator"
	pony.add_child(nav)
	var nav_view := WORLD.navigator(pony)
	check(nav_view == WORLD.navigator(pony), "a navigator view is cached per bound node")
	nav.command_owner = "life:graze"
	nav.reserved_by = "someone"
	nav._has_target = true
	check(nav_view.owner() == "life:graze" and nav_view.reserved() == "someone"
		and nav_view.has_target(), "the view reads her leases and her route")
	nav_view.set_owner("unfplap:test")
	nav_view.set_reserved("")
	nav_view.set_wander(false)
	check(nav.command_owner == "unfplap:test" and nav.reserved_by == ""
		and not nav.wander_enabled and not nav_view.wander(),
		"the lease writes reach her navigator")
	nav_view.stay()
	check(nav.stays == 1, "the stay reaches her navigator")
	nav_view.set_speed_limit(1.5)
	nav_view.set_pace_target(0.25)
	check(is_equal_approx(nav_view.speed_limit(), 1.5)
		and is_equal_approx(nav_view.pace_target(), 0.25), "the speed and pace take the writes")
	nav.conversation_target = nav
	nav_view.clear_facing()
	check(nav.face_point == Vector3.INF and nav.conversation_target == null,
		"the facing clear drops both stale writes")

	check(WORLD.navigator(null).owner() == "", "a null pony has no navigator lease")
	check(is_nan(WORLD.navigator(null).speed_limit()), "a null pony has no speed override")
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	check(WORLD.navigator(pony) != nav_view, "a bind drops the cached navigator views")
	WORLD.unbind()

	pony.queue_free()
	game.queue_free()


## Her AI's live routing and the world context's story rows: the two views, their members and the
## cache each bind owns.
func _check_director_and_story() -> void:
	WORLD.unbind()
	var context := FakeContext.new()
	var impressions := FakeImpressions.new()
	impressions.profiles["charity"] = {"mood": "happy"}
	var journal := FakeStory.new()
	var store := FakeStoryStore.new()
	store.rows = [{"id": "1", "kind": "say", "text": "hello", "speaker": "player",
		"listener": "charity"}]
	store.seen = [{"id": "2", "kind": "say", "text": "again", "speaker": "charity",
		"listener": "player"}]
	journal.store = store
	context.story = journal
	context.impressions = impressions
	context.events = [{"id": "e1", "kind": "intimacy", "text": "one"}]
	root.add_child(context)
	root.add_child(impressions)

	var game := FIXTURE.FakeGame.new()
	game.world_context = context
	root.add_child(game)
	var director := FakeDirector.new()
	director.characters = {"flustershy": {"profile": {
		"voice_status": "character voice", "tts_speaker_id": 5}}}
	director.add_to_group("conversation_director")
	root.add_child(director)
	var tts := FakeTts.new()
	root.add_child(tts)
	director.tts = tts
	var vocal := FakeVocal.new()
	root.add_child(vocal)
	director.vocal = vocal
	var boop := FakeKissBoop.new()
	root.add_child(boop)
	WORLD.bind_world(game)

	var view := WORLD.director()
	check(view == WORLD.director(), "a director view is cached per bound director")
	check(not view.speaking(), "an idle director is not speaking")
	director.state = "speaking"
	check(view.speaking(), "the view reads the director's speaking state")
	view.interrupt()
	check(director.interrupts == 1, "the interrupt reaches the director")
	director.state = "idle"
	check(is_equal_approx(view.clock(), 42.0), "the clock is the director's own")
	check(not view.subsystem_active(null), "no subsystem is not active")
	var approaches := FakeSubsystem.new()
	approaches.live = true
	check(view.subsystem_active(approaches), "an active subsystem reports active")
	check(view.lines().greet("rarity", "hello"), "the greeting reaches the director's host")
	check(view.lines().queue("rarity", "say", "k", Callable(), false),
		"the authored queue reaches the director's host")
	view.lines().cancel("k")
	check(director.cancelled == ["k"], "the authored cancel reaches the director's host")
	director.config = FakeConfig.new()
	director._section = {"model": "m"}
	var llm := FakeLlm.new()
	llm.status_path = "user://llm.json"
	root.add_child(llm)
	director.llm = llm
	var model := view.llm_config()
	check(model.enabled and model.section == {"model": "m"},
		"the model config is the director's own section")
	check(model.status_path == "user://llm.json", "the model status path is the director's")
	view.prepare_vocal("rarity")
	check(vocal.prepared == ["charity"], "the vocal cache prepares in the game's spelling")

	check(view.world_context() == context, "the view reads the bound world's context")
	view.record_event("intimacy", "a line", ["rarity"], ["rarity"], "e2", "town")
	check(context.records.size() == 1 and context.records[0]["place"] == "town",
		"the world event reaches the context")
	view.record_situation("sitting", ["rarity"], "s1")
	check(context.records.size() == 2 and context.records[1]["kind"] == "situation",
		"a situation is one context event")
	check(view.impressions() == impressions, "the view reads the context's store")
	check(view.impression_mood("rarity") == "happy", "the committed mood is read")
	check(view.impression_mood("cadance", "?") == "?", "an absent profile answers the caller's word")
	check(view.set_impression_mood("rarity", "sad", "m1"), "a mood write reaches the store")
	check(view.commit_impression("rarity", "happy", 2, "thought", "e3"),
		"a row commit reaches the store")
	check(impressions.commits.size() == 2, "both impressions writes reach the store")
	check(view.standing_line("rarity") == "steady", "the standing line is the store's own")

	check(view.tts() == tts, "the view reads the director's TTS node")
	check(view.tts_running(tts), "a live TTS node reports its server")
	tts.live = false
	check(not view.tts_running(tts), "a node without a server reports no server")
	check(not view.tts_running(null), "no TTS node reports no server")
	check(view.play_vocal(vocal, "rarity", "m", null, -6.0), "the generated vocal plays")
	check(view.play_kiss(boop, -22.0, true) and boop.kisses == 1, "the stock kiss plays")
	_check_director_adapters(view, director, vocal)

	tts.live = true
	var facts: VOICE.Facts = view.voice_facts("fluttershy", true)
	check(facts.profile == director.characters["flustershy"]["profile"],
		"the voice facts carry the director's profile")
	check(facts.server and facts.tts_enabled and facts.global_mode == "auto",
		"the voice facts carry the server, the switch and the TTS mode")
	check(not facts.ponese and not facts.chatter, "the game's routing keeps her on TTS")
	var routed: Dictionary = VOICE.classify(facts)
	check(bool(routed.get("generated", false)) and not bool(routed.get("effective_ponese", true)),
		"the voice facts classify as the game routes her")

	var story := WORLD.story()
	check(story == WORLD.story(), "a story view is cached per bound context")
	check(story.journal() == journal, "the view reads the context's journal")
	check(story.store() == store, "the journal's line store is read")
	check(story.open(), "an open journal answers open")
	check(story.last_line_id() == 7, "the newest line id is the store's")
	var found := story.search("rarity", ["hello"], 8, 8)
	check(found.size() == 1 and found[0].text == "hello", "a stored line is a typed row")
	var seen := story.witnessed("rarity", 24, 0, ["say"])
	check(seen.size() == 1 and seen[0].id == "2", "a witnessed line is a typed row")
	check(story.line_text(found[0], "rarity", true) == "1:charity:true",
		"the line text is the journal's own")
	check(story.events("rarity", 10).size() == 1, "the context's events are read")

	director.remove_from_group("conversation_director")
	WORLD.unbind()
	check(WORLD.director() != view, "an unbind drops the cached director view")
	var gone := WORLD.director()
	check(gone.world_context() == null and gone.impressions() == null,
		"an unbound director has no world context or store")
	check(gone.impression_mood("rarity") == "" and gone.standing_line("rarity") == "",
		"an unbound director answers no mood")
	check(not gone.play_kiss(null, -20.0, true), "an unbound director plays no kiss")
	check(not gone.present() and not gone.idle() and not gone.floor_held(),
		"an unbound director is absent, not idle and holds no floor")
	check(not gone.participant_busy("rarity") and not gone.engaged("rarity")
		and not gone.speech_committed(), "an unbound director reports no participant state")
	check(gone.authored_state("k") == "unknown" and gone.spoken_lines("rarity", 2).is_empty()
		and gone.last_spoken_at("rarity") == -1e9,
		"an unbound director holds no authored or spoken lines")
	check(gone.player_text() == "" and gone.held_text() == "" and gone.turn_id() == -1
		and gone.turn_owner() == "", "an unbound director has no player or turn reads")
	check(not gone.has_action_executor("rarity")
		and gone.commit_action("rarity", [], 0) == "action unavailable",
		"an unbound director commits no action")
	var gone_story := WORLD.story()
	check(gone_story != story, "an unbind drops the cached story view")
	check(gone_story.journal() == null and gone_story.store() == null,
		"an unbound story has no journal or store")
	check(not gone_story.open() and gone_story.last_line_id() == -1,
		"an unbound story is closed and has no line id")
	check(gone_story.search("rarity", [], 0, 8).is_empty()
		and gone_story.witnessed("rarity", 8, 0, []).is_empty()
		and gone_story.events("rarity", 8).is_empty(), "an unbound story answers no rows")

	context.queue_free()
	impressions.queue_free()
	director.config.free()
	director.queue_free()
	tts.queue_free()
	vocal.queue_free()
	boop.queue_free()
	llm.queue_free()
	game.queue_free()


## The director view's public conversation surface, its isolated private-field adapters and the
## stable-to-game id translation every pony-keyed call owns.
func _check_director_adapters(view: WORLD.Director, director: FakeDirector,
		vocal: FakeVocal) -> void:
	check(view.present() and view.idle() and not view.speaking(),
		"a bound idle director reports present and idle")
	director.state = "speaking"
	check(not view.idle() and view.speaking(), "a speaking director is not idle")
	director.state = "idle"
	check(view.can_greet(), "a director with a greeting entry point can greet")
	director.floor = true
	check(view.floor_held(), "a firm authored floor reports held")
	director.floor = false
	check(not view.floor_held(), "a released floor is not held")
	director._player_text = "  hello  "
	director._held_text = "  wait  "
	director._turn_id = 7
	check(view.player_text() == "hello" and view.held_text() == "wait",
		"the player line and held words are read stripped")
	check(view.turn_id() == 7 and view.action_turn() == 7, "the turn serial is read")
	director._current = "charity"
	check(view.turn_owner() == "charity", "the turn owner is the game spelling")
	director.busy_ids = ["charity"]
	check(view.participant_busy("rarity") and director.busy_seen == ["charity"],
		"participant_busy translates the stable id")
	check(not view.participant_busy(""), "an empty id is never busy")
	director.engaged_ids = ["charity"]
	check(view.engaged("rarity") and director.engaged_seen == ["charity"],
		"engaged translates the stable id")
	director.speech_committed_now = true
	check(view.speech_committed(), "a committed speech reports through the director view")
	director.speech_committed_now = false
	var approaches := FakeSubsystem.new()
	approaches.live = true
	director.player_approaches = approaches
	check(view.approach_active(), "an active approach reports through the view")
	approaches.live = false
	check(not view.approach_active(), "an idle approach is not active")
	var group := FakeSubsystem.new()
	group.live = true
	director.group = group
	check(view.group_active(), "an active group exchange reports through the view")
	group.live = false
	var speech := FakeSpeech.new()
	speech.state = "hearing"
	director.speech = speech
	check(view.hearing(), "a hearing speech input is read")
	speech.state = "idle"
	check(not view.hearing(), "an idle speech input is not hearing")
	var config: FakeConfig = director.config
	config.values["ai_usage"] = "talk"
	check(not view.ai_usage_allowed(), "a talk-only usage refuses background calls")
	config.values["ai_usage"] = "full"
	check(view.ai_usage_allowed(), "a full usage allows background calls")
	director.characters["charity"] = {"profile": {}, "spoken": ["one", "two", "three"],
		"last_spoken_at": 12.5, "chat_last": 41.0}
	check(view.spoken_lines("rarity", 2) == ["two", "three"],
		"the recent spoken lines translate the stable id and keep the newest")
	check(view.spoken_lines("rarity", 0).is_empty(), "a zero limit reads no spoken lines")
	check(is_equal_approx(view.last_spoken_at("rarity"), 12.5),
		"the last spoken time translates the stable id")
	check(view.last_spoken_at("unknown") == -1e9, "an unknown id has no spoken time")
	check(view.chat_recent(2.0), "recent chat is read from the game record")
	check(not view.chat_recent(0.5), "chat older than the gap is not recent")

	director._authored_lines = {
		"queued": {"started": false},
		"delivered": {"delivered": true},
		"speaking": {"started": true},
	}
	director._authored_active = "speaking"
	director.state = "speaking"
	check(view.authored_supported(), "the director reports authored-line support")
	check(view.authored_active() == "speaking", "the active authored key is read")
	check(view.authored_keys().has("queued") and view.authored_keys().size() == 3,
		"the held authored keys are read")
	check(view.authored_state("") == "unknown", "an empty key has unknown authored state")
	check(view.authored_state("missing") == "absent", "a missing key is absent")
	check(view.authored_state("delivered") == "delivered", "a delivered line is delivered")
	check(view.authored_state("queued") == "queued", "a not-started line is queued")
	check(view.authored_state("speaking") == "speaking", "the active spoken line is speaking")
	director.state = "rendering"
	check(view.authored_state("speaking") == "generating",
		"an active line without heard audio is generating")
	director._authored_lines["speaking"]["heard"] = ["beat"]
	check(view.authored_state("speaking") == "speaking",
		"a multi-sentence line between beats stays speaking")
	director.state = "idle"
	director._authored_active = ""
	director._authored_lines.clear()

	var sink := SignalSink.new()
	var on_transcript := Callable(sink, "on_transcript")
	var on_reply := Callable(sink, "on_reply")
	check(view.connect_transcript(on_transcript), "the transcript signal connects")
	check(view.connect_transcript(on_transcript), "connecting twice stays connected once")
	director.transcript.emit("hi")
	check(sink.transcripts == ["hi"], "the transcript reaches its listener once")
	view.disconnect_transcript(on_transcript)
	director.transcript.emit("ignored")
	check(sink.transcripts == ["hi"], "a disconnected transcript listener hears no more")
	check(view.connect_reply(on_reply), "the reply signal connects")
	director.reply.emit("charity", "yes")
	check(sink.replies == ["charity:yes"], "the reply reaches its listener")
	view.disconnect_reply(on_reply)
	director.reply.emit("charity", "no")
	check(sink.replies == ["charity:yes"], "a disconnected reply listener hears no more")
	check(not view.connect_transcript(Callable()), "an invalid callback does not connect")

	var actions := FakeActionCoordinator.new()
	root.add_child(actions)
	actions.executors["charity"] = true
	director.actions = actions
	director._turn_id = 9
	check(view.has_action_executor("rarity"),
		"the action executor translates the stable id")
	check(not view.has_action_executor("fluttershy"),
		"an actor without an executor is absent")
	check(view.commit_action("rarity", [{"type": "take_off"}], view.action_turn()).is_empty(),
		"the action commit reaches the coordinator")
	check(actions.commits.size() == 1 and str(actions.commits[0]["id"]) == "charity"
		and int(actions.commits[0]["turn"]) == 9,
		"the commit carries the game id and the turn serial")
	actions.answer = "not now"
	check(view.commit_action("rarity", [], 9) == "not now",
		"a coordinator error is returned")
	director.actions = null
	check(not view.has_action_executor("rarity"), "a missing coordinator has no executor")
	check(view.commit_action("rarity", [], 9) == "action unavailable",
		"a missing coordinator refuses the commit")
	check(view.vocal() == vocal, "the director's vocal node is read through the view")
	root.remove_child(actions)
	actions.free()


## The relationship, mods and affection views: their receivers, members, typed zeroes and cache.
func _check_relationship_mods_affection() -> void:
	WORLD.unbind()
	var runtime := FakeRelationRuntime.new()
	var bonds := FakeBonds.new()
	runtime.bonds = bonds
	runtime.ladders["charity"] = {"friendship": {"name": "close", "level": 3},
		"love": {"name": "dating", "level": 2}}
	runtime.states["charity"] = {"stage": "dating", "committed": true, "love_level": 2,
		"love_name": "Marefriend", "friend_level": 3, "friend_name": "Friend",
		"trust": 55.0, "familiarity": 60.0, "mood": "happy", "kisses": 2, "casual": 1,
		"committed_intimacy": 3}
	root.add_child(runtime)
	bonds.rows["charity"] = {"stage": "dating", "experiences": {"first": 1}, "affection": 7}
	bonds.anger_now = 40.0
	var pony := FIXTURE.FakeBody.new()
	root.add_child(pony)
	pony.set_meta("relationship_runtime", runtime)
	var stranger := FIXTURE.FakeBody.new()
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	game.relationship_runtime = runtime
	var kisser := FakeKisser.new()
	root.add_child(kisser)
	game.kisser = kisser
	WORLD.bind_world(game)

	var relations := WORLD.relationship()
	check(relations == WORLD.relationship(), "a relationship view is cached per runtime")
	check(relations.runtime() == runtime, "the view reads the scene's runtime")
	check(relations.bonds() == bonds, "the view reads the runtime's bond store")
	var level := WORLD.bond_level("rarity")
	check(level.found and level.love == 2, "the facade reads the stable bond level")
	check(not WORLD.bond_level("fluttershy").found, "a pony without a bond state reads unfound")
	var state := relations.bond_state("rarity")
	check(state.found and state.stage == "dating" and state.committed
		and state.love_level == 2 and state.love_name == "Marefriend"
		and state.friend_level == 3 and state.friend_name == "Friend"
		and is_equal_approx(state.trust, 55.0) and is_equal_approx(state.familiarity, 60.0)
		and state.mood == "happy" and state.kisses == 2 and state.casual == 1
		and state.committed_intimacy == 3,
		"the view reads the typed stable bond state")
	check(relations.note_intimacy("rarity", "intimacy")
		and runtime.intimacy_calls == [["charity", "intimacy"]],
		"the intimacy report reaches the runtime in the game's spelling")
	check(not relations.note_intimacy("", "intimacy"), "an empty id reports nothing")
	var ladder := relations.ladder("rarity")
	check(ladder.friendship_found and ladder.love_found and ladder.love_name == "dating",
		"the view reads one pony's ladder")
	check(relations.love_name(pony, "rarity") == "dating", "the view reads her love stage name")
	check(relations.love_name(stranger, "rarity") == "?",
		"a pony with no relationship runtime answers ?")
	check(relations.bonds_of(pony) == bonds, "the view reads the store she carries")
	check(relations.bonds_of(stranger) == null, "a pony with no store answers null")
	var record := relations.record(bonds, "rarity")
	check(record.stage == "dating" and is_equal_approx(record.anger, 40.0),
		"the view reads one bond record and her live anger")
	var written := record.to_row()
	check(int(written.get("affection", 0)) == 7
		and (written.get("experiences", {}) as Dictionary).has("first"),
		"a key the record does not model survives the write back")
	check(relations.eligible_for_romance(bonds, "rarity"), "the store's romance test answers")
	check(relations.welcomes(bonds, "rarity", "kiss"), "the store's welcome answers")
	check(not relations.welcomes(bonds, "rarity", "smack"), "another kind is not welcomed")
	check(is_equal_approx(relations.day(bonds), 12.5), "the store's day is read")
	check(relations.mark_met(bonds, "rarity") and bonds.met == ["charity"],
		"the met mark reaches the store")
	relations.request_space("rarity")
	check(bonds.spaces == ["charity"], "the space request reaches the store")

	var existing: Node = root.get_node_or_null("Mods")
	if existing != null:
		existing.name = "ModsTestHidden"
	var host := FakeModsHost.new()
	host.name = "Mods"
	host.rows = [{"id": "unfplap", "version": "1.0.0"}]
	host.pack_data = [
		{"ids": ["unfplap"], "version": "1.0.0", "mounted": true,
			"declared": {"unfplap": {"version": "1.0.0"}}},
		{"ids": ["dance_mod"], "version": "2.0.0", "mounted": true,
			"declared": {"dance_mod": {"version": "2.0.0"}}},
	]
	root.add_child(host)
	var mods := WORLD.mods()
	check(mods == WORLD.mods(), "a mods view is cached for the registry")
	check(mods.state("unfplap").rows.is_empty(), "an untouched section starts empty")
	mods.state("unfplap").rows["serial"] = 3
	check(int(host.data["unfplap"].get("serial", 0)) == 3,
		"the state section is the registry's live dictionary")
	check(mods.active("dance_mod") and not mods.active("other"),
		"the registry answers which pack is on")
	check(mods.list().size() == 1 and str(mods.list()[0].get("id", "")) == "unfplap",
		"the installed rows are a typed copy")
	var rows: Array[Dictionary] = mods.pack_rows()
	check(rows.get_typed_builtin() == TYPE_DICTIONARY, "the pack rows are typed dictionaries")
	check(rows.size() == 2 and str(rows[0].get("version", "")) == "1.0.0",
		"the stable pack rows keep their version")
	check(mods.api_of("unfplap") == 1 and mods.api_of("missing") == 0,
		"the hook API number is read by mod id")
	check(mods.version_of("unfplap") == "1.0.0" and mods.version_of("missing").is_empty(),
		"the declared version is read by mod id")
	check(mods.at_least("unfplap", "0.9.0") and mods.at_least("unfplap", "1.0.0"),
		"an equal or newer version satisfies the minimum")
	check(not mods.at_least("unfplap", "1.0.1"), "an older version fails the minimum")
	check(not mods.compatible("unfplap", "1.0.0"),
		"an installed but switched-off pack is not compatible")
	check(mods.compatible("dance_mod", "2.0.0"),
		"an active pack at the minimum version is compatible")
	var claim := Callable(self, "_noop_event")
	mods.claim_input("unfplap", "unfplap_act", claim, 3, "test")
	check(host.claims.size() == 1 and host.claims[0][1] == "unfplap_act",
		"an input claim reaches the registry")
	mods.release_input("unfplap", "unfplap_act")
	check(host.releases.size() == 1 and host.releases[0][1] == "unfplap_act",
		"an input release reaches the registry")
	var routed := InputEventKey.new()
	host.route_result = true
	check(mods.route_input(routed), "an input route reaches the registry")
	check(host.routed == [routed], "the registry receives the offered event")
	host.route_result = false
	check(not mods.route_input(routed), "a refused input route reports false")
	mods.save()
	check(host.saves == 1, "the save reaches the registry")
	root.remove_child(host)
	host.free()
	var orphan := WORLD.mods()
	check(orphan.state("unfplap").rows.is_empty(), "no registry answers empty rows")
	check(not orphan.active("dance_mod"), "no registry reports no pack active")
	check(orphan.list().is_empty(), "no registry lists no pack")
	check(orphan.pack_rows().is_empty() and orphan.api_of("unfplap") == 0,
		"no registry answers no rows and no API")
	check(orphan.version_of("unfplap").is_empty() and not orphan.compatible("unfplap", "1.0.0"),
		"no registry answers no version and no compatibility")
	check(not orphan.route_input(routed), "no registry routes no input")

	var affection_view := WORLD.affection()
	check(affection_view == WORLD.affection(), "an affection view is cached for the kisser")
	check(affection_view.kisser() == kisser, "the view holds the scene's kisser")
	check(affection_view.begin_from_pony(pony) and kisser.begins == 1,
		"the view starts the stock kiss")
	kisser.accepts = false
	check(not affection_view.begin_from_pony(pony), "a refusing kisser answers false")
	kisser.accepts = true
	affection_view.clear_kisser()
	check(kisser._active == null and not kisser._her_kiss and not kisser._used_hold,
		"the view clears the kisser's latch")
	# The act's own kiss starts at its placed pair, so the kisser's walk-up reach does not apply.
	var act_kiss := FakeAffection.new()
	root.add_child(act_kiss)
	act_kiss.kind = ""
	kisser.accepts = false
	check(affection_view.begin_kiss(kisser, act_kiss, Vector3.FORWARD, Vector3.UP, Basis.IDENTITY),
		"the act's kiss bypasses the kisser's walk-up gate")
	check(kisser._active == act_kiss and act_kiss.target == Vector3.FORWARD,
		"the act's kiss claims the kisser and takes his mouth")
	check(not affection_view.begin_kiss(null, null, Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY),
		"no affection starts no act kiss")
	kisser.accepts = true

	var affection := FakeAffection.new()
	root.add_child(affection)
	affection_view.feed(affection, Vector3.ONE, Vector3.UP, Basis.IDENTITY)
	check(affection.target == Vector3.ONE and affection.eye == Vector3.UP,
		"the view feeds the live mouth and eye")
	affection_view.end(affection)
	affection_view.cancel_afterglow(affection)
	check(affection.ended == 1 and affection.cancelled == 1,
		"the view ends the affection and its afterglow")

	var pose := FakeKissPose.new()
	root.add_child(pose)
	check(not affection_view.side_known(pose), "an unpinned pose has no side")
	affection_view.pin_side(pose, -1.0, 9999.0)
	check(affection_view.side_known(pose) and is_equal_approx(pose._side_now, -1.0),
		"the view pins the kiss side")
	affection_view.release_side(pose)
	check(is_equal_approx(pose._side_wait, 0.0), "the view releases the side hold")

	var excitement := FakeExcitement.new()
	root.add_child(excitement)
	affection_view.settle_excitement(excitement)
	check(is_equal_approx(excitement._until, 0.0), "the view settles the Beat")

	var session := FakeCuddle.new()
	root.add_child(session)
	affection_view.end_cuddle(session)
	check(session.ended == 1, "the view ends the cuddle session")
	check(affection_view.hoof_active(FakeHoof.new()), "the view reads an active hoof")

	var actions := FakeActions.new()
	root.add_child(actions)
	var reach := FakeReach.new()
	reach.held = pony
	reach.cradled = true
	reach.desktop_actions = actions
	root.add_child(reach)
	check(affection_view.carried(reach) == pony, "the view reads the pony in his own carry")
	reach.cradled = false
	check(affection_view.carried(reach) == null, "an ordinary carry is no cradle")
	reach.cradled = true
	reach.held = null
	check(affection_view.carried(reach) == null, "his empty arms carry nobody")
	reach.held = pony
	affection_view.clear_carry(reach)
	check(reach.held == null and not reach.cradled, "the view clears the carry flags")
	affection_view.carry_released(affection_view.carry_actions(reach))
	check(actions.released == 1, "the release reaches the desktop actions")
	var held := FakeEndPony.new()
	root.add_child(held)
	affection_view.end_interaction(held)
	check(held.endings == 1, "the view ends her hold interaction")

	WORLD.bind_world(game)
	check(WORLD.relationship() != relations and WORLD.affection() != affection_view,
		"a bind drops the cached relationship and affection views")

	WORLD.unbind()
	var bare := WORLD.relationship()
	check(bare.runtime() == null and bare.bonds() == null and not bare.ladder("rarity").love_found,
		"an unbound relationship answers no runtime, store or ladder")
	check(not bare.bond_state("rarity").found, "an unbound relationship answers no bond state")
	check(not bare.note_intimacy("rarity"), "an unbound relationship reports no intimacy")
	check(not WORLD.bond_level("rarity").found, "an unbound facade has no bond level")
	check(bare.bonds_of(pony) == bonds and bare.love_name(pony, "rarity") == "dating",
		"the pony-keyed reads still answer while she carries the store")
	var empty := bare.record(null, "rarity")
	check(empty.rows.is_empty() and is_equal_approx(empty.anger, 0.0)
		and not bare.eligible_for_romance(null, "rarity"), "no store answers an empty record")
	check(not bare.welcomes(null, "rarity", "kiss") and is_nan(bare.day(null)),
		"no store welcomes nothing and has no day")
	check(not bare.mark_met(null, "rarity"), "no store takes no met mark")
	bare.request_space("rarity")

	var bare_affection := WORLD.affection()
	check(bare_affection.kisser() == null and not bare_affection.begin_from_pony(pony),
		"no kisser starts no kiss")
	check(not bare_affection.begin_kiss(null, null, Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY),
		"no kisser starts no act kiss")
	bare_affection.clear_kisser()
	bare_affection.end(null)
	bare_affection.cancel_afterglow(null)
	bare_affection.feed(null, Vector3.ZERO, Vector3.ZERO, Basis.IDENTITY)
	check(not bare_affection.side_known(null), "no node answers the typed zeroes")
	bare_affection.pin_side(null, 1.0, 1.0)
	bare_affection.release_side(null)
	bare_affection.settle_excitement(null)
	bare_affection.end_cuddle(null)
	check(not bare_affection.hoof_active(null), "no node holds a hoof")
	check(bare_affection.carried(null) == null, "no reach cradles nobody")
	check(bare_affection.carry_actions(null) == null, "no reach has no desktop actions")
	bare_affection.clear_carry(null)
	bare_affection.carry_released(null)
	bare_affection.end_interaction(null)

	affection.queue_free()
	pose.queue_free()
	excitement.queue_free()
	session.queue_free()
	actions.queue_free()
	reach.queue_free()
	held.queue_free()
	pony.queue_free()
	stranger.free()
	kisser.queue_free()
	runtime.queue_free()
	game.queue_free()
	if existing != null and is_instance_valid(existing):
		existing.name = "Mods"


func _noop_event(_event: InputEvent) -> bool:
	return false
