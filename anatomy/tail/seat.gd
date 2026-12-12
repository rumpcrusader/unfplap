extends Node
## Per-mare tail seat: each adult mare's hair tail moves to the game's reference dock, and the
## dock comes with it. One controller under the anatomy facade; it never touches the body,
## skeleton, mane or act systems.
## Originals are cached up front, so a restore returns the game tail and dock.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const Body := preload("res://mods/unfplap/body/body.gd")
const IDENTITY := preload("res://mods/unfplap/anatomy/identity.gd")
const DOCK_FIT := preload("res://mods/unfplap/shared/dock_fit.gd")
const DOCK_SEAT := preload("res://mods/unfplap/anatomy/tail/dock_seat.gd")
const DOCK_ATTACH := preload("res://mods/unfplap/anatomy/tail/dock_attach.gd")
const ANATOMY_PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("anatomy/tail/seat")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

const REFERENCE_PATH := "res://world/characters/hybrid_mare/dock_tail_mounts.json"
## The reference's cap sits just below and in front of the body's own tail root. This fallback is
## the current game relation; the JSON reference wins whenever it is available.
const FALLBACK_TAIL_OFFSET := Vector3(0.0, -0.0044, -0.0235)
## Settle delay before the one dock rebuild a placement edit needs: only the base-ring snap does.
const DOCK_SETTLE_S := 0.12
## A freshly presented body's hair link and dock can arrive a few frames after the body. The seat
## retries for this window instead of waiting for the next settings or roster pass.
const SEAT_RETRY_STEP_S := 0.2
const SEAT_RETRY_TRIES := 15
## The per-mare placement keys and their defaults, compared in `refresh_all()`.
const PLACEMENT_KEYS := [["tail_y", 0.0], ["tail_z", 0.0], ["dock_y", 0.0],
	["dock_scale", 1.0], ["tail_tilt_deg", 0.0]]

## One mare's seat: the measured anchor and cap, the cached originals and the live placement.
class SeatRow:
	var pony: Node
	var id := ""
	var fit_id := ""
	## The presented body's shared handle this row was fitted for; null on a legacy row.
	var handle: Body = null
	var body := "mare"
	var link: Node
	var dock: MeshInstance3D
	var body_sk: Skeleton3D
	var hair_sk: Skeleton3D
	var original_pelvis := Transform3D.IDENTITY
	var original_dock: Mesh
	var original_skin: Skin
	var original_material: Material
	var original_parent: Node
	var original_transform := Transform3D.IDENTITY
	var original_skeleton := NodePath()
	var hips_rest := Transform3D.IDENTITY
	var anchor := Vector3.ZERO
	var cap_centre := NAN
	var fit: DOCK_FIT = null
	var tail_y := 0.0
	var tail_z := 0.0
	var dock_y := 0.0
	var dock_scale := 1.0
	var tail_tilt_deg := 0.0
	var seated := false
	var attached := false
	var drop := 0.0
	var builds := 0
	var applied := Vector3.ZERO

	## The target seat: the reference anchor plus the row's own tail trims.
	func target(reference_anchor: Vector3) -> Vector3:
		return reference_anchor + Vector3(0.0, tail_y, tail_z)


## pony -> cached original values, target and live state.
var _rows: Dictionary[Node, SeatRow] = {}
## Last applied Dock colour.
var _dock_style := ""
static var _reference := Vector3.INF
static var _reference_loaded := false
var _perf_window := 0.0
## Rows whose dock mesh is stale after a placement edit; rebuilt when the settle timer fires.
var _dirty: Array[SeatRow] = []
## Pending seat retries: pony -> {handle, tries, clock}.
var _pending: Dictionary[Node, Dictionary] = {}
var _settle: Timer


func _ready() -> void:
	_settle = Timer.new()
	_settle.name = "UnfplapTailSeatSettle"
	_settle.one_shot = true
	_settle.wait_time = DOCK_SETTLE_S
	_settle.timeout.connect(_flush_dirty)
	add_child(_settle)


func _process(delta: float) -> void:
	PERF.begin("tail_seat_process")
	_retry_pending(delta)
	if PERF.logging:
		_perf_window += delta
		if _perf_window >= 1.0:
			_perf_window = 0.0
			_log_perf()
	else:
		_perf_window = 0.0
	PERF.end("tail_seat_process")


## The game's exact reference anchor, in body mesh space. Falls back to the body tail root.
func reference(body: Body = null) -> Vector3:
	if not _reference_loaded:
		_reference_loaded = true
		if FileAccess.file_exists(REFERENCE_PATH):
			var parsed: Variant = JSON.parse_string(
				FileAccess.get_file_as_string(REFERENCE_PATH))
			if parsed is Dictionary:
				var value: Variant = (parsed as Dictionary).get("reference")
				if value is Array and (value as Array).size() == 3:
					var point := Vector3(float(value[0]), float(value[1]), float(value[2]))
					if point.is_finite():
						_reference = point
	if _reference.is_finite():
		return _reference
	var skeleton := body.skeleton() if body != null else null
	if skeleton != null:
		var bone := skeleton.find_bone("pony_tail_01")
		if bone >= 0:
			return skeleton.get_bone_global_rest(bone).origin + FALLBACK_TAIL_OFFSET
	return Vector3.INF


## Vertical centre of the pinned hair tail cap in body bind space, or NAN when unmeasurable.
## The dock's cuff sits here, which puts the visible band under the tail base.
func _tail_cap_centre(body: Body) -> float:
	if body == null:
		return NAN
	var identity := body.identity()
	var hair_node := body.hair()
	if identity == null or not is_instance_valid(hair_node):
		return NAN
	var body_mesh := body.body_mesh()
	var tail := hair_node.find_child(
		str(identity.get("hair_prefix")) + "DevkitTail", true, false) as MeshInstance3D
	if not is_instance_valid(body_mesh) or not is_instance_valid(tail):
		return NAN
	var transform: Transform3D = _bind_for(body_mesh, "pony_hips").affine_inverse() \
		* body.hair_link_pelvis() * _bind_for(tail, "mPelvis")
	var low := INF
	var high := -INF
	var count := 0
	for surface in tail.mesh.get_surface_count():
		var vertices: PackedVector3Array = tail.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for i: int in tail.mesh.get_meta("pinned_" + str(surface), PackedInt32Array()):
			var y: float = (transform * vertices[i]).y
			low = minf(low, y)
			high = maxf(high, y)
			count += 1
	return (low + high) * 0.5 if count > 0 else NAN


## A skinned mesh's skeleton path, including a hidden rig mesh that lends its skeleton while
## parked (`hybrid_mare.set_rig_parking`). Mirrors `dock_tail_mount.bind_for`.
static func _bind_for(mesh: MeshInstance3D, bone_name: String) -> Transform3D:
	var sk: Skeleton3D = mesh.get_node(mesh.get_meta(&"parked_skeleton", mesh.skeleton)) \
		as Skeleton3D
	for i in mesh.skin.get_bind_count():
		var bone := sk.find_bone(mesh.skin.get_bind_name(i))
		if bone < 0:
			bone = mesh.skin.get_bind_bone(i)
		if sk.get_bone_name(bone) == bone_name:
			return mesh.skin.get_bind_pose(i)
	return Transform3D.IDENTITY


## Called by the anatomy service when a pony is ready. Idempotent. `handle` is the presented body's
## shared handle, so a borrowed shape seats its own fit and a source-owned tail is left to its
## provider. A late hair link or dock queues a short retry instead of waiting for a settings pass.
func attach(pony: Node, handle: Body = null) -> void:
	if not is_instance_valid(pony) or _rows.has(pony):
		return
	if _source_tail(handle):
		_pending.erase(pony)
		return
	if not _seat_ready(pony, handle):
		_queue_retry(pony, handle)
		return
	_pending.erase(pony)
	PERF.begin("tail_attach")
	var row := _prepare(pony, handle)
	if row == null:
		PERF.end("tail_attach")
		return
	_rows[pony] = row
	pony.tree_exiting.connect(func() -> void: _forget(pony))
	_apply(row)
	PERF.end("tail_attach")
	L.debug("%s anchor=(%.3f,%.3f,%.3f) delta=(%.3f,%.3f,%.3f)", [
		row.id, row.anchor.x, row.anchor.y, row.anchor.z,
		row.applied.x, row.applied.y, row.applied.z])


## Release one body's seat now, for a body whose fit was dropped while it stayed put.
func release(pony: Node) -> void:
	_pending.erase(pony)
	if not is_instance_valid(pony):
		return
	var row: SeatRow = _rows.get(pony) as SeatRow
	if row == null:
		return
	_restore(row)
	_forget(pony)


## The same body, revised: re-resolve the row and re-seat only when the fit changed.
func refresh_handle(pony: Node, handle: Body) -> void:
	if not _bound_to(pony, handle):
		return
	var row: SeatRow = _rows.get(pony) as SeatRow
	if row == null:
		# A form that drops a source tail can become a seat on the same body; a body whose dock
		# was late gets its retry here too.
		attach(pony, handle)
		return
	if _source_tail(handle):
		if _seated(row):
			_restore(row)
		_forget(pony)
		return
	# A same-body form revision can swap the drawn body, and with it the game dock. Rebuild the
	# row from the new dock instead of writing the old mesh through a retargeted handle.
	var dock := handle.dock()
	if not is_same(row.dock, dock):
		_restore(row)
		_forget(pony)
		attach(pony, handle)
		return
	var fit_id := _fit_id(pony, handle)
	row.handle = handle
	row.fit_id = fit_id
	if not _seated(row):
		return
	var placement := C.char(row.id).placement_for(fit_id)
	var tail_moved := false
	var dock_stale := false
	for pair: Array in PLACEMENT_KEYS:
		var key := str(pair[0])
		var value := float(placement.get(key, float(pair[1])))
		if is_equal_approx(value, _row_value(row, key)):
			continue
		_set_row_value(row, key, value)
		match key:
			"dock_y":
				pass
			"dock_scale":
				dock_stale = true
			_:
				tail_moved = true
				dock_stale = true
	if tail_moved:
		_apply_tail(row)
	if dock_stale:
		_apply_dock(row)
	elif tail_moved:
		_apply_lift(row)


## A provider-owned tail root is not a seat row: the source applies its own placement wrapper.
static func _source_tail(handle: Body) -> bool:
	return handle != null and is_instance_valid(handle.form().tail_root)


## The fit a row resolves its placement with. A null form is a legacy direct attach and falls
## back to the body-fit mirror.
static func _fit_id(pony: Node, handle: Body) -> String:
	if handle != null:
		return handle.fit_id()
	return IDENTITY.body_fit_id(pony)


## Re-apply every live pony. Called on every settings edit; a changed saved exception or a
## changed placement causes a write.
func refresh_all() -> void:
	var dock_style := C.dock_style
	var style_changed := dock_style != _dock_style
	_dock_style = dock_style
	var checked := 0
	var rebuilt := 0
	for pony: Node in _rows.keys():
		if not is_instance_valid(pony):
			_forget(pony)
			continue
		var row: SeatRow = _rows[pony]
		if not _seat_ready(pony, row.handle):
			if _seated(row):
				_restore(row)
			_forget(pony)
			continue
		checked += 1
		var placement := C.char(row.id).placement_for(row.fit_id)
		var changed := false
		var tail_moved := false
		var dock_stale := false
		for pair: Array in PLACEMENT_KEYS:
			var key := str(pair[0])
			var value := float(placement.get(key, float(pair[1])))
			if is_equal_approx(value, _row_value(row, key)):
				continue
			_set_row_value(row, key, value)
			changed = true
			match key:
				"dock_y":
					# No rebuild: the offset rides the instance transform after skinning.
					pass
				"dock_scale":
					dock_stale = true
				_:
					# The tail moved, and the base-ring snap follows it.
					tail_moved = true
					dock_stale = true
		if not changed:
			continue
		if tail_moved:
			_apply_tail(row)
		if dock_stale:
			_mark_dirty(row)
		else:
			_apply_lift(row)
		rebuilt += 1
	if PERF.logging and rebuilt > 0:
		L.debug("perf refresh checked=%d rebuilt=%d", [checked, rebuilt])
	if style_changed:
		for pony: Node in _rows.keys():
			if is_instance_valid(pony):
				refresh_dock_color(pony)

## Log every live mare's seat and the resolved placement; return a short summary.
func report_all() -> String:
	var lines := PackedStringArray()
	var count := 0
	var exceptions := 0
	for pony: Node in _rows.keys():
		if not is_instance_valid(pony):
			_forget(pony)
			continue
		var row: SeatRow = _rows[pony]
		if not _seated(row) or not _bound_to(pony, row.handle):
			continue
		var source := _source(row)
		var placement := C.char(row.id).placement_for(row.fit_id)
		var target := row.target(reference(row.handle))
		lines.append("%s anchor=(%.3f,%.3f,%.3f) target=(%.3f,%.3f,%.3f) %s applied=(%.3f,%.3f,%.3f) source=%s" % [
			row.id, row.anchor.x, row.anchor.y, row.anchor.z, target.x, target.y, target.z,
			ANATOMY_PLACEMENT.text(placement), row.applied.x, row.applied.y, row.applied.z,
			source])
		count += 1
		if source == "override":
			exceptions += 1
	if not lines.is_empty():
		var base := C.char("default").placement
		L.debug("seats default %s\n\t%s", [ANATOMY_PLACEMENT.text(base),
			"\n\t".join(lines)])
	return "tail seats: %d live, %d exceptions (see log)" % [count, exceptions]

func _exit_tree() -> void:
	for pony: Node in _rows.keys():
		if is_instance_valid(pony):
			_restore(_rows[pony])
	_rows.clear()
	_dirty.clear()


## The live seat row for a pony, or null. The placement suite reads it.
func row(pony: Node) -> SeatRow:
	return _rows.get(pony) as SeatRow


## Docks waiting for the settle rebuild.
func pending_rebuilds() -> int:
	return _dirty.size()


## True for a measured row.
func _seated(row: SeatRow) -> bool:
	return row != null and row.seated


## Drop a pony from the row set and from the pending settle pass.
func _forget(pony: Node) -> void:
	_rows.erase(pony)
	_pending.erase(pony)
	for index in range(_dirty.size() - 1, -1, -1):
		var row := _dirty[index]
		if row != null and row.pony == pony:
			_dirty.remove_at(index)


## A presented body whose hair link or dock is not built yet: retry a few times from this Node's
## own process, so a pack that finishes the body after the anatomy present still seats the dock.
func _queue_retry(pony: Node, handle: Body) -> void:
	if handle == null or not _bound_to(pony, handle) or not pony.is_inside_tree():
		return
	if _pending.has(pony):
		return
	_pending[pony] = {"handle": handle, "tries": 0, "clock": 0.0}


func _retry_pending(delta: float) -> void:
	if _pending.is_empty():
		return
	for pony: Variant in _pending.keys():
		var record: Dictionary = _pending[pony]
		var node := pony as Node
		var handle: Body = record.get("handle") as Body
		if not is_instance_valid(node) or handle == null or not _bound_to(node, handle):
			_pending.erase(pony)
			continue
		if _rows.has(node) or _source_tail(handle):
			_pending.erase(pony)
			continue
		record["clock"] = float(record.get("clock", 0.0)) + delta
		if float(record["clock"]) < SEAT_RETRY_STEP_S:
			continue
		record["clock"] = 0.0
		var tries := int(record.get("tries", 0)) + 1
		record["tries"] = tries
		if _seat_ready(node, handle):
			_pending.erase(pony)
			attach(node, handle)
			continue
		if tries >= SEAT_RETRY_TRIES:
			_pending.erase(pony)


func _seat_ready(pony: Node, body: Body) -> bool:
	if not _bound_to(pony, body):
		return false
	if body.hair_skeleton() == null or body.skeleton() == null:
		return false
	if not body.hair_link_ready():
		return false
	var dock := body.dock()
	return dock != null and dock.mesh != null


## True when this handle is the body the row's pony presents. A retargeted handle must never let
## an old row write its cached pelvis, dock or far state through the new body.
static func _bound_to(pony: Node, body: Body) -> bool:
	if body == null or not is_instance_valid(pony):
		return false
	var node := pony as Node3D
	return node != null and body.presented_is(node)


## True when the tail/dock placement can ever move this pony.
func can_seat(pony: Node) -> bool:
	return is_instance_valid(pony) and _seat_ready(pony, Body.of(pony))


## True when the pony has a dock the dock controls can move.
func can_dock(pony: Node) -> bool:
	return can_seat(pony)


## Cache every value the controller needs before its first write. Null when the pony cannot be
## measured; the controller then leaves her alone.
func _prepare(pony: Node, handle: Body = null) -> SeatRow:
	if not _bound_to(pony, handle):
		return null
	var body := handle
	var link := body.hair_link()
	var skeleton := body.skeleton()
	var dock := body.dock()
	if link == null or skeleton == null or dock == null:
		L.debug("no body anchor for %s", [pony.name])
		return null
	var hips := skeleton.find_bone("pony_hips")
	var anchor := body.dock_anchor()
	if hips < 0 or not anchor.is_finite():
		L.debug("no anchor for %s", [pony.name])
		return null
	# `effective_fit()` adds the game's seat shift for a seated tail; the seat delta below cancels
	# it, so the dock keeps the player's fit.
	var fit: DOCK_FIT = body.dock_fit()
	if fit == null:
		L.debug("no dock fit for %s", [pony.name])
		return null
	var identity := body.identity()
	var id := str(pony.get_meta("relationship_id", ""))
	if id.is_empty():
		id = str(identity.get("id"))
	var fit_id := _fit_id(pony, handle)
	var placement := C.char(id).placement_for(fit_id)
	var hair := body.hair_skeleton()
	var original_skin: Skin = dock.skin
	# Far ponies' docks may be parked with an empty skeleton path and the real one in
	# `parked_skeleton`; cache the resolved path so the restore always puts it back.
	var original_skeleton: NodePath = dock.skeleton
	if original_skeleton.is_empty() and dock.has_meta(&"parked_skeleton"):
		original_skeleton = dock.get_meta(&"parked_skeleton")
	var row := SeatRow.new()
	row.pony = pony
	row.id = id
	row.fit_id = fit_id
	row.handle = handle
	row.body = "stallion" if bool(identity.get("stallion")) else "mare"
	row.link = link
	row.dock = dock
	row.body_sk = skeleton
	row.hair_sk = hair
	row.original_pelvis = body.hair_link_pelvis()
	row.original_dock = dock.mesh
	row.original_skin = original_skin
	row.original_material = dock.get_surface_override_material(0)
	row.original_parent = dock.get_parent()
	row.original_transform = dock.transform
	row.original_skeleton = original_skeleton
	row.hips_rest = skeleton.get_bone_global_rest(hips)
	row.anchor = anchor
	row.cap_centre = _tail_cap_centre(body)
	row.fit = fit
	row.tail_y = float(placement.get("tail_y", 0.0))
	row.tail_z = float(placement.get("tail_z", 0.0))
	row.dock_y = float(placement.get("dock_y", 0.0))
	row.dock_scale = float(placement.get("dock_scale", 1.0))
	row.tail_tilt_deg = float(placement.get("tail_tilt_deg", 0.0))
	row.seated = true
	row.attached = false
	row.drop = 0.0
	row.builds = 0
	row.applied = Vector3.ZERO
	return row


static func _row_value(row: SeatRow, key: String) -> float:
	match key:
		"tail_y":
			return row.tail_y
		"tail_z":
			return row.tail_z
		"dock_y":
			return row.dock_y
		"dock_scale":
			return row.dock_scale
		"tail_tilt_deg":
			return row.tail_tilt_deg
	return 0.0


static func _set_row_value(row: SeatRow, key: String, value: float) -> void:
	match key:
		"tail_y":
			row.tail_y = value
		"tail_z":
			row.tail_z = value
		"dock_y":
			row.dock_y = value
		"dock_scale":
			row.dock_scale = value
		"tail_tilt_deg":
			row.tail_tilt_deg = value


## Seat her and build the dock: the attach path and a settled placement edit.
func _apply(row: SeatRow) -> void:
	if not _apply_tail(row):
		return
	_apply_dock(row)


## Write the seat to the hair link; the skinned dock follows without a rebuild.
func _apply_tail(row: SeatRow) -> bool:
	var pony := row.pony
	if not _bound_to(pony, row.handle) or not pony.is_inside_tree():
		return false
	var reference_anchor := reference(row.handle)
	if not reference_anchor.is_finite():
		return false
	var target := row.target(reference_anchor)
	var delta := target - row.anchor
	var link := row.handle.hair_link()
	if link == null or not link.is_inside_tree():
		return false
	var next := row.original_pelvis
	next.origin += row.hips_rest.basis.inverse() * delta
	var tilt := deg_to_rad(row.tail_tilt_deg)
	if absf(tilt) > 0.000001:
		next.basis = Basis(Vector3.BACK, tilt) * next.basis
	row.handle.set_hair_link_pelvis(next)
	row.handle.notify_hair_link()
	row.applied = delta
	_invalidate_far(row)
	return true


## Rebuild the dock mesh for the current fit and seat delta. Expensive: attach and one pass per
## settled placement edit only.
func _apply_dock(row: SeatRow) -> void:
	var pony := row.pony
	if not _bound_to(pony, row.handle) or not pony.is_inside_tree():
		return
	_move_dock(row, row.applied)


## The dock offset is a post-skin lift on the instance transform, so a `dock_y` edit needs no
## mesh rebuild.
func _apply_lift(row: SeatRow) -> void:
	if not row.attached:
		return
	var dock := row.dock
	var hair := row.hair_sk
	var body := row.body_sk
	if not is_instance_valid(dock) or not is_instance_valid(hair) or not is_instance_valid(body):
		return
	dock.transform = DOCK_ATTACH.lift_transform(body, hair, row.drop + row.dock_y)


## Queue her dock for the settle pass. A slider drag rewrites the tail every tick; the dock mesh
## is rebuilt once after the last edit.
func _mark_dirty(row: SeatRow) -> void:
	if not _dirty.has(row):
		_dirty.append(row)
	if is_instance_valid(_settle):
		_settle.start()


func _flush_dirty() -> void:
	var rows: Array[SeatRow] = _dirty
	_dirty = []
	for row: SeatRow in rows:
		if row == null:
			continue
		var pony: Node = row.pony
		if not is_instance_valid(pony) or not _rows.has(pony) or not is_same(_rows[pony], row):
			continue
		if not row.seated:
			continue
		_apply_dock(row)


func _restore(row: SeatRow) -> void:
	if not _seated(row):
		return
	var pony := row.pony
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		return
	var bound := _bound_to(pony, row.handle)
	var link := row.handle.hair_link() if bound else null
	if link != null and link.is_inside_tree():
		row.handle.set_hair_link_pelvis(row.original_pelvis)
		row.handle.notify_hair_link()
	_clear_skin(row)
	var dock := row.dock
	if is_instance_valid(dock):
		# Same relative-path hazard as the skin install: detach first, then move the node.
		dock.skeleton = NodePath()
		dock.skin = null
		var original_parent := row.original_parent
		if is_instance_valid(original_parent) and dock.get_parent() != original_parent:
			var current: Node = dock.get_parent()
			if is_instance_valid(current):
				current.remove_child(dock)
			original_parent.add_child(dock)
		# The dock is watched by the game's rig parking; a stale parked path would make the next
		# unpark restore our hair binding instead of the body one.
		dock.remove_meta(&"parked_skeleton")
		dock.mesh = row.original_dock
		dock.skin = row.original_skin
		dock.skeleton = row.original_skeleton
		dock.transform = row.original_transform
		# Back under the body model; re-hide if the pony is far, so the far-end restore takes it too.
		if bound and row.handle.far_mesh_shown() and dock.visible:
			dock.set_meta(&"far_hidden", true)
			dock.visible = false
		dock.set_surface_override_material(0, row.original_material)
	row.applied = Vector3.ZERO
	row.drop = 0.0
	_invalidate_far(row)


## Place the dock in its fitted position and install the hair-bound two-bone skin.
## The fit is captured before the first write, so repeated nudges rebuild from the original.
func _move_dock(row: SeatRow, delta: Vector3) -> void:
	if not _bound_to(row.pony, row.handle):
		return
	var dock := row.dock
	if not is_instance_valid(dock):
		return
	var fit: Dictionary = row.fit.data.duplicate(true)
	var dock_scale := maxf(row.dock_scale, 0.05)
	if not is_equal_approx(dock_scale, 1.0):
		fit["scale"] = float(fit.get("scale", 1.0)) * dock_scale
	var position: Variant = fit.get("position")
	if not position is Array or (position as Array).size() != 3:
		return
	fit["position"] = [
		float(position[0]) + delta.x,
		float(position[1]) + delta.y,
		float(position[2]) + delta.z,
	]
	var nudged := DOCK_FIT.new()
	nudged.data = fit
	var fitted: ArrayMesh = row.handle.dock_fitted_mesh(nudged)
	var mesh: ArrayMesh = row.handle.dock_reach(fitted)
	if mesh == null:
		return
	mesh = DOCK_SEAT.snap_base(mesh, row.body)
	if mesh != null:
		_install_skin(row, mesh, delta)


func _install_skin(row: SeatRow, mesh: ArrayMesh, delta: Vector3) -> void:
	var dock := row.dock
	var hair := row.hair_sk
	var body := row.body_sk
	if not is_instance_valid(dock) or not is_instance_valid(hair) or not is_instance_valid(body):
		return
	# Seat the dock's outer opening on the tail cap's centre line. `mesh` is already moved by the
	# seat delta, so subtract that delta before comparing it with the cap measured in the mare's
	# own pre-seat frame. The Anatomy Dock offset trims it from there.
	var top := mesh.get_aabb().end.y - delta.y
	var drop := row.cap_centre - top
	if not is_finite(drop):
		drop = 0.0
	# The lift is cached so a later `dock_y` edit can rewrite the instance transform alone.
	row.drop = drop
	var parts := DOCK_ATTACH.build(mesh, body, hair, drop + row.dock_y)
	if parts.is_empty():
		return
	_clear_skin(row)
	# Drop the old binding before the node moves: `skeleton` is a relative path, and an old skin
	# must not resolve against the new parent while the node is re-entering the tree.
	dock.skeleton = NodePath()
	dock.skin = null
	# The hair-bound skin must live under the hair skeleton: the far bake would remap it onto body
	# bones, and under the hair the far-mesh pass hides the cuff with it.
	var parent: Node = dock.get_parent()
	if parent != hair:
		if is_instance_valid(parent):
			parent.remove_child(dock)
		hair.add_child(dock)
	var placement: Transform3D = parts.get("transform")
	var skinned: ArrayMesh = parts.get("mesh")
	var skin: Skin = parts.get("skin")
	dock.remove_meta(&"parked_skeleton")
	dock.transform = placement
	dock.mesh = skinned
	# Set the skin while the skeleton path is empty, then resolve it once: setting the path with
	# no skin would make Godot register a temporary rest skin for the whole hair rig.
	dock.skin = skin
	dock.skeleton = dock.get_path_to(hair)
	# The dock left the body model, so the far-mesh pass cannot undo the mark it set: hand it back.
	if dock.has_meta(&"far_hidden"):
		dock.remove_meta(&"far_hidden")
		dock.visible = C.dock_style != "hide"
	dock.set_surface_override_material(0, _dock_material(row))
	row.attached = true
	row.builds += 1


## The dock's chosen colour. Genitals uses a copy of the live anatomy material, recoloured so the
## cuff matches her genital skin tone; otherwise the game's original coat material is kept.
func _dock_material(row: SeatRow) -> Material:
	if C.dock_style == "genitals":
		var pony := row.pony
		if _bound_to(pony, row.handle):
			var skeleton := row.handle.skeleton()
			if skeleton != null:
				var anatomy := skeleton.find_child(
					"UnfplapAnatomy", true, false) as MeshInstance3D
				if is_instance_valid(anatomy) and not anatomy.is_queued_for_deletion():
					var base := anatomy.get_active_material(0)
					if base is ShaderMaterial:
						# The anatomy material is shared with the vulva and never sets `coat_color`, so the dock
						# needs a copy: without one its missing COLOR leaves `to_coat` at 1 and the cuff renders
						# black.
						var dock := (base as ShaderMaterial).duplicate() as ShaderMaterial
						var skin: Variant = base.get_shader_parameter("skin_color")
						var shadow: Variant = base.get_shader_parameter("skin_shadow")
						if skin is Color:
							dock.set_shader_parameter("coat_color", skin)
						if shadow is Color:
							dock.set_shader_parameter("coat_shadow", shadow)
						dock.set_shader_parameter("fold_coloring", 0.0)
						dock.set_shader_parameter("contour_amount", 0.0)
						# The dock rides the hair skeleton, not the body coat line.
						dock.set_shader_parameter("line_count", 0)
						return dock
	var original := row.original_material
	return original if original != null else null


## Re-apply the chosen dock material after the anatomy attaches, changes or detaches.
func refresh_dock_color(pony: Node) -> void:
	if not is_instance_valid(pony) or not _rows.has(pony):
		return
	var row: SeatRow = _rows[pony]
	if not _seated(row) or not _bound_to(pony, row.handle):
		return
	var dock := row.dock
	if not is_instance_valid(dock) or dock.is_queued_for_deletion():
		return
	var mesh: Mesh = dock.mesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	dock.set_surface_override_material(0, _dock_material(row))


## The dock is a real skinned mesh, so there is no follower to free; a rebuild overwrites it.
func _clear_skin(row: SeatRow) -> void:
	row.attached = false


func _invalidate_far(row: SeatRow) -> void:
	if row == null or not _bound_to(row.pony, row.handle):
		return
	row.handle.forget_far_mesh()
	if row.handle.far_mesh_shown() and row.pony.is_inside_tree():
		row.handle.set_near_mesh(true)


func _log_perf() -> void:
	var seats := 0
	var skinned := 0
	var builds := 0
	for pony: Node in _rows.keys():
		if not is_instance_valid(pony):
			continue
		var row: SeatRow = _rows[pony]
		if not _seated(row):
			continue
		seats += 1
		if row.attached:
			skinned += 1
		builds += row.builds
		row.builds = 0
	L.debug("perf seats=%d skinned=%d builds=%d/s", [seats, skinned, builds])


func _source(row: SeatRow) -> String:
	if C.char(row.id).has_placement_override(row.fit_id):
		return "override"
	return "auto"


