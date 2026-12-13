extends RefCounted
## Shared, pure act motion math: lean mapping and travel, pose action mapping, glance fade and
## hip-phase smoothing. The camera, caress and runtime controllers call these; none touch the
## scene.

const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

## The share of her body scale the face point is carried forward from the neck.
const FACE_FORWARD_SHARE := 0.12

const LEAN_RAMP_SECONDS := 0.5
const LEAN_RETURN_SECONDS := 1.6
const LEAN_FORWARD_M := 0.24
const LEAN_SIDE_M := 0.18
const LEAN_PITCH_DEG := 6.0
const LEAN_ROLL_DEG := 1.5
const LEAN_SIDE_ROLL_DEG := 8.0
const LEAN_SIDE_YAW_DEG := 3.0
const HOLD_SWAY_FORWARD := 0.010
const LEAN_FIRE := 0.75
const LEAN_RELEASE := 0.60
const HIP_SMOOTH_S := 0.04
const GLANCE_BACK_FADE := 0.45
## Yaw limit for a look-back glance. She turns farther over her shoulder than a normal glance.
const GLANCE_BACK_YAW := 1.62
## The chain's share of a full standing glance turn, in degrees. The pose overlay spreads it from
## the spine into the neck; the head and its gaze own the rest.
const GLANCE_CHAIN_DEG := 55.0
## The chain's per-joint shares, lowest spine to highest neck. Each joint takes a small local
## angle, so the chest turns less than the neck and the head follows without a body-wide tilt.
const GLANCE_CHAIN_WEIGHTS: Array[float] = [0.04, 0.06, 0.08, 0.40, 0.42]
## The ordinary side glance's share of a full turn. The chin uses this as its full-lift point, so
## every glance gets the whole chin lift rather than a fraction of it.
const GLANCE_SIDE_TURN := 0.65
## The extra chin lift a look carries, in degrees at a full lift, split over the neck and head so
## no one joint takes the whole amount.
const GLANCE_CHIN_DEG := 30.0
const GLANCE_CHIN_WEIGHTS: Array[float] = [0.4, 0.4, 0.2]
## The head's own yaw share, in degrees, so the muzzle follows the neck chain toward Anon.
const GLANCE_HEAD_DEG := 12.0
## The kiss lean's own distances, in metres at the reference height; callers scale by the actor.
const KISS_LEAN_M := 0.27
const KISS_LEAN_DROP_M := 0.035
## The lean the standing kiss asks for, and the forward lean the bed kiss asks for.
const STANDING_KISS_LEAN := 0.90
const MISSIONARY_KISS_LEAN := 0.90
## A bed side press also folds into the forward lean, so the side's own share tells a front lean
## from a sideways one; a real front lean keeps it near zero.
const MISSIONARY_KISS_SIDE_MAX := 0.50


## Pure mapping for tests: vector x is side, y is forward. Q/E contribute both.
static func lean_targets(move_x: float, move_y: float) -> Vector2:
	var side := clampf(move_x, -1.0, 1.0)
	var forward := clampf(-move_y + absf(side), -1.0, 1.0)
	return Vector2(forward, side)


## The live breath's rate and strength at a satisfaction share. Both reach two at full warmth.
static func breath_scales(satisfaction: float) -> Vector2:
	var value := 1.0 + clampf(satisfaction, 0.0, 1.0)
	return Vector2(value, value)


## One chain joint's local yaw in radians for a normalized turn, lowest joint first.
static func glance_chain_angle(turn: float, joint: int) -> float:
	var at := clampi(joint, 0, GLANCE_CHAIN_WEIGHTS.size() - 1)
	return deg_to_rad(GLANCE_CHAIN_DEG) * clampf(turn, -1.0, 1.0) \
		* GLANCE_CHAIN_WEIGHTS[at]


## How far the glance has risen from rest: zero at no glance, one at an ordinary side glance.
## The chin, head yaw and neck rebase all use the same point, so a side glance gets the full pose.
static func glance_weight(turn: float) -> float:
	return clampf(absf(clampf(turn, -1.0, 1.0)) / GLANCE_SIDE_TURN, 0.0, 1.0)


## One neck/head joint's extra chin lift in radians. It follows the glance's size, so the full
## lift belongs to a look-back and a side glance takes its share.
static func glance_chin_angle(turn: float, joint: int) -> float:
	var at := clampi(joint, 0, GLANCE_CHIN_WEIGHTS.size() - 1)
	return deg_to_rad(GLANCE_CHIN_DEG) * absf(clampf(turn, -1.0, 1.0)) \
		* GLANCE_CHIN_WEIGHTS[at]


## The head's own yaw share in radians, signed with the glance.
static func glance_head_angle(turn: float) -> float:
	return deg_to_rad(GLANCE_HEAD_DEG) * glance_weight(turn) \
		* signf(clampf(turn, -1.0, 1.0))


## Forward and backward leans use different distances. JRHNBR (`1.0`) is the reference size;
## smaller ponies need a longer lean to reach the same place. Canon (`0.66`) is +34%.
static func lean_size_scale_for(size_scale: float) -> float:
	return clampf(2.0 - size_scale, 0.75, 1.5)


## Only a forward lean travels. Backing off is a shoulder recentre, not camera travel.
static func lean_distance(forward: float, size_scale := 1.0) -> float:
	return LEAN_FORWARD_M * maxf(forward, 0.0) * size_scale


## The lean always holds a released position. `return_to_zero` is only used by the explicit
## S shoulder recentre; forced end-of-act returns bypass this helper.
static func lean_step(current: float, target: float, delta: float,
		return_to_zero := false) -> float:
	if is_zero_approx(target):
		if not return_to_zero:
			return current
		return move_toward(current, 0.0, delta / maxf(LEAN_RETURN_SECONDS, 0.001))
	return move_toward(current, target, delta / maxf(LEAN_RAMP_SECONDS, 0.001))


## The side-lean action a pose profile fires at full lean. Kissing is not a lean action; both poses
## use the front/shoulder lean with F held.
static func lean_action_kind(profile: String) -> String:
	if profile == CATALOG.STANDING:
		return "reach"
	return ""


## The pure kiss decision: the key plus the view's own lean. The bed gate also reads the side share,
## because the lean map adds a side press to the forward axis; standing reads the side alone. A pose
## with no lean or only a forward press has no side/forward gate to satisfy, so the key alone asks
## for a centred kiss.
static func kiss_wanted(family: String, key_down: bool, lean_side: float,
		lean_forward: float, lean_locked := false) -> bool:
	if not key_down:
		return false
	if lean_locked:
		return true
	if family == "standing":
		return absf(lean_side) >= STANDING_KISS_LEAN
	if family == "bed":
		return lean_forward >= MISSIONARY_KISS_LEAN \
			and absf(lean_side) < MISSIONARY_KISS_SIDE_MAX
	return false


## Her head tilt is the opposite world side to his; a centred lean leaves the side to her.
static func kiss_pony_side(lean_side: float) -> float:
	if absf(lean_side) <= 0.001:
		return 0.0
	return signf(lean_side)


## The side travel blended by the amount; the camera and his hip share one implementation.
static func kiss_lateral_offset(lean_side: float, kiss_side: float, amount: float,
		size_scale: float, kiss_side_m: float) -> float:
	var blend := clampf(amount, 0.0, 1.0)
	var lean := LEAN_SIDE_M * lean_side * size_scale
	var kiss := kiss_side_m * kiss_side
	return lerpf(lean, kiss, blend)


## Multiplier-based glance-back speed. Higher speed means a shorter fade.
static func glance_back_fade_for(speed: float) -> float:
	return GLANCE_BACK_FADE / clampf(speed, 0.25, 3.0)


## Pure hip smoothing for tests: depth is the input, this only removes single-frame steps.
static func hip_phase_step(current: float, depth_value: float, delta: float) -> float:
	var alpha := 1.0 - exp(-delta / maxf(HIP_SMOOTH_S, 0.001))
	return lerpf(current, clampf(depth_value, 0.0, 1.0), alpha)
