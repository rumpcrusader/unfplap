extends "res://mods/unfplap/shared/service.gd"
## TAILS -- world service. The one owner of tail seating and dock visibility: it follows the
## roster's adult mares, not the anatomy feature, so showing or hiding her anatomy never changes the
## seat. The private seat and hide nodes do the per-pony work; this facade is the roster's lifecycle
## handle and the debug placement editor's typed port.
##
## Tail and dock settings still live in the anatomy config block; this service reads them at use.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CHANGE := preload("res://mods/unfplap/shared/config_change.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const SEAT := preload("res://mods/unfplap/tails/seat.gd")
const VISIBILITY := preload("res://mods/unfplap/tails/visibility.gd")

## The private per-mare seat: cached originals, placement, retries and the settle timer.
var _seat: SEAT
## The private debug hide switch: the tail-bone collapse while `debug_hide_tails` is on.
var _visibility: VISIBILITY


func _ready() -> void:
	_seat = SEAT.new()
	_seat.name = "UnfplapTailSeat"
	add_child(_seat)
	_visibility = VISIBILITY.new()
	_visibility.name = "UnfplapTailVisibility"
	add_child(_visibility)
	CHANGE.on_changed(Callable(self, "refresh_all"))


## Ask for one adult mare's tail seat. The first call seats her; a later call for the same body
## re-resolves her row after a form revision, so the roster can repeat it every pass. The pony
## node is the seat's own working surface; the handle supplies the typed body reads. A body
## without a hair tail or dock is left alone and retried briefly by the seat itself.
func present(body: Body, pony: Node3D) -> void:
	if _seat == null or body == null or not is_instance_valid(pony):
		return
	_seat.present(pony, body)


## Release one pony's seat and give back the game's tail and dock. Idempotent: a pony with no row
## and a freed pony are both ignored, so the roster may withdraw any body that stopped being adult.
func withdraw(pony: Node) -> void:
	if _seat != null:
		_seat.release(pony)


## Re-read the saved placement, dock style and hide switch for every live pony. A settings edit,
## a world enter and a debug placement edit all land here.
func refresh_all() -> void:
	if _seat != null:
		_seat.refresh_all()
	if _visibility != null:
		_visibility.set_enabled(C.debug_hide_tails)


## Re-apply one pony's saved placement and dock look now. A pony the seat does not track is
## ignored; the next `present()` seats her.
func refresh_for(pony: Node) -> void:
	if _seat != null:
		_seat.refresh_for(pony)


## True when her tail and dock can take a seat: the two skeletons, her hair link, and a dock the
## game built.
func can_seat(pony: Node) -> bool:
	return _seat != null and _seat.can_seat(pony)


## True when her body has a dock the dock placement controls can move, even if the tail itself
## cannot be seated.
func can_dock(pony: Node) -> bool:
	return _seat != null and _seat.can_dock(pony)


## The debug Show report: every live row's anchor, target and applied placement, written to the
## log, plus the one-line summary the placement editor shows.
func report() -> String:
	return _seat.report_all() if _seat != null else ""


## A world enter: the roster has no rows yet, but the saved hide switch still has to reach the
## private visibility node before any pony appears.
func on_world(_host: Node) -> void:
	refresh_all()


## A world close: the ponies belonged to that world, so every seat is restored and dropped.
func on_world_closed() -> void:
	if _seat != null:
		_seat.clear()
	if _visibility != null:
		_visibility.set_enabled(false)


## The process exit: leave the config notification, restore the remaining seats and release the
## private handles with this facade.
func shutdown() -> void:
	CHANGE.off_changed(Callable(self, "refresh_all"))
	if _seat != null:
		_seat.clear()
		_seat = null
	if _visibility != null:
		_visibility.set_enabled(false)
		_visibility = null
