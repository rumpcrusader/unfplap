extends "res://mods/unfplap/tests/support/suite.gd"
## The world facade's bed contract: the mattress and rest a body resolves to, who
## occupies it, and the managed rest release.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/world/test_world_bed.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_world_fixture.gd")


class FakeSeat extends Node3D:
	var free_for_pony: Variant = null

	func free_for(pony: Variant) -> bool:
		return pony == free_for_pony


## A couch rest: the seats, the guest entry and the partner one seat reads.
class FakeCouch extends Node3D:
	var seats: Array = []
	var _mare_fits := false
	var _cooldowns := {}
	var _guest := {}
	var _ponies := {}
	var invites: Array = []
	var finishes := 0
	var releases: Array = []

	func pony_transform(seat: Node3D) -> Transform3D:
		return Transform3D(Basis.IDENTITY, seat.global_position)

	func open() -> bool:
		return true

	func invite(pony: Node3D, seat: Node3D) -> bool:
		invites.append([pony, seat])
		return true

	func approach(_seat: Node3D) -> Vector3:
		return Vector3(2.0, 0.0, 0.0)

	func partner(seat: Node) -> Variant:
		return seats[0] if seat != seats[0] else null

	func rest_word() -> String:
		return "bed"

	func _finish_guest() -> void:
		finishes += 1

	func _release_pony(id: int, _force: bool) -> void:
		releases.append(id)


## The stock bed rest: the fit, guest and sleeper rows the bed consumers gate on.
class FakeRest extends Node:
	var _bed: Variant = null
	var _mare_fits := false
	var _guest := {}
	var _sleeper: Variant = null
	var _front := Vector3.ONE
	var _exit: Variant = null
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1

	func accept(_pony: Node3D) -> bool:
		return _mare_fits

	func _willing(_pony: Node3D) -> bool:
		return true

	func eligible(_pony: Node3D) -> bool:
		return _mare_fits

	func _front_for(_pony: Node3D) -> Vector3:
		return _front


## The pony seating system: one entry per pony and the release the shared rest release takes.
class FakeSeating extends Node:
	var _users := {}
	var released: Array = []
	var phase_calls := 0
	var reported_phase := ""

	func phase(actor: Node) -> String:
		phase_calls += 1
		if not reported_phase.is_empty():
			return reported_phase
		var entry: Variant = _users.get(actor.get_instance_id())
		return str((entry as Dictionary).get("phase", "")) if entry is Dictionary else ""

	func _release(entry: Dictionary) -> void:
		released.append(entry.get("id"))


## Her carry rest: the doze the game tracks while Anon holds her, and the sleep it can reach.
class FakeCradleRest extends Node:
	var drowse := 0.0
	var asleep := false


## A pony whose sleep state the shared rest release reads.
class FakeSleeper extends Node3D:
	var sleeping := false


func run() -> void:
	_check_real_bed()
	_check_bed_occupancy()
	_check_player_beside_bed()
	_check_bed_view()
	_check_release_rest()
	await _check_bed_under()
	if failures == 0:
		print("WORLD_BED_PASS")
	finish()


func _check_real_bed() -> void:
	var bed := Node3D.new()
	bed.set_meta("mattress_top", 0.6)
	root.add_child(bed)
	var support := Node3D.new()
	bed.add_child(support)
	check(WORLD.real_bed(support) == bed, "a mattress ancestor is the bed")
	var rest_support := Node3D.new()
	rest_support.set_meta("shared_rest_support", true)
	bed.add_child(rest_support)
	check(WORLD.real_bed(rest_support) == bed, "a shared rest support resolves to its parent")
	var soft := Node3D.new()
	soft.set_meta("soft_support", true)
	root.add_child(soft)
	check(WORLD.real_bed(soft) == soft, "a soft support is its own bed")
	var floor := Node3D.new()
	root.add_child(floor)
	check(WORLD.real_bed(floor) == null, "a plain node is no bed")
	bed.queue_free()
	soft.queue_free()
	floor.queue_free()


func _check_bed_occupancy() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	var bed := Node3D.new()
	bed.set_meta("mattress_top", 0.6)
	root.add_child(bed)
	var target := FIXTURE.FakeMare.new()
	var neighbour := FIXTURE.FakeMare.new()
	neighbour.requested = "lie_down"
	root.add_child(target)
	root.add_child(neighbour)
	game.mares = [target, neighbour]
	neighbour.global_position = bed.to_global(Vector3(0.0, 0.6, 0.0))
	WORLD.bind_world(game)
	check(WORLD.bed_occupied(bed, target), "a lying mare on the mattress top occupies it")
	check(not WORLD.bed_occupied(bed, neighbour), "the target never occupies its own bed")
	neighbour.requested = "stand"
	check(not WORLD.bed_occupied(bed, target), "a standing mare does not occupy the bed")
	neighbour.requested = "lie_down"
	neighbour.global_position = bed.to_global(Vector3(3.0, 0.6, 0.0))
	check(not WORLD.bed_occupied(bed, target), "a mare across the room does not occupy it")
	neighbour.global_position = bed.to_global(Vector3(0.0, 1.8, 0.0))
	check(not WORLD.bed_occupied(bed, target), "a mare a storey up does not occupy it")
	game.queue_free()
	bed.queue_free()
	target.queue_free()
	neighbour.queue_free()
	WORLD.unbind()


func _check_player_beside_bed() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	var bed := Node3D.new()
	root.add_child(bed)
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	WORLD.bind_player(player)
	check(WORLD.player_beside_bed(bed), "a standing Anon is beside the bed")
	var seat := FakeSeat.new()
	bed.add_child(seat)
	player.seat = seat
	check(WORLD.player_beside_bed(bed), "a seat on the bed is beside it")
	var elsewhere := FakeSeat.new()
	root.add_child(elsewhere)
	player.seat = elsewhere
	check(not WORLD.player_beside_bed(bed), "a seat elsewhere is not beside it")
	player.queue_free()
	bed.queue_free()
	elsewhere.queue_free()
	game.queue_free()
	WORLD.unbind()


## The bed view: the couch, rest and seating members behind the facade's cached handle, the typed
## zero on an absent node, and the cache dropped by a bind.
func _check_bed_view() -> void:
	WORLD.unbind()
	var bed := FakeCouch.new()
	root.add_child(bed)
	var player_seat := FakeSeat.new()
	var guest_seat := FakeSeat.new()
	root.add_child(player_seat)
	root.add_child(guest_seat)
	bed.seats = [player_seat, guest_seat]
	var pony := FIXTURE.FakeBody.new()
	root.add_child(pony)

	var view := WORLD.bed(bed)
	check(view == WORLD.bed(bed), "a bed view is cached per bound node")
	var seats := view.couch_seats()
	check(seats.size() == 2 and seats[1] == guest_seat, "the view reads the couch's seats")
	check(view.couch_open(), "the view opens the couch rest")
	check(view.couch_invite(pony, guest_seat) and bed.invites.size() == 1,
		"the guest invite reaches the couch rest")
	check(view.couch_approach(guest_seat) == Vector3(2.0, 0.0, 0.0),
		"the approach point is the couch's own")
	check(view.couch_pony_transform(guest_seat).origin == guest_seat.global_position,
		"the guest transform is the couch's own")
	check(not view.fits(), "an unmeasured couch does not fit a mare")
	check(view.couch_partner(guest_seat) == player_seat, "the partner of one seat is the other")
	check(view.rest_word() == "bed", "the view reads the rest's own word")

	var rest := FakeRest.new()
	root.add_child(rest)
	rest._bed = bed
	var rest_view := WORLD.bed(rest)
	check(rest_view == WORLD.bed(rest) and rest_view != view, "the rest gets its own view")
	check(rest_view.rest_bed() == bed, "the view reads the bed a rest resolves to")
	rest_view.refresh()
	check(rest.refreshes == 1, "the refresh reaches the stock rest")
	check(not rest_view.fits() and not rest_view.has_guest() and rest_view.sleeper() == null,
		"a free rest fits nobody and holds no guest")
	check(rest_view.guest_state() == "none" and not rest_view.fallback_front().is_finite(),
		"a free rest names no guest and no fallback front")
	rest._exit = Vector3(5.0, 0.0, 1.0)
	check(rest_view.fallback_front() == Vector3(5.0, 0.0, 1.0),
		"the fallback front is the rest's own exit point")
	rest._mare_fits = true
	rest._guest = {"state": "resting"}
	rest._sleeper = pony
	check(rest_view.fits() and rest_view.has_guest() and rest_view.sleeper() == pony,
		"the view reads the rest's fit, guest row and sleeper")
	check(rest_view.front(pony) == Vector3.ONE, "the front point is the rest's own")
	check(rest_view.guest_state() == "resting", "the guest state word is read")
	rest._guest = {"actor": pony}
	check(rest_view.guest_state() == "?", "a guest row without a state answers ?")
	rest._guest = {"state": "resting"}
	check(rest_view.accepts(pony) and rest_view.willing(pony) and rest_view.eligible(pony),
		"the rest's own gates answer through the view")
	check(not rest_view.seat_free_for(player_seat, pony), "a seat held by nobody is not his")
	guest_seat.free_for_pony = pony
	check(rest_view.seat_free_for(guest_seat, pony), "the seat's own free test answers")

	check(is_equal_approx(view.surface_top([bed.global_position], 0.75), 0.75),
		"a bed with no drawn bedding answers the measured top")
	check(not view.exit_point(null, Vector3.ZERO, 1.0, 0.3).is_finite(),
		"a body in no physics space has no exit floor")
	var loose := FakeCouch.new()
	check(WORLD.bed(loose).stock_rest() == null, "a bed outside the tree has no stock rest")
	loose.free()

	check(WORLD.bed(null).couch_seats().is_empty(), "no bed has no seats")
	check(not WORLD.bed(null).couch_open(), "no bed opens nothing")
	check(WORLD.bed(null).rest_word() == "" and WORLD.bed(null).rest_bed() == null,
		"no node resolves to no bed")
	check(WORLD.bed(null).guest_state() == "none" and not WORLD.bed(null).fallback_front().is_finite(),
		"no rest has no guest or fallback front")
	check(not WORLD.bed(null).fits() and not WORLD.bed(null).has_guest()
		and WORLD.bed(null).sleeper() == null, "no rest fits nobody and holds no guest")
	check(not WORLD.bed(null).accepts(pony) and not WORLD.bed(null).willing(pony)
		and not WORLD.bed(null).eligible(pony), "no rest accepts no pony")
	check(not WORLD.bed(null).couch_pony_transform(null).origin.is_finite(),
		"no couch answers an infinite guest transform")
	check(not WORLD.bed(null).front(pony).is_finite(), "no rest answers no front point")
	check(WORLD.bed(null).stock_rest() == null, "no bed has no stock rest")

	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	check(WORLD.bed(bed) != view, "a bind drops the cached bed views")
	check(WORLD.bed(bed) == WORLD.bed(bed), "the new bind caches its own bed view")
	WORLD.unbind()

	bed.queue_free()
	rest.queue_free()
	player_seat.queue_free()
	guest_seat.queue_free()
	pony.queue_free()
	game.queue_free()


## The managed-rest release: seating first, then the guest, then the occupant list; a sleeping body
## and a seat she is still walking to refuse it; nothing to release is a true answer.
func _check_release_rest() -> void:
	WORLD.unbind()
	var pony := FakeSleeper.new()
	root.add_child(pony)
	var seating := FakeSeating.new()
	seating.add_to_group("pony_seating")
	root.add_child(seating)
	var couch := FakeCouch.new()
	couch.add_to_group("couches")
	root.add_child(couch)
	var id := pony.get_instance_id()
	check(WORLD.release_rest(pony), "a pony in no rest has nothing to release")
	check(WORLD.release_rest(null), "a missing pony has nothing to release")
	pony.sleeping = true
	check(not WORLD.release_rest(pony), "a sleeping pony keeps her rest")
	pony.sleeping = false
	var rest := FakeCradleRest.new()
	rest.name = "CradleRest"
	rest.asleep = true
	pony.add_child(rest)
	check(not WORLD.release_rest(pony), "a pony asleep in his arms keeps her rest")
	rest.asleep = false
	seating._users[id] = {"phase": "climbing", "id": 7}
	check(not WORLD.release_rest(pony), "a climbing pony keeps her seat")
	seating._users[id]["phase"] = "approach"
	check(not WORLD.release_rest(pony), "a pony still walking to the seat keeps it")
	seating._users[id]["phase"] = "seated"
	seating.reported_phase = "climbing"
	check(not WORLD.release_rest(pony), "the public seating phase decides a climb")
	seating.reported_phase = ""
	seating._users.clear()
	var other := FakeSleeper.new()
	root.add_child(other)
	couch._guest = {"actor": other}
	check(WORLD.release_rest(pony), "another pony's guest row is not hers to end")
	check_eq(couch.finishes, 0, "another pony's guest stay is untouched")
	couch._guest = {"actor": pony}
	seating._users[id] = {"phase": "seated", "id": 7}
	check(WORLD.release_rest(pony), "a seated guest is released")
	check_eq(seating.released, [7], "the seating entry goes first")
	check(couch.finishes == 1, "the couch guest stay ends next")
	check_empty(couch.releases, "the occupant list is untouched once the guest ended")
	check(seating.phase_calls >= 5, "the release reads the seating system's public phase")
	couch._guest = {}
	couch._ponies[id] = {}
	check(WORLD.release_rest(pony), "a couch occupant is released")
	check_eq(couch.releases, [id], "the occupant release names her id")
	couch._ponies.clear()
	seating._users.clear()
	check(WORLD.release_rest(pony), "a cleared couch has nothing left to release")
	other.free()
	pony.remove_child(rest)
	rest.free()
	couch.queue_free()
	seating.queue_free()
	pony.queue_free()


## The one read that needs a live physics space: a mattress probe under a resting body.
func _check_bed_under() -> void:
	var bed := Node3D.new()
	bed.name = "FakeBed"
	bed.set_meta("mattress_top", 0.6)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 0.2, 4.0)
	shape.shape = box
	body.add_child(shape)
	bed.add_child(body)
	root.add_child(bed)
	bed.global_position = Vector3(0.0, 0.5, 0.0)
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	var game := FIXTURE.BareGame.new()
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	await physics_frame
	await physics_frame
	var found := WORLD.bed_under(Vector3(0.0, 0.6, 0.0))
	check(found == bed, "the probe under a body finds the bed")
	check(WORLD.bed_under(Vector3(40.0, 0.6, 0.0)) == null, "the probe under nothing finds no bed")
	var camera := Camera3D.new()
	player.add_child(camera)
	player.camera = camera
	camera.position = Vector3(0.0, 1.5, 3.0)
	var carried := FIXTURE.FakeBody.new()
	root.add_child(carried)
	carried.global_position = Vector3(0.0, 1.2, 0.0)
	check(WORLD.bed_for_cradle(carried) == bed,
		"a carried pony over the mattress finds the bed under her")
	carried.global_position = Vector3(5.0, 1.2, 0.0)
	camera.rotation.x = -0.5
	check(WORLD.bed_for_cradle(carried) == bed,
		"a carried pony a step away finds the bed his eye points at")
	camera.rotation.x = 0.5
	check(WORLD.bed_for_cradle(carried) == null,
		"an eye lifted off the bed finds no cradle bed")
	carried.free()
	bed.queue_free()
	player.queue_free()
	game.free()
	WORLD.unbind()
