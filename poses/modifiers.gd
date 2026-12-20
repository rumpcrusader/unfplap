extends RefCounted
## The act's extra scene modifiers: the tail, its lay, the body, prone, ride and face-sit sways
## and the ear twitch, with the authored profile table that decides which ones a pose change installs.

const TAIL := preload("res://mods/unfplap/body/tail_pose.gd")
const TAIL_LAY := preload("res://mods/unfplap/poses/tail_lay.gd")
const BODY_SWAY := preload("res://mods/unfplap/poses/body_sway.gd")
const PRONE_SWAY := preload("res://mods/unfplap/poses/prone_sway.gd")
const RIDE_SWAY := preload("res://mods/unfplap/poses/ride_sway.gd")
const FACESIT_SWAY := preload("res://mods/unfplap/poses/facesit_sway.gd")
const EAR_TWITCH := preload("res://mods/unfplap/poses/ear_twitch.gd")
const HAIR_JOLT := preload("res://mods/unfplap/poses/hair_jolt.gd")
const TAIL_WAVE := preload("res://mods/unfplap/poses/tail_wave.gd")
const POSE_SPEC := preload("res://mods/unfplap/poses/pose_spec.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/poses/host.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const NO_OWNERS: Array[String] = []
const MODIFIER_ORDER := ["body_sway", "prone_sway", "ride_sway", "facesit_sway", "ear_twitch",
	"tail", "tail_lay", "hair_jolt", "tail_jolt"]
## The pose evaluator runs at priority 5. A sway that caches a bone base or a hoof plant must see
## the authored pose, so it runs just after it; the hand scale (10) and tails (20) still follow.
const AFTER_POSE_PRIORITY := 6
## The act tail pose and lay run at 20 and Lively Manes and Tails' tail layer at 21; the tail
## spring runs last so its bend layers on top of both.
const TAIL_JOLT_PRIORITY := 22

var _session: Variant = null
var _tail: TAIL = null
var _tail_lay: TAIL_LAY = null
var _body_sway: BODY_SWAY = null
var _prone_sway: PRONE_SWAY = null
var _ride_sway: RIDE_SWAY = null
var _facesit_sway: FACESIT_SWAY = null
var _ear_twitch: EAR_TWITCH = null
var _hair_jolt: HAIR_JOLT = null
var _tail_jolt: TAIL_WAVE = null
var _profiles: Dictionary = {}


func _init(session: Variant) -> void:
	_session = session


## The release's break: the modifier table stops pointing at the engine. The live owners are
## already released by the teardown, so nothing here can reach the dead session afterwards.
func _release_graph() -> void:
	_session = null


## Replace the authored profile table, for the engine's shipped table and a synthetic one.
func set_profiles(table: Dictionary) -> void:
	_profiles = table.duplicate()


## The spec's modifier profile name, or empty when the row has no block.
func profile_of(spec: POSE_SPEC) -> String:
	if spec == null:
		return ""
	return str(spec.modifiers.get("profile", ""))


## Keep the shared owners, install the target-only ones and remove the source-only ones. The act
## exit's `remove_extras()` is still the full removal; this never calls it.
func reconcile(from_profile: String, to_profile: String) -> void:
	var from_owners := _owners(from_profile)
	var to_owners := _owners(to_profile)
	var pony: Node3D = _session._pony()
	var skeleton_value: Variant = pony.get("skeleton") if is_instance_valid(pony) else null
	var skeleton := skeleton_value as Skeleton3D
	for owner: String in MODIFIER_ORDER:
		var wanted: bool = owner in to_owners
		var shared: bool = wanted and owner in from_owners
		_sync_owner(owner, wanted, shared, skeleton)


## Drop the live-installed extra modifiers, keeping the pose node, the standing tail and the config.
func remove_extras() -> void:
	if is_instance_valid(_body_sway):
		_session._drop(_body_sway)
	_body_sway = null
	if is_instance_valid(_prone_sway):
		_session._drop(_prone_sway)
	_prone_sway = null
	if is_instance_valid(_ride_sway):
		_session._drop(_ride_sway)
	_ride_sway = null
	if is_instance_valid(_facesit_sway):
		_session._drop(_facesit_sway)
	_facesit_sway = null
	if is_instance_valid(_ear_twitch):
		_session._drop(_ear_twitch)
	_ear_twitch = null
	if is_instance_valid(_hair_jolt):
		_session._drop(_hair_jolt)
	_hair_jolt = null
	if is_instance_valid(_tail_jolt):
		_session._drop(_tail_jolt)
	_tail_jolt = null


## Release the bed tail lay for a pose-start leave; the standing tail stays.
func release_tail_lay() -> void:
	if is_instance_valid(_tail_lay):
		_tail_lay.restore_tail()
		_session._drop(_tail_lay)
	_tail_lay = null


## Release the standing tail for the one act exit. Safe to repeat.
func release() -> void:
	if is_instance_valid(_tail):
		_tail.restore_tail()
		_session._drop(_tail)
	_tail = null


## Replay the family's sway on top of the render-time pose write. A bed pose uses the prone slide,
## the cowgirl ride or the face-sit sway, whichever profile installed.
func apply_render(skeleton: Skeleton3D, family: String) -> void:
	if is_instance_valid(_tail):
		var ready: Variant = _session._bindings().readiness if _session._bindings() != null else null
		_tail.depth = float(ready.depth()) if ready != null else 0.0
	if family == "standing":
		if is_instance_valid(_body_sway):
			_body_sway.apply_render(skeleton)
	elif family == "bed":
		if is_instance_valid(_prone_sway):
			_prone_sway.apply_render(skeleton)
		if is_instance_valid(_ride_sway):
			_ride_sway.apply_render(skeleton)
		if is_instance_valid(_facesit_sway):
			_facesit_sway.apply_render(skeleton)

## The tail handle's one write: the lift/flick weight the afterglow sets. A bed act's visible tail is
## the lay, which carries the same two motions, so whichever tail the profile installed takes it.
func tail_target(value: float) -> void:
	if is_instance_valid(_tail):
		_tail.target_amount = value
	if is_instance_valid(_tail_lay):
		_tail_lay.lift_target = value


func flick(count: int) -> void:
	if is_instance_valid(_tail):
		_tail.flick(count)
	if is_instance_valid(_tail_lay):
		_tail_lay.flick(count)


## The tail handle's thrust wave, scaled by the caller.
func thrust(weight: float) -> void:
	if is_instance_valid(_tail):
		_tail.thrust(weight)


## One thrust's mane spring impulse, scaled by the caller; a profile without it ignores the call.
func bone_jolt(weight: float) -> void:
	if is_instance_valid(_hair_jolt):
		_hair_jolt.thrust(weight)


## One thrust's tail spring impulse, scaled by the caller; a profile without it ignores the call.
func tail_jolt(weight: float) -> void:
	if is_instance_valid(_tail_jolt):
		_tail_jolt.thrust(weight)


## One thrust's ear flick; a released pose or a disabled feature ignores it.
func ear_twitch(impact: float) -> void:
	if is_instance_valid(_ear_twitch):
		_ear_twitch.try_trigger(impact)


func reset_sway() -> void:
	if is_instance_valid(_body_sway):
		_body_sway.reset_base()


## Retarget the live standing tail with the current pose config's angles.
func apply_config() -> void:
	if is_instance_valid(_tail):
		_tail.aside_angle = float(_session._pose_config.get("tail_aside", 0.0))
		_tail.lift_angle = float(_session._pose_config.get("tail_lift", 0.0))


## A rebuilt pose starts settled, so the start ramp is not a visible second entrance.
func settle() -> void:
	if is_instance_valid(_tail):
		_tail.amount = 1.0
		_tail.target_amount = 1.0
	if is_instance_valid(_tail_lay):
		# The bed's tail lay has its own slow fade; a rebuild must not replay it either.
		_tail_lay.amount = 1.0
		_tail_lay.target_amount = 1.0
		_tail_lay.lift_amount = 0.0
		_tail_lay.lift_target = 0.0


## The act's body handle the tail modifiers follow; null outside an act.
func _body() -> Body:
	var bindings: BINDINGS = _session._bindings() if _session != null else null
	return bindings.body if bindings != null else null


func install_tail() -> void:
	if is_instance_valid(_tail):
		return
	var mare := _body()
	if mare == null:
		return
	var chain := mare.tail().chain()
	var tail_root := mare.tail().root()
	if chain == null and tail_root == null:
		return
	var skeleton: Skeleton3D = chain.skeleton if chain != null else null
	if skeleton == null:
		skeleton = mare.skeleton()
	if skeleton == null:
		return
	_tail = TAIL.new()
	_tail.name = "UnfplapTail"
	_tail.mare = mare
	_tail.aside_angle = float(_session._pose_config.get("tail_aside", TAIL.ASIDE_ANGLE))
	_tail.lift_angle = float(_session._pose_config.get("tail_lift", TAIL.LIFT_ANGLE))
	_tail.amount = 0.0
	_tail.target_amount = 1.0
	var side_anchor: Variant = _session._tail_anchor
	if not side_anchor is Vector3:
		side_anchor = Vector3.INF
	_tail.choose_side(side_anchor)
	_tail.process_priority = 20
	skeleton.add_child(_tail)


func install_tail_lay() -> void:
	var mare := _body()
	if mare == null:
		return
	var chain := mare.tail().chain()
	var tail_root := mare.tail().root()
	if chain == null and tail_root == null:
		return
	var skeleton: Skeleton3D = chain.skeleton if chain != null else null
	if skeleton == null:
		skeleton = mare.skeleton()
	if skeleton == null:
		return
	_tail_lay = TAIL_LAY.new()
	_tail_lay.name = "UnfplapTailLay"
	_tail_lay.mare = mare
	_tail_lay.bind(_session._bindings())
	_tail_lay.process_priority = 20
	skeleton.add_child(_tail_lay)


## The standing body sway's last world offset, or zero while no sway is installed.
func sway_offset() -> Vector3:
	return _body_sway.offset() if is_instance_valid(_body_sway) else Vector3.ZERO


func install_body_sway(skeleton: Skeleton3D) -> void:
	var pony: Node3D = _session._pony()
	_body_sway = BODY_SWAY.new()
	_body_sway.name = "UnfplapBodySway"
	_body_sway.process_priority = AFTER_POSE_PRIORITY
	_body_sway.mare = pony
	_body_sway.bind(_session._bindings())
	skeleton.add_child(_body_sway)
	reset_sway()


func install_prone_sway(skeleton: Skeleton3D) -> void:
	var pony: Node3D = _session._pony()
	_prone_sway = PRONE_SWAY.new()
	_prone_sway.name = "UnfplapProneSway"
	_prone_sway.process_priority = AFTER_POSE_PRIORITY
	_prone_sway.mare = pony
	_prone_sway.bind(_session._bindings())
	skeleton.add_child(_prone_sway)


func install_ride_sway(skeleton: Skeleton3D) -> void:
	var pony: Node3D = _session._pony()
	_ride_sway = RIDE_SWAY.new()
	_ride_sway.name = "UnfplapRideSway"
	_ride_sway.process_priority = AFTER_POSE_PRIORITY
	_ride_sway.mare = pony
	_ride_sway.bind(_session._bindings())
	skeleton.add_child(_ride_sway)


func install_facesit_sway(skeleton: Skeleton3D) -> void:
	var pony: Node3D = _session._pony()
	_facesit_sway = FACESIT_SWAY.new()
	_facesit_sway.name = "UnfplapFacesitSway"
	_facesit_sway.process_priority = AFTER_POSE_PRIORITY
	_facesit_sway.mare = pony
	_facesit_sway.bind(_session._bindings())
	skeleton.add_child(_facesit_sway)


func install_ear_twitch() -> void:
	var pony: Node3D = _session._pony()
	if not _session._feature("thrust_ear_twitch"):
		return
	var head := _head_skeleton(pony.get("boop_node"))
	if head == null:
		return
	_ear_twitch = EAR_TWITCH.new()
	_ear_twitch.name = "UnfplapEarTwitch"
	_ear_twitch.mare = pony
	head.add_child(_ear_twitch)


func install_hair_jolt() -> void:
	if not C.lively_manes_and_tails_thrust_jiggle:
		return
	var pony: Node3D = _session._pony()
	if not is_instance_valid(pony):
		return
	var hair_value: Variant = pony.get("hair_skeleton")
	var hair := hair_value as Skeleton3D
	if hair == null:
		return
	_hair_jolt = HAIR_JOLT.new()
	_hair_jolt.name = "UnfplapHairJolt"
	_hair_jolt.process_priority = AFTER_POSE_PRIORITY
	_hair_jolt.mare = pony
	hair.add_child(_hair_jolt)


func install_tail_jolt() -> void:
	var mare := _body()
	if mare == null:
		return
	var pony: Node3D = _session._pony()
	if not is_instance_valid(pony):
		return
	var hair_value: Variant = pony.get("hair_skeleton")
	var hair := hair_value as Skeleton3D
	if hair == null:
		return
	_tail_jolt = TAIL_WAVE.new()
	_tail_jolt.name = "UnfplapTailJolt"
	_tail_jolt.process_priority = TAIL_JOLT_PRIORITY
	_tail_jolt.mare = mare
	hair.add_child(_tail_jolt)


## The owner list of an authored profile. An unknown profile is the empty set.
func _owners(profile: String) -> Array:
	var value: Variant = _profiles.get(profile, NO_OWNERS)
	return value as Array if value is Array else NO_OWNERS


## Install, keep and retarget, or remove one owner. A shared keep calls the owner's own idempotent
## `pose_changed()`; a feature edit that turns the owner off removes it even on a shared keep.
func _sync_owner(owner: String, wanted: bool, retarget: bool, skeleton: Skeleton3D) -> void:
	var keep := wanted and _owner_feature(owner)
	match owner:
		"body_sway":
			if keep:
				if not is_instance_valid(_body_sway):
					if skeleton != null:
						install_body_sway(skeleton)
				elif retarget:
					_body_sway.pose_changed(_session._view)
			elif is_instance_valid(_body_sway):
				_session._drop(_body_sway)
				_body_sway = null
		"prone_sway":
			if keep:
				if not is_instance_valid(_prone_sway):
					if skeleton != null:
						install_prone_sway(skeleton)
				elif retarget:
					_prone_sway.pose_changed(_session._view)
			elif is_instance_valid(_prone_sway):
				_session._drop(_prone_sway)
				_prone_sway = null
		"ride_sway":
			if keep:
				if not is_instance_valid(_ride_sway):
					if skeleton != null:
						install_ride_sway(skeleton)
				elif retarget:
					_ride_sway.pose_changed(_session._view)
			elif is_instance_valid(_ride_sway):
				_session._drop(_ride_sway)
				_ride_sway = null
		"facesit_sway":
			if keep:
				if not is_instance_valid(_facesit_sway):
					if skeleton != null:
						install_facesit_sway(skeleton)
				elif retarget:
					_facesit_sway.pose_changed(_session._view)
			elif is_instance_valid(_facesit_sway):
				_session._drop(_facesit_sway)
				_facesit_sway = null
		"ear_twitch":
			if keep:
				if not is_instance_valid(_ear_twitch):
					install_ear_twitch()
				elif retarget:
					_ear_twitch.pose_changed(_session._view)
			elif is_instance_valid(_ear_twitch):
				_session._drop(_ear_twitch)
				_ear_twitch = null
		"tail":
			if keep:
				if not is_instance_valid(_tail):
					install_tail()
				elif retarget:
					_tail.pose_changed(_session._view)
			elif is_instance_valid(_tail):
				_tail.restore_tail()
				_session._drop(_tail)
				_tail = null
		"tail_lay":
			if keep:
				if not is_instance_valid(_tail_lay):
					install_tail_lay()
				elif retarget:
					_tail_lay.pose_changed(_session._view)
			elif is_instance_valid(_tail_lay):
				_tail_lay.restore_tail()
				_session._drop(_tail_lay)
				_tail_lay = null
		"hair_jolt":
			if keep:
				if not is_instance_valid(_hair_jolt):
					install_hair_jolt()
				elif retarget:
					_hair_jolt.pose_changed(_session._view)
			elif is_instance_valid(_hair_jolt):
				_session._drop(_hair_jolt)
				_hair_jolt = null
		"tail_jolt":
			if keep:
				if not is_instance_valid(_tail_jolt):
					install_tail_jolt()
				elif retarget:
					_tail_jolt.pose_changed(_session._view)
			elif is_instance_valid(_tail_jolt):
				_session._drop(_tail_jolt)
				_tail_jolt = null


## The feature gate an owner installs behind. The body, prone and ride sways and the tails have none.
func _owner_feature(owner: String) -> bool:
	match owner:
		"ear_twitch":
			return _session._feature("thrust_ear_twitch")
		"hair_jolt":
			return C.lively_manes_and_tails_thrust_jiggle
	return true


## The head skeleton the ear twitch rides, or null.
func _head_skeleton(boop: Node) -> Skeleton3D:
	if boop == null:
		return null
	var head: Variant = boop.get("head_skeleton")
	return head as Skeleton3D
