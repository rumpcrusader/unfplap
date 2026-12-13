extends Node
## Per-mare tail seat: each adult mare's hair tail moves to the game's reference dock, and the
## dock comes with it. One private controller under the tails facade; its writes stay on the hair
## link and dock, never the body mesh or rig. Originals are cached up front, so a restore returns
## the game tail and dock.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("tails/seat")
const Body := preload("res://mods/unfplap/body/body.gd")
const DOCK_FIT := preload("res://mods/unfplap/shared/dock_fit.gd")
const SKIN_TONES := preload("res://mods/unfplap/shared/skin_tones.gd")
const DOCK := preload("res://mods/unfplap/tails/dock.gd")
const ANATOMY_PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## The anatomy shell's shader is reused as a pure resource, so the cuff keeps the exact material
## parity it had when it copied the live anatomy material. The shader-folder pass moves the asset
## and this path; no anatomy node is read.
const DOCK_SHADER_PATH := "res://mods/unfplap/shaders/anatomy.gdshader"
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
	## The form revision the row's fit was resolved for. A presented revision that still matches
	## means the fit, dock and placement cannot have changed under this row.
	var revision := 0
	## The presented body's shared handle this row was fitted for; null on a legacy row.
	var handle: Body = null
	var body := "mare"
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
	## Whether the game had the dock shown before this seat took it; a restore puts this back.
	var original_visible := true
	var hips_rest := Transform3D.IDENTITY
	var anchor := Vector3.ZERO
	var cap_centre := NAN
	var fit: DOCK_FIT = null
	var tail_y := 0.0
	var tail_z := 0.0
	var dock_y := 0.0
	var dock_scale := 1.0
	var tail_tilt_deg := 0.0
	var attached := false
	var drop := 0.0
	var applied := Vector3.ZERO

	## The target seat: the reference anchor plus the row's own tail trims.
	func target(reference_anchor: Vector3) -> Vector3:
		return reference_anchor + Vector3(0.0, tail_y, tail_z)


## pony -> cached original values, target and live state.
var _rows: Dictionary[Node, SeatRow] = {}
## Last applied Dock colour.
var _dock_style := ""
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
	_prune()
	_retry_pending(delta)
	PERF.end("tail_seat_process")


## Drop a pony whose node was freed from the row and retry maps, and the stale rows that keyed it
## from the settle list. A typed dictionary cannot erase a freed object key, so the maps are
## emptied and refilled with the keys that still exist instead.
func _prune() -> void:
	var dead := false
	for key: Variant in _rows.keys():
		if not is_instance_valid(key):
			dead = true
			break
	if not dead:
		for key: Variant in _pending.keys():
			if not is_instance_valid(key):
				dead = true
				break
	if not dead:
		for row in _dirty:
			if row == null or not is_instance_valid(row.pony) or not _rows.has(row.pony) \
					or not is_same(_rows[row.pony], row):
				dead = true
				break
	if not dead:
		return
	var live_rows: Dictionary[Node, SeatRow] = {}
	for key: Variant in _rows.keys():
		if is_instance_valid(key):
			var pony := key as Node
			live_rows[pony] = _rows[pony]
	_rows.clear()
	for pony: Node in live_rows.keys():
		_rows[pony] = live_rows[pony]
	var live_pending: Dictionary[Node, Dictionary] = {}
	for key: Variant in _pending.keys():
		if is_instance_valid(key):
			var pony := key as Node
			live_pending[pony] = _pending[pony]
	_pending.clear()
	for pony: Node in live_pending.keys():
		_pending[pony] = live_pending[pony]
	for index in range(_dirty.size() - 1, -1, -1):
		var row := _dirty[index]
		if row == null or not is_instance_valid(row.pony) or not _rows.has(row.pony) \
				or not is_same(_rows[row.pony], row):
			_dirty.remove_at(index)


## Called by the tails service when the roster presents a pony. Idempotent; a later call for the
## same body re-resolves the row after a revised fit instead of adding a second one. `handle` is
## the presented body's shared handle, so a borrowed shape seats its own fit and a source-owned
## tail is left to its provider. A late hair link or dock queues a short retry instead of waiting
## for a settings pass.
func present(pony: Node, handle: Body) -> void:
	if not is_instance_valid(pony):
		_prune()
		return
	if _rows.has(pony):
		refresh_handle(pony, handle)
		return
	attach(pony, handle)


## Seat one pony for the first time. Idempotent. `handle` is the presented body's shared handle, so
## a borrowed shape seats its own fit and a source-owned tail is left to its provider. A late hair
## link or dock queues a short retry instead of waiting for a settings pass.
func attach(pony: Node, handle: Body) -> void:
	if not is_instance_valid(pony) or _rows.has(pony):
		return
	if _source_tail(handle):
		_pending.erase(pony)
		return
	if not _seat_ready(pony, handle):
		_queue_retry(pony, handle)
		return
	_pending.erase(pony)
	var row := _prepare(pony, handle)
	if row == null:
		return
	_rows[pony] = row
	pony.tree_exiting.connect(func() -> void: _forget(pony))
	if _apply_tail(row):
		_apply_dock(row)


## Release one body's seat now, for a body whose fit was dropped while it stayed put.
func release(pony: Node) -> void:
	_prune()
	if not is_instance_valid(pony):
		return
	_pending.erase(pony)
	var row: SeatRow = _rows.get(pony) as SeatRow
	if row == null:
		return
	_restore(row)
	_forget(pony)


## The same body, revised: re-resolve the row and re-seat only when the fit changed. A pass repeats
## this for every adult mare, so a matching fit and form revision is the steady-state no-op: the
## dock probe and placement chain are the expensive half and nothing can have moved them.
func refresh_handle(pony: Node, handle: Body) -> void:
	if not is_instance_valid(pony):
		_prune()
		return
	if not _bound_to(pony, handle):
		return
	var row: SeatRow = _rows.get(pony) as SeatRow
	if row == null:
		# A form that drops a source tail can become a seat on the same body; a body whose dock
		# was late gets its retry here too.
		attach(pony, handle)
		return
	row.handle = handle
	var fit_id := _fit_id(handle)
	if row.fit_id == fit_id and row.revision == handle.form().revision:
		return
	if _source_tail(handle):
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
	row.fit_id = fit_id
	row.revision = handle.form().revision
	var placement := C.char(row.id).placement_for(fit_id)
	_sync_placement(row, placement, false)


## A provider-owned tail root is not a seat row: the source applies its own placement wrapper.
static func _source_tail(handle: Body) -> bool:
	return handle != null and is_instance_valid(handle.form().tail_root)


## The fit a row resolves its placement with.
static func _fit_id(handle: Body) -> String:
	return handle.fit_id()


## Re-apply every live pony. Called on every settings edit; a changed saved exception or a
## changed placement causes a write.
func refresh_all() -> void:
	_prune()
	var dock_style := C.dock_style
	var style_changed := dock_style != _dock_style
	_dock_style = dock_style
	for pony: Node in _rows.keys():
		var row: SeatRow = _rows[pony]
		if not _seat_ready(pony, row.handle):
			_restore(row)
			_forget(pony)
			continue
		var placement := C.char(row.id).placement_for(row.fit_id)
		_sync_placement(row, placement, true)
	if style_changed:
		for pony: Node in _rows.keys():
			if is_instance_valid(pony):
				_refresh_dock(pony)


## Apply a row's saved placement. `settle` batches the dock rebuild after a slider pass; the
## handle refresh applies it at once. A dock_y-only change still needs its instance lift.
func _sync_placement(row: SeatRow, placement: Dictionary, settle: bool) -> void:
	var changed := false
	var tail_moved := false
	var dock_stale := false
	var lift_needed := false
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
				lift_needed = true
			"dock_scale":
				dock_stale = true
			_:
				# The tail moved, and the base-ring snap follows it.
				tail_moved = true
				dock_stale = true
	if not changed:
		return
	if tail_moved:
		_apply_tail(row)
	if dock_stale:
		if settle:
			_mark_dirty(row)
		else:
			_apply_dock(row)
	elif tail_moved or lift_needed:
		_apply_lift(row)


## Report every live mare's seat and the resolved placement; return a short summary.
func report_all() -> String:
	_prune()
	var lines := PackedStringArray()
	var count := 0
	var exceptions := 0
	for pony: Node in _rows.keys():
		var row: SeatRow = _rows[pony]
		if not _bound_to(pony, row.handle):
			continue
		var source := _source(row)
		var placement := C.char(row.id).placement_for(row.fit_id)
		var target := row.target(row.handle.tail().dock_reference())
		lines.append("%s anchor=(%.3f,%.3f,%.3f) target=(%.3f,%.3f,%.3f) %s applied=(%.3f,%.3f,%.3f) source=%s" % [
			row.id, row.anchor.x, row.anchor.y, row.anchor.z, target.x, target.y, target.z,
			ANATOMY_PLACEMENT.text(placement), row.applied.x, row.applied.y, row.applied.z,
			source])
		count += 1
		if source == "override":
			exceptions += 1
	if not lines.is_empty():
		L.block("TAIL SEATS", lines)
	return "tail seats: %d live, %d exceptions (see log)" % [count, exceptions]

## Restore every row and drop it, leaving the private nodes alive for a later world. Called by the
## tails facade on a world close and at shutdown.
func clear() -> void:
	_prune()
	for pony: Node in _rows.keys():
		_restore(_rows[pony])
	_rows.clear()
	_dirty.clear()
	_pending.clear()


func _exit_tree() -> void:
	clear()


## Drop a pony from the row set and from the pending settle pass. A freed pony is dropped by the
## prune instead, because erasing its key would read the dead object.
func _forget(pony: Node) -> void:
	if not is_instance_valid(pony):
		_prune()
		return
	_rows.erase(pony)
	_pending.erase(pony)
	for index in range(_dirty.size() - 1, -1, -1):
		var row := _dirty[index]
		if row != null and row.pony == pony:
			_dirty.remove_at(index)


## A presented body whose hair link or dock is not built yet: retry a few times from this Node's
## own process, so a pack that finishes the body after the tails present still seats the dock.
func _queue_retry(pony: Node, handle: Body) -> void:
	if handle == null or not _bound_to(pony, handle) or not pony.is_inside_tree():
		return
	if _pending.has(pony):
		return
	_pending[pony] = {"handle": handle, "tries": 0, "clock": 0.0}


func _retry_pending(delta: float) -> void:
	_prune()
	if _pending.is_empty():
		return
	for pony: Variant in _pending.keys():
		var node := pony as Node
		if not is_instance_valid(node):
			continue
		var record: Dictionary = _pending[node]
		var handle: Body = record.get("handle") as Body
		if handle == null or not _bound_to(node, handle):
			_pending.erase(node)
			continue
		if _rows.has(node) or _source_tail(handle):
			_pending.erase(node)
			continue
		record["clock"] = float(record.get("clock", 0.0)) + delta
		if float(record["clock"]) < SEAT_RETRY_STEP_S:
			continue
		record["clock"] = 0.0
		var tries := int(record.get("tries", 0)) + 1
		record["tries"] = tries
		if _seat_ready(node, handle):
			_pending.erase(node)
			attach(node, handle)
			continue
		if tries >= SEAT_RETRY_TRIES:
			_pending.erase(node)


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


## True when the pony has a dock the dock controls can move. The dock edits need only a dock, so
## a body without a usable hair tail still answers yes.
func can_dock(pony: Node) -> bool:
	if not is_instance_valid(pony):
		return false
	var body := Body.of(pony)
	if not _bound_to(pony, body):
		return false
	var dock := body.dock()
	return dock != null and dock.mesh != null


## Cache every value the controller needs before its first write. Null when the pony cannot be
## measured; the controller then leaves her alone.
func _prepare(pony: Node, handle: Body) -> SeatRow:
	if not _bound_to(pony, handle):
		return null
	var body := handle
	var link := body.hair_link()
	var skeleton := body.skeleton()
	var dock := body.dock()
	if link == null or skeleton == null or dock == null:
		return null
	var hips := skeleton.find_bone("pony_hips")
	var anchor := body.dock_anchor()
	if hips < 0 or not anchor.is_finite():
		return null
	# `effective_fit()` adds the game's seat shift for a seated tail; the seat delta below cancels
	# it, so the dock keeps the player's fit.
	var fit: DOCK_FIT = body.dock_fit()
	if fit == null:
		return null
	var identity := body.identity()
	var id := str(pony.get_meta("relationship_id", ""))
	if id.is_empty():
		id = str(identity.get("id"))
	var fit_id := _fit_id(handle)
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
	row.revision = handle.form().revision
	row.handle = handle
	row.body = "stallion" if bool(identity.get("stallion")) else "mare"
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
	# A far-hidden dock is still the game's shown dock: the far pass, not the body art, set that.
	row.original_visible = dock.visible or dock.has_meta(&"far_hidden")
	row.hips_rest = skeleton.get_bone_global_rest(hips)
	row.anchor = anchor
	row.cap_centre = body.tail().dock_cap_centre()
	row.fit = fit
	row.tail_y = float(placement.get("tail_y", 0.0))
	row.tail_z = float(placement.get("tail_z", 0.0))
	row.dock_y = float(placement.get("dock_y", 0.0))
	row.dock_scale = float(placement.get("dock_scale", 1.0))
	row.tail_tilt_deg = float(placement.get("tail_tilt_deg", 0.0))
	row.attached = false
	row.drop = 0.0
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


## Write the seat to the hair link; the skinned dock follows without a rebuild.
func _apply_tail(row: SeatRow) -> bool:
	var pony := row.pony
	if not _bound_to(pony, row.handle) or not pony.is_inside_tree():
		return false
	var reference_anchor := row.handle.tail().dock_reference()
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
	_move_dock(row)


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
	dock.transform = DOCK.lift_transform(body, hair, row.drop + row.dock_y)


## Queue her dock for the settle pass. A slider drag rewrites the tail every tick; the dock mesh
## is rebuilt once after the last edit.
func _mark_dirty(row: SeatRow) -> void:
	if not _dirty.has(row):
		_dirty.append(row)
	if is_instance_valid(_settle):
		_settle.start()


func _flush_dirty() -> void:
	_prune()
	var rows: Array[SeatRow] = _dirty
	_dirty = []
	for row: SeatRow in rows:
		if row == null:
			continue
		var pony: Node = row.pony
		if not is_instance_valid(pony) or not _rows.has(pony) or not is_same(_rows[pony], row):
			continue
		_apply_dock(row)


func _restore(row: SeatRow) -> void:
	if row == null:
		return
	var pony := row.pony
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		return
	var bound := _bound_to(pony, row.handle)
	var link := row.handle.hair_link() if bound else null
	if link != null and link.is_inside_tree():
		row.handle.set_hair_link_pelvis(row.original_pelvis)
		row.handle.notify_hair_link()
	row.attached = false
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
		dock.visible = row.original_visible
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
func _move_dock(row: SeatRow) -> void:
	if not _bound_to(row.pony, row.handle):
		return
	var dock := row.dock
	var delta := row.applied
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
	mesh = DOCK.snap_base(mesh, row.body)
	if mesh != null:
		_install_skin(row, mesh)


func _install_skin(row: SeatRow, mesh: ArrayMesh) -> void:
	var dock := row.dock
	var delta := row.applied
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
	var parts := DOCK.build(mesh, body, hair, drop + row.dock_y)
	if parts.is_empty():
		return
	row.attached = false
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
	# The tails service owns the dock visibility now: the game's own shown flag and the style.
	dock.visible = row.original_visible and C.dock_style != "hide"
	dock.set_surface_override_material(0, _dock_material(row))
	row.attached = true


## The dock's chosen colour. Genitals builds a copy of her coat tone so the cuff matches her genital
## skin; otherwise the game's original material is kept. The tone is computed from her identity and
## the shared skin-tone helper, never from the anatomy shell.
func _dock_material(row: SeatRow) -> Material:
	if C.dock_style == "genitals":
		var kept := row.original_material
		var shader := load(DOCK_SHADER_PATH) as Shader
		if shader == null:
			return kept
		var tones := _dock_tones(row)
		var dock := ShaderMaterial.new()
		dock.shader = shader
		# The anatomy copy these tones came from never set `coat_color`, so the dock's missing COLOR
		# left `to_coat` at 1 and the cuff rendered black. Both pairs are set here instead.
		dock.set_shader_parameter("skin_color", tones[0])
		dock.set_shader_parameter("skin_shadow", tones[1])
		dock.set_shader_parameter("coat_color", tones[0])
		dock.set_shader_parameter("coat_shadow", tones[1])
		dock.set_shader_parameter("fold_coloring", 0.0)
		dock.set_shader_parameter("contour_amount", 0.0)
		# The dock rides the hair skeleton, not the body coat line.
		dock.set_shader_parameter("line_count", 0)
		return dock
	var original := row.original_material
	return original if original != null else null


## Her skin-tone pair, from the body handle's coat fill/shade and the shared slider policy.
func _dock_tones(row: SeatRow) -> Array[Color]:
	var identity: Resource = row.handle.identity() if row.handle != null else null
	var fill: Variant = identity.get("coat_fill") if identity != null else null
	var shade: Variant = identity.get("coat_shade") if identity != null else null
	var base: Color = fill if fill is Color else Color(0.8, 0.8, 0.8)
	var dark: Color = shade if shade is Color else Color(0.68, 0.68, 0.68)
	return SKIN_TONES.of(base, dark, C.skin_tone)


## Re-apply the chosen dock material and visibility after a style change.
func _refresh_dock(pony: Node) -> void:
	if not is_instance_valid(pony) or not _rows.has(pony):
		return
	var row: SeatRow = _rows[pony]
	if not _bound_to(pony, row.handle):
		return
	var dock := row.dock
	if not is_instance_valid(dock) or dock.is_queued_for_deletion():
		return
	var mesh: Mesh = dock.mesh
	if mesh == null or mesh.get_surface_count() == 0:
		return
	dock.visible = row.original_visible and C.dock_style != "hide"
	dock.set_surface_override_material(0, _dock_material(row))


func _invalidate_far(row: SeatRow) -> void:
	if row == null or not _bound_to(row.pony, row.handle):
		return
	row.handle.forget_far_mesh()
	if row.handle.far_mesh_shown() and row.pony.is_inside_tree():
		row.handle.set_near_mesh(true)


func _source(row: SeatRow) -> String:
	if C.char(row.id).has_placement_override(row.fit_id):
		return "override"
	return "auto"


