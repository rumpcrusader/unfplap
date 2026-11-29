extends "res://mods/unfplap/shared/service.gd"
## Scope: world
## The debug surface: every public member forwards to the private executor child this facade owns.

const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const INITIATION := preload("res://mods/unfplap/initiation/api.gd")
const NEGOTIATION := preload("res://mods/unfplap/negotiation/api.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/api.gd")
const ACT_OWNER := preload("res://mods/unfplap/act_owner/api.gd")
const PONIES := preload("res://mods/unfplap/ponies/api.gd")
const ELIGIBILITY := preload("res://mods/unfplap/eligibility/api.gd")
const ESTRUS := preload("res://mods/unfplap/estrus/api.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const DEBUG_UI := preload("res://mods/unfplap/debug/ui.gd")

## The private executor child: built in `wire()`, parented in `_ready()`, forwarded here.
var _executor: EXECUTOR = null


## Set by the entry: the services every action acts through.
func wire(body_change: BODY_CHANGE_SERVICE, initiation: INITIATION,
		negotiation: NEGOTIATION, anatomy: ANATOMY, pantyhose: Node, owner: ACT_OWNER,
		hud: Node = null, ponies: PONIES = null, eligibility: ELIGIBILITY = null,
		estrus: ESTRUS = null) -> void:
	_executor = EXECUTOR.new()
	_executor.name = "UnfplapDebugExecutor"
	_executor.wire(body_change, initiation, negotiation, anatomy, pantyhose, owner, hud,
		ponies, eligibility, estrus)


## The Debug block builder the settings page calls; the buttons run on the executor.
func build_settings_block(list: VBoxContainer, font_size: int, tab: String) -> void:
	DEBUG_UI.build_actions(list, font_size, _executor, tab)


## One input event for the action wheel: true when the wheel owns it.
func wheel_event(event: InputEvent) -> bool:
	if not is_instance_valid(_executor):
		return false
	return _executor.debug_wheel_input(event)


## One left click for the skeleton overlay; false when no joint is under the pointer.
func skeleton_click() -> bool:
	if not is_instance_valid(_executor):
		return false
	return _executor.skeleton_click()


## The installed Idle Life entry node, for the deep-stretch action.
func on_idle_life(node: Node) -> void:
	if is_instance_valid(_executor):
		_executor.on_idle_life(node)


func _ready() -> void:
	if is_instance_valid(_executor):
		add_child(_executor)


func _exit_tree() -> void:
	if is_instance_valid(_executor):
		_executor.on_exit()


## A world enter drops a wheel that was opened on the world being replaced.
func on_world(host: Node) -> void:
	if is_instance_valid(_executor):
		_executor.on_world(host)


func on_world_closed() -> void:
	if is_instance_valid(_executor):
		_executor.on_world_closed()
