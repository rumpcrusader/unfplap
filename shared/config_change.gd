extends RefCounted
## The config change notification: one real signal, emitted once per edit. A listener re-reads what
## it caches; order is connection order, and a freed listener is dropped by the signal itself.
##
## It sits here because shared modules cannot import services, and the log sink subscribes too.
## The two wrapper functions keep the frozen log sink's own call shape.

class Signals extends RefCounted:
	signal updated

static var _signals := Signals.new()
static var updated: Signal = _signals.updated


## Join the config notification; a repeated callable still counts once.
static func on_changed(cb: Callable) -> void:
	if not cb.is_valid() or updated.is_connected(cb):
		return
	updated.connect(cb)


## Leave the config notification. A callable that is not registered is ignored.
static func off_changed(cb: Callable) -> void:
	if cb.is_valid() and updated.is_connected(cb):
		updated.disconnect(cb)


## Every live listener, in connection order. One emission, so the engine's own rules apply: a
## freed target is dropped, a disconnect during the pass is honoured, and a one-shot or an
## awaited connection behaves as the caller asked.
static func notify() -> void:
	_signals.updated.emit()


## How many listeners are connected.
static func listener_count() -> int:
	return updated.get_connections().size()
