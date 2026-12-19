extends "res://mods/unfplap/tests/support/suite.gd"
## The tail seat: the dock's measurable rows, the retargeted handle, the late dock retry and the
## source-owned tail root. The placement layers are `test_placement.gd`.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/tails/test_tail_seat.gd

const TAIL_SEAT := preload("res://mods/unfplap/tails/seat.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass

class FakePony extends Node3D:
	var identity: Resource
	var rig: Node
	var skeleton: Skeleton3D
	var hair: Node
	var hair_skeleton: Skeleton3D
	var hair_link: Node
	var head_width := 1.0
	var head_width_factor := 1.0


class FakeHairLink extends Node:
	var pelvis_offset := Transform3D.IDENTITY
	var updates := 0

	func _body_updated() -> void:
		updates += 1


## A seat that counts placement resolutions; the fit-stamp test needs to see the early-out.
class CountingSeat extends TAIL_SEAT:
	var synced := 0

	func _sync_placement(row: TAIL_SEAT.SeatRow, placement: Dictionary, settle: bool) -> void:
		synced += 1
		super(row, placement, settle)


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	return pony


## A pony rigged enough for the tail seat's capability check: both skeletons, a hair link and a
## dock. It has no body model, so the seat cannot measure it.
func _rigged_pony(id: String) -> FakePony:
	var pony := _pony(id)
	pony.skeleton = Skeleton3D.new()
	pony.add_child(pony.skeleton)
	pony.hair_skeleton = Skeleton3D.new()
	pony.add_child(pony.hair_skeleton)
	pony.hair_link = FakeHairLink.new()
	pony.add_child(pony.hair_link)
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	dock.mesh = BoxMesh.new()
	pony.add_child(dock)
	return pony


func run() -> void:
	_check_seat()
	_check_seat_anchor()
	_check_no_double_seat()
	_check_fit_stamp()
	_check_freed_keys()
	if failures == 0:
		print("TAILS_TAIL_SEAT_PASS")
	finish()


func _check_seat() -> void:
	# An eligible pony with no measurable body gets no seat row, but still reports as seatable.
	var seat := TAIL_SEAT.new()
	root.add_child(seat)
	var rigged := _rigged_pony("twilight_sparkle")
	root.add_child(rigged)
	seat.call("attach", rigged, BODY_HANDLE.for_id("twilight_sparkle", rigged))
	check(bool(seat.call("can_seat", rigged)), "the seat still reports the pony as seatable")
	# A retargeted handle reads the new body; an old row must not use it for its old pony.
	var transformed := _rigged_pony("seat_binding_mare")
	root.add_child(transformed)
	var binding_handle := BODY_HANDLE.for_id("seat_binding_mare", rigged)
	check(bool(seat.call("_seat_ready", rigged, binding_handle)),
		"the row's own body is seat-ready")
	BODY_HANDLE.for_id("seat_binding_mare", transformed)
	check(not bool(seat.call("_seat_ready", rigged, binding_handle)),
		"a retargeted handle is not seat-ready for the old body")
	check(bool(seat.call("_seat_ready", transformed, binding_handle)),
		"the new body answers its own seat-ready read")
	transformed.free()
	seat.call("refresh_all")
	var seat_row := TAIL_SEAT.SeatRow.new()
	seat_row.tail_y = 0.01
	seat_row.tail_z = -0.02
	check(seat_row.target(Vector3(0.1, 0.2, 0.3)).is_equal_approx(Vector3(0.1, 0.21, 0.28)),
		"the row target adds its tail trims to the reference")

	# A late form on a body with no row is a no-op; a source-owned tail root is never a row.
	var borrowed := BODY_FORM.default_form(rigged)
	borrowed.form_id = "borrowed_form"
	borrowed.fit_id = "fluttershy"
	seat.call("refresh_handle", rigged, BODY_HANDLE.for_id("late_form_mare", rigged, borrowed))
	var source_form := BODY_FORM.default_form(rigged)
	source_form.fit_id = "twilight_sparkle"
	source_form.tail_root = Node3D.new()
	seat.call("refresh_handle", rigged, BODY_HANDLE.for_id("late_form_mare", rigged, source_form))
	source_form.tail_root.free()
	seat.call("release", rigged)
	# A body whose dock arrives after the anatomy present keeps a short retry until it is ready.
	var late := _rigged_pony("late_seat_mare")
	root.add_child(late)
	var late_handle := BODY_HANDLE.for_id("late_seat_mare", late)
	var late_dock := late.get_node("OpenPonyDock") as MeshInstance3D
	var late_mesh := late_dock.mesh
	late_dock.mesh = null
	seat.set_process(false)
	seat.call("attach", late, late_handle)
	var pending: Dictionary = seat.get("_pending")
	check(pending.has(late), "a late dock queues a seat retry")
	late_dock.mesh = late_mesh
	seat.call("_retry_pending", 0.5)
	check(not pending.has(late), "the retry drains once the dock arrives")
	late.free()
	seat.set_process(true)
	rigged.free()
	seat.free()


## The anchor the game already seated her at: the reference plus the seat's own shift. The game
## measured her hair asset before seating her, so the row needs no second scan of the tail mesh.
func _check_seat_anchor() -> void:
	var seat := TAIL_SEAT.new()
	root.add_child(seat)
	seat.set_process(false)
	var pony := _rigged_pony("anchor_mare")
	root.add_child(pony)
	pony.skeleton.add_bone("pony_hips")
	var base_shift := Vector3(0.0, -0.01, -0.02)
	pony.set_meta("tail_seated", {
		"collar": 0.60, "shift": base_shift, "dock_y": 0.01, "dock_scale": 1.2})
	var handle := BODY_HANDLE.for_id("anchor_mare", pony)
	var reference := handle.tail().dock_reference()
	check(reference.is_finite(), "the game's reference collar is readable")
	var row: Variant = seat.call("_prepare", pony, handle)
	check(row != null, "a game-seated body prepares a row")
	if row != null:
		check((row as TAIL_SEAT.SeatRow).anchor.is_equal_approx(reference + base_shift),
			"the row anchors at the game's seat shift, not a new mesh scan")
		seat.call("_disconnect_visibility_watch", row)
	pony.free()
	seat.free()


## The seat overlays the game's already-seated tail: it moves the hair link from the game seat to
## the mod target once, updates the game's seat values without adding the two shifts together, and
## restores the game values on release.
func _check_no_double_seat() -> void:
	var seat := TAIL_SEAT.new()
	root.add_child(seat)
	seat.set_process(false)
	var pony := _rigged_pony("applejack")
	root.add_child(pony)
	var link := pony.hair_link as FakeHairLink
	var base_shift := Vector3(0.0, -0.01, -0.02)
	var base_pelvis := Transform3D(Basis.IDENTITY, Vector3(0.02, 0.10, 0.0))
	link.pelvis_offset = base_pelvis
	pony.set_meta("tail_seated", {
		"collar": 0.60, "shift": base_shift, "dock_y": 0.01, "dock_scale": 1.2})
	var handle := BODY_HANDLE.for_id("applejack", pony)
	var placement := C.char("applejack").placement_for("applejack")
	var reference := handle.tail().dock_reference()
	var row := TAIL_SEAT.SeatRow.new()
	row.pony = pony
	row.id = "applejack"
	row.fit_id = "applejack"
	row.revision = 0
	row.handle = handle
	row.dock = handle.dock()
	row.original_pelvis = base_pelvis
	row.original_seat = handle.dock_seat()
	row.original_dock = row.dock.mesh
	row.original_material = null
	row.original_visible = true
	row.hips_rest = Transform3D.IDENTITY
	row.anchor = reference + base_shift
	row.tail_y = float(placement.get("tail_y", 0.0))
	row.tail_z = float(placement.get("tail_z", 0.0))
	row.dock_y = float(placement.get("dock_y", 0.0))
	row.dock_scale = float(placement.get("dock_scale", 1.0))
	row.tail_tilt_deg = float(placement.get("tail_tilt_deg", 0.0))
	var target := reference + Vector3(0.0, row.tail_y, row.tail_z)
	var delta := target - row.anchor
	check(bool(seat.call("_apply_tail", row)),
		"the first tail write marks the dock mesh stale")
	var expected_pelvis := base_pelvis
	expected_pelvis.origin += row.hips_rest.basis.inverse() * delta
	check(link.pelvis_offset.is_equal_approx(expected_pelvis),
		"the tail moves once from the game's seated pose to the mod target")
	check_eq(link.updates, 1, "the hair link is notified once")
	var values: Dictionary = pony.get_meta("tail_seated")
	check((values.get("shift") as Vector3).is_equal_approx(Vector3(0.0, row.tail_y, row.tail_z)),
		"the game seat shift is the mod target, not the base and mod shifts added")
	check(near(float(values.get("collar", 0.0)), 0.60 + delta.y),
		"the game seat collar follows the tail move")
	check(near(float(values.get("dock_y", 0.0)), row.dock_y),
		"the game seat carries the mod dock height")
	check(near(float(values.get("dock_scale", 1.0)), row.dock_scale),
		"the game seat carries the mod dock scale")
	# A repeated apply is a no-op: no second hair write, no doubled offset, no stale dock.
	var settled_pelvis := link.pelvis_offset
	check(not bool(seat.call("_apply_tail", row)),
		"a repeated apply leaves the dock mesh alone")
	check_eq(link.updates, 1, "a repeated apply does not seat the tail again")
	check(link.pelvis_offset.is_equal_approx(settled_pelvis),
		"a repeated apply keeps the seated pose")
	# Releasing hands back the game's seated pose and seat values.
	seat.call("_restore", row)
	check(link.pelvis_offset.is_equal_approx(base_pelvis),
		"release restores the game's seated tail pose")
	var restored: Dictionary = pony.get_meta("tail_seated")
	check((restored.get("shift") as Vector3).is_equal_approx(base_shift),
		"release restores the game's seat shift")
	check(near(float(restored.get("collar", 0.0)), 0.60),
		"release restores the game's seat collar")
	pony.free()
	seat.free()


## An unchanged fit and form revision is the roster's steady-state no-op: the dock probe and the
## placement chain are skipped. A revised form still resolves the placement once.
func _check_fit_stamp() -> void:
	var seat := CountingSeat.new()
	root.add_child(seat)
	seat.set_process(false)
	var pony := _rigged_pony("fit_stamp_mare")
	root.add_child(pony)
	var form := BODY_FORM.default_form(pony)
	form.fit_id = "fit_stamp"
	var handle := BODY_HANDLE.for_id("fit_stamp_mare", pony, form)
	var placement := C.char("fit_stamp_mare").placement_for(form.fit_id)
	var row := TAIL_SEAT.SeatRow.new()
	row.pony = pony
	row.id = "fit_stamp_mare"
	row.fit_id = form.fit_id
	row.revision = form.revision
	row.handle = handle
	row.dock = handle.dock()
	row.tail_y = float(placement.get("tail_y", 0.0))
	row.tail_z = float(placement.get("tail_z", 0.0))
	row.dock_y = float(placement.get("dock_y", 0.0))
	row.dock_scale = float(placement.get("dock_scale", 1.0))
	row.tail_tilt_deg = float(placement.get("tail_tilt_deg", 0.0))
	var rows: Dictionary = seat.get("_rows")
	rows[pony] = row
	seat.call("refresh_handle", pony, handle)
	check_eq(seat.synced, 0, "an unchanged fit and form revision skips the placement read")
	form.revision += 1
	seat.call("refresh_handle", pony, handle)
	check_eq(seat.synced, 1, "a revised form resolves the placement once")
	check(is_same(rows.get(pony), row), "a same-dock revision keeps the row")
	pony.free()
	seat.free()


## A pony freed while still keyed in the retry map or the row map is dropped by the seat's own
## process, and a later present still queues and drains its ordinary retry.
func _check_freed_keys() -> void:
	var seat := TAIL_SEAT.new()
	root.add_child(seat)
	seat.set_process(false)

	var late := _rigged_pony("freed_late_mare")
	var late_dock := late.get_node("OpenPonyDock") as MeshInstance3D
	late_dock.mesh = null
	root.add_child(late)
	seat.call("attach", late, BODY_HANDLE.for_id("freed_late_mare", late))
	var pending: Dictionary = seat.get("_pending")
	check(pending.has(late), "the freed-key fixture queues a retry")
	late.free()
	seat.call("_process", 0.0)
	check(pending.is_empty(), "the seat's process drops a freed pending key")

	var doomed := _rigged_pony("freed_row_mare")
	root.add_child(doomed)
	var rows: Dictionary = seat.get("_rows")
	var row := TAIL_SEAT.SeatRow.new()
	row.pony = doomed
	rows[doomed] = row
	seat.call("_mark_dirty", row)
	doomed.free()
	seat.call("_process", 0.0)
	check(rows.is_empty(), "the seat's process drops a freed row key")
	check_empty(seat.get("_dirty") as Array, "the seat's process drops the freed row's settle entry")

	var fresh := _rigged_pony("freed_retry_mare")
	var fresh_dock := fresh.get_node("OpenPonyDock") as MeshInstance3D
	var fresh_mesh := fresh_dock.mesh
	fresh_dock.mesh = null
	root.add_child(fresh)
	seat.call("present", fresh, BODY_HANDLE.for_id("freed_retry_mare", fresh))
	check(pending.has(fresh), "a present after the prune queues its own retry")
	fresh_dock.mesh = fresh_mesh
	seat.call("_retry_pending", 0.5)
	check(not pending.has(fresh), "the fresh present drains once the dock arrives")
	fresh.free()
	seat.free()
