extends RefCounted
## The act's integrations part: the one seam that calls the Kissing bridge in the act's fixed order
## and owns the act-level Beat hold. One per act, driven by the Act's fixed step.
##
## The typed handles arrive once in `bind`: her stable body, the meter the bridge reads and the
## scene lease whose Beat the bridge takes. The part never sees the Act's context.

const KISSING := preload("res://mods/unfplap/integrations/kissing.gd")
const World := preload("res://mods/unfplap/world/api.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const HOLD := preload("res://mods/unfplap/act/hold.gd")

## Her stable body handle: the bridge resolves its nodes through it.
var _mare: BODY = null
## The meter the bridge's build-up reads.
var _readiness: READINESS = null
## The scene lease whose Beat the bridge takes and gives back.
var _hold: HOLD = null
var _bridge := KISSING.new()
var _frame := KISSING.Frame.new()
var _begun := false
var _active := false
var _held := false
var _afterglow := false


## Bind the act's typed handles once, before `begin`. A missing meter or lease is a quiet no-op
## row, not a refused start.
func bind(readiness: READINESS, mare: BODY, hold: HOLD) -> void:
	_readiness = readiness
	_mare = mare
	_hold = hold


## Start the bridge for a new act. Idempotent.
func begin() -> void:
	if _begun:
		return
	_begun = true
	_afterglow = false
	if _mare == null or not World.mods().active(KISSING.MOD_ID):
		return
	_start()


## Per-tick bridge facts and one bridge tick. Idempotent and allocation-free after the first tick.
func tick(delta: float, climax := false) -> void:
	if not _begun or not _active:
		return
	_frame.afterglow = _afterglow
	_frame.climax = climax
	_frame.affection_kind = _mare.affection_kind() if _mare != null else ""
	_frame.mood = _readiness.mood() if _readiness != null else ""
	_frame.satisfaction = _readiness.satisfaction() if _readiness != null else 0.0
	_frame.seconds_since_stroke = _readiness.seconds_since_stroke() if _readiness != null else 0.0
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
	if _mare == null:
		return
	var wanted := World.mods().active(KISSING.MOD_ID)
	if _active and (not wanted or not _bridge.available()):
		_stop()
	elif not _active and wanted:
		_start()


## Restore every saved value, give the Beat back and forget the act. Idempotent.
func reset() -> void:
	if not _begun and not _held:
		return
	_stop()
	_begun = false
	_afterglow = false


func _start() -> bool:
	_bridge.begin(_mare)
	if not _bridge.available():
		_bridge.reset()
		return false
	if _hold != null:
		_hold.hold_beat(KISSING.MOD_ID)
	_held = true
	_active = true
	return true


func _stop() -> void:
	if _held and _hold != null:
		_hold.release_beat(KISSING.MOD_ID)
	_held = false
	_bridge.reset()
	_active = false
