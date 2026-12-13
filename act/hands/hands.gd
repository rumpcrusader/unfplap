extends RefCounted
## The act's hand part: caress, shoulder reach, smack and palm-on-coat contact.
##
## The Act owns one part per act and calls `enter`, `update`, `present` and `exit`; the part has
## no engine frame of its own. The Act's states own the actionable verdict and pass it with the
## fixed step, so the caress still follows whether the player is leaning.

const T := preload("res://mods/unfplap/act/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const CONTROLLER := preload("res://mods/unfplap/act/hands/controller.gd")
## The part's own script, for the enum type its callers name (`Hands.Side`). An enum annotation
## only matches the script-qualified name, so the public side type is declared through it.
const SELF := preload("res://mods/unfplap/act/hands/hands.gd")

## A hand side; NONE is the smack hand's “no preference” sentinel.
enum Side { NONE, LEFT, RIGHT }

var _controller: CONTROLLER = null
## The Act state's verdict: the lean is live, so the caress and the smack may advance.
var _actionable := false


func _init(ctx: T.Context = null) -> void:
	_controller = CONTROLLER.new(ctx)


## Enter the act: drop a previous act's holds and arm the hands.
func enter() -> void:
	_actionable = false
	reset()


## One fixed step: settle a released reach; when the lean is live, also advance the caress and
## the smack. A false verdict drops input-driven contact.
func update(dt: float) -> void:
	if _controller != null:
		_controller.tick(dt, _actionable)


## The palm target belongs to the render pass: the caress reads her posed bones, so writing it
## after the frame's pose keeps the hand on the coat the player sees.
func present(dt: float) -> void:
	if _controller != null:
		_controller.present(dt)


## Leave the part: clear the game's hold targets while the body handles still answer, then drop
## the controller and its module graph. The Act calls it once.
func exit() -> void:
	_actionable = false
	if _controller != null:
		_controller.reset()
		_controller._release()
	_controller = null


## The Act state's actionable verdict for this frame: true while the shot takes lean and caress.
func set_actionable(value: bool) -> void:
	_actionable = value


## Retarget on a pose or contact change; the standing ↔ oral pair keeps holds.
func pose_changed(view: POSE_VIEW) -> void:
	if _controller != null:
		_controller.pose_changed(view)


## LEFT/RIGHT start or hold the shoulder reach; NONE releases it.
func set_reach(side: SELF.Side) -> void:
	if _controller != null:
		_controller.set_reach(_side(side))


## True while a shoulder reach still owns a hand.
func reach_active() -> bool:
	return _controller != null and _controller.reach_active()


## Swing one smack from the act input route. The state dispatches it only in the live act, so
## there is no afterglow route to gate here.
func smack() -> void:
	if _controller != null:
		_controller.smack()


## Idempotent per-act reset; the exit, a fresh act and a body swap call it.
func reset() -> void:
	_actionable = false
	if _controller != null:
		_controller.reset()


## True while either hand holds a caress.
func any_active() -> bool:
	return _controller != null and _controller.any_active()


func _side(side: SELF.Side) -> MODEL.Side:
	match side:
		Side.LEFT:
			return MODEL.Side.LEFT
		Side.RIGHT:
			return MODEL.Side.RIGHT
		_:
			return MODEL.Side.NONE
