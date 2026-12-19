extends Node
## The debug executor: the facade's private child. It composes the typed host and the action
## registry, owns the wheel, the tail hide and the aim points, and dispatches one action id; the
## action files own the bodies and the host owns the live-act reads.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("debug/executor")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")
const HOST := preload("res://mods/unfplap/debug/host.gd")
const ACTIONS := preload("res://mods/unfplap/debug/actions.gd")
const DEBUG_CYCLE := preload("res://mods/unfplap/debug/cycle.gd")
const DEBUG_WHEEL := preload("res://mods/unfplap/debug/wheel.gd")
const TAIL_HIDE := preload("res://mods/unfplap/debug/tail_hide.gd")
const AIM_POINTS := preload("res://mods/unfplap/debug/aim_points.gd")
const TABLE := preload("res://mods/unfplap/debug/table.gd")


## The wheel's one target read: the pony to act on, where it came from and whether an act is
## live.
class WheelTarget extends RefCounted:
	var pony: Node = null
	var source := "none"
	var act := false


## The live act and roster reads; a suite may bind its own before the node enters the tree.
var host: HOST = null
## The one instance per action file; built in `_ready()` or `wire()`.
var _actions: ACTIONS = null

var _debug_wheel: DEBUG_WHEEL
## The private tail hide: the bone-chain collapse while `debug_hide_tails` is on.
var _tail_hide: TAIL_HIDE = null
## The private aim-point view: the live opening and player-tip markers while `debug_aim_points`
## is on.
var _aim_points: AIM_POINTS = null


func _ready() -> void:
	if host == null:
		host = HOST.new()
	if _actions == null:
		_actions = ACTIONS.new()
	_aim_points = AIM_POINTS.new()
	_aim_points.name = "UnfplapAimPoints"
	add_child(_aim_points)
	_aim_points.host = host
	_aim_points.set_enabled(C.debug_aim_points)
	_tail_hide = TAIL_HIDE.new()
	_tail_hide.name = "UnfplapTailHide"
	add_child(_tail_hide)
	CHANGE.on_changed(Callable(self, "apply_settings"))


## Set by the entry: the handles every action reads through.
func wire(body_change_in: BODY_CHANGE_SERVICE, mares_in: MARES, act_lock_in: ACT_LOCK,
		anatomy_in: Node, hud_in: HUD, stool_in: STOOL,
		dialogue_in: DIALOGUE = null, tails_in: TAILS = null) -> void:
	if host == null:
		host = HOST.new()
	host.wire(body_change_in, mares_in, act_lock_in, anatomy_in, hud_in, stool_in,
		dialogue_in, tails_in, self)
	if is_instance_valid(_aim_points):
		_aim_points.host = host
	if _actions == null:
		_actions = ACTIONS.new()
	assert(body_change_in != null and mares_in != null and act_lock_in != null)
	assert(anatomy_in != null and stool_in != null)


## Leave the settings notification as the node leaves the tree; the facade no longer forwards it.
func _exit_tree() -> void:
	CHANGE.off_changed(Callable(self, "apply_settings"))
	_clear_tail_hide()
	_clear_aim_points()


## A settings edit: the wheel closes when debug mode goes off, and the tail hide and aim points
## follow their switches.
func apply_settings() -> void:
	if not L.enabled:
		close_debug_wheel()
	_push_tail_hide()
	_push_aim_points()


## Push the saved hide switch to the private module; the module itself never reads Settings.
func _push_tail_hide() -> void:
	if is_instance_valid(_tail_hide):
		_tail_hide.set_enabled(C.debug_hide_tails)


## Push the saved aim-point switch to the private view; the view itself never reads Settings.
func _push_aim_points() -> void:
	if is_instance_valid(_aim_points):
		_aim_points.set_enabled(C.debug_aim_points)


## The world close and the process exit: restore every hidden chain, keeping the node for a later
## world until shutdown drops it.
func _clear_tail_hide() -> void:
	if is_instance_valid(_tail_hide):
		_tail_hide.set_enabled(false)


## The world close and the process exit: hide both aim markers, keeping the node for a later world
## until shutdown drops it.
func _clear_aim_points() -> void:
	if is_instance_valid(_aim_points):
		_aim_points.set_enabled(false)


## The installed Idle Life entry node, when that mod is on; the deep-stretch action uses it.
func on_idle_life(node: Node) -> void:
	if host == null:
		host = HOST.new()
	host.idle_life = node if node.has_method("play") else null


## One action id from the table; the registry owns the action instance and the body.
func debug_action(name: String) -> String:
	if not is_instance_valid(host) or _actions == null:
		return ""
	return _actions.run(name, host)


## The aimed mare's effective estrus phase, for the cycle label.
func debug_cycle_phase() -> String:
	return DEBUG_CYCLE.phase(host) if is_instance_valid(host) else ""


## The form buttons' gate: an installed shape-changing source is active.
func shape_source_active() -> bool:
	return is_instance_valid(host) and host.shape_source_active()


## The face-sit toggle's wheel gate.
func facesit_available() -> bool:
	return is_instance_valid(host) and host.facesit_available()


## The cowgirl toggle's wheel gate.
func cowgirl_available() -> bool:
	return is_instance_valid(host) and host.cowgirl_available()


## The glance toggle's wheel gate.
func glance_available() -> bool:
	return is_instance_valid(host) and host.glance_available()


## The live act's presence, for the debug helpers that must not drop an act-owned flag.
func debug_act_live() -> bool:
	return is_instance_valid(host) and host.act_live()


func debug_wheel_act_live() -> bool:
	return debug_act_live()


## The wheel's one open path: its input claim asks here, and false leaves the press to the game.
## The gate is read before the lazy node exists, so a pack with debug off never builds it.
func debug_wheel_open(event: InputEvent) -> bool:
	if not event is InputEventMouseButton:
		return false
	var button := event as InputEventMouseButton
	if button.button_index != MOUSE_BUTTON_MIDDLE or not button.pressed:
		return false
	if is_instance_valid(_debug_wheel) and _debug_wheel.is_open():
		return false
	if not debug_wheel_allowed():
		return false
	if not is_instance_valid(_debug_wheel):
		_debug_wheel = DEBUG_WHEEL.new()
		_debug_wheel.name = "UnfplapDebugWheel"
		_debug_wheel.actions = self
		add_child(_debug_wheel)
	return _debug_wheel.open()


## The open wheel's own input path: motion, release and the close/select buttons.
func debug_wheel_input(event: InputEvent) -> bool:
	if not is_instance_valid(_debug_wheel):
		return false
	return _debug_wheel.handle_input(event)


## A world enter or a world close: a wheel opened on a world that is gone closes with it. A world
## enter also re-applies the saved tail hide and aim points, which the previous close turned off.
func on_world(game: Node) -> void:
	host.bind_game(game)
	close_debug_wheel()
	_push_tail_hide()
	_push_aim_points()


## The player exists: the host keeps his rig for the actions' direct game reads.
func on_player(body: Node) -> void:
	host.bind_player(body as Node3D)


func on_world_closed() -> void:
	host.bind_game(null)
	host.bind_player(null)
	close_debug_wheel()
	_clear_tail_hide()
	_clear_aim_points()


## The process exit: restore the hidden chains and markers and release the private handles with the
## executor.
func shutdown() -> void:
	_clear_tail_hide()
	_tail_hide = null
	_clear_aim_points()
	_aim_points = null


func close_debug_wheel() -> void:
	if is_instance_valid(_debug_wheel):
		_debug_wheel.close()


## The wheel's open gate: this frame's facts, handed to the facade's one ruled decision.
func debug_wheel_allowed() -> bool:
	var tree := get_tree()
	var viewport: Viewport = get_viewport() if tree != null else null
	var focus: Control = viewport.gui_get_focus_owner() if viewport != null else null
	var live := is_instance_valid(host)
	return TABLE.wheel_gate(L.enabled,
		DisplayServer.get_name() == "headless",
		live and host.player_ready(),
		tree != null and tree.paused, live and host.headset(), DisplayServer.window_is_focused(),
		Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, WORLD.menu_open(),
		focus is LineEdit or focus is TextEdit,
		Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


## The wheel's target: the active act's mare while an act runs, else the aimed mare.
func debug_wheel_context() -> WheelTarget:
	var out := WheelTarget.new()
	if is_instance_valid(host) and host.act_live():
		out.act = true
		var mare := host.act_mare_node()
		if is_instance_valid(mare):
			out.pony = mare
			out.source = "act"
		return out
	var target: Node = host.aim() if is_instance_valid(host) else null
	if is_instance_valid(target):
		out.pony = target
		out.source = "aimed"
	return out


## Run a wheel action and show its result as a toast, keeping the block in the log.
func debug_wheel_action(name: String) -> String:
	var result := TABLE.run(name, self)
	var hud: HUD = host.hud_service() if is_instance_valid(host) else null
	if not result.is_empty() and is_instance_valid(hud):
		hud.toast(result, 3.0)
	return result
