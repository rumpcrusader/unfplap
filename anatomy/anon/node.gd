extends Node
## ANATOMY -- the player's anatomy node, attached to the player body. It owns the one player part
## and exposes its operations, so neither the part nor its warm/body resolution needs a second
## wrapper. The anatomy service creates and frees the node; the part is its private child.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const PLAYER := preload("res://mods/unfplap/anatomy/anon/part.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")

## The name the entry parents it under and the Act finds it by.
const NODE_NAME := "UnfplapAnonAnatomy"

## The player body this node was created for. The part reads the live rig through the body handle
## itself; this field only decides whether the part may exist.
var _player: PlayerBody
## The extension registry whose owner layer decides outside-act visibility and throb; null in bare
## tests, where the outside layer stays hidden.
var _extensions: EXT = null
var _part: PLAYER = null
## The part whose hidden mesh is already built, and whether a deferred warm is queued.
var _warm_part: PLAYER = null
var _warm_queued := false
## True from an act's begin until its release: the act owns presentation and throb while set.
var _act_owned := false
## True while the outside-act member layer is presenting the part.
var _outside_shown := false


func _init(player: PlayerBody, extensions: EXT = null) -> void:
	_player = player
	_extensions = extensions


func _ready() -> void:
	CHANGE.on_changed(Callable(self, "_on_config_changed"))
	refresh()


## A settings edit applies live to the part this node already owns, without rebuilding its mesh;
## a mode change drops or builds the part through the same refresh.
func _on_config_changed() -> void:
	refresh()


func _process(delta: float) -> void:
	if _act_owned:
		return
	PERF.begin("anon_process")
	_sync_outside(delta)
	PERF.end("anon_process")


## Outside-act presentation: only the always mode may show him, the registry's owner layer decides
## whether and how hard, and an act owns the part while one is presented.
func _sync_outside(delta: float) -> void:
	if C.anatomy_mode != "always" or _extensions == null:
		if _outside_shown:
			if is_instance_valid(_part):
				_part.encounter(false)
			_outside_shown = false
		return
	if not _extensions.member_shown():
		if _outside_shown:
			if is_instance_valid(_part):
				_part.encounter(false)
			_outside_shown = false
		return
	if not _outside_shown or not is_instance_valid(_part):
		if not is_instance_valid(_part):
			refresh()
		if not is_instance_valid(_part):
			_outside_shown = false
			return
		_part.encounter(true)
		_outside_shown = true
	_part.set_throb(_extensions.member_throb())
	_part.rest_tick(delta)


## Re-read the mode for the player body this node was created for; a config change and a player
## rebind both come here. A part that is already live is kept and reshaped, never rebuilt.
func refresh() -> void:
	var enabled := C.anatomy_mode != "never" and is_instance_valid(_player)
	if not enabled:
		_drop_part()
		return
	if not _act_owned and C.anatomy_mode != "always" and _outside_shown:
		if is_instance_valid(_part):
			_part.encounter(false)
		_outside_shown = false
	if not is_instance_valid(_part):
		_part = PLAYER.new()
		_part.name = "UnfplapAnonPart"
		add_child(_part)
	_part.apply_live()
	_queue_warm()


func _drop_part() -> void:
	if is_instance_valid(_part):
		# A part leaving with its world cannot run the fade: the tween needs a tree, and the body
		# it dressed is leaving too.
		if _part.is_inside_tree():
			_part.encounter(false)
		_part.queue_free()
	_part = null
	_warm_part = null
	_warm_queued = false
	_outside_shown = false


func _queue_warm() -> void:
	if _warm_queued or not is_instance_valid(_part):
		return
	if is_instance_valid(_warm_part) and _warm_part == _part:
		return
	_warm_queued = true
	_warm_now.call_deferred()


func _warm_now() -> void:
	_warm_queued = false
	if C.anatomy_mode == "never" or not is_instance_valid(_part):
		return
	if _part.prepare():
		_warm_part = _part


## The part is the node's own, and it dies with the node.
func _exit_tree() -> void:
	CHANGE.off_changed(Callable(self, "_on_config_changed"))
	_drop_part()
	_player = null


## Build the hidden mesh now instead of waiting for the warm. False without a part or a rig.
func prepare() -> bool:
	if not is_instance_valid(_part):
		return false
	return _part.prepare()


## True while this node owns a player part, shown or hidden.
func available() -> bool:
	return is_instance_valid(_part)


## The part's world placement while it is visibly presented; identity when absent or hidden.
func transform_world() -> Transform3D:
	if not is_instance_valid(_part) or not _part.showing():
		return Transform3D.IDENTITY
	return _part.transform_world()


func showing() -> bool:
	return is_instance_valid(_part) and _part.showing()


## The placed part's pelvis pivot in world space; INF when nothing is showing.
func root_now() -> Vector3:
	if not is_instance_valid(_part):
		return Vector3.INF
	var value := _part.root_now()
	return value if value.is_finite() else Vector3.INF


func shaft_length_m() -> float:
	if not is_instance_valid(_part):
		return 0.0
	return _part.shaft_length_m()


## His visible tip in world space; INF when nothing is showing.
func tip_world() -> Vector3:
	if not is_instance_valid(_part):
		return Vector3.INF
	var value := _part.tip_world()
	return value if value.is_finite() else Vector3.INF


## The tip centre the act's wink cadence measures her lips against; INF when nothing is showing.
func tip_center() -> Vector3:
	if not is_instance_valid(_part):
		return Vector3.INF
	var value := _part.tip_center()
	return value if value.is_finite() else Vector3.INF


## The shaft profile the shell mask reads, base to tip in world metres.
func shaft_radii() -> PackedFloat32Array:
	if not is_instance_valid(_part):
		return PackedFloat32Array()
	return _part.shaft_radii()


## His girth at one world point, in metres; zero without a part.
func girth_at(point: Vector3) -> float:
	if not is_instance_valid(_part):
		return 0.0
	return maxf(_part.girth_at(point), 0.0)


## Her opening's outward normal and point, plus the anal aim tilt: the act's one aim write.
func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
	if is_instance_valid(_part):
		_part.set_aim(normal, opening, pitch)


## The act's beat multiplier: 0 still, 1 the configured Throb, above 1 harder.
func set_throb(scale: float) -> void:
	if is_instance_valid(_part):
		_part.set_throb(scale)


## Place the part for this frame: the target, her opening's axis, the applied penetration and the
## fixed step the bend solve reads.
func track(target: Vector3, rear: Vector3, penetration_m: float, delta: float) -> void:
	if is_instance_valid(_part):
		_part.track(target, rear, penetration_m, delta)


## The Hips-bone offset this frame's placement asks the pose body to apply, or zero.
func hip_offset() -> Vector3:
	if not is_instance_valid(_part) or not _part.showing():
		return Vector3.ZERO
	var value := _part.hip_offset_wanted()
	return value if value.is_finite() else Vector3.ZERO


## Record the pelvis offset the pose body applied, so next frame measures from the moved body.
func note_hip_offset(offset: Vector3) -> void:
	if is_instance_valid(_part) and _part.showing():
		_part.hip_offset_applied = offset


## Drop the pelvis handshake and the smoothed penetration when the body changes.
func reset_pelvis() -> void:
	if is_instance_valid(_part):
		_part.reset_pelvis()


## Show the part for this act and start the ready blend; the act owns presentation until release.
func enter_act() -> void:
	_act_owned = true
	_outside_shown = false
	if is_instance_valid(_part):
		_part.encounter(true)


## Hide the part again for the rest of the act; used for face park, the act still owns it.
func exit_act() -> void:
	if is_instance_valid(_part):
		_part.encounter(false)


## Release the act and hand presentation back to the outside layer in the same frame.
func leave_act() -> void:
	exit_act()
	_act_owned = false
	_sync_outside(0.0)
