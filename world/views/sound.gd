extends RefCounted
## The game's bounded interaction-sound mixer: one owner's catalogue registration and spatial event
## playback, leaving the voices, cooldowns and world bus to the base service.

const MIXER := preload("res://world/audio/interaction_sounds.gd")


## Register one owner's stream catalogue with the mixer, rooted in the game's tree.
func register(events: Dictionary) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	MIXER.register_catalogue(tree.root, events)


## Play one registered spatial event from `source` at `at`; false when the mixer refuses it.
func play(source: Node3D, event: String, parameters: Dictionary = {},
		at: Vector3 = Vector3.INF) -> bool:
	if not is_instance_valid(source):
		return false
	return MIXER.play_event(source, event, parameters, at)
