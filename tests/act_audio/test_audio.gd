extends "res://mods/unfplap/tests/support/suite.gd"
## The world audio facade and its per-act handle: the interaction-sound catalogue registration,
## event playback and cooldown, the base-game breath and squee, the Ponese mute, her own generated
## vocal and the act identity it binds.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act_audio/test_audio.gd

const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const CATALOGUE := preload("res://mods/unfplap/audio/cues.gd")
const POOL := preload("res://mods/unfplap/audio/pool.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const SOUND := preload("res://mods/unfplap/audio/sound.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const INTERACTION_SOUNDS := preload("res://world/audio/interaction_sounds.gd")



class FakePony extends Node3D:
	var head: Variant = null
	var boop_node: Variant = null


class FakeHead extends Node3D:
	var voice: Variant = null


class FakeBoop extends Node:
	var kisses := 0
	var volumes: Array[float] = []
	var softs: Array[bool] = []

	func nose_world() -> Vector3:
		return Vector3(0.5, 1.4, 0.25)

	func play_kiss(volume_db := -22.0, soft := false) -> void:
		kisses += 1
		volumes.append(volume_db)
		softs.append(soft)


class FakeTts extends Node:
	var voice_mode := "auto"

	func has_server() -> bool:
		return true


class FakeVocal extends Node:
	var _players: Dictionary = {}
	var plays := 0

	func play(_id: String, _kind: String, _pony: Variant, _db: float) -> bool:
		plays += 1
		return true


class FakeDirector extends Node:
	var state := "idle"
	var characters: Dictionary = {}
	var tts: Node = null
	var vocal: Node = null


func _played(mixer: Node) -> Dictionary:
	return mixer.call("diagnostics") as Dictionary


func run() -> void:
	var before := C.mute_ponese_audio
	C._set_value("mute_ponese_audio", false)
	# Make the game mixer first so the service's catalogue addition is measurable.
	INTERACTION_SOUNDS.register_catalogue(root, {})
	var mixer := root.get_node_or_null("InteractionSounds")
	check(mixer != null, "the game interaction-sound mixer exists")
	var base_catalogue := int(_played(mixer).get("catalogue", 0))
	var service: Node = AUDIO.new()
	root.add_child(service)
	var sound: RefCounted = service.get("_sound")
	check(service.get("_pool") == null, "the audio service owns no parallel pool")
	check(service.get_child_count() == 0, "the audio service owns no player nodes")
	check(sound != null, "the audio service builds its breath policy")
	check(int(_played(mixer).get("catalogue", 0)) == base_catalogue + 8,
		"the service registers its six foley cues, breath and squee once")
	check(POOL.event_name(CATALOGUE.Cue.PLAP_FIRM) == "unfplap_plap_firm",
		"a foley cue has one catalogue event name")

	check(SOUND.phase_for_state("Progress") == "active", "the active act breathes")
	check(SOUND.phase_for_state("Progress", true) == "climax", "the climax peaks the breath")
	check(SOUND.phase_for_state("Afterglow") == "afterglow", "the afterglow fades the breath")
	check(SOUND.phase_for_state("Start").is_empty(), "the start beat is silent")
	check(SOUND.phase_for_state("Finish(COMPLETED)").is_empty(),
		"the restore beat is silent")

	# The bound bed owns the fabric layer and its point: couch, sofa and cloth are soft.
	var pony := FakePony.new()
	var head := FakeHead.new()
	var voice := AudioStreamPlayer3D.new()
	voice.volume_db = -6.0
	head.voice = voice
	head.add_child(voice)
	pony.head = head
	pony.add_child(head)
	var boop := FakeBoop.new()
	pony.boop_node = boop
	pony.add_child(boop)
	root.add_child(pony)
	var body := BODY.new(pony, "rarity")
	var couch := Node3D.new()
	couch.name = "Couch"
	root.add_child(couch)
	var audio: AUDIO.ActAudio = AUDIO.ActAudio.new(service)
	audio.begin_act(pony, body, "rarity", couch)
	## The act handle's bed profile is a private cache; this pins it on purpose.
	check(audio.get("_bed_soft"), "a couch is a soft bed")
	check(audio.get("_impact_profile") == "missionary", "a bound bed selects the bed layer")
	check(audio._bed_point(Vector3.ONE).is_equal_approx(couch.global_position
		+ Vector3.UP * 0.35), "the bed point rides the bound bed")
	check(audio._snout().is_equal_approx(Vector3(0.5, 1.4, 0.25)),
		"the snout reads her own kiss point")
	var plain_boop := Node.new()
	pony.boop_node = plain_boop
	pony.add_child(plain_boop)
	check(audio._snout().is_equal_approx(pony.global_position + Vector3.UP * 1.0),
		"a boop without a nose point falls back to her head position")
	pony.boop_node = boop

	# The bound bed decides the fabric: a bed-less (standing) act plays none. Each check clears
	# the mixer's cooldowns first so the event counts are the impact's own.
	mixer.call("reset_world")
	var mark := int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.9, Vector3.ZERO, 0.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 3,
		"the bound soft bed plays the plap, fabric and slide events")
	audio.rebind_body(pony, body, "rarity", null)
	check(audio.get("_impact_profile") == "", "a bed-less act has no bed profile")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.9, Vector3.ZERO, 0.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 2,
		"a standing act plays no bed fabric")
	audio.rebind_body(pony, body, "rarity", couch)

	# The body slap needs his skin to reach her coat; the slide is never gated.
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.7, Vector3.ZERO, 0.03, true)
	check(int(_played(mixer).get("played", 0)) - mark == 2,
		"a stroke short of contact has no plap but keeps the bed and slide")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.7, Vector3.ZERO, 0.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 3, "true contact plays the plap")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.7, Vector3.ZERO, CATALOGUE.CONTACT_GAP_M, true)
	check(int(_played(mixer).get("played", 0)) - mark == 3,
		"a gap inside the floating-point contact window plays the plap")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.7, Vector3.ZERO, CATALOGUE.CONTACT_GAP_M * 2.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 2,
		"a gap past the floating-point contact window has no plap")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("", 0.7, Vector3.ZERO, 0.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 2, "an untiered bottom emits no plap")
	check(CATALOGUE.cue_for_plap("soft") == CATALOGUE.Cue.PLAP_FIRM,
		"a soft full-depth bottom maps to the firm cue")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("soft", 0.15, Vector3.ZERO, 0.0, true)
	check(int(_played(mixer).get("played", 0)) - mark == 3,
		"a soft full-depth bottom plays the firm cue")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.impact("rough", 0.7, Vector3.ZERO, 0.0, false)
	check(int(_played(mixer).get("played", 0)) - mark == 2, "an oral impact skips the plap")

	check(audio.crossing_out(0.5, 0.1), "an outward crossing is a withdraw")
	check(not audio.crossing_out(0.1, 0.5), "an inward move is not a withdraw")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.slide_out(0.5, 0.1, 0.6, Vector3.ZERO)
	check(int(_played(mixer).get("played", 0)) - mark == 2, "the outward slide fires with the bed layer")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.slide_out(0.1, 0.5, 0.6, Vector3.ZERO)
	check(int(_played(mixer).get("played", 0)) == mark, "an inward move plays no outward slide")

	# The mixer's own cooldown drops a repeated mouth kiss; no parallel pool is involved.
	mixer.call("reset_world")
	var before_kiss := _played(mixer)
	audio.mouth_kiss()
	var after_kiss := _played(mixer)
	check(int(after_kiss.get("played", 0)) - int(before_kiss.get("played", 0)) == 1,
		"the mouth kiss plays at her snout")
	audio.mouth_kiss()
	var dropped_kiss := _played(mixer)
	check(int(dropped_kiss.get("played", 0)) == int(after_kiss.get("played", 0))
		and int(dropped_kiss.get("cooldown_drops", 0)) > int(after_kiss.get("cooldown_drops", 0)),
		"a second kiss inside the cue cooldown is dropped")
	pony.boop_node = plain_boop
	audio.oral_kiss()
	check(boop.kisses == 0, "a boop without a kiss op makes the soft kiss a no-op")
	pony.boop_node = boop
	audio.oral_kiss()
	check(boop.kisses == 1, "the soft kiss plays one base-game kiss")
	check(boop.volumes.size() == 1
		and is_equal_approx(boop.volumes[0], CATALOGUE.ORAL_KISS_DB),
		"the soft kiss uses the stock soft volume")
	check(boop.softs.size() == 1 and bool(boop.softs[0]), "the soft kiss is the soft variant")

	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.tick(0.1, "Progress", 2.0)
	check(int(_played(mixer).get("played", 0)) - mark == 1, "the active act emits a breath event")
	mark = int(_played(mixer).get("played", 0))
	audio.tick(0.1, "Start", 0.0)
	check(int(_played(mixer).get("played", 0)) == mark, "the start beat plays no breath")
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.climax()
	check(int(_played(mixer).get("played", 0)) - mark == 1, "the climax plays the squee event")
	audio.silence_breath()

	# Her own generated vocal: the director's idle vocal plays once per cooldown, and a stale
	# cache slot in the game's player map is dropped before the play so a body swap recovers.
	var director := FakeDirector.new()
	var tts := FakeTts.new()
	director.tts = tts
	director.characters = {"charity": {"profile": {
		"voice_status": "Ponese; no approved voice bank", "tts_speaker_id": -1}}}
	var vocal := FakeVocal.new()
	vocal._players = {"charity": null, "applesack": "kept"}
	director.vocal = vocal
	director.add_child(vocal)
	director.add_to_group("conversation_director")
	root.add_child(director)
	audio.rebind_body(pony, body, "rarity", null)
	audio.vocal()
	check(vocal.plays == 1, "a stroke plays her own vocal")
	audio.vocal()
	check(vocal.plays == 1, "the vocal cooldown holds the next stroke silent")
	audio.tick(CATALOGUE.VOCAL_COOLDOWN_S, "Progress", 0.0)
	audio.vocal()
	check(vocal.plays == 2, "the cooldown releases the next vocal")
	check(not (vocal._players as Dictionary).has("charity"),
		"the stale vocal cache slot for this act is dropped")
	check((vocal._players as Dictionary).has("applesack"),
		"another pony's vocal cache slot is untouched")
	director.state = "speaking"
	audio.tick(CATALOGUE.VOCAL_COOLDOWN_S, "Progress", 0.0)
	audio.vocal()
	check(vocal.plays == 2, "a busy director keeps the stroke silent")
	var plain_vocal := Node.new()
	director.vocal = plain_vocal
	director.state = "idle"
	audio.tick(CATALOGUE.VOCAL_COOLDOWN_S, "Progress", 0.0)
	audio.vocal()
	check(vocal.plays == 2, "a vocal node without a play op keeps the stroke silent")
	plain_vocal.free()
	director.vocal = vocal

	# The Ponese mute is audio's own: a settings edit reaches the open act without an act call.
	voice.volume_db = -6.0
	C._set_value("mute_ponese_audio", true)
	CHANGE.notify()
	check(is_equal_approx(voice.volume_db, -80.0),
		"muting Ponese silences the live voice player")
	C._set_value("mute_ponese_audio", false)
	CHANGE.notify()
	check(is_equal_approx(voice.volume_db, -6.0),
		"unmuting Ponese restores the voice player")

	# A generated character voice is not a Ponese voice and is left alone.
	director.characters = {"charity": {"profile": {
		"voice_status": "character voice", "tts_speaker_id": 5}}}
	C._set_value("mute_ponese_audio", true)
	CHANGE.notify()
	check(is_equal_approx(voice.volume_db, -6.0), "a generated-voice pony is not muted")
	C._set_value("mute_ponese_audio", false)
	CHANGE.notify()

	# The game's TTS switch arrives through the config mirror: an absent autoload reads as TTS
	# off, so the mute reaches the generated voice.
	var game_settings: Node = root.get_node_or_null("Settings")
	var saved_settings: Node = C._game_settings
	C._game_settings = null
	C._refresh_game()
	if game_settings != null:
		root.remove_child(game_settings)
	C._set_value("mute_ponese_audio", true)
	CHANGE.notify()
	check(is_equal_approx(voice.volume_db, -80.0),
		"a missing TTS switch reads as TTS off, so the mute reaches the generated voice")
	C._set_value("mute_ponese_audio", false)
	CHANGE.notify()
	check(is_equal_approx(voice.volume_db, -6.0), "the mute off gives the volume back")
	if game_settings != null:
		root.add_child(game_settings)
	C._game_settings = saved_settings
	C._refresh_game()

	# The act's end silences the handle and a new act can play the same catalogue events.
	audio.end_act()
	mixer.call("reset_world")
	mark = int(_played(mixer).get("played", 0))
	audio.mouth_kiss()
	check(int(_played(mixer).get("played", 0)) == mark, "an ended act plays no cue")
	audio.begin_act(pony, body, "rarity", couch)
	mixer.call("reset_world")
	audio.mouth_kiss()
	check(int(_played(mixer).get("played", 0)) > mark, "a new act reuses the registered catalogue")
	audio.end_act()

	C._set_value("mute_ponese_audio", before)
	CHANGE.notify()
	service.shutdown()
	root.remove_child(director)
	director.free()
	root.remove_child(couch)
	couch.free()
	root.remove_child(pony)
	pony.free()
	tts.free()
	root.remove_child(service)
	service.free()
	if is_instance_valid(mixer):
		root.remove_child(mixer)
		mixer.free()

	if failures == 0:
		print("AUDIO_PASS")
	finish()
