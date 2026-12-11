extends RefCounted
## The scene side of the player's target filter. It answers one question for one pose: would the
## act key's press be a real attempt right now, and when not, is the footstool the only missing
## piece?
##
## The hint and the press share this one read, so a blocked hint and a refused press cannot
## disagree. The Act re-runs the world gate and the pair's readiness at Start; this read is the
## initiator's own pose and place validation.
##
## One source is its own hold: a cradle is Anon's carry, so the roster's held veto is lifted there
## and the carry's own sleep rows stand in.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const CRADLE_RULES := preload("res://mods/unfplap/shared/cradle_rules.gd")
const AUTHORED := preload("res://mods/unfplap/act/pose/authored_pose.gd")
const MEASURE := preload("res://mods/unfplap/stool/measure.gd")
const ITEM := preload("res://mods/unfplap/stool/item.gd")
const MARE_ANATOMY := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const Mares := preload("res://mods/unfplap/mares/api.gd")

static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The cradle source's name, as `target.gd` writes it.
const CRADLE := "cradle"
## The standing pose's moving threshold, as the scene rows read it.
const STILL_SPEED := 0.06
## The navigator owner a mare's own request route claims her with.
const REQUEST_OWNER := "unfplap:request:"

## The last rig gate: the authored bones a skeleton lacks, cached per skeleton, asset and revision.
static var _rig_skeleton := 0
static var _rig_path := ""
static var _rig_revision := -1
static var _rig_missing: Array[String] = []


## One place read. `ok` is the whole answer; `need`/`have` carry the footstool shortfall only when
## every other row passed, so a blocked offer can say what it needs without hiding another refusal.
class Read extends RefCounted:
	var ok := false
	var need := 0
	var have := 0


## Parse the two offerable pose documents while the world is still under its loading cover, so the
## first hint never pays the JSON read inside its own evaluation.
static func warm() -> void:
	for pose: String in [CATALOG.MISSIONARY, CATALOG.STANDING]:
		var path := str(POSE_SPECS.spec(pose).get("asset", ""))
		if not path.is_empty():
			AUTHORED.shared(path)


## The full read for one candidate.
static func read(mares: Mares, body: Node3D, handle: Body, pose: String, source: String,
		bed: Node3D) -> Read:
	var out := Read.new()
	if not is_instance_valid(body) or handle == null or not WORLD.ready():
		return out
	if not target_ok(mares, body, handle, source) or not available(body):
		return out
	if not pose_ok(pose, source) or not assets_ok(pose, handle):
		return out
	# The carry owns and parks her navigator, and the start releases it before the act claims it.
	if source != CRADLE and not navigator_ok(body, handle, pose, source):
		return out
	if not posture_ok(body, handle, pose):
		return out
	if is_bed_pose(pose):
		if not is_instance_valid(bed) or not bed_ok(bed, body):
			return out
	if not player_ok(body, handle, pose, source, bed):
		return out
	if bool(POSE_SPECS.scene(pose).get("stool", false)):
		var pair := stool_pair(body)
		if pair.x > 0 and pair.y < pair.x:
			out.need = pair.x
			out.have = pair.y
			return out
	out.ok = true
	return out


## Her availability for this source: the roster's awake-and-unheld row, except for the cradle, where
## Anon's own carry is the source and its sleep rows stand in.
static func target_ok(mares: Mares, body: Node3D, handle: Body, source: String) -> bool:
	if source != CRADLE:
		return mares.available_body(handle)
	return carried_ok(body, handle)


## Whether she is the pony in Anon's own bridal carry and awake enough to be laid on a bed.
static func carried_ok(body: Node3D, handle: Body) -> bool:
	var carried := handle.carried_by(WORLD.interactor())
	return CRADLE_RULES.ready(carried, bool(body.get("sleeping")), handle.cradle_drowse())


## Not mid-act and not held by another affection. The roster answers sleep and the held veto; the
## rest belongs to the scene, and a source whose hold is its own answers through `target_ok` first.
static func available(body: Node3D) -> bool:
	if bool(body.get_meta("sex_active", false)):
		return false
	if body.has_meta("sex_aftercare"):
		return false
	if not conversation_ok(body):
		return false
	return free_of_affection(body)


## The pose's public profile, its authored source and the form and view it supports.
static func pose_ok(pose: String, source: String) -> bool:
	if not POSE_SPECS.is_public(pose):
		return false
	if str(POSE_SPECS.scene(pose).get("frame", "")).is_empty():
		return false
	if not source_allowed(pose, source):
		return false
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	return POSE_SPECS.supports(pose, form, view)


## The authored document and the bones the live rig must carry. A bed or ground pose needs both;
## a pose without a live rig is refused, since the act would pose half a body.
static func assets_ok(pose: String, handle: Body) -> bool:
	var scene := POSE_SPECS.scene(pose)
	var frame := str(scene.get("frame", ""))
	if not (_is_bed(pose) or frame == "ground"):
		return true
	var path := str(POSE_SPECS.spec(pose).get("asset", ""))
	if path.is_empty():
		return false
	var asset: Variant = AUTHORED.shared(path)
	if asset == null or not bool(asset.available) or not bool(asset.usable(frame)):
		return false
	var skeleton := handle.skeleton()
	if not skeleton is Skeleton3D:
		return false
	var instance := skeleton.get_instance_id()
	if instance != _rig_skeleton or _rig_path != path or _rig_revision != AUTHORED.revision:
		_rig_skeleton = instance
		_rig_path = path
		_rig_revision = AUTHORED.revision
		_rig_missing = asset.missing_bones(skeleton)
	return _rig_missing.is_empty()


## Her navigator exists, is unreserved and its owner allows this pose.
static func navigator_ok(body: Node3D, handle: Body, pose: String, source: String) -> bool:
	var nav := WORLD.navigator(body)
	if not nav.present() or not nav.reserved().is_empty():
		return false
	return owner_ok(body, handle, pose, source)


## The owner lease's live rows: a request walk is free while no act owns the frame, a bed rest is
## free for a bed pose, and an active route of the game's own is not.
static func owner_ok(body: Node3D, handle: Body, pose: String, source: String) -> bool:
	var nav := WORLD.navigator(body)
	if not nav.present():
		return false
	var owner := nav.owner()
	if owner.is_empty():
		return true
	if owner.begins_with(REQUEST_OWNER):
		# The mare's own request walk presents her; the press is the next step of that route.
		return true
	if owner.begins_with("sleep:"):
		return _sleep_allows_bed(body, handle, pose, source)
	if owner.begins_with("unfplap:"):
		return false
	if owner.begins_with("weather:") or owner.begins_with("show:"):
		return false
	if owner.begins_with("cuddle:") or owner.begins_with("leisure:"):
		return _is_bed(pose) and source_allowed(pose, source)
	if owner.begins_with("social:"):
		return owner.begins_with("social:talk") and conversation_ok(body)
	if owner.begins_with("life:") or owner.begins_with("day:"):
		return not nav.has_target()
	if owner.begins_with("bond:") or owner.begins_with("player:") \
			or owner == "rest_after_command":
		return true
	return false


## A standing pose needs her planted and still; a bed pose is placed by the act.
static func posture_ok(body: Node3D, handle: Body, pose: String) -> bool:
	if not _is_standing(pose):
		return true
	if handle.is_held() or not handle.grounded():
		return false
	if bool(body.get("motion_paused")):
		return false
	if body.has_meta("seated"):
		return false
	if not handle.interruption_reason().is_empty():
		return false
	if handle.posture() != "stand" or not handle.posture_settled():
		return false
	var speed: Variant = body.get("actual_speed")
	return speed == null or float(speed) <= STILL_SPEED


## Anon's side: free to act, and for a bed pose, beside the same bed with the source's own seat
## condition. The cradle's condition is his carry. A visible cursor reads as a menu owning the input,
## exactly as the rest of the mod.
static func player_ok(body: Node3D, handle: Body, pose: String, source: String, bed: Node3D) -> bool:
	if not WORLD.ready():
		return false
	var rig := WORLD.player_rig()
	if not is_instance_valid(rig):
		return false
	if rig.get("controls_locked") == true:
		return false
	if rig.get("flying") == true:
		return false
	var wing: Variant = rig.get("wing_flight")
	if wing != null and bool(wing.get("active")):
		return false
	if bool(rig.get_meta("knocked_down", false)):
		return false
	var swimming: Variant = rig.get("swimming")
	if swimming != null and bool(swimming.get("active")):
		return false
	if DisplayServer.get_name() != "headless" and not WORLD.headset_view() \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	var inventory := WORLD.inventory()
	if inventory.held_count() > 0:
		return false
	if not inventory.holding_case().is_empty():
		return false
	if not pose_ok(pose, source):
		return false
	var seat: Variant = rig.get("seat")
	if _is_standing(pose):
		return seat == null
	if source == CRADLE:
		# He stands with her in his arms; the start lays her on the bed and frees the carry.
		return not PlayerBody.bound().is_pony() and carried_ok(body, handle)
	if source == "bed_side":
		if seat == null:
			return false
		var rest: Variant = rig.get("_couch_rest")
		if rest != null and is_instance_valid(rest) and float(rest.get("amount")) < 0.99:
			return false
		return WORLD.player_beside_bed(bed)
	if source == "already_lying":
		return WORLD.player_beside_bed(bed)
	return true


## Another mare already on the mattress is the only occupancy row; the target is excluded.
static func bed_ok(bed: Node3D, body: Node) -> bool:
	return not WORLD.bed_occupied(bed, body)


## The bed under her own body, resolved to the real mattress.
static func resolve_bed(body: Node3D) -> Node3D:
	if not is_instance_valid(body):
		return null
	var exclude := (body as CollisionObject3D).get_rid() if body is CollisionObject3D else RID()
	return WORLD.bed_under(body.global_position, exclude)


## The footstool pair `(need, have)` for a standing start. `(0, 0)` means no stool is needed or
## the reach cannot be measured, which reads as no block.
static func stool_pair(body: Node3D) -> Vector2i:
	if not C.standing_stool or C.anatomy_mode == "never":
		return Vector2i.ZERO
	if PlayerBody.bound().is_pony() or WORLD.headset_view():
		return Vector2i.ZERO
	var mare_anatomy: Variant = body.get_node_or_null(MARE_ANATOMY.NODE_NAME)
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
	var gap := MEASURE.gap(opening.y, body.global_position.y, part.y, rig.global_position.y)
	var need := MEASURE.count(gap, C.stool_gap_m, C.stool_height_m)
	var store := WORLD.inventory().store()
	var have := ITEM.case_count(store) if ITEM.writable(store) else 0
	return Vector2i(need, have)


## True while she is free of another affection's hold. A cuddle is not a hold: starting an act
## ends it, so it never hides the hint.
static func free_of_affection(body: Node3D) -> bool:
	var affection := body.get_node_or_null("Affection")
	if affection != null:
		var kind: Variant = affection.get("kind")
		if kind != null and not str(kind).is_empty():
			return false
	var hoof: Variant = body.get("hoof_hold")
	return hoof == null or not WORLD.affection().hoof_active(hoof)


## The player's own conversation with her is free; another pony's conversation is not.
static func conversation_ok(body: Node3D) -> bool:
	var target: Variant = body.get("conversation_target")
	if target == null or not is_instance_valid(target):
		return true
	var rig := WORLD.player_rig()
	var avatar := WORLD.player_body()
	if target == rig or target == avatar:
		return true
	if is_instance_valid(rig) and target is Node and rig.is_ancestor_of(target as Node):
		return true
	return false


## True while the body reports an active cuddle marker or a live session.
static func cuddle_active(body: Node3D) -> bool:
	if body.has_meta("cuddle_active"):
		return true
	if not body.has_meta("cuddle_session"):
		return false
	var session: Variant = body.get_meta("cuddle_session")
	if session == null or not is_instance_valid(session):
		return false
	if bool(session.get("enabled")):
		return true
	var blend: Variant = session.get("blend")
	return blend != null and float(blend) > 0.01


static func source_allowed(pose: String, source: String) -> bool:
	var value: Variant = POSE_SPECS.scene(pose).get("sources", [])
	if not value is Array:
		return true
	var sources := value as Array
	return sources.is_empty() or source in sources


static func is_bed_pose(pose: String) -> bool:
	return _is_bed(pose)


static func is_standing_pose(pose: String) -> bool:
	return _is_standing(pose)


static func _is_bed(pose: String) -> bool:
	return bool(POSE_SPECS.scene(pose).get("requires_bed", false))


static func _is_standing(pose: String) -> bool:
	return bool(POSE_SPECS.scene(pose).get("standing_free", false))


## NightRest's sleep lease also covers an awake bed rest: only a pony already lying in a bed may
## accept a bed-side act through it.
static func _sleep_allows_bed(body: Node3D, handle: Body, pose: String, source: String) -> bool:
	if not _is_bed(pose) or not source_allowed(pose, source):
		return false
	if bool(body.get("sleeping")):
		return false
	return handle.posture() == "lie_down"
