extends Node
## unfplap mod entry: the ordered service list, the act factory and the one release.
##
## A service joins a broadcast by being in the list and naming the hook; the world close and the
## process exit run the same release, so a service cannot be released on one path and forgotten.

const Types := preload("res://mods/unfplap/shared/types.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const POSES := preload("res://mods/unfplap/poses/api.gd")
const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const AUDIO := preload("res://mods/unfplap/audio/api.gd")
const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const ANON_ANATOMY := preload("res://mods/unfplap/anatomy/anon/node.gd")
const PLAYER_INITIATOR := preload("res://mods/unfplap/player_initiator/node.gd")
const TAILS := preload("res://mods/unfplap/tails/api.gd")
const BODY_CHANGE := preload("res://mods/unfplap/body_change/api.gd")
const INTEGRATIONS := preload("res://mods/unfplap/integrations/api.gd")
const STOOL := preload("res://mods/unfplap/stool/api.gd")
const DEBUG := preload("res://mods/unfplap/debug/api.gd")
const API := preload("res://mods/unfplap/api.gd")
const EXTENSIONS := preload("res://mods/unfplap/extensions/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("main")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const PONY_PATH := "res://world/characters/locomotion/pony_locomotion.gd"
const SETTINGS_PAGE_PATH := "res://world/ui/settings_page.gd"
const WORLD_GROUP := "unfplap_world"
const API_NODE := "UnfplapApi"
## The files whose newest mtime identifies the build. A source file has a real mtime while a pack
## reports 0, so the ready line separates a source run from a packed build.
const PATHS: Array[String] = [
	"res://mods/unfplap/main.gd",
	"res://mods/unfplap/act/node.gd",
	"res://mods/unfplap/act/readiness/thrust.gd",
	"res://mods/unfplap/shared/preferences.gd",
	"res://mods/unfplap/dialogue/utterance.gd",
	"res://mods/unfplap/poses/defs/missionary.gd",
	"res://mods/unfplap/poses/defs/standing.gd",
]

var _services: Array[Node] = []

var hud: HUD
var dialogue: DIALOGUE
var audio: AUDIO
var poses: POSES
var history: HISTORY
var mares: MARES
var anatomy: Anatomy
var tails: TAILS
var body_change: BODY_CHANGE
var integrations: INTEGRATIONS
var stool: STOOL
var debug: DEBUG
var extensions: EXTENSIONS
## The one live act's lock and serial. A plain object, owned but not broadcast.
var act_lock: ACT_LOCK
## Cross-mod API facade.
var api: API

var _in_world := false
var _player_body: Node3D = null
var _live_act: Node = null


func prompt_note(pony: String) -> String:
	var live := _live()
	if not is_instance_valid(live) or live.mare_id() != pony:
		return ""
	return dialogue.history_note(pony)


func _ready() -> void:
	process_priority = 100
	set_process(true)
	var mods: Variant = get_node_or_null("/root/Mods")
	if mods == null:
		L.error("the Mods autoload is missing; the mod is not loading")
		set_process(false)
		return
	# Connected before the load so a saved Log, Show or Both reaches the profiler on boot; None
	# needs no delivery because the service starts off.
	C.perf_enabled.connect(PERF.perf_enabled)
	C.perf_view_enabled.connect(PERF.perf_view_enabled)
	if not C.load():
		L.error("shipped settings data is invalid; the mod is not loading")
		set_process(false)
		return
	add_to_group("pony_prompt_notes")
	C.debug_mode_changed.connect(L.set_debug)
	L.set_debug(C.debug_mode)
	PERF.bind(self)
	_build()
	log_stamp()
	mods.world_ready.connect(_on_world)
	mods.world_closed.connect(_on_world_closed)
	mods.player_ready.connect(_on_player)
	mods.on_node(PONY_PATH, _on_pony)
	mods.on_node(SETTINGS_PAGE_PATH, _on_settings_page)
	mods.on_node(HUD.CAPTION_PATH, Callable(hud, "caption_node"))
	if is_instance_valid(mods.game):
		_on_world(mods.game)
		var existing: Variant = WORLD.game_player()
		if is_instance_valid(existing):
			_on_player(existing)


## The provider form must be stored before the roster's scan creates the anatomy node. The anatomy
## node presents the identity handle itself when it is ready. The player's own pony belongs to the
## live PonyForm, never a mare.
func _on_pony(pony: Node) -> void:
	if not is_instance_valid(pony) or PLAYER_BODY.is_player_pony(pony):
		return
	body_change.notify_body_ready(pony as Node3D)


func _build() -> void:
	extensions = EXTENSIONS.new()
	hud = HUD.new()
	dialogue = DIALOGUE.new()
	audio = AUDIO.new()
	poses = POSES.new()
	history = HISTORY.new()
	anatomy = Anatomy.new(extensions)
	tails = TAILS.new()
	body_change = BODY_CHANGE.new()
	integrations = INTEGRATIONS.new()
	stool = STOOL.new()
	debug = DEBUG.new()
	api = _add_node(API.new(extensions, anatomy), API_NODE)
	act_lock = ACT_LOCK.new(_make_act)
	mares = MARES.new(act_lock, dialogue, tails, stool)
	mares.wire(audio, extensions)
	integrations.wire(anatomy, body_change, mares, api)
	stool.wire(act_lock)
	history.wire(mares)
	dialogue.wire(history)
	debug.wire(body_change, mares, act_lock, anatomy, hud, stool, dialogue, tails)
	_attach(extensions, "UnfplapExtensions")
	_attach(hud, "UnfplapHUD")
	_attach(dialogue, "UnfplapDialogue")
	_attach(audio, "UnfplapAudio")
	_attach(poses, "UnfplapPoses")
	_attach(history, "UnfplapHistory")
	_attach(anatomy, "UnfplapAnatomy")
	_attach(tails, "UnfplapTails")
	_attach(mares, "UnfplapMares")
	_attach(body_change, "UnfplapBodyChange")
	_attach(integrations, "UnfplapIntegrations")
	_attach(stool, "UnfplapStool")
	_attach(debug, "UnfplapDebug")


func _attach(service: Node, node_name: String) -> void:
	service.name = node_name
	add_child(service)
	service.add_to_group(WORLD_GROUP)
	_services.append(service)


func _add_node(service: Node, node_name: String) -> Variant:
	service.name = node_name
	add_child(service)
	return service


func _on_world(host: Node) -> void:
	WORLD.bind_world(host)
	for service: Node in _services:
		if is_instance_valid(service):
			service.on_world(host)
	_in_world = true


func _on_world_closed(_host: Node) -> void:
	_release()


func _release() -> void:
	if is_instance_valid(_live_act):
		var act := _live_act
		_live_act = null
		if api != null:
			api._unbind_act(act)
		act.free()
	_remove_player_nodes()
	for service: Node in _services:
		if is_instance_valid(service):
			service.on_world_closed()
	WORLD.unbind()
	_in_world = false


func _on_player(body: Node) -> void:
	WORLD.bind_player(body)
	_remove_player_nodes()
	_player_body = body as Node3D
	if not is_instance_valid(_player_body):
		return
	var player := PLAYER_INITIATOR.new(act_lock, mares, hud, dialogue)
	player.name = PLAYER_INITIATOR.NODE_NAME
	_player_body.add_child(player)
	for service: Node in _services:
		if is_instance_valid(service):
			service.on_player(body)


func _remove_player_nodes() -> void:
	if not is_instance_valid(_player_body):
		return
	for node_name: String in [ANON_ANATOMY.NODE_NAME, PLAYER_INITIATOR.NODE_NAME]:
		var node := _player_body.get_node_or_null(node_name)
		if node != null:
			node.queue_free()
	_player_body = null


func _make_act(request: Types.ActStartRequest) -> Node:
	var audio_act := AUDIO.ActAudio.new(audio)
	var act := ACT.new(request, act_lock, mares, history, hud, dialogue, audio_act, stool, anatomy,
		poses, extensions)
	# The successful start runs the world integrations' pack hooks (the worn-garment undress).
	act.started.connect(Callable(integrations, "act_started"))
	act.progress.connect(api._on_progress)
	act.result.connect(api._on_result)
	_live_act = act
	act.tree_exited.connect(_on_act_exited.bind(act))
	add_child(act)
	api._bind_act(act)
	return act


func _on_act_exited(act: Node) -> void:
	if api != null:
		api._unbind_act(act)
	if act == _live_act:
		_live_act = null


func _on_settings_page(page: Node) -> void:
	C.bind_page(page, Callable(debug, "build_settings_block"))


func _process(_delta: float) -> void:
	PERF.start_frame()
	if _in_world:
		var body: Variant = WORLD.player_body()
		if not is_instance_valid(_player_body) or body != _player_body:
			_on_player(body)
		hud.caption_tick(_caption_name(_live()))
	PERF.end_frame()


## The debug action wheel's one input route. The wheel answers false for an event it does not
## claim, so an unclaimed event keeps its normal path; the gate that keeps the wheel off without
## debug mode lives in the service.
func _input(event: InputEvent) -> void:
	if debug != null and debug.wheel_event(event):
		get_viewport().set_input_as_handled()


## The lock's live act, typed for the entry's own reads. The lock hands out plain Nodes because it
## stores one; the entry's factory is the only thing that fills it, so the cast is exact.
func _live() -> ACT:
	if act_lock == null:
		return null
	var live: ACT = act_lock.active()
	return live


## The HUD's caption path speaks the act's own published state name; no act is idle.
func _caption_name(live: ACT) -> String:
	if not is_instance_valid(live):
		return "IDLE"
	return str(live.state_label())


func _exit_tree() -> void:
	_release()
	_shutdown()


func _shutdown() -> void:
	_shutdown_services()
	C.shutdown()


func _shutdown_services() -> void:
	for index: int in range(_services.size() - 1, -1, -1):
		var service: Node = _services[index]
		if not is_instance_valid(service):
			continue
		service.shutdown()
		service.queue_free()
	_services.clear()


## The newest mtime in a list. Pure: the entry suite feeds values instead of files.
static func newest(mtimes: Array[int]) -> int:
	var newest := 0
	for mtime: int in mtimes:
		newest = maxi(newest, mtime)
	return newest


## The newest mtime over the source files, or 0 in a pack.
static func source_mtime() -> int:
	var mtimes: Array[int] = []
	for path: String in PATHS:
		mtimes.append(FileAccess.get_modified_time(path))
	return newest(mtimes)


## The one line the entry logs after construction.
static func log_stamp() -> void:
	if not L.enabled:
		return
	L.debug("entry ready runtime_mtime=%d", [source_mtime()])
