extends "res://mods/unfplap/tests/support/suite.gd"
## The act lock: one live act, the one serial and the event id the game stores dedupe on.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act_lock/test_lock.gd

const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")

const SERIAL_KEY := "unfplap.serial"


## The world context the game's mods autoload keeps its state in.
class FakeContext extends Node:
	var state: Dictionary = {}
	var saves := 0

	func _changed() -> void:
		saves += 1


## A world root with a context: the registry's `state()` and the facade's world root.
class FakeWorld extends Node:
	var world_context: Node = null


## The entry's factory stand-in: a call counter, the request it last saw and a fresh node per call.
class Factory extends RefCounted:
	var made := 0
	var fail := false
	var last: Variant = null

	func make(request: Variant) -> Node:
		made += 1
		last = request
		return null if fail else Node.new()


var _context: FakeContext
var _world: FakeWorld


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)


func teardown() -> void:
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	if is_instance_valid(_world):
		_world.free()


func run() -> void:
	_check_free_and_take()
	_check_one_serial_and_event_id()
	_check_stored_floor()
	_check_release_only_by_holder()
	_check_factory_failure()
	_check_factory_absent()
	_check_request_is_filled()
	if failures == 0:
		print("ACT_LOCK_PASS")
	finish()


func _request(id := "test_mare") -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.mare_id = id
	request.pose = "missionary"
	request.source = "bed_side"
	return request


func _state() -> Dictionary:
	return WORLD.mods().state("unfplap").rows


## The stored serial this lock is about to pass.
func _floor() -> int:
	var value: Variant = _state().get(SERIAL_KEY, 0)
	return int(value) if value is int or value is float else 0


## A free lock takes the first act; a second acquire is refused with no second factory call.
func _check_free_and_take() -> void:
	var factory := Factory.new()
	var lock := LOCK.new(factory.make)
	check(not lock.locked(), "a new lock is free")
	check_null(lock.active(), "a free lock has no active act")
	var act: Node = lock.acquire(_request())
	check_not_null(act, "the first acquire returns the act")
	check(lock.locked(), "the lock reports the act live")
	check_same(lock.active(), act, "active() is the act the factory made")
	check_eq(factory.made, 1, "the factory ran once")
	check_null(lock.acquire(_request()), "a second acquire is refused")
	check_eq(factory.made, 1, "a refused acquire does not call the factory")
	lock.release(act)
	act.free()


## The serial rises by one per act and the event id is the one shape the stores key on.
func _check_one_serial_and_event_id() -> void:
	var factory := Factory.new()
	var lock := LOCK.new(factory.make)
	var first := _request("rarity")
	var before := _floor()
	var act_one: Node = lock.acquire(first)
	check_eq(first.serial, before + 1, "the first act takes the next stored serial")
	check_eq(first.event_id, "intimacy_rarity_%d" % first.serial,
		"the event id names the mare and the serial")
	lock.release(act_one)
	act_one.free()
	var second := _request("rarity")
	var act_two: Node = lock.acquire(second)
	check_eq(second.serial, first.serial + 1, "the next act takes the next serial")
	check_ne(second.event_id, first.event_id, "a second act has a second event id")
	lock.release(act_two)
	act_two.free()


## A store that is ahead of this lock is the floor: no act may repeat a stored serial.
func _check_stored_floor() -> void:
	_state()[SERIAL_KEY] = 41
	var factory := Factory.new()
	var lock := LOCK.new(factory.make)
	var request := _request("applejack")
	var act: Node = lock.acquire(request)
	check_eq(request.serial, 42, "a stored serial is the floor for the next act")
	check_eq(int(_state().get(SERIAL_KEY, 0)), 42, "the store keeps the issued serial")
	check(_context.saves > 0, "the issued serial is saved")
	lock.release(act)
	act.free()
	# A store rolled back under the same lock never repeats a serial this lock already issued.
	_state()[SERIAL_KEY] = 1
	var later := _request("applejack")
	var again: Node = lock.acquire(later)
	check_eq(later.serial, 43, "the lock keeps the highest serial it issued")
	lock.release(again)
	again.free()


## Only the live act releases the lock; another node released early leaves it held.
func _check_release_only_by_holder() -> void:
	var factory := Factory.new()
	var lock := LOCK.new(factory.make)
	var act: Node = lock.acquire(_request())
	var other := Node.new()
	lock.release(other)
	check(lock.locked(), "a release from another node leaves the act live")
	check_same(lock.active(), act, "the holder is still the live act")
	lock.release(act)
	check(not lock.locked(), "the holder's release frees the lock")
	# A free lock stays free when an outsider releases again.
	lock.release(other)
	check(not lock.locked(), "releasing a free lock is harmless")
	other.free()
	act.free()


## A factory that cannot build the act leaves the lock free, so the next press can try again.
func _check_factory_failure() -> void:
	var factory := Factory.new()
	factory.fail = true
	var lock := LOCK.new(factory.make)
	check_null(lock.acquire(_request()), "a failed factory returns null")
	check(not lock.locked(), "a failed factory leaves the lock free")
	check_eq(factory.made, 1, "the failed factory was asked once")
	factory.fail = false
	var act: Node = lock.acquire(_request())
	check_not_null(act, "the next acquire after a failed factory succeeds")
	lock.release(act)
	act.free()


## A lock with no factory never takes an act.
func _check_factory_absent() -> void:
	var lock := LOCK.new(Callable())
	check_null(lock.acquire(_request()), "an unbound factory takes nothing")
	check(not lock.locked(), "an unbound factory leaves the lock free")


## The lock writes the serial and the event id onto the request the factory receives.
func _check_request_is_filled() -> void:
	var factory := Factory.new()
	var lock := LOCK.new(factory.make)
	var request := _request("fluttershy")
	var act: Node = lock.acquire(request)
	check_same(factory.last, request, "the factory receives the caller's request")
	check_eq(request.serial, _floor(), "the request carries the new serial")
	check_eq(request.event_id, "intimacy_fluttershy_%d" % request.serial,
		"the request carries the event id")
	lock.release(act)
	act.free()
