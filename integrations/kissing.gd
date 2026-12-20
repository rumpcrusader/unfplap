extends RefCounted
## Kissing reaction bridge. The act drives Kissing's build-up directly: nothing before close, a
## bond-capped ramp while she is close and stroked, and the full cap through climax.
##
## The weight-shift root and hoof-tap clock stay suppressed until climax, since the act pins
## her hips. The bridge owns Kissing's field names, its node lookups and the originals it puts back.

const Body := preload("res://mods/unfplap/body/body.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const MOD_ID := "kissing"
## The pack version this bridge was built against; an older pack stays off.
const VERIFIED_VERSION := "1.2.18"

## The act's "she is close" cue, matching the shared cue table's `CLOSE_AT`.
const CLOSE_AT := 65.0
const READINESS_MAX := 100.0
## A real stroke inside this window keeps the build going; it matches the act's stroke memory.
const ACTIVE_GRACE_S := 1.2
## Level per second. The rise follows the readiness ramp; the fall matches Kissing's own fade.
const RISE_RATE := 0.45
const FALL_RATE := 0.25
## The climax pins her to the cap quickly instead of waiting for the close ramp.
const CLIMAX_RATE := 1.5


## One tick's act facts, reused: the act part fills it, the bridge never reads the act.
class Frame extends RefCounted:
	var afterglow := false
	var climax := false
	var affection_kind := ""
	var mood := ""
	var satisfaction := 0.0
	var seconds_since_stroke := 0.0


var _body: Body = null
var _feelings: Node = null
var _excitement: Node = null
var _beat: Node = null
var _skeleton: Skeleton3D = null
var _fidgets: Node = null

## The level the act is currently asking for, eased toward the target so steps in readiness do not
## snap the horn or wings.
var _level := 0.0
## Her bond-stage ceiling, read once at begin.
var _cap := 1.0
## Whether the climax currently has the full fidget set restored.
var _full_fidgets := false
## Whether the suppression the act wrote is still in place.
var _fidgets_suppressed := false

var _until_saved := false
var _saved_until: Variant = null
var _level_saved := false
var _saved_level: Variant = null
var _root_saved := false
var _saved_root: Variant = null
var _tap_saved := false
var _saved_tap: Variant = null
## The resolved nodes' property presence, probed once instead of scanning their property lists
## every tick.
var _has_until := false
var _has_level := false
var _has_root := false
var _has_tap := false
## The last level and cause values this bridge wrote, so a steady tick skips the node reads.
var _level_written := NAN
var _until_written := NAN


## True when Kissing is active at a readable version this bridge was built for.
static func compatible() -> bool:
	return WORLD.mods().compatible(MOD_ID, VERIFIED_VERSION)


## Whether the bridge can run: the feature flag is on and the required Kissing nodes are present.
func available() -> bool:
	if not C.kissing_reactions:
		return false
	return is_instance_valid(_feelings) and is_instance_valid(_excitement) \
		and is_instance_valid(_beat)


## Take this act's body, resolve the required nodes, clear the cause and suppress the fidgets.
func begin(body: Body) -> void:
	_body = body
	_level = 0.0
	_full_fidgets = false
	_fidgets_suppressed = false
	_feelings = null
	_excitement = null
	_beat = null
	_skeleton = null
	_fidgets = null
	_has_until = false
	_has_level = false
	_has_root = false
	_has_tap = false
	_level_written = NAN
	_until_written = NAN
	_resolve_required()
	if not available():
		return
	_cap = _read_cap()
	_write_until(0.0)
	_refresh_fidgets()
	_sync_fidgets(false)


func tick(delta: float, frame: Frame) -> void:
	if frame == null:
		return
	var appeared := _refresh_fidgets()
	if frame.afterglow or frame.affection_kind == "kiss":
		# The old optional-binding watch suppressed a fidget node that appeared late even while
		# the policy itself stayed out of the way.
		if appeared:
			_suppress_fidgets()
		return
	_sync_fidgets(frame.climax)
	var target := _target(frame)
	var rate := RISE_RATE if target > _level else FALL_RATE
	if frame.climax:
		rate = CLIMAX_RATE
	_level = move_toward(_level, target, rate * maxf(0.0, delta))
	if not is_equal_approx(_level, _level_written):
		_write_level(_level)
	var until_value := 0.5 if _level > 0.001 else 0.0
	if until_value != 0.0 or _until_written != 0.0:
		_write_until(until_value)


## Let Kissing's own hold and fade run.
func afterglow() -> void:
	_write_until(0.0)
	if _full_fidgets:
		_suppress_fidgets()
		_full_fidgets = false


## Put back every saved original and drop the body. Idempotent.
func reset() -> void:
	_restore_until()
	_restore_level()
	_restore_fidgets()
	_root_saved = false
	_tap_saved = false
	_body = null
	_feelings = null
	_excitement = null
	_beat = null
	_skeleton = null
	_fidgets = null
	_has_until = false
	_has_level = false
	_has_root = false
	_has_tap = false
	_level_written = NAN
	_until_written = NAN
	_full_fidgets = false
	_fidgets_suppressed = false


## The level the act asks for, capped by her bond. Before close, or once the player has stopped
## stroking, the target is zero and the level falls back at FALL_RATE.
func _target(frame: Frame) -> float:
	if _cap <= 0.0:
		return 0.0
	if frame.climax:
		return _cap
	if frame.mood != "close":
		return 0.0
	if frame.seconds_since_stroke > ACTIVE_GRACE_S:
		return 0.0
	var progress := clampf(
		(frame.satisfaction - CLOSE_AT) / (READINESS_MAX - CLOSE_AT),
		0.0, 1.0)
	var eased := progress * progress * (3.0 - 2.0 * progress)
	return _cap * eased


## Restore the weight-shift root and hoof-tap clock while she is climaxing; every other time the
## bridge keeps them suppressed. The saved originals stay until reset.
func _sync_fidgets(restore: bool) -> void:
	if restore:
		_restore_fidgets()
		_full_fidgets = true
		_fidgets_suppressed = false
	elif _full_fidgets or not _fidgets_suppressed:
		_suppress_fidgets()
		_full_fidgets = false


func _resolve_required() -> void:
	if _body == null:
		return
	_feelings = _body.find_attachment("KissingFeelings")
	var excitement := _body.physical().excitement()
	if is_instance_valid(excitement):
		_excitement = excitement
	if _excitement != null:
		_beat = _excitement.get_node_or_null("Beat")
		_has_until = _has_property(_excitement, "_until")
	if is_instance_valid(_feelings):
		_has_level = _has_property(_feelings, "level")


## The optional fidget node may appear mid-act; the typed skeleton view is re-read until it does.
## Returns true when this call resolved it.
func _refresh_fidgets() -> bool:
	if is_instance_valid(_fidgets):
		return false
	_fidgets = null
	if not is_instance_valid(_skeleton) and _body != null:
		_skeleton = _body.skeleton()
	if _skeleton == null:
		return false
	_fidgets = _skeleton.get_node_or_null("KissingFidgets")
	if _fidgets == null:
		return false
	_save_fidgets()
	return true


## The bond-stage ceiling. Kissing exposes it as `Feelings._peak()`; a missing method leaves her
## uncapped.
func _read_cap() -> float:
	if not is_instance_valid(_feelings) or not _feelings.has_method("_peak"):
		return 1.0
	var value: Variant = _feelings.call("_peak")
	if not (value is float or value is int):
		return 1.0
	return clampf(float(value), 0.0, 1.0)


func _write_until(value: float) -> void:
	_until_written = value
	if not _has_until or not is_instance_valid(_excitement):
		return
	var current: Variant = _excitement.get("_until")
	if not _until_saved:
		_saved_until = current
		_until_saved = true
	# Kissing's beat counts the cause down every beat, so a value that still equals the ask needs
	# no write; a live cause that moved past zero is pulled back on the next fixed step.
	if (current is float or current is int) and is_equal_approx(float(current), value):
		return
	_excitement.set("_until", value)


func _restore_until() -> void:
	if _until_saved and _has_until and is_instance_valid(_excitement):
		_excitement.set("_until", _saved_until)
	_until_saved = false
	_until_written = NAN


func _write_level(value: float) -> void:
	_level_written = value
	if not _has_level or not is_instance_valid(_feelings):
		return
	var current: Variant = _feelings.get("level")
	if not _level_saved:
		_saved_level = current
		_level_saved = true
	if (current is float or current is int) and is_equal_approx(float(current), value):
		return
	_feelings.set("level", value)


func _restore_level() -> void:
	if _level_saved and _has_level and is_instance_valid(_feelings):
		_feelings.set("level", _saved_level)
	_level_saved = false
	_level_written = NAN


func _save_fidgets() -> void:
	if not is_instance_valid(_fidgets):
		return
	_has_root = _has_property(_fidgets, "_root")
	_has_tap = _has_property(_fidgets, "_tap_next")
	if _has_root and not _root_saved:
		_saved_root = _fidgets.get("_root")
		_root_saved = true
	if _has_tap and not _tap_saved:
		_saved_tap = _fidgets.get("_tap_next")
		_tap_saved = true


func _suppress_fidgets() -> void:
	if not is_instance_valid(_fidgets):
		return
	_save_fidgets()
	if _has_root:
		_fidgets.set("_root", -1)
	if _has_tap:
		_fidgets.set("_tap_next", 1.0e9)
	_fidgets_suppressed = true


func _restore_fidgets() -> void:
	if is_instance_valid(_fidgets):
		if _root_saved and _has_root:
			_fidgets.set("_root", _saved_root)
		if _tap_saved and _has_tap:
			_fidgets.set("_tap_next", _saved_tap)


static func _has_property(node: Node, property: String) -> bool:
	if not is_instance_valid(node):
		return false
	for row: Dictionary in node.get_property_list():
		if str(row.get("name", "")) == property:
			return true
	return false
