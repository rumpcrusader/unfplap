extends RefCounted
## The act's integrations part: the one seam that calls the Kissing bridge in the act's fixed order
## and owns the act-level Beat hold. One per act, driven by the Act's fixed step.

const T := preload("res://mods/unfplap/act/types.gd")
const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("act/integrations")

var _ctx_ref: WeakRef = null
var _bridge := KISSING.new()
var _frame := KISSING.Frame.new()
var _begun := false
var _active := false
var _held := false
var _afterglow := false


## The act's typed context, held weakly: the context owns the parts, so a strong handle would keep
## the whole act alive after the node is freed.
func _ctx() -> T.Context:
	return _ctx_ref.get_ref() as T.Context if _ctx_ref != null else null


func _init(ctx: T.Context) -> void:
	_ctx_ref = weakref(ctx)


## Start the bridge for a new act. Idempotent.
func begin() -> void:
	if _begun:
		return
	_begun = true
	_afterglow = false
	var ctx := _ctx()
	if ctx == null or not ctx.host.mod_active(KISSING.MOD_ID):
		return
	_start(ctx)


## Per-tick bridge facts and one bridge tick. Idempotent and allocation-free after the first tick.
func tick(delta: float, climax := false) -> void:
	if not _begun or not _active:
		return
	var ctx := _ctx()
	if ctx == null:
		return
	var readiness := ctx.readiness
	_frame.afterglow = _afterglow
	_frame.climax = climax
	_frame.affection_kind = ctx.mare.affection_kind() if ctx.mare != null else ""
	_frame.mood = readiness.mood() if readiness != null else ""
	_frame.satisfaction = readiness.satisfaction() if readiness != null else 0.0
	_frame.seconds_since_stroke = readiness.seconds_since_stroke() if readiness != null else 0.0
	_bridge.tick(delta, _frame)


## Let Kissing's own hold and fade run. Idempotent.
func afterglow() -> void:
	if not _begun or _afterglow or not _active:
		return
	_afterglow = true
	_bridge.afterglow()


## Re-read the mod state and the feature flag, and start or stop the bridge live.
func apply_live_settings() -> void:
	if not _begun:
		return
	var ctx := _ctx()
	if ctx == null:
		return
	var wanted := ctx.host.mod_active(KISSING.MOD_ID)
	if _active and (not wanted or not _bridge.available()):
		_stop()
	elif not _active and wanted:
		_start(ctx)


## Restore every saved value, give the Beat back and forget the act. Idempotent.
func reset() -> void:
	if not _begun and not _held:
		return
	_stop()
	_begun = false
	_afterglow = false


func _start(ctx: T.Context) -> bool:
	_bridge.begin(ctx.mare)
	if not _bridge.available():
		_bridge.reset()
		return false
	ctx.host.hold_beat(KISSING.MOD_ID)
	_held = true
	_active = true
	L.debug("%s on", [KISSING.MOD_ID])
	return true


func _stop() -> void:
	var ctx := _ctx()
	if _held and ctx != null:
		ctx.host.release_beat(KISSING.MOD_ID)
	_held = false
	_bridge.reset()
	if _active:
		L.debug("%s off", [KISSING.MOD_ID])
	_active = false
