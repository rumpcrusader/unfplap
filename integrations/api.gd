extends "res://mods/unfplap/shared/service.gd"
## The optional pack integrations: the two pack modules and the act-start undress hook.

const PANTYHOSE := preload("res://mods/unfplap/integrations/pantyhose.gd")
const LIVELY := preload("res://mods/unfplap/integrations/lively_manes_and_tails.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const CHANGELINGS := preload("res://mods/unfplap/integrations/changelings.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const BODY_CHANGE_SERVICE := preload("res://mods/unfplap/body_change/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")

var _anatomy: Anatomy = null
var _body_change: BODY_CHANGE_SERVICE = null
var _mares: MARES = null
var _api: Node = null
var _pantyhose: PANTYHOSE = null
var _changelings: CHANGELINGS = null


## Takes the peers the two pack modules read; the composition root is the only caller.
func wire(anatomy: Anatomy, body_change: BODY_CHANGE_SERVICE,
		mares: MARES, api: Node) -> void:
	_anatomy = anatomy
	_body_change = body_change
	_mares = mares
	_api = api
	assert(_anatomy != null and _body_change != null)
	assert(_mares != null)
	_pantyhose = PANTYHOSE.new()
	_pantyhose.name = "UnfplapPantyhose"
	_pantyhose.wire(_anatomy)
	_changelings = CHANGELINGS.new()
	_changelings.name = "UnfplapChangelings"
	_changelings.wire(_mares, _body_change, _api)


## A module built in `wire()` attaches here, wired, at the service's own attach.
func _ready() -> void:
	if is_instance_valid(_pantyhose):
		add_child(_pantyhose)
	if is_instance_valid(_changelings):
		add_child(_changelings)
	if is_instance_valid(_body_change) and is_instance_valid(_changelings):
		_body_change.register_source(_changelings)


## The garment module the body-change service binds; null before `wire()`.
func pantyhose() -> PANTYHOSE:
	return _pantyhose


## The body-change provider the service registers; null before `wire()`.
func changelings() -> CHANGELINGS:
	return _changelings


## The runtime's act start, forwarded to the module that acts on it.
func act_started(body: Body) -> void:
	if is_instance_valid(_pantyhose):
		_pantyhose.act_started(body)


func on_world(host: Node) -> void:
	LIVELY._reset_cache()
	if is_instance_valid(_pantyhose):
		_pantyhose.on_world(host)
	if is_instance_valid(_changelings):
		_changelings.on_world(host)


func on_world_closed() -> void:
	LIVELY._reset_cache()
	if is_instance_valid(_pantyhose):
		_pantyhose.on_world_closed()
	if is_instance_valid(_changelings):
		_changelings.on_world_closed()


func on_player(body: Node) -> void:
	if is_instance_valid(_pantyhose):
		_pantyhose.on_player(body)
	if is_instance_valid(_changelings):
		_changelings.on_player(body)


## The entry's teardown: the modules go in the reverse of their attach order.
func shutdown() -> void:
	if is_instance_valid(_changelings):
		if is_instance_valid(_body_change):
			_body_change.unregister_source(_changelings)
		_changelings.shutdown()
	if is_instance_valid(_pantyhose):
		_pantyhose.shutdown()
	_anatomy = null
	_body_change = null
	_mares = null
	_api = null
