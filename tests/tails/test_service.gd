extends "res://mods/unfplap/tests/support/suite.gd"
## The tails service lifecycle: the private seat and hide nodes, the roster's present/withdraw
## handshake, the idempotent repeat and the settings-driven hide switch. The seat's row math is
## `test_tail_seat.gd`.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/tails/test_service.gd

const TAILS := preload("res://mods/unfplap/tails/api.gd")
const TAIL_SEAT := preload("res://mods/unfplap/tails/seat.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass


class FakePony extends Node3D:
	var identity: Resource
	var hair: Node = null
	var skeleton: Skeleton3D
	var hair_skeleton: Skeleton3D
	var hair_link: Node
	var _far_mesh_shown := false


class FakeHairLink extends Node:
	var pelvis_offset := Transform3D.IDENTITY


## A pony rigged enough for the seat's readiness read but with no measurable body, so a present
## cannot build a row. `with_dock` false leaves the late-dock retry case.
func _rigged_pony(id: String, with_dock: bool) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	pony.skeleton = Skeleton3D.new()
	pony.add_child(pony.skeleton)
	pony.hair_skeleton = Skeleton3D.new()
	pony.add_child(pony.hair_skeleton)
	pony.hair_link = FakeHairLink.new()
	pony.add_child(pony.hair_link)
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	dock.mesh = BoxMesh.new() if with_dock else null
	pony.add_child(dock)
	root.add_child(pony)
	return pony


func run() -> void:
	var tails: TAILS = TAILS.new()
	root.add_child(tails)
	check(tails.get("_seat") is TAIL_SEAT, "the service owns its private seat")
	check(tails.get("_visibility") is Node, "the service owns its private hide node")

	var pony := _rigged_pony("tails_service_mare", true)
	var handle := BODY_HANDLE.for_id("tails_service_mare", pony)
	check(tails.can_seat(pony), "a rigged pony can take a seat")
	check(tails.can_dock(pony), "a rigged pony with a dock answers the dock controls")
	tails.present(handle, pony)
	var seat := tails.get("_seat") as TAIL_SEAT
	var rows: Dictionary = seat.get("_rows")
	check(not rows.has(pony), "a body with no measurable mount gets no row")
	check(tails.report().begins_with("tail seats: 0 live"),
		"the report counts no rows before the body exists")

	# A body whose dock arrives after the roster presented it keeps a short retry instead.
	var late := _rigged_pony("tails_late_mare", false)
	var late_handle := BODY_HANDLE.for_id("tails_late_mare", late)
	var pending: Dictionary = seat.get("_pending")
	tails.present(late_handle, late)
	check(pending.has(late), "a late dock queues the seat retry")
	tails.present(late_handle, late)
	check(pending.size() == 1, "a repeated present never queues a second retry")
	tails.refresh_for(late)
	check(pending.has(late), "refreshing an unseated pony leaves its retry alone")

	tails.withdraw(late)
	check(not pending.has(late), "withdraw drops the retry")
	tails.withdraw(late)
	check(not tails.can_seat(null), "a null pony is not seatable")

	var before := C.debug_hide_tails
	C._set_value("debug_hide_tails", true)
	tails.refresh_all()
	check(bool((tails.get("_visibility") as Node).get("_on")),
		"refresh_all pushes the hide switch on")
	C._set_value("debug_hide_tails", before)
	tails.refresh_all()
	check(not bool((tails.get("_visibility") as Node).get("_on")),
		"refresh_all pushes the hide switch off again")

	tails.on_world(null)
	tails.on_world_closed()
	tails.shutdown()
	check(tails.get("_seat") == null and tails.get("_visibility") == null,
		"shutdown drops the private service handles")
	root.remove_child(tails)
	tails.free()
	for node: Node in [pony, late]:
		root.remove_child(node)
		node.free()
	finish()
