extends "res://mods/unfplap/tests/support/suite.gd"
## The outside-act pack smack through the audio facade: the native flank player's stream swap,
## the live switch, the roster's pony handoff and the act's take-and-return.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act_audio/test_stock_smack.gd

const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const CUES := preload("res://mods/unfplap/shared/smack_cues.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


func run() -> void:
	var before := C.pack_smack_sound
	C._set_value("pack_smack_sound", true)

	var service := AUDIO.new()
	root.add_child(service)

	var pony := _pony()
	root.add_child(pony)
	var player := _player(pony)
	var stock_stream := player.stream
	service.pony_ready(pony)
	service.pony_ready(pony)
	var randomizer := player.stream as AudioStreamRandomizer
	check(randomizer != null, "a ready pony gets the pack stream")
	check(pony.get_node("FlankTouch").get_child_count() == 1,
		"a repeated handoff swaps the native player without adding a second one")
	if randomizer != null:
		check(randomizer.streams_count == CUES.PATHS.size(),
			"every pack smack variant is in the pool")
		check(randomizer.playback_mode == AudioStreamRandomizer.PLAYBACK_RANDOM_NO_REPEATS,
			"the pool avoids repeating the previous slap")
		check(near(randomizer.random_pitch, CUES.PITCH_MAX),
			"the pool varies pitch by the act range")
	check(near(player.volume_db, CUES.STOCK_VOLUME_DB),
		"the native player uses the outside-act level")
	check(near(player.pitch_scale, 1.0), "the native pitch is neutral before the pool varies it")

	# The switch is live: the service follows the config notification, no act call needed.
	C._set_value("pack_smack_sound", false)
	check(player.stream == stock_stream, "turning the switch off restores the stock stream")
	check(near(player.volume_db, -10.0) and near(player.pitch_scale, 1.2),
		"turning the switch off restores the stock level and pitch")

	C._set_value("pack_smack_sound", true)
	check(player.stream is AudioStreamRandomizer, "turning the switch on installs the pack stream")

	var other := _pony()
	root.add_child(other)
	var other_player := _player(other)
	var other_stock := other_player.stream
	service.pony_ready(other)
	check(other_player.stream is AudioStreamRandomizer, "a new pony joins while the switch is on")

	C._set_value("pack_smack_sound", false)
	check(other_player.stream == other_stock, "a later off also restores the newer pony")
	var late := _pony()
	root.add_child(late)
	var late_player := _player(late)
	var late_stock := late_player.stream
	service.pony_ready(late)
	check(late_player.stream == late_stock, "a pony seen while off keeps the stock stream")
	C._set_value("pack_smack_sound", true)
	check(late_player.stream is AudioStreamRandomizer,
		"turning the switch on reaches a pony seen while off")

	var bare := Node3D.new()
	root.add_child(bare)
	service.pony_ready(bare)
	check(bare.get_child_count() == 0, "a pony without FlankTouch gets no player")

	# The act takes the native player for its per-impact swap and gets the pack layer back.
	var handle := AUDIO.ActAudio.new(service)
	handle.begin_act(pony, BODY.new(pony, "rarity"), "rarity", null)
	check(player.stream == stock_stream, "an act pony gives its player back to the stock act path")
	check(pony.get_node("FlankTouch").get_child_count() == 1,
		"the act swap keeps the one native player")
	handle.end_act()
	handle.end_act()
	check(player.stream is AudioStreamRandomizer, "the pack stream returns after the act")
	check(pony.get_node("FlankTouch").get_child_count() == 1,
		"a repeated act end adds no duplicate playback player")

	service.on_world_closed()
	check(player.stream == stock_stream and other_player.stream == other_stock
		and late_player.stream == late_stock, "a world close puts every stock player back")
	service.shutdown()
	check(player.stream == stock_stream, "shutdown restores without a second restore")
	check(pony.get_node("FlankTouch").get_child_count() == 1,
		"shutdown leaves the one native player")
	root.remove_child(service)
	service.free()

	C._set_value("pack_smack_sound", before)
	for node: Node in [pony, other, late, bare]:
		root.remove_child(node)
		node.free()

	if failures == 0:
		print("STOCK_SMACK_PASS")
	finish()


func _pony() -> Node3D:
	var pony := Node3D.new()
	var flank := Node3D.new()
	flank.name = "FlankTouch"
	pony.add_child(flank)
	var player := AudioStreamPlayer3D.new()
	player.name = "sound"
	player.stream = AudioStreamWAV.new()
	player.volume_db = -10.0
	player.pitch_scale = 1.2
	flank.add_child(player)
	return pony


func _player(pony: Node3D) -> AudioStreamPlayer3D:
	return pony.get_node("FlankTouch/sound") as AudioStreamPlayer3D
