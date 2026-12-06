extends RefCounted
## The act's hand part: caress, shoulder reach, smack and palm-on-coat contact.
##
## The Act owns one part per act and calls `enter`, `update`, `present` and `exit`; the part has
## no engine frame of its own. The camera part publishes the lean verdict and this part consumes
## it in the same fixed step, so the caress still follows whether the player is leaning.

const T := preload("res://mods/unfplap/act/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const CONTROLLER := preload("res://mods/unfplap/act/hands/controller.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
## The part's own script, for the enum type its callers name (`Hands.Side`). An enum annotation
## only matches the script-qualified name, so the public side type is declared through it.
const SELF := preload("res://mods/unfplap/act/hands/hands.gd")

## A hand side; NONE is the smack hand's “no preference” sentinel.
enum Side { NONE, LEFT, RIGHT }

var _controller: CONTROLLER = null
## The camera's verdict: the lean is live, so the caress and the smack may advance.
var _actionable := false
## The Act holds the part only while its hands are live.
var _live := false
## A smack is an active-phase verb; the held afterglow stops taking them.
var _smacks_allowed := true


func _init(ctx: T.Context = null) -> void:
	_controller = CONTROLLER.new(ctx)


## Enter the act: drop a previous act's holds and arm the hands.
func enter() -> void:
	_live = true
	_actionable = false
	_smacks_allowed = true
	reset()


## The held post-act: the caress stays live, the smack does not.
func afterglow() -> void:
	_smacks_allowed = false


## One fixed step: settle a released reach; when the lean is live, also advance the caress and
## the smack. A false verdict drops input-driven contact.
func update(dt: float) -> void:
	if _controller == null:
		return
	PERF.begin("caress_tick")
	_controller.tick(dt, _actionable and _live)
	PERF.end("caress_tick")


## The palm target belongs to the render pass: the caress reads her posed bones, so writing it
## after the frame's pose keeps the hand on the coat the player sees.
func present(dt: float) -> void:
	if _live and _controller != null:
		_controller.present(dt)


## Leave the part: clear the game's hold targets while the body handles still answer, then drop
## the controller and its module graph. The Act calls it once.
func exit() -> void:
	_live = false
	_actionable = false
	if _controller != null:
		_controller.release_all()
	_release()


## Drop the controller and its module graph; the world-close path calls it once.
func _release() -> void:
	if _controller != null:
		_controller._release()
		_controller = null


## The camera's lean verdict for this frame: true while the shot takes lean and caress.
func set_actionable(value: bool) -> void:
	_actionable = value


## One frame with the verdict passed directly, for a caller that owns it.
func tick(delta: float, actionable: bool) -> void:
	if _controller != null:
		_controller.tick(delta, actionable)


## Retarget on a pose or contact change; the standing ↔ oral pair keeps holds.
func pose_changed(view: POSE_VIEW) -> void:
	_controller.pose_changed(view)


## LEFT/RIGHT start or hold the shoulder reach; NONE releases it.
func set_reach(side: SELF.Side) -> void:
	_controller.set_reach(_side(side))


## True while a shoulder reach still owns a hand.
func reach_active() -> bool:
	return _controller.reach_active()


## Swing one smack from the act input route.
func smack() -> void:
	if not _live or not _smacks_allowed or _controller == null:
		return
	_controller.smack()


## Idempotent per-act reset; the exit, a fresh act and a body swap call it.
func reset() -> void:
	_actionable = false
	if _controller != null:
		_controller.reset()


## True while either hand holds a caress.
func any_active() -> bool:
	return _controller.any_active()


func _side(side: SELF.Side) -> MODEL.Side:
	match side:
		Side.LEFT:
			return MODEL.Side.LEFT
		Side.RIGHT:
			return MODEL.Side.RIGHT
		_:
			return MODEL.Side.NONE
