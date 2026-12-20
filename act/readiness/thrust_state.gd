extends RefCounted
## Per-act stroke and penetration state: the one depth tracker, the public 0..1 depth, the physical
## penetration in metres and the depth scale they share. It turns the tracker's raw readings into
## the typed stroke/impact events the act presentation consumes. Readiness owns it.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const THRUST := preload("res://mods/unfplap/act/readiness/thrust.gd")

## The shaft length used for the depth scale when the anatomy part is not showing, so the mouse
## feel is the same with the anatomy off. Close to the default part's visible length.
const NOMINAL_SHAFT_M := 0.2
## The body slap fires only when his skin has actually reached her coat; the small tolerance
## only absorbs floating-point residue around the deepest point.
const CONTACT_GAP_M := 0.00001
## Strength to visual response: slow or shallow strokes stay light, hard ones saturate.
const THRUST_IMPACT_GAIN := 2.0


## One closed stroke or one stroke bottom. The raw tracker fields keep their scale; the derived
## ones are the physical facts presentation reads.
class StrokeEvent extends RefCounted:
	var kind := "stroke"
	var direction := 0
	var end_depth := 0.0
	var travel := 0.0
	var duration := 0.0
	var speed := 0.0
	var peak_speed := 0.0
	var strength := 0.0
	var thrust := false
	var impact_speed := 0.0
	var tier := ""
	var plap := false
	var gap := 0.0
	var jiggle := 0.0
	var visual := 0.0


var depth := 0.0
var penetration_m := 0.0

## This step's reads for the depth scale: his visible shaft length in metres and the live pose
## family. Readiness writes them through `frame`; the input part's own mirror fills its frame from
## the typed shaft source. A part that has not written a frame reads the nominal length and a
## detached reach.
var _shaft_frame := 0.0
var _family_frame := ""

var _tracker: RefCounted = THRUST.new()
## The idle return for an empty tracker answer, reused so a steady tick allocates nothing.
var _empty_events: Array[StrokeEvent] = []


func reset() -> void:
	depth = 0.0
	penetration_m = 0.0
	_shaft_frame = 0.0
	_family_frame = ""
	_tracker.reset()


## This step's reads, before the reach and the depth scale use them: his visible shaft length in
## metres and the pose family word.
func frame(shaft_m: float, family: String) -> void:
	_shaft_frame = shaft_m
	_family_frame = family


## His visible shaft length in metres.
func shaft_length_m() -> float:
	return _shaft_frame if _shaft_frame > 0.001 else NOMINAL_SHAFT_M


## The deepest the tip can reach. Both poses carry his body on the stroke, so the pelvis gap keeps
## him that far back; a detached placement is limited by the shaft alone. The gap is read at use so
## a live edit reaches the next sample.
func reach() -> float:
	var length := shaft_length_m()
	if _family_frame == "standing" or _family_frame == "bed":
		return maxf(length - C.pelvis_gap_m, 0.02)
	return maxf(length, 0.02)


## True while a stroke is open; an idle tracker has nothing to close or fire.
func tracking() -> bool:
	return _tracker != null and _tracker.is_active()


func live_strength(now: float) -> float:
	return _tracker.live_strength(now)


## Keep the physical penetration consistent with the share verb: depth is a share of the reach.
func sync_penetration() -> void:
	penetration_m = depth * reach()


## Move the physical penetration and mirror it into the public 0..1 depth. Depth is zero at her
## entrance, so the resting standoff never eats the start of a stroke.
func set_penetration(target_m: float, now: float) -> Array[StrokeEvent]:
	var reach_m := reach()
	penetration_m = clampf(target_m, 0.0, reach_m)
	return move(THRUST.penetration_to_depth(penetration_m, reach_m) - depth, now)


## Hold the tip at a physical penetration, allowing the negative standoff behind her lips. The
## tracker keeps the public depth at zero there while the physical value stays signed.
func set_hold_penetration(target_m: float, now: float,
		min_m: float = 0.0) -> Array[StrokeEvent]:
	var reach_m := reach()
	var next_m := clampf(target_m, minf(min_m, 0.0), reach_m)
	var wanted_depth := THRUST.penetration_to_depth(maxf(next_m, 0.0), reach_m)
	var events: Array[StrokeEvent] = move(wanted_depth - depth, now)
	penetration_m = next_m
	return events


func move(amount: float, now: float) -> Array[StrokeEvent]:
	if _tracker == null:
		return _empty_events
	var raw_events: Array[Dictionary] = _tracker.move(amount, now)
	depth = _tracker.depth
	if raw_events.is_empty():
		return _empty_events
	var events: Array[StrokeEvent] = []
	for raw: Dictionary in raw_events:
		events.append(_event(raw))
	return events


func tick(now: float) -> Array[StrokeEvent]:
	if _tracker == null or not _tracker.is_active():
		return _empty_events
	var raw_events: Array[Dictionary] = _tracker.tick(now)
	depth = _tracker.depth
	if raw_events.is_empty():
		return _empty_events
	var events: Array[StrokeEvent] = []
	for raw: Dictionary in raw_events:
		events.append(_event(raw))
	return events


## Fill the derived physical facts at the tracker's edge, so presentation receives values instead
## of recomputing them from the depth scale.
func _event(raw: Dictionary) -> StrokeEvent:
	var event := StrokeEvent.new()
	event.kind = str(raw.get("kind", "stroke"))
	event.direction = int(raw.get("direction", 0))
	event.end_depth = float(raw.get("end_depth", depth))
	event.travel = float(raw.get("travel", 0.0))
	event.duration = float(raw.get("duration", 0.0))
	event.speed = float(raw.get("speed", 0.0))
	event.peak_speed = float(raw.get("peak_speed", 0.0))
	event.strength = clampf(float(raw.get("strength", 0.0)), 0.0, 1.0)
	event.thrust = bool(raw.get("thrust", false))
	event.visual = clampf(event.strength * THRUST_IMPACT_GAIN, 0.0, 1.0)
	if event.kind != "impact":
		return event
	var reach_m := reach()
	event.impact_speed = float(raw.get("impact_speed", 0.0))
	event.gap = THRUST.skin_gap_m(event.end_depth * reach_m, reach_m)
	event.tier = THRUST.plap_tier(event.impact_speed, THRUST.PLAP_FIRM_SPEED,
		THRUST.PLAP_ROUGH_SPEED, event.end_depth >= THRUST.PLAP_SOFT_DEPTH)
	event.plap = THRUST.plap_touching(event.gap, CONTACT_GAP_M) and not event.tier.is_empty()
	event.jiggle = THRUST.jiggle_amount(event.travel, event.strength)
	return event
