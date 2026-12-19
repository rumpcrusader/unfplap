extends Node
## Unfplap manual test lab. Run with:
##   ./lab.sh
## The session is written to last-run.log at the mod root.
##
## Pins the clock at 09:11 and pauses time, population, the living world and the player's needs.
## The eight test ponies are the residents the lab manages: each is moved to her saved spot
## (`user://unfplap-lab-spots.json` when present, else TEST_SPAWNS, else the library row) and left
## standing in a neutral idle. Applejack starts as a stranger: friendship 0, no romance tier and no
## dating record.
##
## The panel (Shift+F9) saves the test ponies' current spots, resets them to the built-in fallback, sends
## them all to the library, and brings one of them in front of Anon for review. It frees the mouse
## while it is open.
##
## Generated town houses skip furnishing before the loading wait; the authored library keeps its
## room. The dialogue director stays running, because it serializes replies and a stopped director
## leaves ponies stuck "thinking". A mod's own scripted visit can still add a resident after the
## prune, so Queen Chrysalis may arrive; the lab leaves her alone.

const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PANEL := preload("res://mods/unfplap/tools/lab_panel.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("tools/lab")

const WORLD_WAIT_MS := 180000
const TEST_IDS := ["twilight_sparkle", "fluttershy", "rarity", "derpy_hooves", "applejack",
	"tempest_shadow", "lily_valley", "minuette"]
## Strangers start at friendship 0 (Stranger level), with no romance tier and no dating record.
const TEST_STRANGERS := ["applejack"]
## The clock the lab holds, so every session starts at the same hour.
const CLOCK_HOUR := 9
const CLOCK_MINUTE := 11
const SPOTS_PATH := "user://unfplap-lab-spots.json"
const SPOTS_VERSION := 1
## Review framing: she stands in front of Anon with her rump toward him, slightly to his right and
## turned so the camera sees one hip and the dock at a 3/4 rear angle.
const REVIEW_AHEAD_M := 1.25
const REVIEW_SIDE_M := 0.15
const REVIEW_TURN_DEG := 35.0
## First-run fallback spots; the panel's saved file wins over this table. Position and yaw only;
## the ground raycast and `_upright()` still run on top.
const TEST_SPAWNS := {
	"twilight_sparkle": [Vector3(-42.32326889038086, -12.62147331237793, -261.1934509277344),
		0.772023618221283],
	"fluttershy": [Vector3(-39.58679962158203, -13.043929100036621, -253.56686401367188),
		2.0684242248535156],
	"rarity": [Vector3(-39.45050811767578, -13.06634521484375, -252.7421112060547),
		1.9742286205291748],
	"derpy_hooves": [Vector3(-25.958627700805664, -12.776995658874512, -254.7842559814453),
		-0.8870112299919128],
	"applejack": [Vector3(-30.345932006835938, -12.755083084106445, -259.98870849609375),
		0.09786661714315414],
	"tempest_shadow": [Vector3(-29.946136474609375, -13.015596389770508, -246.27793884277344),
		-2.327993392944336],
	"lily_valley": [Vector3(-36.51396560668945, -13.163646697998047, -244.48155212402344),
		2.682124614715576],
	"minuette": [Vector3(-35.94418716430664, -12.89651870727539, -255.7242431640625),
		2.76523756980896],
}
## Starting love XP: 0 = New Couple and below the default Marefriend floor, 150 = Marefriend,
## 400 = Head Over Hooves, 900 = the dating maximum (Soulmates still needs marriage).
const TEST_ROMANCE := {
	"twilight_sparkle": 150,
	"fluttershy": 400,
	"rarity": 900,
	"derpy_hooves": 0,
}
## Printed at startup so the lab's full session setup is explicit in the log.
const SETUP_ACTIONS := [
	"wait for the game's world loading screen to finish",
	"temporarily set world/opening=skip, then restore the stored value",
	"skip the arrival tutorial when it is active",
	"skip generated house furnishing before the loading wait",
	"restrict population to the eight test ponies (memory only)",
	"assign any missing test pony to Horseville before spawning",
	"lift Max nearby ponies to Unlimited for the loading screen, then restore it",
	"place any far-off test pony's spawn at the library",
	"despawn any other resident already live in the world",
	"pin the clock at 09:11 and pause time, population, life, needs and the town events",
	"keep the dialogue director alive with ai_usage=talk",
	"move every test pony to her saved spot; the library row is only a fallback",
	"set friendship >= 500 for the non-strangers; romance and dating only for the non-strangers",
	"give every test pony a neutral mood and a standing idle; a stranger keeps friendship 0",
	"clear the adult test mares' long-term act history",
	"open the Shift+F9 panel for spots, the library and one-to-one review",
]

var game: Node
var _old_opening := ""
var _opening_saved := false
var _settings: Node
var _furnishing_trimmed := false
var _population_restricted := false
## The player's Max nearby ponies cap; -1 when the lab has not lifted it.
var _old_nearby := -1
## Id -> `[Vector3 position, float yaw]`. The saved file wins, then TEST_SPAWNS.
var _spots: Dictionary = {}
var _panel: PANEL = null
## The mare currently standing in front of Anon; the next Bring returns her to her spot.
var _review_id := ""
var _review_mare: Node3D = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The title screen adds this lab before starting the game scene. Skip the opening tutorial
	# before the arrival story reads the setting, then restore the player's preference afterwards.
	_settings = get_node_or_null("/root/Settings")
	if _settings != null:
		_old_opening = str(_settings.get_value("world/opening"))
		_opening_saved = true
		_settings.set_value("world/opening", "skip")
		_lift_nearby_cap()
	_load_spots()
	print("[unfplap test] ready game=%s" % str(game))
	run.call_deferred()


func run() -> void:
	L.set_debug(true)
	print("[unfplap test] lab start game=%s" % str(game))
	_log_action("lab setup actions", PackedStringArray(SETUP_ACTIONS))
	if not await _wait_for_world():
		_cleanup()
		return
	await _skip_arrival_tutorial()
	_restore_opening()
	_restrict_population()
	_stop_standard_systems()
	_restore_nearby_cap()
	_prune_population()
	var ponies := _test_ponies()
	if ponies.is_empty():
		print("[unfplap test] no test ponies loaded")
		_cleanup()
		return
	_setup_ponies(ponies)
	_build_panel()
	_print_facts()
	print("[unfplap test] E sit, Ctrl lie back; the wheel's Sex ready / Bed cuddle are the act inputs")
	print("[unfplap test] Shift+F9 opens the lab panel: save or reset spots, all to the library, bring one mare")


func _wait_for_world() -> bool:
	# Do not touch the population until the game's own loading screen is gone. The loading
	# coroutine is still spawning residents behind "Waking up the ponies…"; stopping population
	# early freezes that loop and the screen waits forever at "2 out, 39 to go".
	var waiting_logged := false
	var deadline := Time.get_ticks_msec() + WORLD_WAIT_MS
	while Time.get_ticks_msec() < deadline:
		if not is_instance_valid(game):
			var scene := get_tree().current_scene
			if scene != null and scene.get("world_context") != null:
				game = scene
		if is_instance_valid(game):
			_trim_generated_furnishing()
			_restrict_population()
			var loading: bool = game.get("title_active") == true \
				or game.get_node_or_null("LoadingCover") != null
			if loading and not waiting_logged:
				waiting_logged = true
				print("[unfplap test] waiting for the world loading screen to finish")
			if not loading and is_instance_valid(game.get("player")) \
					and is_instance_valid(game.get("world_context")):
				return true
		await get_tree().process_frame
	print("[unfplap test] world did not become ready game=%s player=%s ctx=%s" % [
		str(game), str(game.get("player")) if is_instance_valid(game) else "null",
		str(game.get("world_context")) if is_instance_valid(game) else "null"])
	return false


## An existing save can already be in the tutorial stage even with `world/opening = skip`.
## Skip that sequence explicitly before the test mares are moved.
func _skip_arrival_tutorial() -> void:
	var arrival: Variant = game.get("arrival")
	if arrival == null or not is_instance_valid(arrival) or not arrival.has_method("stage"):
		return
	var stage := str(arrival.call("stage"))
	if stage not in ["wake", "tutorial", "found"]:
		return
	print("[unfplap test] skipping arrival stage=%s" % stage)
	if arrival.has_method("skip_to_free_home"):
		await arrival.call("skip_to_free_home")
	elif arrival.has_method("end_opening"):
		arrival.call("end_opening")


## The player's "Max nearby ponies" setting caps the loading screen too, so a value of four leaves
## two test ponies unspawned. Lift it in memory for the session only; settings.cfg is not written,
## and `_restore_nearby_cap()` puts the player's value back once the population is paused.
func _lift_nearby_cap() -> void:
	if _old_nearby >= 0 or not is_instance_valid(_settings):
		return
	_old_nearby = int(_settings.get_value("ponies/max_nearby"))
	if _old_nearby == 0:
		return
	if _set_nearby_cap_in_memory(0):
		print("[unfplap test] nearby cap lifted from %d to unlimited for the loading screen" % _old_nearby)


func _restore_nearby_cap() -> void:
	if _old_nearby < 0 or not is_instance_valid(_settings):
		return
	_set_nearby_cap_in_memory(_old_nearby)
	_old_nearby = -1


## Adapter over Settings' private in-memory map: the public set_value persists the choice to
## settings.cfg, and the game has no public in-memory-only setter (upstream gap). The lab lifts
## and restores the cap for this session without overwriting the player's saved value.
func _set_nearby_cap_in_memory(value: int) -> bool:
	var values: Variant = _settings.get("_values")
	if not values is Dictionary:
		return false
	(values as Dictionary)["ponies/max_nearby"] = value
	return true


## Keep only the test ponies in this session's population config, before the loading screen
## starts spawning the rest. A test pony that the world's config does not list is assigned to
## Horseville here, because membership in TEST_IDS alone never spawns anybody. The edit is in
## memory only; population.json is not saved. Adapter over the population config's private
## `config.assignments`: the game exposes no public assignment setter (upstream gap).
func _restrict_population() -> void:
	if _population_restricted or not is_instance_valid(game):
		return
	var population: Variant = game.get("population")
	if not is_instance_valid(population):
		return
	var config: Variant = population.get("config")
	var assignments: Variant = config.get("assignments") if config != null else null
	if not assignments is Dictionary:
		return
	var added: Array[String] = []
	for id: String in TEST_IDS:
		var game_id := PONY_ID.game_id(id)
		if (assignments as Dictionary).has(game_id):
			continue
		(assignments as Dictionary)[game_id] = "horseville"
		added.append(id)
	if not added.is_empty():
		print("[unfplap test] population assigned %s to horseville" % ", ".join(PackedStringArray(added)))
	var removed: Array[String] = []
	for id: Variant in (assignments as Dictionary).keys():
		if TEST_IDS.has(PONY_ID.original_id(str(id))):
			continue
		removed.append(str(id))
		(assignments as Dictionary).erase(id)
	if not removed.is_empty():
		print("[unfplap test] population restricted to %s (removed %d)" % [
			", ".join(PackedStringArray(TEST_IDS)), removed.size()])
	_place_missing_test_spawns(population)
	_population_restricted = true


## A test pony whose home point sits outside the 240 m activation radius never spawns, because
## the loading screen only brings out nearby candidates. Put her saved row at the library front
## with a fresh resume marker so the game's own spawn path places her there; the lab moves her
## into the row afterwards. Adapter over the population's private spawn rows: the game exposes no
## public spawn-row write (upstream gap); memory only.
func _place_missing_test_spawns(population: Variant) -> void:
	if not is_instance_valid(population):
		return
	var anchor: Variant = population.get("anchor")
	if not anchor is Node3D:
		return
	var saved: Variant = population.get("saved")
	if not saved is Dictionary:
		return
	var live: Variant = population.get("live")
	var at := _test_spawn_point()
	if not at.is_finite():
		return
	var origin: Vector3 = (anchor as Node3D).global_position
	for id: String in TEST_IDS:
		var game_id := PONY_ID.game_id(id)
		if live is Dictionary and (live as Dictionary).has(game_id):
			continue
		if (saved as Dictionary).has(game_id) and (saved as Dictionary)[game_id] is Dictionary \
				and ((saved as Dictionary)[game_id] as Dictionary).has("resume"):
			continue
		var where: Vector3 = population.call("candidate_position", game_id)
		var reach := float(population.call("activate_distance", game_id))
		var distance := _flat_distance(where, origin) if where.is_finite() else INF
		if distance < reach - 5.0:
			continue
		(saved as Dictionary)[game_id] = {"region": "horseville", "position": at,
			"rotation": Vector3.ZERO, "resume": {}}
		print("[unfplap test] %s spawn placed at the library; her home was %.0f m away" % [
			id, distance])


func _test_spawn_point() -> Vector3:
	var home := _library_home()
	if is_instance_valid(home) and home.has_method("outside"):
		return home.call("outside")
	if is_instance_valid(game) and is_instance_valid(game.get("player")):
		return (game.get("player") as Node3D).global_position
	return Vector3.INF


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The loading screen waits for every generated town house to finish furnishing, and they start
## 200 ms apart (house_interior._furnish_when_ready). The lab only uses the authored Golden Oak
## library, so stop the generated houses before their furnisher starts. Authored homes keep their
## furniture.
func _trim_generated_furnishing() -> void:
	if _furnishing_trimmed or not is_instance_valid(game):
		return
	var houses := get_tree().get_nodes_in_group("house_interiors")
	if houses.is_empty():
		return
	_furnishing_trimmed = true
	var stopped := 0
	for node: Variant in houses:
		var house: Node = node as Node
		if not is_instance_valid(house):
			continue
		# Authored homes (the library, boutique, cottage, ...) carry `home_kind` on themselves or
		# on an ancestor. Their interiors are not part of the generated-house wait.
		var authored := false
		var ancestor: Node = house
		while is_instance_valid(ancestor):
			if ancestor.get("home_kind") != null:
				authored = true
				break
			ancestor = ancestor.get_parent()
		if authored or not bool(house.get("furnish")):
			continue
		house.set("furnish", false)
		# A scheduled _do_furnish checks its generation, so bumping this stops the timer from
		# starting a furnisher after this point. One already running may finish, but the loading
		# wait no longer counts it because `furnish` is false.
		house.set("furnish_gen", int(house.get("furnish_gen")) + 1)
		stopped += 1
	print("[unfplap test] skipped generated house furnishing for %d houses; authored homes keep theirs" % stopped)


## A late filter can still leave a non-test pony already out. Retire those through the game's
## own despawn path after loading, then pause population so the streamer cannot bring them back.
## Adapter over `game._despawn_resident` and the population live map: the game exposes no public
## despawn hook (upstream gap).
func _prune_population() -> void:
	var population: Variant = game.get("population") if is_instance_valid(game) else null
	if not is_instance_valid(population):
		return
	var live: Variant = population.get("live")
	if not live is Dictionary:
		return
	for id: Variant in (live as Dictionary).keys():
		if TEST_IDS.has(PONY_ID.original_id(str(id))):
			continue
		var entry: Variant = (live as Dictionary)[id]
		var actor: Variant = (entry as Dictionary).get("actor") if entry is Dictionary else null
		if is_instance_valid(actor) and game.has_method("_despawn_resident"):
			game.call("_despawn_resident", str(id), actor)
		(live as Dictionary).erase(id)
		print("[unfplap test] despawned non-test pony %s" % str(id))


## The simulation half of setup. Called once after the world loads.
func _stop_standard_systems() -> void:
	if is_instance_valid(game.get("population")):
		game.get("population").set_physics_process(false)
		game.get("population").set_process(false)
	# The dialogue director must keep processing: it serializes every reply, so stopping it
	# leaves a pony stuck in "thinking" forever and blocks all later conversation. Silence the
	# world's own AI instead by switching this session to usage "talk": ambient group chatter,
	# approach greetings and lulls stop, while player-initiated replies and the act's generated
	# lines still run.
	var director: Variant = game.get("director")
	if is_instance_valid(director):
		var config: Variant = director.get("config")
		var data: Variant = config.get("data") if config != null else null
		if data is Dictionary:
			(data as Dictionary)["ai_usage"] = "talk"
			print("[unfplap test] director kept alive (processing=%s); background AI disabled (ai_usage=talk)" \
				% str(director.is_processing()))
	if is_instance_valid(game.get("life")):
		game.get("life").set_physics_process(false)
	if is_instance_valid(game.get("needs")):
		game.get("needs").set_physics_process(false)
	# Story visitors and Trixie's show can add their own characters; pause those so the lab's own
	# population stays the eight test ponies. A provider's own scripted visit (the changelings
	# queen) is that pack's system and may still add her after the prune; the lab leaves her alone.
	for name: String in ["PrincessVisits", "TrixieShow", "DayRunner", "NightRest", "StuckRescue"]:
		var extra: Node = game.get_node_or_null(name)
		if extra != null:
			extra.set_physics_process(false)
			extra.set_process(false)
	var clock: Node = get_node_or_null("/root/TimeOfDay")
	if clock != null:
		# The living world returns while the clock is paused, so this pins the schedules as well
		# as the sky. Set the hour before the hold so the world sees it once.
		clock.set("hours", float(CLOCK_HOUR) + float(CLOCK_MINUTE) / 60.0)
		clock.set("paused", true)
	print("[unfplap test] clock pinned at %s; population, life, needs and the town events paused" \
		% _clock_text())


static func _clock_text() -> String:
	return "%02d:%02d" % [CLOCK_HOUR, CLOCK_MINUTE]


## The one line the lab prints for a reproducible session.
func _print_facts() -> void:
	var quality: Node = get_node_or_null("/root/Quality")
	var season := "?"
	var season_state: Node = game.get_node_or_null("SeasonState") if is_instance_valid(game) else null
	if season_state != null and season_state.has_method("season"):
		season = str(season_state.call("season"))
	print("[unfplap test] facts world=%s time=%s size=%s anatomy=%s estrus=%s promiscuity=%s quality=%s season=%s" % [
		str(game.get("context_world_id")) if is_instance_valid(game) else "?",
		_clock_text(), C.pony_size, C.anatomy_mode, str(C.estrus_cycle), C.promiscuity,
		str(quality.get("preset")) if quality != null else "?", season])


func _restore_opening() -> void:
	if not _opening_saved or not is_instance_valid(_settings):
		return
	_settings.set_value("world/opening", _old_opening)
	_opening_saved = false


func _cleanup() -> void:
	_restore_opening()
	_restore_nearby_cap()


## The test ponies' own setup: clear a stale act/cuddle, neutral mood and a standing idle.
func _setup_ponies(ponies: Array) -> void:
	var impressions := _impressions()
	var xp: Dictionary = {}
	if is_instance_valid(impressions):
		var current: Variant = impressions.get("xp")
		if current is Dictionary:
			xp = current
		else:
			impressions.set("xp", xp)
	var rows := PackedStringArray()
	var home := _library_home()
	var index := 0
	var stranger_index := 0
	# Fallback placement only: a stranger without a snapshot row spawns away from the library row.
	var row_count := 0
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if is_instance_valid(pony) and not TEST_STRANGERS.has(_pony_id(pony)):
			row_count += 1
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if not is_instance_valid(pony):
			continue
		var id := _pony_id(pony)
		if id.is_empty():
			continue
		var young := _is_young(pony)
		var stranger := TEST_STRANGERS.has(id)
		var friendship_xp := 0
		if is_instance_valid(impressions):
			var game_id := PONY_ID.game_id(id)
			var row: Dictionary = xp.get(game_id, impressions.call("xp_for", game_id))
			if stranger:
				row["friendship"] = 0
				if not young:
					row["romance"] = 0
			else:
				row["friendship"] = maxi(int(row.get("friendship", 0)), 500)
				if not young:
					row["romance"] = int(TEST_ROMANCE.get(id, 150))
			friendship_xp = int(row["friendship"])
			xp[game_id] = row
		if not young and not stranger:
			_set_dating_record(pony)
		if stranger:
			_forget_meeting(pony)
		_clear_busy(pony)
		WORLD.release_rest(pony)
		_set_mood(pony, "neutral")
		_make_idle(pony, true)
		var spawn := "saved"
		if not _place_saved(pony, id):
			spawn = "row"
			if stranger:
				_place_stranger(pony, home, stranger_index)
			else:
				_place_front(pony, home, index, row_count)
		if stranger:
			stranger_index += 1
		else:
			index += 1
		if young:
			rows.append("%s young friendship_xp=%d pos=%s spawn=%s" % [
				id, friendship_xp, str(pony.global_position), spawn])
		elif stranger:
			rows.append("%s stranger friendship_xp=%d pos=%s spawn=%s" % [
				id, friendship_xp, str(pony.global_position), spawn])
		else:
			rows.append("%s romance_xp=%d pos=%s spawn=%s" % [
				id, int(TEST_ROMANCE.get(id, 150)), str(pony.global_position), spawn])
	var found := {}
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if is_instance_valid(pony):
			found[_pony_id(pony)] = true
	var missing := PackedStringArray()
	for id: String in TEST_IDS:
		if not found.has(id):
			missing.append(id)
	if not missing.is_empty():
		print("[unfplap test] missing test ponies: %s" % ", ".join(missing))
	if not rows.is_empty():
		_log_action("test ponies", rows)
	if is_instance_valid(impressions):
		impressions.set("xp", xp)
	var history_section: Dictionary = WORLD.mods().state(ACT_HISTORY.MOD_ID).rows
	var history_rows := PackedStringArray()
	for id: String in TEST_IDS:
		if history_section.erase(id):
			history_rows.append(id)
	if not history_rows.is_empty():
		WORLD.mods().save()
		_log_action("act history cleared", history_rows)
	var context: Variant = game.get("world_context")
	if is_instance_valid(context):
		context.call("_changed")


## Fallback for a stranger with no snapshot row: a separate nearby point, away from the row in
## front of the door.
func _place_stranger(pony: Node3D, home: Node3D, stranger_index: int) -> bool:
	if not is_instance_valid(pony) or not is_instance_valid(home):
		return false
	if not home.has_method("outside"):
		return false
	var front: Vector3 = home.call("outside")
	var right: Vector3 = home.global_basis.x.normalized()
	var back: Vector3 = home.global_basis.z.normalized()
	# Side of the library, stepping each stranger apart so they do not overlap.
	var at := front + right * (4.0 + float(stranger_index) * 0.60) + back * (1.0 + float(stranger_index) * 0.40)
	var space := pony.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, 1)
	query.exclude = [pony.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		at = hit.get("position", at)
	pony.global_position = at
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	_upright(pony)
	pony.reset_physics_interpolation()
	return true


# --------------------------------------------------------------------------- panel

## The panel's one instance. It asks; every action stays in this file.
func _build_panel() -> void:
	if is_instance_valid(_panel):
		return
	_panel = PANEL.new()
	_panel.name = "UnfplapLabPanel"
	add_child(_panel)
	_panel.setup(TEST_IDS)
	_panel.save_requested.connect(_save_spots)
	_panel.reset_requested.connect(_reset_spots)
	_panel.library_requested.connect(_send_all_to_library)
	_panel.bring_requested.connect(_bring_test_pony)


## Read the panel's saved spots. A missing or unreadable file leaves the built-in table in place.
func _load_spots() -> void:
	_spots = {}
	if FileAccess.file_exists(SPOTS_PATH):
		var file := FileAccess.open(SPOTS_PATH, FileAccess.READ)
		var text := file.get_as_text() if file != null else ""
		var parsed: Variant = JSON.parse_string(text) if not text.is_empty() else null
		var stored: Variant = (parsed as Dictionary).get("spots") if parsed is Dictionary else null
		if stored is Dictionary:
			for id: Variant in (stored as Dictionary).keys():
				var row := _spot_row((stored as Dictionary)[id])
				if row.is_empty():
					continue
				_spots[str(id)] = row
	if _spots.is_empty():
		for id: String in TEST_SPAWNS:
			_spots[id] = (TEST_SPAWNS[id] as Array).duplicate(true)
		print("[unfplap test] spots: no saved file; using the built-in spots")
		return
	print("[unfplap test] spots: %d saved spots from %s" % [_spots.size(), SPOTS_PATH])


static func _spot_row(value: Variant) -> Array:
	if not value is Array or (value as Array).size() != 4:
		return []
	var values := PackedFloat64Array()
	for entry: Variant in value:
		if not (entry is float or entry is int):
			return []
		values.append(float(entry))
	return [Vector3(values[0], values[1], values[2]), values[3]]


## Write every live test pony's current standing transform, keeping a saved row for an absent one.
func _save_spots() -> void:
	var ponies := _test_ponies()
	if ponies.is_empty():
		_panel_status("no test ponies live")
		return
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if not is_instance_valid(pony):
			continue
		var id := _pony_id(pony)
		if id.is_empty():
			continue
		_spots[id] = [pony.global_position, _yaw_of(pony)]
	var rows := {}
	for id: String in _spots.keys():
		var row: Array = _spots[id]
		var at: Vector3 = row[0]
		rows[id] = [at.x, at.y, at.z, float(row[1])]
	var file := FileAccess.open(SPOTS_PATH, FileAccess.WRITE)
	if file == null:
		_panel_status("cannot write %s" % SPOTS_PATH)
		return
	file.store_string(JSON.stringify({"version": SPOTS_VERSION, "spots": rows}, "\t"))
	var text := "saved %d spots to %s" % [_spots.size(), SPOTS_PATH]
	print("[unfplap test] %s" % text)
	_panel_status(text)


## Drop the saved file and put every live test pony back on the built-in spots.
func _reset_spots() -> void:
	if FileAccess.file_exists(SPOTS_PATH):
		var removed := DirAccess.remove_absolute(SPOTS_PATH)
		if removed != OK:
			_panel_status("cannot remove %s" % SPOTS_PATH)
			return
	_spots = {}
	for id: String in TEST_SPAWNS:
		_spots[id] = (TEST_SPAWNS[id] as Array).duplicate(true)
	var home := _library_home()
	var ponies := _test_ponies()
	var row_index := 0
	var stranger_index := 0
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if not is_instance_valid(pony):
			continue
		var id := _pony_id(pony)
		_clear_busy(pony)
		if not _place_saved(pony, id):
			if not is_instance_valid(home):
				continue
			if TEST_STRANGERS.has(id):
				_place_stranger(pony, home, stranger_index)
				stranger_index += 1
			else:
				_place_front(pony, home, row_index, ponies.size())
				row_index += 1
		_make_idle(pony, true)
	_review_id = ""
	_review_mare = null
	_panel_status("built-in spots restored")
	print("[unfplap test] spots reset to the built-in table")


## Put every live test pony in the row outside the library door.
func _send_all_to_library() -> void:
	var home := _library_home()
	if not is_instance_valid(home):
		_panel_status("no library loaded")
		return
	var ponies := _test_ponies()
	var index := 0
	for pony_node: Variant in ponies:
		var pony: Node3D = pony_node as Node3D
		if not is_instance_valid(pony):
			continue
		_clear_busy(pony)
		_place_front(pony, home, index, ponies.size())
		_make_idle(pony, true)
		index += 1
	_review_id = ""
	_review_mare = null
	_panel_status("sent %d test ponies to the library" % index)
	print("[unfplap test] sent %d test ponies to the library" % index)


## Move one test pony in front of Anon in the review framing; the previous one goes back to her
## saved spot.
func _bring_test_pony(id: String) -> void:
	if is_instance_valid(_review_mare) and _review_mare.has_meta("sex_active"):
		_panel_status("%s is in an act; end it first" % _review_id)
		return
	var pony := _find_live_pony(id)
	if not is_instance_valid(pony):
		_panel_status("%s is not live" % id)
		return
	if pony.has_meta("sex_active"):
		_panel_status("%s is in an act; end it first" % id)
		return
	_restore_previous_review(id)
	_bring_to_anon(pony)
	_review_id = id
	_review_mare = pony
	_panel_status("%s in front of Anon" % id)


func _panel_status(text: String) -> void:
	if is_instance_valid(_panel):
		_panel.set_status(text)


static func _yaw_of(pony: Node3D) -> float:
	return pony.global_basis.orthonormalized().get_euler().y


# --------------------------------------------------------------------------- mares

## One action = one printed entry. The first line identifies the action; every following line
## starts with a tab so multi-line reports stay readable in the log.
func _log_action(title: String, rows: PackedStringArray) -> void:
	var text := "[unfplap test] " + title
	for row: String in rows:
		if row.is_empty():
			continue
		text += "\n\t" + row
	print(text)


## The live actor for an id, or null. `WORLD.mares()` holds every spawned resident.
func _find_live_pony(id: String) -> Node3D:
	if id.is_empty():
		return null
	for node: Node3D in WORLD.mares():
		if is_instance_valid(node) and _pony_id(node) == id:
			return node
	return null


## The previous review mare goes back to her saved spot, so only the current one stands in front
## of Anon.
func _restore_previous_review(next_id: String) -> void:
	if _review_id.is_empty() or _review_id == next_id:
		return
	var id := _review_id
	var pony := _review_mare
	_review_id = ""
	_review_mare = null
	if not is_instance_valid(pony):
		return
	_clear_busy(pony)
	if not _place_saved(pony, id):
		var home := _library_home()
		if is_instance_valid(home):
			_place_front(pony, home, 0, 1)
	_make_idle(pony, true)
	print("[unfplap test] returned %s to her spot" % id)


func _bring_to_anon(pony: Node3D) -> void:
	if not is_instance_valid(pony) or not is_instance_valid(game):
		return
	var body: Variant = game.get("player")
	if not is_instance_valid(body) or not body is Node3D:
		return
	var view: Camera3D = WORLD.camera()
	var forward: Vector3 = -(view as Camera3D).global_basis.z \
		if is_instance_valid(view) else -(body as Node3D).global_basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.000001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = (view as Camera3D).global_basis.x \
		if is_instance_valid(view) else (body as Node3D).global_basis.x
	right.y = 0.0
	if right.length_squared() < 0.000001:
		right = forward.cross(Vector3.UP)
	if right.length_squared() < 0.000001:
		right = Vector3.RIGHT
	right = right.normalized()
	var at: Vector3 = (body as Node3D).global_position + forward * REVIEW_AHEAD_M \
		+ right * REVIEW_SIDE_M
	var space := pony.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5,
		at + Vector3.DOWN * 4.0, 1, [pony.get_rid()])
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		at = hit.get("position", at)
	_clear_busy(pony)
	pony.global_position = at
	var scale := pony.global_basis.get_scale()
	var away := Basis.looking_at(forward, Vector3.UP)
	var turned := Basis(Vector3.UP, deg_to_rad(REVIEW_TURN_DEG)) * away
	pony.global_transform = Transform3D(turned * Basis.from_scale(scale), at)
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	_upright(pony)
	_make_idle(pony, true)
	pony.reset_physics_interpolation()
	_log_action("lab mare", PackedStringArray([
		"%s pos=%s 3/4 rear view" % [_pony_id(pony), str(at)]]))


func _test_ponies() -> Array:
	var out: Array = []
	if not is_instance_valid(game):
		return out
	var by_id := {}
	var list: Variant = game.get("mares")
	if list is Array:
		for node: Variant in list:
			if not is_instance_valid(node):
				continue
			var id := _pony_id(node)
			if TEST_IDS.has(id) and not by_id.has(id):
				by_id[id] = node
	for id: String in TEST_IDS:
		if by_id.has(id):
			out.append(by_id[id])
	return out


func _pony_id(pony: Variant) -> String:
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.from(str((pony as Node).get_meta("relationship_id", "")),
		(pony as Node).get("identity"))


## The game's young flag: true for fillies and colts alike. Young test ponies never get a
## romance tier or a dating record.
func _is_young(pony: Variant) -> bool:
	if not is_instance_valid(pony):
		return false
	var identity: Variant = (pony as Node).get("identity")
	return identity != null and bool(identity.get("filly"))


func _impressions() -> Node:
	var director: Variant = WORLD.director()
	return director.impressions() if director != null else null


func _set_dating_record(pony: Node3D) -> String:
	if _is_young(pony):
		return "young; no dating record"
	var id := _pony_id(pony)
	var rel: Variant = pony.get_meta("relationship_runtime")
	if rel == null or not is_instance_valid(rel):
		return "no relationship runtime"
	var bonds: Variant = rel.get("bonds")
	if bonds == null or not is_instance_valid(bonds) or not bonds.has_method("record_for"):
		return "no bonds"
	var row: Dictionary = bonds.call("record_for", PONY_ID.game_id(id))
	var before := str(row.get("stage", "?"))
	row["stage"] = "dating"
	row["familiarity"] = maxf(float(row.get("familiarity", 0.0)), 80.0)
	row["trust"] = maxf(float(row.get("trust", 0.0)), 40.0)
	row["together_s"] = maxf(float(row.get("together_s", 0.0)), 3600.0)
	if row.get("plan") is Dictionary:
		row["plan"] = {}
	if row.get("offer") is Dictionary:
		row["offer"] = {}
	var stored: Variant = row.get("cooldowns", {})
	var cooldowns: Dictionary = stored if stored is Dictionary else {}
	cooldowns.erase("boundary")
	cooldowns.erase("dating")
	row["cooldowns"] = cooldowns
	bonds.call("_save", PONY_ID.game_id(id), row)
	if bonds.has_method("mark_met"):
		bonds.call("mark_met", PONY_ID.game_id(id))
	return "stage %s -> dating" % before


## Clear "met" knowledge so the pony reads as Stranger (friendship level 0). The lab reuses a
## saved test world, so a prior session's meeting receipt would otherwise keep her at Acquaintance.
func _forget_meeting(pony: Node3D) -> String:
	var id := _pony_id(pony)
	var rel: Variant = pony.get_meta("relationship_runtime")
	if rel == null or not is_instance_valid(rel):
		return "no relationship runtime"
	var bonds: Variant = rel.get("bonds")
	if bonds == null or not is_instance_valid(bonds):
		return "no bonds"
	var data: Variant = bonds.get("data")
	if not data is Dictionary:
		return "no bonds data"
	var knowledge: Variant = (data as Dictionary).get("knowledge", {})
	if not knowledge is Dictionary:
		return "no knowledge"
	var known: Dictionary = knowledge as Dictionary
	var game_id := PONY_ID.game_id(id)
	if not known.has(game_id):
		return "already unknown"
	known.erase(game_id)
	(data as Dictionary)["knowledge"] = known
	var context: Node = game.get("world_context") if is_instance_valid(game) else null
	if context == null:
		return "no world context"
	context.state.player_bonds = (data as Dictionary).duplicate(true)
	context.call("_changed")
	return "forgot meeting"


func _set_mood(pony: Node3D, mood: String) -> String:
	var id := _pony_id(pony)
	var impressions := _impressions()
	if not is_instance_valid(impressions):
		return "no impressions"
	var before := str(impressions.call("profile", PONY_ID.game_id(id)).get("mood", "neutral"))
	impressions.call("commit", PONY_ID.game_id(id), {"mood": mood},
		"unfplap-lab-mood:%s:%d" % [id, Time.get_ticks_usec()])
	var after := str(impressions.call("profile", PONY_ID.game_id(id)).get("mood", "neutral"))
	return "%s -> %s" % [before, after]


## A saved test-world actor can carry a non-yaw transform from an old throw/cuddle. Reset the
## tilt while keeping the facing yaw; otherwise support recovery fights the tilted collider every
## tick and the body looks broken on every reload.
func _upright(pony: Node3D) -> void:
	if not is_instance_valid(pony):
		return
	var t := pony.global_transform
	var euler := t.basis.get_euler()
	if absf(euler.x) < 0.01 and absf(euler.z) < 0.01:
		return
	var yaw := euler.y
	var scale := t.basis.get_scale()
	t.basis = Basis(Vector3.UP, yaw) * Basis.from_scale(scale)
	pony.global_transform = t
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	pony.reset_physics_interpolation()
	print("[unfplap test] upright %s rot=(%.2f, %.2f, %.2f) -> yaw=%.2f" % [
		str(pony.name), euler.x, euler.y, euler.z, yaw])


func _make_idle(pony: Node3D, stand: bool) -> String:
	if not is_instance_valid(pony):
		return "none"
	var notes := PackedStringArray()
	var nav: Node = pony.get_node_or_null("Navigator")
	if nav != null:
		nav.call("stay")
		if str(nav.get("command_owner")) != "":
			notes.append("owner " + str(nav.get("command_owner")))
			nav.set("command_owner", "")
		nav.set("wander_enabled", false)
		if str(nav.get("reserved_by")) != "":
			notes.append("reserved " + str(nav.get("reserved_by")))
			nav.set("reserved_by", "")
	if pony.has_meta("active_follow"):
		pony.remove_meta("active_follow")
	if pony.get("motion_paused") == true:
		pony.set("motion_paused", false)
	var status: Dictionary = pony.call("posture_status") if pony.has_method("posture_status") else {}
	if stand and str(status.get("requested", "")) != "stand":
		if pony.has_method("request_posture"):
			pony.call("request_posture", "stand")
			notes.append("stand requested")
	if stand:
		_upright(pony)
	return "none" if notes.is_empty() else ", ".join(notes)


func _clear_busy(pony: Node3D) -> String:
	if not is_instance_valid(pony):
		return "none"
	var notes := PackedStringArray()
	var session: Node = pony.get_node_or_null("CuddleSession")
	var blend := 0.0
	if session != null and session.get("blend") != null:
		blend = float(session.get("blend"))
	if session != null and (bool(session.get("enabled")) or blend > 0.0):
		session.call("end", true)
		notes.append("cuddle ended")
	for meta: String in ["couch_cuddle", "cuddle_active", "sex_aftercare"]:
		if pony.has_meta(meta):
			pony.remove_meta(meta)
			notes.append("cleared " + meta)
	if pony.has_meta("sex_active"):
		pony.remove_meta("sex_active")
		notes.append("cleared sex_active")
	return "none" if notes.is_empty() else ", ".join(notes)


func _library_home() -> Node3D:
	for node: Node in get_tree().get_nodes_in_group("house_interiors"):
		if not is_instance_valid(node) or not node is Node3D:
			continue
		if node.has_method("place_id") and str(node.call("place_id")) == "house:golden_oak_library":
			return node as Node3D
	return null


## Put her back on her saved spot: position and yaw, with a floor snap only when the hit is close
## to the saved height so a roof above her cannot pull her up. Returns false when she has no spot,
## so the caller falls back to the library row.
func _place_saved(pony: Node3D, id: String) -> bool:
	if not is_instance_valid(pony):
		return false
	var row: Variant = _spots.get(id)
	if not row is Array or (row as Array).size() != 2:
		return false
	var at: Vector3 = (row as Array)[0]
	var yaw := float((row as Array)[1])
	var space := pony.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0, 1)
	query.exclude = [pony.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		var floor_at: Vector3 = hit.get("position", at)
		if absf(floor_at.y - at.y) <= 0.6:
			at.y = floor_at.y
	var scale := pony.global_basis.get_scale()
	pony.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), at)
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	_upright(pony)
	pony.reset_physics_interpolation()
	return true


## Put the test ponies in a loose row on the path outside the library door (fallback only).
func _place_front(pony: Node3D, home: Node3D, index: int, count: int) -> bool:
	if not is_instance_valid(pony) or not is_instance_valid(home):
		return false
	if not home.has_method("outside"):
		return false
	var front: Vector3 = home.call("outside")
	var right: Vector3 = home.global_basis.x.normalized()
	var back: Vector3 = home.global_basis.z.normalized()
	var at := front + right * ((float(index) - (float(count) - 1.0) * 0.5) * 0.80) + back * 0.80
	var space := pony.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 2.0, at + Vector3.DOWN * 4.0, 1)
	query.exclude = [pony.get_rid()]
	var hit: Dictionary = space.intersect_ray(query)
	if not hit.is_empty():
		at = hit.get("position", at)
	pony.global_position = at
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	_upright(pony)
	pony.reset_physics_interpolation()
	return true


func _exit_tree() -> void:
	_cleanup()
