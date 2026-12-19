extends "res://mods/unfplap/shared/service.gd"
## The debug surface: every public member forwards to the private executor child this facade owns.

const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const DEBUG_UI := preload("res://mods/unfplap/debug/ui.gd")
const IDLE_STRETCH := preload("res://mods/unfplap/debug/idle_stretch.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

## This mod's registry id, for the hook claims the service owns.
const MOD_ID := "unfplap"
const WHEEL_CLAIM := "mouse:middle"

## The private executor child: built in `wire()`, parented in `_ready()`, forwarded here.
var _executor: EXECUTOR = null


## Set by the entry: the handles every action reads through. The live act comes from the lock, the
## roster and readiness from `mares`, the anatomy placement aids from the anatomy locator and the
## tail port from `tails`; dialogue is optional and feeds the prompt rows only. The locator resolves
## the mare node each placement read needs, so this facade takes its node interface and not its type.
func wire(body_change: BODY_CHANGE_SERVICE, mares: MARES, act_lock: ACT_LOCK, anatomy: Node,
		hud: HUD, stool: STOOL, dialogue: DIALOGUE = null, tails: TAILS = null) -> void:
	if not is_instance_valid(_executor):
		_executor = EXECUTOR.new()
		_executor.name = "UnfplapDebugExecutor"
	_executor.wire(body_change, mares, act_lock, anatomy, hud, stool, dialogue, tails)


## The Debug block builder the settings page calls; the buttons run on the executor.
func build_settings_block(list: VBoxContainer, font_size: int, tab: String) -> void:
	DEBUG_UI.build_actions(list, font_size, _executor, tab)


## One input event for the action wheel: true when the wheel owns it.
func wheel_event(event: InputEvent) -> bool:
	if not is_instance_valid(_executor):
		return false
	return _executor.debug_wheel_input(event)


## The installed Idle Life entry node, for the deep-stretch action; an older pack stays unbound.
func on_idle_life(node: Node) -> void:
	if is_instance_valid(_executor) and IDLE_STRETCH.compatible():
		_executor.on_idle_life(node)


## The entry wires before it attaches the facade, so the executor joins the tree here: `wire()`
## takes peers and never touches the tree. The service owns its own third-party hook too, so the
## entry does not preload a debug file for one path.
func _ready() -> void:
	if is_instance_valid(_executor) and _executor.get_parent() == null:
		add_child(_executor)
	var mods: Variant = get_node_or_null("/root/Mods")
	if mods != null and mods.has_method("on_node"):
		mods.on_node(IDLE_STRETCH.ENTRY_PATH, Callable(self, "on_idle_life"))
	WORLD.mods().claim_input(MOD_ID, WHEEL_CLAIM, Callable(self, "_on_wheel_claim"), 0,
		"debug wheel")


## The wheel's middle press is one claim; the callback answers false whenever the gate refuses, so
## a refused press keeps its normal game route.
func _on_wheel_claim(event: InputEvent) -> bool:
	if not is_instance_valid(_executor):
		return false
	return _executor.debug_wheel_open(event)


## A world enter drops a wheel that was opened on the world being replaced.
func on_world(host: Node) -> void:
	if is_instance_valid(_executor):
		_executor.on_world(host)


## The player exists: the executor's host keeps the rig for the actions' direct game reads.
func on_player(body: Node) -> void:
	if is_instance_valid(_executor):
		_executor.on_player(body)


func on_world_closed() -> void:
	if is_instance_valid(_executor):
		_executor.on_world_closed()


## The process exit: the executor restores the private tail hide and drops it with the service.
func shutdown() -> void:
	WORLD.mods().release_input(MOD_ID, WHEEL_CLAIM)
	if is_instance_valid(_executor):
		_executor.shutdown()


func _exit_tree() -> void:
	WORLD.mods().release_input(MOD_ID, WHEEL_CLAIM)
