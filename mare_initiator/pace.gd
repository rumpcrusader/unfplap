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
	return now - _last(id) >= wait_seconds(id, in_heat)


## The effective wait: the history's offer cooldown, quartered in heat.
func wait_seconds(id: String, in_heat: bool) -> float:
	var section := _section()
	var row := ACT_HISTORY.effective_row(section, id, ACT_HISTORY.day_now())
	var wait := ACT_HISTORY.offer_cooldown(row)
	return wait * POLICY.HEAT_COOLDOWN if in_heat else wait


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


## The history facts her reasoning reads: the tier, the hurt and comfort counts, and the three
## gates the negotiation context used to carry. The wait already lengthens with a hurt row; these
## tell her whether to offer at all.
func history_facts(id: String) -> Dictionary:
	var row := ACT_HISTORY.effective_row(_section(), id, ACT_HISTORY.day_now())
	return {
		"tier": ACT_HISTORY.tier_name(row),
		"hurt": int(row.get("hurt", 0)),
		"comfort": int(row.get("comfort", 0)),
		"blocks_offers": ACT_HISTORY.blocks_offers(row),
		"blocks_start": ACT_HISTORY.blocks_start(row),
		"offer_weight": ACT_HISTORY.offer_weight(row),
	}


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
