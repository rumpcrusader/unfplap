extends "res://mods/unfplap/tests/support/suite.gd"
## The optional VR part and the two Act callbacks that feed it: the part builds only for a rig with
## an avatar, a headset camera and a rig origin and releases every handle it took; the Act's
## forward axis is her flattened facing; the hip depth scores the act's meter while the live states
## own it and presents nothing.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/act/test_vr.gd

const STUB_POSES := preload("res://mods/unfplap/tests/support/fakes/stub_poses.gd")
const ACT := preload("res://mods/unfplap/act/node.gd")
const VR := preload("res://mods/unfplap/act/vr.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const LOCK := preload("res://mods/unfplap/act_lock/api.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const HISTORY := preload("res://mods/unfplap/history/api.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

const MARE_ID := "vr_mare"


## The roster's two predicates and the live body the forward axis reads.
class StubMares extends MARES:
	var current: Node3D = null

	func _init() -> void:
		pass

	func act_ready(_id: String) -> bool:
		return true

	func reconciled(_handle: BODY) -> bool:
		return true


## A state that only answers its name, for the Act callbacks that read it.
class NamedState extends T.State:
	var label := ""

	func _init(value: String) -> void:
		label = value

	func name() -> String:
		return label

	func enter(_act: T.Act, _parts: T.Parts) -> void:
		pass

	func present(_dt: float, _act: T.Act, _parts: T.Parts) -> void:
		pass

	func update(_dt: float, _act: T.Act, _parts: T.Parts) -> T.State:
		return null

	func exit(_act: T.Act, _parts: T.Parts) -> void:
		pass


## The HUD calls the start makes; a suite has no canvas.
class StubHud extends HUD:
	func _init() -> void:
		pass

	func hint(_text: String, _key_label: String) -> void:
		pass

	func toast(_text: String, _seconds := 4.0) -> void:
		pass

	func act_inventory(_hidden: bool) -> void:
		pass

	func hide_prompt() -> void:
		pass

	func card(_facts: Variant) -> void:
		pass

	func hide_act() -> void:
		pass

	func hide_all() -> void:
		pass


## The dialogue reads and writes the start makes without a director.
class StubDialogue extends DIALOGUE:
	func _init() -> void:
		pass

	func reset(_now: float, _gap: float) -> void:
		pass

	func prepare_vocal(_pony_id: String) -> void:
		pass

	func last_spoken_at() -> float:
		return 0.0

	func end_act(_event_id: String, _keep_speaking := true) -> void:
		pass

	func history_note(_pony_id: String) -> String:
		return ""


## History's one write; a start that never reaches the afterglow writes nothing.
class StubHistory extends HISTORY:
	func _init() -> void:
		pass

	func commit_summary(_summary: Types.ActSummary) -> void:
		pass


## The entry's factory stand-in: it builds the Act with the lock the request came through.
class Harness extends RefCounted:
	var lock: LOCK
	var mares: MARES
	var history: HISTORY
	var hud: HUD
	var dialogue: DIALOGUE
	var poses := STUB_POSES.new()

	func build(request: Types.ActStartRequest) -> Node:
		return ACT.new(request, lock, mares, history, hud, dialogue, null, null, null, poses)


class FakeWorld extends Node:
	var world_context: Node = null


class FakeContext extends Node:
	var state: Dictionary = {}


## The avatar's hip target, the one member the VR part reads off the body.
class FakeAvatar extends Node3D:
	var _hip_target: Node3D = null


var _world: FakeWorld
var _context: FakeContext
var _player: Node3D
var _mare: Node3D
var _harness: Harness
var _mares: StubMares
var _hud: StubHud
var _dialogue: StubDialogue
var _history: StubHistory
var _lock: LOCK


func before() -> void:
	_context = FakeContext.new()
	_world = FakeWorld.new()
	_world.world_context = _context
	_world.add_child(_context)
	root.add_child(_world)
	_player = Node3D.new()
	root.add_child(_player)
	_mare = Node3D.new()
	root.add_child(_mare)
	_mares = StubMares.new()
	_mares.current = _mare
	_hud = StubHud.new()
	_dialogue = StubDialogue.new()
	_history = StubHistory.new()
	_harness = Harness.new()
	_harness.mares = _mares
	_harness.history = _history
	_harness.hud = _hud
	_harness.dialogue = _dialogue
	_lock = LOCK.new(_harness.build)
	_harness.lock = _lock
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", _world)
	WORLD.bind_world(_world)
	WORLD.bind_player(_player)


func teardown() -> void:
	# The suite's own factory cycle: the lock holds a Callable into the harness and the harness
	# holds the lock.
	if is_instance_valid(_harness.poses):
		_harness.poses.free()
	_harness.lock = null
	_lock._act_factory = Callable()
	WORLD.unbind()
	var mods: Node = root.get_node_or_null("Mods")
	if mods != null:
		mods.set("game", null)
	for node: Node in [_mare, _player, _world, _mares, _hud, _dialogue, _history]:
		if is_instance_valid(node):
			if node.is_inside_tree():
				root.remove_child(node)
			node.free()


func run() -> void:
	_check_attach()
	_check_desktop_no_part()
	_check_forward()
	_check_depth()
	if failures == 0:
		print("ACT_VR_PASS")
	finish()


## The optional part is a typed context handle: a desktop act builds none, and the release route
## leaves the handle null.
func _check_desktop_no_part() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	check_null(act._vr, "a desktop act builds no VR part")
	act._release_vr()
	check_null(act._vr, "the release keeps an absent VR handle null")
	_drop_act(act)


## The part builds only when the player's XR view carries the three scene pieces it drives, and
## its release drops every one of them.
func _check_attach() -> void:
	check(VR.attach(null) == null, "no player builds no VR part")
	var bare := Node3D.new()
	root.add_child(bare)
	check(VR.attach(PLAYER_BODY.new(bare)) == null, "a player with no avatar builds no VR part")
	var avatar_only := Node3D.new()
	root.add_child(avatar_only)
	var body := Node3D.new()
	body.name = "AnonBody"
	avatar_only.add_child(body)
	check(VR.attach(PLAYER_BODY.new(avatar_only)) == null,
		"an avatar with no headset camera builds no VR part")
	var rig := _rig()
	var player := PLAYER_BODY.new(rig)
	var part: VR = VR.attach(player)
	check(part != null, "a player with avatar, camera and origin builds the VR part")
	if part != null:
		check_same(part.rig_view, player.xr(), "the part keeps the player's XR rig view")
		check_not_null(part.camera, "the part resolves the headset camera")
		check_not_null(part.origin, "the part resolves the rig origin")
		check_same(part.hip_target, rig.get_node("AnonBody/_hip_target"),
			"the part takes the avatar's hip target")
		part.bind(Callable(), Callable(), Callable(), Callable(), Callable(), Callable(),
			Callable())
		part.update()
		check(not part.y_held, "a rig with no controllers holds no button")
		part.exit()
		check(part.rig_view == null, "exit drops the XR rig view")
		check(part.camera == null, "exit drops the camera")
		check(part.origin == null, "exit drops the rig origin")
		check(part.hip_target == null, "exit drops the hip target")
	rig.free()
	bare.free()
	avatar_only.free()


## Her flattened facing is the axis, and a missing body falls back to the world's forward.
func _check_forward() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	_mare.rotation_degrees = Vector3(40.0, -90.0, 0.0)
	var forward: Vector3 = act._vr_forward()
	check_approx(forward.y, 0.0, "the axis lies on the floor")
	check_approx(forward.length(), 1.0, "the axis is normalized")
	check_approx(forward.x, 1.0, "the axis follows her facing, not the world")
	check_approx(forward.z, 0.0, "a pitched body does not tilt the axis")
	var body := data.mare
	data.mare = null
	check(act._vr_forward().is_equal_approx(Vector3.FORWARD),
		"no live body falls back to the world's forward")
	data.mare = body
	_drop_act(act)


## The hip depth moves the one meter while the live states own it; the events the meter returns
## carry no presentation path here, so nothing but the meter changes.
func _check_depth() -> void:
	var act: Node = _lock.acquire(_request())
	root.add_child(act)
	var data: T.Act = act._act
	var parts: T.Parts = act._parts
	var readiness: READINESS = parts.readiness
	check_not_null(readiness, "the act builds its readiness part")
	readiness.start(MARE_ID, data.metrics)
	readiness.activate()
	var reach := readiness.reach_m()
	check(reach > 0.0, "a detached readiness still has a reach")
	act._state = NamedState.new("Start")
	act._vr_depth(0.8)
	check_approx(readiness.depth(), 0.0, "the start state scores no hip depth")
	act._state = NamedState.new("Progress")
	act._vr_depth(0.5)
	check_approx(readiness.depth(), 0.5, "the live state scores the hip depth")
	check_approx(readiness.penetration_m(), 0.5 * reach,
		"the hip share becomes the same metres a hand reaches")
	act._state = NamedState.new("Progress")
	act._vr_depth(0.75)
	check_approx(readiness.depth(), 0.75, "the climax keeps scoring the hip depth")
	act._vr_depth(0.25)
	check_approx(readiness.depth(), 0.25, "the hip depth is a placement, not a move to add")
	_drop_act(act)


func _request() -> Types.ActStartRequest:
	var request := Types.ActStartRequest.new()
	request.initiator = Types.Initiator.PLAYER
	request.mare = _mare
	request.mare_id = MARE_ID
	request.pose = CATALOG.MISSIONARY
	request.source = "bed_side"
	request.is_private = true
	return request


## A rig shaped like the live one: the avatar with its hip target, a headset camera and an origin.
func _rig() -> Node3D:
	var rig := Node3D.new()
	root.add_child(rig)
	var avatar := FakeAvatar.new()
	avatar.name = "AnonBody"
	rig.add_child(avatar)
	var hips := Node3D.new()
	hips.name = "_hip_target"
	avatar.add_child(hips)
	avatar._hip_target = hips
	var camera := XRCamera3D.new()
	camera.name = "Head"
	rig.add_child(camera)
	var origin := XROrigin3D.new()
	origin.name = "Origin"
	rig.add_child(origin)
	return rig


## Release this fixture's act through its own exit.
func _drop_act(act: Node) -> void:
	if not is_instance_valid(act):
		return
	if act.is_inside_tree():
		root.remove_child(act)
	act.free()
