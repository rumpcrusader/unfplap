extends RefCounted
## Her pacing: the durable per-mare offer cooldown in the mod's own state row, and the short retry
## clock after a failed route. The cooldown is the act history's offer wait, so a hurt or a fresh
## memory already lengthens it; heat quarters it.
##
## A recreated initiator (a body swap) reads the same stored row, so pacing survives the swap.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const ACT_HISTORY := preload("res://mods/unfplap/shared/act_history.gd")
const POLICY := preload("policy.gd")

const MOD_ID := "unfplap"
const KEY := "request_times"
const NEVER := -100000.0

## id -> monotonic retry deadline in seconds. Session state: a world close clears it.
var _retry_at: Dictionary = {}


## True when her stored offer wait has passed. The caller supplies the heat phase it read.
func ready(id: String, in_heat: bool) -> bool:
	if id.is_empty():
		return false
	var section := _section()
	var now := Time.get_unix_time_from_system()
	return now - _last(section, id) >= _wait_seconds(section, id, in_heat)


## True when even the shortest possible wait has passed. False lets the caller skip the heat phase
## and the exact cooldown read; true only opens that check.
func due(id: String) -> bool:
	if id.is_empty():
		return false
	var section := _section()
	var now := Time.get_unix_time_from_system()
	var shortest := ACT_HISTORY.OFFER_MIN_S * minf(1.0, POLICY.HEAT_COOLDOWN)
	return now - _last(section, id) >= shortest


## The effective wait: the history's offer cooldown, quartered in heat.
func wait_seconds(id: String, in_heat: bool) -> float:
	return _wait_seconds(_section(), id, in_heat)


## Stamp the full wait for one mare and save.
func stamp(id: String) -> void:
	if id.is_empty():
		return
	var times := _rows()
	times[id] = Time.get_unix_time_from_system()
	_section()[KEY] = times
	_save()
	_retry_at.erase(id)


## Drop her stored wait. A cuddle's rising edge does this.
func clear(id: String) -> void:
	if id.is_empty():
		return
	var times := _rows()
	if not times.has(id):
		return
	times.erase(id)
	_section()[KEY] = times
	_save()
	_retry_at.erase(id)


## The short retry after a failed reasoning or a lost start.
func retry_ready(id: String) -> bool:
	return _now() >= float(_retry_at.get(id, NEVER))


func set_retry(id: String, seconds: float) -> void:
	if not id.is_empty():
		_retry_at[id] = _now() + seconds


func clear_retry(id: String) -> void:
	_retry_at.erase(id)


func reset() -> void:
	_retry_at.clear()


func _wait_seconds(section: Dictionary, id: String, in_heat: bool) -> float:
	var wait := ACT_HISTORY.offer_cooldown_from_comfort(_comfort(section, id))
	return wait * POLICY.HEAT_COOLDOWN if in_heat else wait


## The stored comfort the offer cooldown reads. Hurt's day decay never touches it, so the raw row
## is enough and the full history sanitize stays out of the gate.
func _comfort(section: Dictionary, id: String) -> int:
	var history: Variant = section.get(ACT_HISTORY.KEY, {})
	if not history is Dictionary:
		return 0
	var row: Variant = (history as Dictionary).get(id, {})
	if not row is Dictionary:
		return 0
	return int((row as Dictionary).get("comfort", 0))


func _last(section: Dictionary, id: String) -> float:
	var times: Variant = section.get(KEY, {})
	if not times is Dictionary:
		return NEVER
	return float((times as Dictionary).get(id, NEVER))


func _rows() -> Dictionary:
	var value: Variant = _section().get(KEY, {})
	return value if value is Dictionary else {}


func _section() -> Dictionary:
	return WORLD.mods().state(MOD_ID).rows


func _save() -> void:
	WORLD.mods().save()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
