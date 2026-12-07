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
	var now := Time.get_unix_time_from_system()
	return POLICY.cooldown_ready(now, _last(id), wait_seconds(id, in_heat))


## The effective wait: the history's offer cooldown, quartered in heat.
func wait_seconds(id: String, in_heat: bool) -> float:
	var section := _section()
	var row := ACT_HISTORY.effective_row(section, id, ACT_HISTORY.day_now())
	var wait := ACT_HISTORY.offer_cooldown(row)
	return POLICY.heat_cooldown(wait) if in_heat else wait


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


func retry_left(id: String) -> float:
	return maxf(0.0, float(_retry_at.get(id, NEVER)) - _now())


func clear_retry(id: String) -> void:
	_retry_at.erase(id)


func reset() -> void:
	_retry_at.clear()


func _last(id: String) -> float:
	return float(_rows().get(id, NEVER))


func _rows() -> Dictionary:
	var value: Variant = _section().get(KEY, {})
	return value if value is Dictionary else {}


func _section() -> Dictionary:
	return WORLD.mods().state(MOD_ID).rows


func _save() -> void:
	WORLD.mods().save()


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
