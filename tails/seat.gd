extends Node
## Per-mare tail placement over the game's automatic tail seat and dock. The game seats the tail
## and builds the body-skinned dock at body ready; this controller overlays the mod's placement
## rows, tail tilt and dock colour/visibility, and restores the game's seated values on release.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
static var L := preload("res://mods/unfplap/shared/log.gd").L("tails/seat")
const Body := preload("res://mods/unfplap/body/body.gd")
const SKIN_TONES := preload("res://mods/unfplap/shared/skin_tones.gd")
const ANATOMY_PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")

## The anatomy shell's shader is reused as a pure resource, so the cuff keeps the exact material
## parity it had when it copied the live anatomy material. The shader-folder pass moves the asset
## and this path; no anatomy node is read.
const DOCK_SHADER_PATH := "res://mods/unfplap/shaders/anatomy.gdshader"
## Settle delay before the one dock mesh refresh a placement edit needs.
const DOCK_SETTLE_S := 0.12
## A freshly presented body's hair link and dock can arrive a few frames after the body. The seat
## retries for this window instead of waiting for the next settings or roster pass.
const SEAT_RETRY_STEP_S := 0.2
const SEAT_RETRY_TRIES := 15
## The per-mare placement keys and their defaults, compared in `refresh_all()`.
const PLACEMENT_KEYS := [["tail_y", 0.0], ["tail_z", 0.0], ["dock_y", 0.0],
	["dock_scale", 1.0], ["tail_tilt_deg", 0.0]]

## One mare's seat: the measured anchor, the cached game state and the live placement.
class SeatRow:
	var pony: Node
	var id := ""
	var fit_id := ""
	## The form revision the row's fit was resolved for. A presented revision that still matches
	## means the fit, dock and placement cannot have changed under this row.
	var revision := 0
	## The presented body's shared handle this row was fitted for; null on a legacy row.
	var handle: Body = null
	var dock: MeshInstance3D
	var original_pelvis := Transform3D.IDENTITY
	var original_seat: Body.DockSeat = null
	var original_dock: Mesh
	var original_material: Material
	## Whether the game had the dock shown before this seat took it; a restore puts this back.
	var original_visible := true
	## The dock visibility listener that keeps a hidden style hidden across the game's far pass.
	var visibility_watch: Callable = Callable()
	var hips_rest := Transform3D.IDENTITY
	var anchor := Vector3.ZERO
	var tail_y := 0.0
	var tail_z := 0.0
	var dock_y := 0.0
	var dock_scale := 1.0
	var tail_tilt_deg := 0.0
	var attached := false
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
## Rows whose dock style became visible while the game's far pass was showing.
var _show_when_near: Array[SeatRow] = []
## Restored rows whose dock was still visible before their style was removed while the game's far
## pass was showing; their docks return to the game's visibility once the far pass ends.
var _restored_when_near: Array[SeatRow] = []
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
	_show_pending()
	PERF.end("tail_seat_process")


## Drop a pony whose node was freed from the row and retry maps, and the stale rows that keyed it
## from the settle and visibility lists. A typed dictionary cannot erase a freed object key, so
## the maps are emptied and refilled with the keys that still exist instead.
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
			if not _row_live(row):
				dead = true
				break
	if not dead:
		for row in _show_when_near:
			if not _row_live(row):
				dead = true
				break
	if not dead:
		for row in _restored_when_near:
			if not _restore_row_live(row):
				dead = true
				break
	if not dead:
		return
	var live_rows: Dictionary[Node, SeatRow] = {}
	# A freed key cannot index the typed dictionary, so walk the parallel key/value arrays.
	var row_keys: Array = _rows.keys()
	var row_values: Array = _rows.values()
	for i in row_keys.size():
		var key: Variant = row_keys[i]
		var row: SeatRow = row_values[i]
		if is_instance_valid(key):
			var pony := key as Node
			live_rows[pony] = row
		else:
			# A row whose pony is gone can outlive it through its own bound watch Callable.
			_disconnect_visibility_watch(row)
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
		if not _row_live(_dirty[index]):
			_dirty.remove_at(index)
	for index in range(_show_when_near.size() - 1, -1, -1):
		if not _row_live(_show_when_near[index]):
			_show_when_near.remove_at(index)
	for index in range(_restored_when_near.size() - 1, -1, -1):
		if not _restore_row_live(_restored_when_near[index]):
			_restored_when_near.remove_at(index)


func _row_live(row: SeatRow) -> bool:
	return row != null and is_instance_valid(row.pony) and _rows.has(row.pony) \
		and is_same(_rows[row.pony], row)


func _restore_row_live(row: SeatRow) -> bool:
	return row != null and is_instance_valid(row.pony) and is_instance_valid(row.dock) \
		and not _rows.has(row.pony)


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


## Seat one pony for the first time. Idempotent. The game has already seated her tail and built
## the dock; this overlays only the mod placement. A late hair link or dock queues a short retry
## instead of waiting for a settings pass.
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
	PERF.begin("tail_attach")
	_attach_row(pony, handle)
	PERF.end("tail_attach")


## The row build and its first write, inside the attach chunk. Early exits stay inside the callee
## so the profiler pair never spans a return.
func _attach_row(pony: Node, handle: Body) -> void:
	PERF.begin("tail_prepare")
	var row := _prepare(pony, handle)
	PERF.end("tail_prepare")
	if row == null:
		return
	_rows[pony] = row
	pony.tree_exiting.connect(func() -> void: _forget(pony))
	PERF.begin("tail_tail")
	var dock_stale := _apply_tail(row)
	PERF.end("tail_tail")
	_style_dock(row)
	row.attached = true
	# The first dock rebuild is deferred to the same settle pass a slider edit uses: it is the
	# game's full mesh build and would otherwise land on the attach frame.
	if dock_stale:
		_mark_dirty(row)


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


## Apply a row's saved placement. `settle` batches the dock mesh rebuild after a slider pass; the
## handle refresh applies it at once. A tail tilt moves only the hair pose; the dock mesh follows
## tail height/depth and the dock trims.
func _sync_placement(row: SeatRow, placement: Dictionary, settle: bool) -> void:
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
			"dock_y", "dock_scale":
				dock_stale = true
			"tail_tilt_deg":
				tail_moved = true
			_:
				tail_moved = true
				dock_stale = true
	if not changed:
		return
	if tail_moved:
		_apply_tail(row)
	elif dock_stale:
		_apply_seat_values(row)
	if dock_stale:
		if settle:
			_mark_dirty(row)
		else:
			PERF.begin("tail_dock")
			_apply_dock(row)
			PERF.end("tail_dock")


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
	_show_when_near.clear()
	for row: SeatRow in _restored_when_near:
		if row != null and is_instance_valid(row.dock):
			row.dock.visible = row.original_visible
	_restored_when_near.clear()
	_pending.clear()


func _exit_tree() -> void:
	clear()


## Drop a pony from the row set and from the pending lists. A freed pony is dropped by the prune
## instead, because erasing its key would read the dead object.
func _forget(pony: Node) -> void:
	if not is_instance_valid(pony):
		_prune()
		return
	var row: SeatRow = _rows.get(pony) as SeatRow
	if row != null:
		_disconnect_visibility_watch(row)
	_rows.erase(pony)
	_pending.erase(pony)
	_show_when_near.erase(row)
	for index in range(_dirty.size() - 1, -1, -1):
		var dirty := _dirty[index]
		if dirty != null and dirty.pony == pony:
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


## Cache every value the controller needs before its first write. Null when the game has not
## seated her tail or the seat cannot be measured; the controller then leaves her alone.
func _prepare(pony: Node, handle: Body) -> SeatRow:
	if not _bound_to(pony, handle):
		return null
	var body := handle
	var link := body.hair_link()
	var skeleton := body.skeleton()
	var dock := body.dock()
	if link == null or skeleton == null or dock == null:
		return null
	var seat := body.dock_seat()
	if not seat.seated:
		return null
	var hips := skeleton.find_bone("pony_hips")
	# The game measured her hair asset once before seating her; the seat meta carries the result,
	# so the current anchor is the reference plus that shift and needs no second mesh scan.
	var reference := body.tail().dock_reference()
	var anchor := reference + seat.shift
	if hips < 0 or not anchor.is_finite():
		return null
	var id := PONY_ID.of(pony)
	var fit_id := _fit_id(handle)
	var placement := C.char(id).placement_for(fit_id)
	var row := SeatRow.new()
	row.pony = pony
	row.id = id
	row.fit_id = fit_id
	row.revision = handle.form().revision
	row.handle = handle
	row.dock = dock
	row.original_pelvis = body.hair_link_pelvis()
	row.original_seat = seat
	row.original_dock = dock.mesh
	row.original_material = dock.get_surface_override_material(0)
	# A far-hidden dock is still the game's shown dock: the far pass, not the body art, set that.
	row.original_visible = dock.visible or handle.far_mesh_shown()
	row.hips_rest = skeleton.get_bone_global_rest(hips)
	row.anchor = anchor
	row.tail_y = float(placement.get("tail_y", 0.0))
	row.tail_z = float(placement.get("tail_z", 0.0))
	row.dock_y = float(placement.get("dock_y", 0.0))
	row.dock_scale = float(placement.get("dock_scale", 1.0))
	row.tail_tilt_deg = float(placement.get("tail_tilt_deg", 0.0))
	row.attached = false
	row.applied = Vector3.ZERO
	row.visibility_watch = Callable(self, "_on_dock_visibility").bind(row)
	if not dock.visibility_changed.is_connected(row.visibility_watch):
		dock.visibility_changed.connect(row.visibility_watch)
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


## Write the mod placement's tail pose and seat values to the game handle. The dock mesh is rebuilt
## separately from the game builder; true when that mesh is stale and needs the settle pass, which
## is only when the link moved or the seat values changed.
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
	row.applied = delta
	var moved := false
	if not row.handle.hair_link_pelvis().is_equal_approx(next):
		row.handle.set_hair_link_pelvis(next)
		row.handle.notify_hair_link()
		moved = true
	var seat_changed := _apply_seat_values(row)
	if moved:
		row.handle.refresh_lod()
	return moved or seat_changed


## Update the game's seat trims after a dock-only placement change or as part of the tail write.
func _apply_seat_values(row: SeatRow) -> bool:
	if row == null or not _bound_to(row.pony, row.handle):
		return false
	var seat := row.original_seat
	if seat == null or not seat.seated:
		return false
	var shift := Vector3(0.0, row.tail_y, row.tail_z)
	var collar := seat.collar + row.applied.y
	var current := row.handle.dock_seat()
	if current.seated and current.shift.is_equal_approx(shift) \
			and _same_float(current.collar, collar) \
			and is_equal_approx(current.dock_y, row.dock_y) \
			and is_equal_approx(current.dock_scale, row.dock_scale):
		return false
	return row.handle.set_dock_seat(shift, collar, row.dock_y, row.dock_scale)


static func _same_float(a: float, b: float) -> bool:
	return (is_nan(a) and is_nan(b)) or is_equal_approx(a, b)


## Rebuild the game dock mesh and reapply the mod's material and visibility. Expensive: attach and
## one settled placement edit only.
func _apply_dock(row: SeatRow) -> void:
	if row == null:
		return
	var pony := row.pony
	if not _bound_to(pony, row.handle) or not pony.is_inside_tree():
		return
	row.handle.refresh_dock()
	_style_dock(row)
	row.attached = true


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
		PERF.begin("tail_dock")
		_apply_dock(row)
		PERF.end("tail_dock")


func _restore(row: SeatRow) -> void:
	if row == null:
		return
	var pony := row.pony
	if not is_instance_valid(pony) or not pony.is_inside_tree():
		return
	_disconnect_visibility_watch(row)
	_show_when_near.erase(row)
	var settled_visible := row.original_visible
	var bound := _bound_to(pony, row.handle)
	var link := row.handle.hair_link() if bound else null
	if link != null and link.is_inside_tree():
		var current := row.handle.hair_link_pelvis()
		if not current.is_equal_approx(row.original_pelvis):
			row.handle.set_hair_link_pelvis(row.original_pelvis)
			row.handle.notify_hair_link()
			row.handle.refresh_lod()
	if bound and row.original_seat != null and row.original_seat.seated:
		var seat := row.original_seat
		var current_seat := row.handle.dock_seat()
		if not current_seat.seated or not current_seat.shift.is_equal_approx(seat.shift) \
				or not _same_float(current_seat.collar, seat.collar) \
				or not is_equal_approx(current_seat.dock_y, seat.dock_y) \
				or not is_equal_approx(current_seat.dock_scale, seat.dock_scale):
			row.handle.set_dock_seat(seat.shift, seat.collar, seat.dock_y, seat.dock_scale)
	row.attached = false
	var dock := row.dock
	if is_instance_valid(dock):
		dock.mesh = row.original_dock
		if row.original_dock != null and row.original_dock.get_surface_count() > 0:
			dock.set_surface_override_material(0, row.original_material)
		# Back under the body model; re-hide if the pony is far, so the far-end restore takes it too.
		if bound and row.handle.far_mesh_shown() and settled_visible:
			dock.visible = false
			if not _restored_when_near.has(row):
				_restored_when_near.append(row)
		else:
			dock.visible = settled_visible
			_restored_when_near.erase(row)
	row.applied = Vector3.ZERO


func _disconnect_visibility_watch(row: SeatRow) -> void:
	if row == null:
		return
	if row.visibility_watch.is_valid() and is_instance_valid(row.dock) \
			and row.dock.visibility_changed.is_connected(row.visibility_watch):
		row.dock.visibility_changed.disconnect(row.visibility_watch)
	# The Callable is bound to the row; clearing it breaks the row's reference to itself.
	row.visibility_watch = Callable()


## Keep a hidden dock style hidden when the game's far pass restores its own visibility.
func _on_dock_visibility(row: SeatRow) -> void:
	if row == null or not is_instance_valid(row.dock):
		return
	if C.dock_style == "hide" and row.dock.visible:
		row.dock.visible = false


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
		# The dock rides the body coat line, not the anatomy line.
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
	_style_dock(row)


func _style_dock(row: SeatRow) -> void:
	if row == null or not is_instance_valid(row.dock):
		return
	var dock := row.dock
	if dock.mesh != null and dock.mesh.get_surface_count() > 0:
		dock.set_surface_override_material(0, _dock_material(row))
	if not _dock_desired_visible(row):
		_show_when_near.erase(row)
		if dock.visible:
			dock.visible = false
		return
	if row.handle != null and row.handle.far_mesh_shown():
		if not dock.visible:
			if not _show_when_near.has(row):
				_show_when_near.append(row)
		else:
			_show_when_near.erase(row)
		return
	_show_when_near.erase(row)
	if not dock.visible:
		dock.visible = true


func _dock_desired_visible(row: SeatRow) -> bool:
	return row.original_visible and C.dock_style != "hide"


## Show a dock whose style became visible or whose seat was restored while the far pass owned the
## model's visibility, once the far mesh is gone.
func _show_pending() -> void:
	_show_pending_rows()
	_show_pending_restored()


func _show_pending_rows() -> void:
	if _show_when_near.is_empty():
		return
	for index in range(_show_when_near.size() - 1, -1, -1):
		var row: SeatRow = _show_when_near[index]
		if not _row_live(row) or not is_instance_valid(row.dock) \
				or not _bound_to(row.pony, row.handle):
			_show_when_near.remove_at(index)
			continue
		if not _dock_desired_visible(row):
			_show_when_near.remove_at(index)
			continue
		if row.handle.far_mesh_shown():
			continue
		if not row.dock.visible:
			row.dock.visible = true
		_show_when_near.remove_at(index)


func _show_pending_restored() -> void:
	if _restored_when_near.is_empty():
		return
	for index in range(_restored_when_near.size() - 1, -1, -1):
		var row: SeatRow = _restored_when_near[index]
		if not _restore_row_live(row):
			_restored_when_near.remove_at(index)
			continue
		if _bound_to(row.pony, row.handle) and row.handle.far_mesh_shown():
			continue
		if row.dock.visible != row.original_visible:
			row.dock.visible = row.original_visible
		_restored_when_near.remove_at(index)


func _source(row: SeatRow) -> String:
	if C.char(row.id).has_placement_override(row.fit_id):
		return "override"
	return "auto"
