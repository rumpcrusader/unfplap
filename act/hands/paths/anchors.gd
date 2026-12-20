extends RefCounted
## Sphere-anchored caress path: one fitted sphere per authored area, sampled analytically.

const Coat := preload("res://mods/unfplap/body/coat.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const MODEL := preload("res://mods/unfplap/act/hands/model.gd")
const SHIPPED := preload("res://mods/unfplap/shared/shipped_file.gd")
const ANCHORS_FILE := "res://mods/unfplap/act/hands/paths/anchors.json"
const AREAS_FILE := "res://mods/unfplap/act/hands/areas/areas.json"
const BELLY_U := 0.25

static var _authored_data: Dictionary = {}
static var _areas_data: Dictionary = {}

## The background fit queue: one authored area per tick while an act poses.
static var _prefit: Array[MODEL.AnchorPoint] = []
static var _prefit_body_id := 0

## One authored area's coat sphere bound to the skeleton that poses it. The bound record is the
## coat's own, so a cached fit serves every body that shares the skin.
class Anchor extends RefCounted:
	var bound: Coat.BoundPrimitive = null
	var id := ""
	var roll := 1.0


var anchors: Array[Anchor] = []
var valid := false
var single_mode := "palm"
var belly_u := BELLY_U
## Reusable per-path runtime anchors, so the render caress does not allocate records per frame.
var _live_world: Array[MODEL.AnchorWorld] = []
var _skin_scratch := Coat.SkinnedPrimitive.new()


## The authored slot chain in `anchors.json`: the flank-to-neck walk both offerable poses share.
func build(body: Body, coat: Coat, hand_side: MODEL.Side) -> bool:
	valid = false
	anchors.clear()
	belly_u = 0.0
	if body == null:
		return false
	if not _authored_ready(hand_side):
		return false
	anchors = _build_authored(body, coat, hand_side)
	if anchors.size() < 3:
		anchors.clear()
		return false
	valid = true
	return true


## The marked caress areas as a lean-sampled chain, one fitted sphere per area. The area file is
## written in her own body sides, so the hand side is taken as it stands; the slot chains are
## written from Anon's side instead, which is why the oral single area reads the other one.
func build_areas(body: Body, coat: Coat, hand_side: MODEL.Side,
		pose_name: String) -> bool:
	valid = false
	anchors.clear()
	belly_u = 0.0
	if body == null:
		return false
	var data := _areas()
	var poses: Variant = data.get("poses", {})
	if not poses is Dictionary:
		return false
	var pose: Variant = (poses as Dictionary).get(pose_name, {})
	if not pose is Dictionary:
		return false
	var order: Variant = (pose as Dictionary).get("order", [])
	if not order is Array or (order as Array).size() < 2:
		return false
	var areas: Variant = data.get("areas", {})
	if not areas is Dictionary:
		return false
	var side_key := MODEL.side_key(hand_side)
	for slot_value: Variant in (order as Array):
		var slot := str(slot_value)
		var entry: Variant = (areas as Dictionary).get(slot, {})
		if not entry is Dictionary:
			continue
		var side_entry: Variant = (entry as Dictionary).get(side_key, {})
		if not side_entry is Dictionary:
			continue
		var position := _entry_position(side_entry)
		if not position.is_finite():
			continue
		var region := str((entry as Dictionary).get("region", "torso"))
		var anchor := _anchor(body, coat, region, position)
		if anchor == null:
			continue
		_anchor_meta(anchor, slot, 1.0)
		anchors.append(anchor)
	if anchors.size() < 3:
		anchors.clear()
		return false
	var start := str((pose as Dictionary).get("start", ""))
	for i in anchors.size():
		if anchors[i].id == start:
			belly_u = float(i) / maxf(float(anchors.size() - 1), 1.0)
			break
	valid = true
	return true


## One named anchor from the built chain, or null when this body's chain lacks it.
func anchor_by_id(id: String) -> Anchor:
	for anchor: Anchor in anchors:
		if anchor.id == id:
			return anchor
	return null


## One fixed area, for paths that hold a single node: no chain, start or lean sampling.
func build_single_area(body: Body, coat: Coat, hand_side: MODEL.Side,
		area_name: String) -> bool:
	valid = false
	anchors.clear()
	single_mode = "palm"
	belly_u = 0.0
	if body == null:
		return false
	var data := _areas()
	var areas: Variant = data.get("areas", {})
	if not areas is Dictionary:
		return false
	var entry: Variant = (areas as Dictionary).get(area_name, {})
	if not entry is Dictionary:
		return false
	var side_entry: Variant = (entry as Dictionary).get(MODEL.side_key(hand_side), {})
	if not side_entry is Dictionary:
		return false
	var position := _entry_position(side_entry)
	if not position.is_finite():
		return false
	var region := str((entry as Dictionary).get("region", "head"))
	var roll := float((entry as Dictionary).get("roll", 1.0))
	single_mode = str((entry as Dictionary).get("mode", "palm"))
	var anchor := _anchor(body, coat, region, position)
	if anchor == null:
		return false
	_anchor_meta(anchor, area_name, roll)
	anchors.append(anchor)
	valid = true
	return true


static func u_for(lean: float, along_u: float, belly := BELLY_U) -> float:
	var u := belly
	if lean >= 0.0:
		u = lerpf(belly, 1.0, clampf(lean, 0.0, 1.0))
	else:
		u = lerpf(belly, 0.0, clampf(-lean, 0.0, 1.0))
	return clampf(u + along_u, 0.0, 1.0)


## Pure sampler over already-skinned anchors: the coat point, its sphere and the frame.
static func sample_world(world: Array[MODEL.AnchorWorld], u: float, hand_side: MODEL.Side,
		body_right: Vector3) -> MODEL.Sample:
	var count := world.size() - 1
	if count < 1:
		return null
	var f := clampf(u, 0.0, 1.0) * count
	var i := int(floor(f))
	var t := f - i
	if i >= count:
		i = count - 1
		t = 1.0
	var p0 := world[maxi(i - 1, 0)].position
	var p1 := world[i].position
	var p2 := world[mini(i + 1, count)].position
	var p3 := world[mini(i + 2, count)].position
	var point := _catmull(p0, p1, p2, p3, t)
	var tangent := _catmull_tangent(p0, p1, p2, p3, t)
	if tangent.length_squared() < 0.000001:
		tangent = p2 - p1
	if tangent.length_squared() < 0.000001:
		tangent = Vector3.UP
	tangent = tangent.normalized()
	var c0 := world[maxi(i - 1, 0)].center
	var c1 := world[i].center
	var c2 := world[mini(i + 1, count)].center
	var c3 := world[mini(i + 2, count)].center
	var center := _catmull(c0, c1, c2, c3, t)
	var a1 := world[i]
	var a2 := world[mini(i + 1, count)]
	var radius := lerpf(a1.radius, a2.radius, t)
	var normal := a1.normal.lerp(a2.normal, t)
	if normal.length_squared() < 0.000001:
		normal = a1.normal
	if normal.length_squared() < 0.000001:
		normal = Vector3.UP
	normal = normal.normalized()
	var lateral := normal.cross(tangent)
	if lateral.length_squared() < 0.000001:
		lateral = tangent.cross(Vector3.UP)
	lateral = lateral.normalized()
	var wanted := body_right.normalized()
	if wanted.length_squared() < 0.5:
		wanted = Vector3.RIGHT
	if hand_side == MODEL.Side.LEFT:
		wanted = -wanted
	if lateral.dot(wanted) < 0.0:
		lateral = -lateral
	var out := MODEL.Sample.new()
	out.u = u
	out.point = point
	out.center = center
	out.radius = radius
	out.normal = normal
	out.finger = tangent
	out.side = lateral
	out.roll = lerpf(a1.roll, a2.roll, t)
	return out


## Skin the anchors into the path's reusable records: same answer as `skinned()` without the
## per-frame array and record churn. An invalid anchor clears the returned array.
func skinned_live() -> Array[MODEL.AnchorWorld]:
	while _live_world.size() < anchors.size():
		_live_world.append(MODEL.AnchorWorld.new())
	if _live_world.size() > anchors.size():
		_live_world.resize(anchors.size())
	for i in anchors.size():
		var anchor := anchors[i]
		Coat.skin_primitive_into(anchor.bound, _skin_scratch)
		var out := _live_world[i]
		out.id = anchor.id
		out.position = _skin_scratch.position
		if not out.position.is_finite():
			_live_world.clear()
			return _live_world
		out.center = _skin_scratch.center
		out.radius = _skin_scratch.radius
		out.normal = _skin_scratch.normal
		out.roll = anchor.roll
	return _live_world


## Skin the anchors: each sphere centre and normal, with the coat point derived from them.
func skinned() -> Array[MODEL.AnchorWorld]:
	var world: Array[MODEL.AnchorWorld] = []
	for anchor: Anchor in anchors:
		var skinned := Coat.skin_primitive(anchor.bound)
		if not skinned.position.is_finite():
			world.clear()
			return world
		var out := MODEL.AnchorWorld.new()
		out.id = anchor.id
		out.position = skinned.position
		out.center = skinned.center
		out.radius = skinned.radius
		out.normal = skinned.normal
		out.roll = anchor.roll
		world.append(out)
	return world


## One fitted anchor: the area's sphere plus the skin that places it on the posed body.
func _anchor(body: Body, coat: Coat, region: String, position: Vector3) -> Anchor:
	var found := coat.mesh(region) if coat != null else null
	if found == null:
		return null
	var skeleton: Skeleton3D = found.skeleton
	if not is_instance_valid(skeleton):
		return null
	var primitive := coat.primitive(region, body.authored_point(position, region),
		body.authored_fit_distance(region))
	if primitive == null:
		return null
	var bound := Coat.bind_primitive(primitive, skeleton)
	if bound == null:
		return null
	var out := Anchor.new()
	out.bound = bound
	return out


## Fit one authored area per call while an act poses; true while entries remain for this body.
static func prefit_tick(body: Body, coat: Coat) -> bool:
	if body == null:
		return false
	var id := body.presented_id()
	if id == 0:
		return false
	if id != _prefit_body_id:
		_prefit_body_id = id
		_prefit = _area_points()
	if _prefit.is_empty():
		return false
	var entry: MODEL.AnchorPoint = _prefit.pop_front()
	var found := coat.mesh(entry.region) if coat != null else null
	if found != null:
		coat.primitive(entry.region, body.authored_point(entry.position, entry.region),
			body.authored_fit_distance(entry.region))
	return not _prefit.is_empty()


## True while this body's background fit queue still has entries.
static func prefit_pending(body: Body) -> bool:
	if body == null:
		return false
	var id := body.presented_id()
	return id != 0 and id == _prefit_body_id and not _prefit.is_empty()


## Every authored area point this body can carry, for either hand, from the marked areas and the
## authored chain, deduplicated so one coat fit is not queued twice.
static func _area_points() -> Array[MODEL.AnchorPoint]:
	var out: Array[MODEL.AnchorPoint] = []
	var seen := {}
	var areas: Variant = _areas().get("areas", {})
	if areas is Dictionary:
		for slot_value: Variant in (areas as Dictionary).values():
			if not slot_value is Dictionary:
				continue
			var entry: Dictionary = slot_value
			var region := str(entry.get("region", "torso"))
			for side_name: String in ["left", "right"]:
				_push_point(out, seen, region, _entry_position(entry.get(side_name, {})))
	var data := _authored()
	for side_name: String in ["left", "right", "shared"]:
		var side_data: Variant = data.get(side_name, {})
		if not side_data is Dictionary:
			continue
		for slot_value: Variant in (side_data as Dictionary).values():
			if not slot_value is Dictionary:
				continue
			var entry: Dictionary = slot_value
			_push_point(out, seen, str(entry.get("region", "torso")),
				_entry_position(entry))
	return out


static func _push_point(out: Array[MODEL.AnchorPoint], seen: Dictionary, region: String,
		point: Vector3) -> void:
	if not point.is_finite():
		return
	var key := "%s|%d|%d|%d" % [region, int(round(point.x * 1000.0)),
		int(round(point.y * 1000.0)), int(round(point.z * 1000.0))]
	if seen.has(key):
		return
	seen[key] = true
	out.append(MODEL.AnchorPoint.new(region, point))


## Parse both shipped documents once ahead of the first hands tick.
static func _warm_documents() -> void:
	_authored()
	_areas()


## The authored chain document. A read that fails is not cached, so a document that appears later
## is read on the next call instead of pinning the hands to the procedural fallback.
static func _authored() -> Dictionary:
	if not _authored_data.is_empty():
		return _authored_data
	var read := SHIPPED.parse(ANCHORS_FILE)
	var data: Dictionary = read["data"]
	if data.is_empty():
		return {}
	_authored_data = data
	return _authored_data


## The marked caress areas, parsed once per process and shared.
static func _areas() -> Dictionary:
	if not _areas_data.is_empty():
		return _areas_data
	var read := SHIPPED.parse(AREAS_FILE)
	var data: Dictionary = read["data"]
	if data.is_empty():
		return {}
	_areas_data = data
	return _areas_data


func _authored_ready(hand_side: MODEL.Side) -> bool:
	var data := _authored()
	var order: Variant = data.get("order", [])
	if not order is Array or (order as Array).is_empty():
		return false
	var shared: Variant = data.get("shared", {})
	var side_data: Variant = data.get(MODEL.side_key(hand_side))
	if not side_data is Dictionary:
		return false
	for slot: Variant in (order as Array):
		var key := str(slot)
		var found := (side_data as Dictionary).get(key) is Dictionary
		if not found and shared is Dictionary:
			found = (shared as Dictionary).get(key) is Dictionary
		if not found:
			return false
	return true


## Authored path from the Blender vertex groups: each slot is one fitted sphere.
func _build_authored(body: Body, coat: Coat, hand_side: MODEL.Side) -> Array[Anchor]:
	var data := _authored()
	var order: Variant = data.get("order", [])
	var out: Array[Anchor] = []
	if not order is Array or (order as Array).is_empty():
		return out
	var shared: Dictionary = {}
	if data.get("shared") is Dictionary:
		shared = data["shared"]
	var side_data: Variant = data.get(MODEL.side_key(hand_side))
	if not side_data is Dictionary:
		return out
	for slot_value: Variant in (order as Array):
		var slot := str(slot_value)
		var entry: Variant = (side_data as Dictionary).get(slot)
		if not entry is Dictionary:
			entry = shared.get(slot)
		if not entry is Dictionary:
			return []
		var region := str((entry as Dictionary).get("region", "torso"))
		var position := _entry_position(entry)
		if not position.is_finite():
			return []
		var anchor := _anchor(body, coat, region, position)
		if anchor == null:
			return []
		_anchor_meta(anchor, slot, _authored_roll(slot))
		out.append(anchor)
	return out


static func _authored_roll(slot: String) -> float:
	if slot == "flank":
		return 1.0
	if slot == "shoulder":
		return 0.7
	if slot == "neck":
		return 0.2
	return 0.0


static func _entry_position(entry: Variant) -> Vector3:
	if not entry is Dictionary:
		return Vector3.INF
	var raw: Variant = (entry as Dictionary).get("position", [])
	if not raw is Array or (raw as Array).size() < 3:
		return Vector3.INF
	return Vector3(float((raw as Array)[0]), float((raw as Array)[1]),
		float((raw as Array)[2]))


static func _anchor_meta(anchor: Anchor, id: String, roll: float) -> void:
	anchor.id = id
	anchor.roll = roll


static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (2.0 * p1 + (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)


static func _catmull_tangent(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3,
		t: float) -> Vector3:
	var t2 := t * t
	return 0.5 * ((-p0 + p2) + 2.0 * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t
		+ 3.0 * (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t2)
