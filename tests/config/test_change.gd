extends "res://mods/unfplap/tests/support/suite.gd"
## The config change notification: one real signal, emitted once per edit. The engine's own rules
## apply, so this suite holds registration order, one place per callable, a freed listener, a
## disconnect during emission, a one-shot connection and an awaited one.
##
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/config/test_change.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")

## The order the listeners were called in, shared by every listener of one check.
var order: Array[String] = []


## One subscriber. It records its call and can leave another listener during the same pass.
class Listener extends RefCounted:
	var name := ""
	var leave := Callable()
	var _record: Array[String]

	func _init(record: Array[String], label: String) -> void:
		_record = record
		name = label

	func changed() -> void:
		_record.append(name)
		if leave.is_valid():
			leave.call()


## A subscriber that counts its calls.
class ChangeSpy extends RefCounted:
	var calls := 0

	func changed() -> void:
		calls += 1


func run() -> void:
	var base := CHANGE.listener_count()
	_check_order(base)
	_check_repeat(base)
	_check_release(base)
	_check_leave_during_pass(base)
	_check_one_shot(base)
	_check_await(base)
	_check_notification(base)
	check(CHANGE.listener_count() == base, "every listener of this suite left the list")
	if failures == 0:
		print("CONFIG_CHANGE_PASS")
	finish()


## The pass runs in registration order, so the subscribers land in the same order as the service
## list that registered them.
func _check_order(base: int) -> void:
	order.clear()
	var first := Listener.new(order, "first")
	var second := Listener.new(order, "second")
	var third := Listener.new(order, "third")
	for listener: Listener in [first, second, third]:
		CHANGE.on_changed(Callable(listener, "changed"))
	check(CHANGE.listener_count() == base + 3, "three listeners registered")
	CHANGE.notify()
	check(order == ["first", "second", "third"], "notify() emits in registration order")
	order.clear()
	CHANGE.off_changed(Callable(second, "changed"))
	check(CHANGE.listener_count() == base + 2, "leaving drops the place")
	CHANGE.notify()
	check(order == ["first", "third"], "a listener that left is not called")
	for listener: Listener in [first, third]:
		CHANGE.off_changed(Callable(listener, "changed"))


## A service subscribes once at construction even if the entry is rebuilt: the same callable keeps
## one place, and an empty callable is ignored in both directions.
func _check_repeat(base: int) -> void:
	order.clear()
	var listener := Listener.new(order, "once")
	var call := Callable(listener, "changed")
	CHANGE.on_changed(call)
	CHANGE.on_changed(call)
	check(CHANGE.listener_count() == base + 1, "the same callable registers once")
	CHANGE.notify()
	check(order == ["once"], "a twice-registered listener is called once")
	CHANGE.on_changed(Callable())
	CHANGE.off_changed(Callable())
	check(CHANGE.listener_count() == base + 1, "an empty callable is ignored")
	CHANGE.off_changed(call)
	check(CHANGE.listener_count() == base, "off_changed removes the place")


## A service that is freed without leaving is skipped and dropped by the signal itself: the freed
## node's callable is never called.
func _check_release(base: int) -> void:
	order.clear()
	var gone := Listener.new(order, "gone")
	var live := Listener.new(order, "live")
	var gone_call := Callable(gone, "changed")
	CHANGE.on_changed(gone_call)
	CHANGE.on_changed(Callable(live, "changed"))
	gone = null
	check(not gone_call.is_valid(), "the freed listener's callable is no longer valid")
	CHANGE.notify()
	check(order == ["live"], "a released listener is skipped")
	check(CHANGE.listener_count() == base + 1, "a released listener is dropped")
	CHANGE.off_changed(Callable(live, "changed"))


## A listener that leaves another one mid-pass is still called in that emission, because the signal
## emits the connections it started with; it is gone from the next one.
func _check_leave_during_pass(base: int) -> void:
	order.clear()
	var first := Listener.new(order, "first")
	var second := Listener.new(order, "second")
	var late := Listener.new(order, "late")
	# The signal holds its targets weakly, so the suite keeps them alive itself.
	var keep: Array[Listener] = [first, second, late]
	var late_call := Callable(late, "changed")
	CHANGE.on_changed(Callable(first, "changed"))
	CHANGE.on_changed(Callable(second, "changed"))
	CHANGE.on_changed(late_call)
	first.leave = func() -> void: CHANGE.off_changed(late_call)
	CHANGE.notify()
	check(order == ["first", "second", "late"],
		"a listener that leaves during the pass is still called in that emission")
	check(CHANGE.listener_count() == base + 2, "the mid-pass leave is kept")
	order.clear()
	CHANGE.notify()
	check(order == ["first", "second"], "the listener that left is gone from the next emission")
	first.leave = Callable()
	CHANGE.off_changed(Callable(first, "changed"))
	CHANGE.off_changed(Callable(second, "changed"))


## The facade aliases the same signal, so a raw connection flag reaches it unchanged.
func _check_one_shot(base: int) -> void:
	var seen := [0]
	var cb := func() -> void: seen[0] += 1
	C.updated.connect(cb, CONNECT_ONE_SHOT)
	check(CHANGE.listener_count() == base + 1, "a raw connection joins the shared signal")
	CHANGE.notify()
	CHANGE.notify()
	check(seen[0] == 1, "a one-shot listener runs once")
	check(CHANGE.listener_count() == base, "a one-shot connection leaves after its call")


## `await C.updated` resumes on the next emission, which the manual pass never did.
func _check_await(base: int) -> void:
	var seen := [false]
	var waiter := func() -> void:
		await C.updated
		seen[0] = true
	waiter.call()
	check(not seen[0], "an awaiting listener waits for an emission")
	CHANGE.notify()
	await process_frame
	check(seen[0], "an awaiting listener resumes on the emission")
	check(CHANGE.listener_count() == base, "the awaited connection is released")


## The service's own edit path reaches every subscriber once; the order itself is above.
func _check_notification(base: int) -> void:
	var first := ChangeSpy.new()
	var second := ChangeSpy.new()
	var first_call := Callable(first, "changed")
	CHANGE.on_changed(first_call)
	CHANGE.on_changed(first_call)
	CHANGE.on_changed(Callable(second, "changed"))
	check(CHANGE.listener_count() == base + 2, "a settings listener keeps one place")
	C._apply_live()
	check(first.calls == 1 and second.calls == 1, "a change notifies every subscriber once")
	CHANGE.off_changed(first_call)
	CHANGE.off_changed(Callable(second, "changed"))
	check(CHANGE.listener_count() == base, "off_changed() releases the place")
	var released := ChangeSpy.new()
	var released_call := Callable(released, "changed")
	released = null
	CHANGE.on_changed(released_call)
	check(CHANGE.listener_count() == base, "a freed callable is never registered")
	C._apply_live()
	check(CHANGE.listener_count() == base, "a settings pass leaves the list as it found it")
