extends RefCounted
## The formation scene rows for one mare and one option: would she be allowed to ask here, and
## would the place accept her? It never reads the player's position: he can still walk over while
## she asks, and the Act's Start re-runs the world gate and the pair's readiness.
##
## The rows are the live scene-only set minus the transient ones, so a bed she will walk to and a
## player who is not yet in position do not refuse the offer.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const MEASURE := preload("res://mods/unfplap/stool/measure.gd")
const ITEM := preload("res://mods/unfplap/stool/item.gd")
const MARE_ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")

static var C := preload("res://mods/unfplap/config/api.gd").CFG

const STILL_SPEED := 0.06
const REQUEST_OWNER := "unfplap:request:"

## The last rig gate: the authored bones a skeleton lacks, cached per skeleton, asset and revision.
static var _rig_skeleton := 0
static var _rig_path := ""
static var _rig_revision := -1
static var _rig_missing: Array[String] = []


## True when every hard row passes for this option.
static func ok(body: Body, pony: Node3D, option: POSE_OPTIONS.Option) -> bool:
	if option == null or not is_instance_valid(pony) or not WORLD.ready():
		return false
	if body == null or not awake(body, pony) or not conversation_ok(pony) \
			or not free_of_affection(pony):
		return false
	if not pose_ok(option.pose, option.source) or not assets_ok(option.pose, body):
		return false
	if not navigator_ok(body, pony, option.pose, option.source):
		return false
	if not posture_ok(body, pony, option.pose):
		return false
	if is_bed_pose(option.pose):
		var bed := WORLD.real_bed(option.bed) if is_instance_valid(option.bed) else null
		if not is_instance_valid(bed) or WORLD.bed_occupied(bed, pony):
			return false
	return stool_ok(option.pose, pony)


## Awake and not in another act or held by an affection.
static func awake(body: Body, pony: Node3D) -> bool:
	if bool(pony.get("sleeping")):
		return false
	if bool(pony.get_meta("sex_active", false)):
		return false
	return not body.is_held()


static func pose_ok(pose: String, source: String) -> bool:
	if not POSE_SPECS.is_public(pose) or not POSE_SPECS.is_offerable(pose):
		return false
	if str(POSE_SPECS.scene(pose).get("frame", "")).is_empty():
		return false
	if not source_allowed(pose, source):
		return false
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	return POSE_SPECS.supports(pose, form, view)


static func assets_ok(pose: String, body: Body) -> bool:
	var frame := str(POSE_SPECS.scene(pose).get("frame", ""))
	if not (_is_bed(pose) or frame == "ground"):
		return true
	var path := str(POSE_SPECS.spec(pose).get("asset", ""))
	if path.is_empty():
		return false
	var asset: Variant = AUTHORED.shared(path)
	if asset == null or not bool(asset.available) or not bool(asset.usable(frame)):
		return false
	var skeleton := body.skeleton()
	if not skeleton is Skeleton3D:
		return false
	var instance := skeleton.get_instance_id()
	if instance != _rig_skeleton or _rig_path != path or _rig_revision != AUTHORED.revision:
		_rig_skeleton = instance
		_rig_path = path
		_rig_revision = AUTHORED.revision
		_rig_missing = asset.missing_bones(skeleton)
	return _rig_missing.is_empty()


static func navigator_ok(body: Body, pony: Node3D, pose: String, source: String) -> bool:
	var nav := WORLD.navigator(pony)
	if not nav.present() or not nav.reserved().is_empty():
		return false
	return owner_ok(body, pony, pose, source)


static func owner_ok(body: Body, pony: Node3D, pose: String, source: String) -> bool:
	var nav := WORLD.navigator(pony)
	if not nav.present():
		return false
	var owner := nav.owner()
	if owner.is_empty():
		return true
	if owner.begins_with(REQUEST_OWNER):
		return true
	if owner.begins_with("sleep:"):
		return _sleep_allows_bed(body, pony, pose, source)
	if owner.begins_with("unfplap:"):
		return false
	if owner.begins_with("weather:") or owner.begins_with("show:"):
		return false
	if owner.begins_with("cuddle:") or owner.begins_with("leisure:"):
		return _is_bed(pose) and source_allowed(pose, source)
	if owner.begins_with("social:"):
		return owner.begins_with("social:talk") and conversation_ok(pony)
	if owner.begins_with("life:") or owner.begins_with("day:"):
		return not nav.has_target()
	if owner.begins_with("bond:") or owner.begins_with("player:") \
			or owner == "rest_after_command":
		return true
	return false


static func posture_ok(body: Body, pony: Node3D, pose: String) -> bool:
	if not _is_standing(pose):
		return true
	if body.is_held() or not body.grounded():
		return false
	if bool(pony.get("motion_paused")):
		return false
	if pony.has_meta("seated"):
		return false
	if not body.interruption_reason().is_empty():
		return false
	if body.posture() != "stand" or not body.posture_settled():
		return false
	var speed: Variant = pony.get("actual_speed")
	return speed == null or float(speed) <= STILL_SPEED


## The footstool row: she needs the case to cover the reach, or she cannot offer standing.
static func stool_ok(pose: String, pony: Node3D) -> bool:
	if not bool(POSE_SPECS.scene(pose).get("stool", false)):
		return true
	var pair := stool_pair(pony)
	return pair.x <= 0 or pair.y >= pair.x


static func stool_pair(pony: Node3D) -> Vector2i:
	if not C.standing_stool or C.anatomy_mode == "never":
		return Vector2i.ZERO
	if PlayerBody.bound().is_pony() or WORLD.headset_view():
		return Vector2i.ZERO
	var mare_anatomy: Variant = pony.get_node_or_null(MARE_ANATOMY.NODE_NAME)
	if mare_anatomy == null or not mare_anatomy.has_method("entrance_point"):
		return Vector2i.ZERO
	var rig := WORLD.player_rig()
	if not is_instance_valid(rig):
		return Vector2i.ZERO
	var anon_node: Variant = rig.get_node_or_null(ANON_ANATOMY.NODE_NAME)
	if anon_node == null or not anon_node.has_method("handle"):
		return Vector2i.ZERO
	var anon: Variant = anon_node.handle()
	if anon == null or not bool(anon.prepare()):
		return Vector2i.ZERO
	var part: Vector3 = anon.root_now()
	var opening: Vector3 = mare_anatomy.entrance_point()
	if not part.is_finite() or not opening.is_finite():
		return Vector2i.ZERO
	var gap := MEASURE.gap(opening.y, pony.global_position.y, part.y, rig.global_position.y)
	var need := MEASURE.count(gap, C.stool_gap_m, C.stool_height_m)
	var store := WORLD.inventory().store()
	var have := ITEM.case_count(store) if ITEM.writable(store) else 0
	return Vector2i(need, have)


static func free_of_affection(pony: Node3D) -> bool:
	var affection := pony.get_node_or_null("Affection")
	if affection != null:
		var kind: Variant = affection.get("kind")
		if kind != null and not str(kind).is_empty():
			return false
	var hoof: Variant = pony.get("hoof_hold")
	return hoof == null or not WORLD.affection().hoof_active(hoof)


static func conversation_ok(pony: Node3D) -> bool:
	var target: Variant = pony.get("conversation_target")
	if target == null or not is_instance_valid(target):
		return true
	var rig := WORLD.player_rig()
	var avatar := WORLD.player_body()
	if target == rig or target == avatar:
		return true
	if is_instance_valid(rig) and target is Node and rig.is_ancestor_of(target as Node):
		return true
	return false


static func source_allowed(pose: String, source: String) -> bool:
	var value: Variant = POSE_SPECS.scene(pose).get("sources", [])
	if not value is Array:
		return true
	var sources := value as Array
	return sources.is_empty() or source in sources


static func is_bed_pose(pose: String) -> bool:
	return _is_bed(pose)


static func _is_bed(pose: String) -> bool:
	return bool(POSE_SPECS.scene(pose).get("requires_bed", false))


static func _is_standing(pose: String) -> bool:
	return bool(POSE_SPECS.scene(pose).get("standing_free", false))


static func _sleep_allows_bed(body: Body, pony: Node3D, pose: String, source: String) -> bool:
	if not _is_bed(pose) or not source_allowed(pose, source):
		return false
	if bool(pony.get("sleeping")):
		return false
	return body.posture() == "lie_down"
