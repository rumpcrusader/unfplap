extends Node
## ANATOMY -- node, attached to the player body. The player's part; it never replaces the player
## body or the rig. The core owns the shared rig state.

const Core := preload("../core.gd")

## The name main parents it under and the Act finds it by.
const NODE_NAME := "UnfplapAnonAnatomy"

var _player: Node3D
var _core: Core


func _init(player: Node3D, core: Core) -> void:
	_player = player
	_core = core


func _process(_dt: float) -> void:
	pass


func enter_act() -> void:
	if is_instance_valid(_core):
		_core.anon().encounter(true)


func exit_act() -> void:
	if is_instance_valid(_core):
		_core.anon().encounter(false)


## The typed player handle the Act and the stool/pose parts read.
func handle() -> Core.AnonBody:
	return _core.anon() if is_instance_valid(_core) else null
