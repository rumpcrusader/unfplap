extends "res://mods/unfplap/poses/pose_driver.gd"
## Standing skeleton recipe, the baked-base delta and the live overlay: the moveable head-back and
## the small breathing and weight shift that keep the free frame alive.

const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const MOTION := preload("res://mods/unfplap/shared/motion.gd")

const STANDING_BOW := 2.4
const STANDING_FORELEG := 2.0
const STANDING_FORELEG_SPREAD := 0.172
const STANDING_HIND_SPREAD := 0.32
const STANDING_CHIN_UP_DEG := 30.0
const STANDING_NECK_DOWN_DEG := 30.0

## The live layer's share. The game's own standing idle is overwritten by the absolute authored
## pose, so these are the small parts of it the act keeps. The pelvis is never moved: the hooves and
## the act contact stay planted.
const LIFE_BREATH_PERIOD_S := 4.3
const LIFE_BREATH_ARCH := 0.012
const LIFE_BREATH_NECK := 0.008
const LIFE_LEAN_PERIOD_S := 9.7
const LIFE_LEAN_DRIFT_S := 19.3
const LIFE_LEAN_ARCH := 0.0045

var _config: Dictionary = {}


## The effective reference config the standing base is baked at: the act defaults, not
## `default.poses.standing`. The bake writes it into the asset and the bake test pins it.
static func reference_config() -> Dictionary:
	return {
		"bow": STANDING_BOW,
		"foreleg": STANDING_FORELEG,
		"foreleg_spread": STANDING_FORELEG_SPREAD,
		"hind_spread": STANDING_HIND_SPREAD,
		"chin_up_deg": STANDING_CHIN_UP_DEG,
		"neck_down_deg": STANDING_NECK_DOWN_DEG,
	}


## The full reference recipe: the bake and the parity baseline. It is never called by the shipped
## runtime, which uses the baked base plus the live-setting difference.
func apply_reference(rig, sk: Skeleton3D, weight: float, config: Dictionary) -> void:
	_config = config
	_stance(rig, sk, weight)


## This recipe splits its base from its overlays, so a pose with a delta keeps base, delta, overlay.
func splits_base() -> bool:
	return true


func apply(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_config = state.get("config", {})
	apply_base(rig, sk, weight, state)
	apply_overlay(rig, sk, weight, state)


## The baked base: the authored asset plus the live-setting difference from its reference. False when
## the asset or the ground frame is unavailable; there is no procedural fallback.
func apply_base(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> bool:
	_config = state.get("config", {})
	var authored: AUTHORED = state.get("authored")
	var frame: Variant = state.get("ground_frame")
	if authored == null or not frame is Transform3D or not authored.available:
		return false
	authored.apply_pony(sk, weight, frame as Transform3D, float(state.get("body_scale", 1.0)),
		str(state.get("size_name", "")))
	_settle_body(rig, sk)
	_apply_difference(rig, sk, weight)
	return true


## Settle the global poses the live difference reads after the authored base wrote every bone. The
## body root carries the whole stance, so its subtree is the narrow update; a rig that has not
## cached its hips yet falls back to the whole skeleton.
static func _settle_body(rig, sk: Skeleton3D) -> void:
	if rig.hips >= 0:
		sk.force_update_bone_child_transform(rig.hips)
	else:
		sk.force_update_all_bone_transforms()


## The live settings as deltas from the reference. The head is not in the asset, so it gets the
## absolute chin and only the neck is a difference.
func _apply_difference(rig, sk: Skeleton3D, weight: float) -> void:
	var reference := reference_config()
	_bow_body(rig, sk, weight, _value("bow") - float(reference["bow"]))
	# The head is not in the asset: apply its full reference bow and chin.
	_bow_head(rig, sk, weight * _value("bow"))
	_bend_forelegs(rig, sk, weight, _value("foreleg") - float(reference["foreleg"]))
	_spread_hind(rig, sk, weight,
		_value("hind_spread") - float(reference["hind_spread"]))
	_chin_neck(rig, sk, weight,
		_value("chin_up_deg"),
		_value("neck_down_deg") - float(reference["neck_down_deg"]))
	_spread_fore(rig, sk, weight, _value("foreleg_spread"))


## The moveable overlay: the head-back lift and the live body layer. The oral swing is the oral
## row's own delta, so it is not part of this base pose. The mouth contact freezes the live layer,
## keeping the oral anchor in place.
func apply_overlay(rig, sk: Skeleton3D, weight: float, state: Dictionary) -> void:
	_config = state.get("config", {})
	var glance_turn := float(state.get("glance_turn", 0.0))
	var held := str(state.get("contact_kind", "")) == "mouth"
	# The standing neck and head already sit near their pitch limits. A glance first blends them
	# back toward rest, like the stock kiss's own neck rebase, so the throw-back and chin have room
	# to move instead of clamping against the authored curve.
	if not held and weight > 0.001:
		var glance := MOTION.glance_weight(glance_turn)
		if glance > 0.001:
			_rebase_glance_neck(rig, sk, glance)
	var head_back := float(state.get("head_back", 0.0))
	if head_back > 0.001:
		_raise_head(rig, sk, weight * head_back)
	if weight <= 0.001 or held:
		return
	var clock := float(state.get("clock", 0.0))
	var breath_clock := float(state.get("breath_clock", clock))
	_breathe(rig, sk, weight, breath_clock, float(state.get("satisfaction", 0.0)))
	_lean(rig, sk, weight, clock)
	_glance_chain(rig, sk, weight, glance_turn)


## The full stance: the bow, foreleg bend and spread, hind spread and the neck/chin curve. Bake and
## parity only; the live path applies the reference recipe once at capture time.
func _stance(rig, sk: Skeleton3D, weight: float) -> void:
	_bow(rig, sk, weight, _value("bow"))
	_bend_forelegs(rig, sk, weight, _value("foreleg"))
	_spread_fore(rig, sk, weight, _value("foreleg_spread"))
	_spread_hind(rig, sk, weight, _value("hind_spread"))
	_chin_neck(rig, sk, weight,
		_value("chin_up_deg"),
		_value("neck_down_deg"))


func _value(key: String) -> float:
	return float(_config[key])


func _bow(rig, sk: Skeleton3D, weight: float, scale: float) -> void:
	_spine_bow(rig, sk, weight, scale)
	_bow_body(rig, sk, weight, scale)
	_bow_head(rig, sk, weight * scale)


## The neck part of the bow, without the head: the head is not in the 30-bone asset, so the live
## path applies its full reference angle itself.
func _bow_body(rig, sk: Skeleton3D, weight: float, scale: float) -> void:
	if rig.neck.is_empty():
		return
	var axis: Vector3 = rig.right_axis(sk)
	var neck_angles: Array[float] = [-0.08, -0.06, -0.04]
	var neck_count := maxi(0, rig.neck.size() - 1)
	for i: int in neck_count:
		rig.rotate(sk, rig.neck[i], axis, neck_angles[mini(i, neck_angles.size() - 1)] * weight * scale)


## The bow's share on the head (`pony_head`), the same last neck angle.
func _bow_head(rig, sk: Skeleton3D, weight: float) -> void:
	if rig.neck.size() < 2:
		return
	var axis: Vector3 = rig.right_axis(sk)
	rig.rotate(sk, rig.neck[rig.neck.size() - 1], axis, -0.04 * weight)


func _spine_bow(rig, sk: Skeleton3D, weight: float, scale: float) -> void:
	var axis: Vector3 = rig.right_axis(sk)
	var spine_angles: Array[float] = [-0.05, -0.06, -0.04]
	for i: int in rig.spine.size():
		rig.rotate(sk, rig.spine[i], axis, spine_angles[mini(i, spine_angles.size() - 1)] * weight * scale)


func _bend_forelegs(rig, sk: Skeleton3D, weight: float, scale: float) -> void:
	var axis: Vector3 = rig.right_axis(sk)
	for leg: Dictionary in rig.fore:
		rig.rotate(sk, int(leg.upper), axis, -0.06 * weight * scale)
		rig.rotate(sk, int(leg.lower), axis, 0.10 * weight * scale)


## `target` is measured from the centreline, not from the current pose; adding the hoof-line
## delta keeps the baked placement unchanged.
func _spread_fore(rig, sk: Skeleton3D, weight: float, target: float) -> void:
	if rig.fore.size() < 2:
		return
	var right: Vector3 = rig.right_axis(sk)
	var forward: Vector3 = rig.forward_axis(sk)
	var up: Vector3 = rig.up_axis(sk)
	var left := sk.get_bone_global_pose(int(rig.fore[0].upper)).origin
	var right_origin := sk.get_bone_global_pose(int(rig.fore[1].upper)).origin
	var center := (left + right_origin) * 0.5
	for leg: Dictionary in rig.fore:
		var upper := int(leg.upper)
		if upper < 0:
			continue
		var side := str(leg.get("side", ""))
		var tip := sk.find_bone("pony_finger_%s" % side)
		if tip < 0:
			tip = sk.find_bone("pony_finger_%s_end" % side)
		if tip < 0:
			tip = sk.find_bone("pony_wrist_%s" % side)
		if tip < 0:
			tip = int(leg.get("lower", -1))
		if tip < 0:
			continue
		var upper_pose := sk.get_bone_global_pose(upper)
		var tip_pose := sk.get_bone_global_pose(tip)
		var outward := tip_pose.origin - center
		var lateral := absf(outward.dot(right))
		var drop := maxf(outward.dot(-up), 0.01)
		var current := atan2(lateral, drop)
		var delta := target - current
		if absf(delta) < 0.00001:
			continue
		var direction := tip_pose.origin - upper_pose.origin
		var side_out := upper_pose.origin - center
		side_out.y = 0.0
		var sign := 1.0 if forward.cross(direction).dot(side_out) >= 0.0 else -1.0
		rig.rotate(sk, upper, forward, sign * delta * weight)


## Standing S-curve: neck reaches down/forward while the chin lifts, so she follows the thrust
## with her snoot instead of standing rigidly upright.
func _chin_neck(rig, sk: Skeleton3D, weight: float, chin_deg: float, neck_deg: float) -> void:
	if rig.neck.is_empty():
		return
	var axis: Vector3 = rig.right_axis(sk)
	var neck_count := maxi(0, rig.neck.size() - 1)
	if neck_count > 0:
		var per := deg_to_rad(neck_deg) * weight / float(neck_count)
		for i: int in neck_count:
			rig.rotate(sk, rig.neck[i], axis, -per)
	# The head's global pose must see the neck it hangs from, before the chin is applied.
	sk.force_update_bone_child_transform(rig.neck[0])
	var head: int = rig.neck[rig.neck.size() - 1]
	rig.rotate(sk, head, axis, deg_to_rad(chin_deg) * weight)


func _spread_hind(rig, sk: Skeleton3D, weight: float, angle: float) -> void:
	if rig.hind.is_empty() or rig.hips < 0:
		return
	var hips_origin := sk.get_bone_global_pose(rig.hips).origin
	var forward: Vector3 = rig.forward_axis(sk)
	for leg: Dictionary in rig.hind:
		var bone := int(leg.femur)
		if bone < 0:
			continue
		var pose := sk.get_bone_global_pose(bone)
		var outward := pose.origin - hips_origin
		outward.y = 0.0
		var direction: Vector3 = -rig.up_axis(sk)
		var lower := int(leg.get("lower", -1))
		if lower >= 0:
			direction = sk.get_bone_global_pose(lower).origin - pose.origin
		var sign := 1.0 if forward.cross(direction).dot(outward) >= 0.0 else -1.0
		rig.rotate(sk, bone, forward, sign * angle * weight)


func _raise_head(rig, sk: Skeleton3D, weight: float) -> void:
	var axis: Vector3 = rig.right_axis(sk)
	var angles: Array[float] = [0.24, 0.22, 0.18]
	for i: int in rig.neck.size():
		rig.rotate(sk, rig.neck[i], axis, angles[mini(i, angles.size() - 1)] * weight)


## The chest rise and fall: the loins lift the back a hair and the withers level it again, so the
## barrel between them breathes. The neck follows with a smaller share, and the head follows the
## neck through the rig instead of taking its own write. The clock is already rate-scaled by the
## pose engine; the meter's warmth sets the strength.
func _breathe(rig, sk: Skeleton3D, weight: float, clock: float, satisfaction: float) -> void:
	if rig.spine.is_empty():
		return
	var axis: Vector3 = rig.right_axis(sk)
	if axis.length_squared() < 0.000001:
		return
	var scales := MOTION.breath_scales(satisfaction)
	var breath := sin(TAU * clock / LIFE_BREATH_PERIOD_S + _life_phase(sk))
	var arch := LIFE_BREATH_ARCH * scales.y
	rig.rotate(sk, rig.spine[0], axis, arch * breath * weight)
	if rig.spine.size() > 1:
		rig.rotate(sk, rig.spine[rig.spine.size() - 1], axis, -arch * breath * weight)
	var neck_count := maxi(0, rig.neck.size() - 1)
	if neck_count > 0:
		var per := LIFE_BREATH_NECK * scales.y * breath * weight / float(neck_count)
		for i: int in neck_count:
			rig.rotate(sk, rig.neck[i], axis, per)


## A slow side-to-side weight shift in the spine. The two periods are incommensurate so the lean
## does not settle into one mechanical beat; the hips stay put, so the contact and the hooves do not.
func _lean(rig, sk: Skeleton3D, weight: float, clock: float) -> void:
	if rig.spine.is_empty():
		return
	var axis: Vector3 = rig.forward_axis(sk)
	if axis.length_squared() < 0.000001:
		return
	var phase := _life_phase(sk)
	var lean := sin(TAU * clock / LIFE_LEAN_PERIOD_S + phase) * 0.65 \
		+ sin(TAU * clock / LIFE_LEAN_DRIFT_S + phase * 1.7 + 1.1) * 0.35
	for bone: int in rig.spine:
		rig.rotate(sk, bone, axis, LIFE_LEAN_ARCH * lean * weight)


## Blend the neck and head local rotations toward rest before a glance; the standing base already
## spends most of their pitch range, so an additive chin would clamp. This is the kiss's own trick
## without borrowing its target: the glance then builds a fresh look-back from a neutral neck.
func _rebase_glance_neck(rig, sk: Skeleton3D, amount: float) -> void:
	var count := mini(rig.neck.size(), 3)
	if count <= 0:
		return
	for i: int in count:
		var bone: int = rig.neck[i]
		var rest := sk.get_bone_rest(bone).basis.get_rotation_quaternion()
		var current := sk.get_bone_pose_rotation(bone)
		sk.set_bone_pose_rotation(bone, current.slerp(rest, amount))
	sk.force_update_bone_child_transform(rig.neck[0])


## The look passes up the frame: a small spine turn, then a larger neck turn, with the head's own
## gaze riding on top. Every glance also adds a chin lift spread over the neck and head, so no one
## joint takes the whole amount. The hips are untouched, so the planted legs and contact stay put.
func _glance_chain(rig, sk: Skeleton3D, weight: float, turn: float) -> void:
	var clamped := clampf(turn, -1.0, 1.0)
	if absf(clamped) < 0.0001 or rig.spine.is_empty():
		return
	var axis: Vector3 = rig.up_axis(sk)
	if axis.length_squared() < 0.000001:
		return
	# Lift the chin first, while the neck is still on the authored line; the turn then carries the
	# lifted head-chain around instead of pitching each already-yawed joint on a body axis.
	if rig.neck.size() >= 3:
		var chin_axis: Vector3 = rig.right_axis(sk)
		if chin_axis.length_squared() >= 0.000001:
			for i: int in 3:
				rig.rotate(sk, rig.neck[i], chin_axis,
					MOTION.glance_chin_angle(clamped, i) * weight)
	var spine_count := mini(rig.spine.size(), 3)
	for i: int in spine_count:
		rig.rotate(sk, rig.spine[i], axis,
			MOTION.glance_chain_angle(clamped, i) * weight)
	var neck_count := mini(maxi(0, rig.neck.size() - 1), 2)
	for i: int in neck_count:
		rig.rotate(sk, rig.neck[i], axis,
			MOTION.glance_chain_angle(clamped, spine_count + i) * weight)
	if rig.neck.size() >= 3:
		rig.rotate(sk, rig.neck[2], axis, MOTION.glance_head_angle(clamped) * weight)


## Different mares should not breathe and shift their weight in unison.
static func _life_phase(sk: Skeleton3D) -> float:
	return fposmod(float(sk.get_instance_id()) * 0.61803398875, TAU)
