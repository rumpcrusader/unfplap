extends "res://mods/unfplap/tests/support/suite.gd"
## The stable player handle: the rig and the visible body, the desktop avatar, the bound resolver,
## the player predicates, the rig-targeted eye/seat/control/marker writes and the rest-hand and
## hold-target passthroughs.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_player_body.gd

const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PONY_AFFECTION := preload("res://world/relationships/pony_affection.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")


## The game's affection attachment, recording the physics body it is asked to buck.
class BuckingAffection extends PONY_AFFECTION:
	var bucks := 0
	var last_target: CharacterBody3D = null

	func _ready() -> void:
		pass

	func buck(player: CharacterBody3D) -> bool:
		bucks += 1
		last_target = player
		return true


class FakeGame extends Node:
	var headset_view := false
	var inventory: Variant = null
	var save_menu: Variant = null


## Anon's visible body under the rig: it carries the desktop driver the act parks.
class FakeAvatar extends Node3D:
	var desktop_pose_driver: Node = null


## The rig the game moves, with the members the typed player writes read.
class FakeRig extends CharacterBody3D:
	var camera: Camera3D = null
	var seat: Node = null
	var form_driver: Node = null
	var mouse_sensitivity := 0.0025
	var invert_y := true
	var controls_locked := false
	var flying := false
	var wing_flight: Variant = null
	var swimming: Variant = null
	var _stand_eye := 1.7
	var _eye_height := 1.7
	var _pitch := 0.2
	var _q_held := false
	var _space_hold := 0.0
	var _rest_held := false
	var eye := 1.72
	var eye_y := NAN
	var stood_up := 0
	var couch_toggles := 0
	var motions := 0
	var sat: Array[Node3D] = []
	var knockdown: Object = null

	func eye_height() -> float:
		return eye

	func _set_eye_y(y: float) -> void:
		eye_y = y

	func force_stand_up() -> void:
		stood_up += 1

	func sit_on(seat_node: Node3D) -> bool:
		sat.append(seat_node)
		return true

	func toggle_couch_sleep() -> bool:
		couch_toggles += 1
		return true

	func reset_motion(at: Transform3D) -> void:
		motions += 1
		global_transform = at


## A hand driver: each palm write is recorded, so the passthrough is observable.
class Driver extends Node:
	var holds: Array[String] = []
	var released: Array[String] = []
	var torso := 0
	var rest_sets := 0
	var rest_clears := 0

	func set_hold_target(side: String, _frame: Transform3D, _kind := "hold") -> void:
		holds.append(side)

	func clear_hold_target(side: String) -> void:
		released.append(side)

	func hand_frame(_side: String) -> Transform3D:
		return Transform3D.IDENTITY

	func apply_torso_pose(_hip: Node3D, _facing: Basis) -> void:
		torso += 1

	func set_rest_hand_targets(_left: Node3D, _right: Node3D) -> void:
		rest_sets += 1

	func clear_rest_hand_targets(_left: Node3D, _right: Node3D) -> void:
		rest_clears += 1


## The knockdown handle the rig's body carries.
class FakeKnockdown extends Node:
	var starts := 0

	func start(_body: Node3D, _direction: Vector3) -> void:
		starts += 1


## The base desktop-interactions node: its public busy, acceptance and refusal gates.
class FakeDesktop extends Node:
	var is_busy := false
	var accepts := true
	var refusal_word := "none"

	func busy() -> bool:
		return is_busy

	func can_accept_world_action() -> bool:
		return accepts

	func refusal() -> String:
		return refusal_word


## The inventory node: held item rows and the case id the view reads.
class FakeInventory extends Node:
	var held: Dictionary = {}
	var holding_case := ""
	var case: Variant = null


## A menu panel that reports itself open to the scene's menu gate.
class FakePanel extends Node:
	var opened := false


## A rig flag whose `active` member the busy predicate reads.
class FakeActive extends RefCounted:
	var active := false


## A pony node an unclaimed form may or may not own.
class FakePony extends Node3D:
	var rig: Variant = null


## The live player form the game's own reader sees; the group is the game's.
class FakeForm extends Node:
	var form: Dictionary = {}
	var rig: Variant = null
	var clamps := 0

	func clamp_view() -> void:
		clamps += 1


var _game: FakeGame
var _rig: FakeRig
var _avatar: FakeAvatar
var _camera: Camera3D
var _space_pose: Node3D
var _rest_left: Node3D
var _rest_right: Node3D
var _driver: Driver
var _form: FakeForm
var _desktop: FakeDesktop
var _inventory: FakeInventory


func before() -> void:
	_game = FakeGame.new()
	root.add_child(_game)
	_inventory = FakeInventory.new()
	_game.add_child(_inventory)
	_game.inventory = _inventory
	_desktop = FakeDesktop.new()
	_desktop.add_to_group("desktop_interactions")
	root.add_child(_desktop)
	_rig = FakeRig.new()
	root.add_child(_rig)
	_avatar = FakeAvatar.new()
	_avatar.name = "AnonBody"
	_rig.add_child(_avatar)
	_camera = Camera3D.new()
	_rig.add_child(_camera)
	_rig.camera = _camera
	_space_pose = Node3D.new()
	_rest_left = Node3D.new()
	_rest_right = Node3D.new()
	_driver = Driver.new()
	_avatar.add_child(_driver)
	_avatar.desktop_pose_driver = _driver
	_form = FakeForm.new()
	root.add_child(_form)
	WORLD.bind_world(_game)
	WORLD.bind_player(_rig)


func teardown() -> void:
	WORLD.unbind()
	if is_instance_valid(_form):
		_form.free()
	for node: Node in [_space_pose, _rest_left, _rest_right, _rig, _desktop, _game]:
		if is_instance_valid(node):
			root.remove_child(node)
			node.free()


func run() -> void:
	_check_bind()
	_check_buck_target()
	_check_avatar_views()
	_check_attachments()
	_check_camera()
	_check_player_view()
	_check_controls()
	_check_busy_reason()
	_check_eye_line()
	_check_knockdown()
	_check_pose_and_hand_targets()
	_check_seat_and_markers()
	_check_rig_writes()
	_check_presentation_lease()
	_check_bound()
	if failures == 0:
		print("ACT_BODY_PLAYER_PASS")
	finish()


func _check_bind() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_same(player.rig(), _rig, "the handle keeps the game's rig")
	check_same(player.collision(), _rig, "the player collision body is the rig")
	check_same(player.visible_body(), _avatar, "the handle keeps the visible body")
	check_same(player.node(), _avatar, "the presented body is the visible body")
	check_same(player.xr().avatar(), _avatar, "the player handle carries its XR rig view")
	check(not player.xr().live(), "a desktop rig has no live XR view")
	var bare := PLAYER_BODY.new(_rig)
	check_same(bare.visible_body(), _rig, "a rig without a shown body presents itself")
	var unbound := PLAYER_BODY.new()
	check_null(unbound.rig(), "a handle with no rig reads none")
	check_null(unbound.collision(), "a handle with no rig has no collision body")
	check_null(unbound.visible_body(), "a handle with no rig has no visible body")
	check(not unbound.live(), "a handle with no rig is not live")
	check(not unbound.wings().has_wings() and unbound.wings().node() == null,
		"an unbound player answers a no-op wing view")
	check_null(unbound.xr().avatar(), "an unbound player has no XR rig view")
	check_eq(unbound.rig_transform(), Transform3D.IDENTITY, "a handle with no rig has no transform")
	player._bind_player(_rig, _avatar)
	check_same(player.visible_body(), _avatar, "a player retarget keeps the pair")


## The game bucks a physics body. The player handle presents the avatar but collides as the rig,
## so the mare must hand the game the rig, never the Node3D avatar.
func _check_buck_target() -> void:
	var pony := Node3D.new()
	root.add_child(pony)
	var attachment := BuckingAffection.new()
	attachment.name = "Affection"
	pony.add_child(attachment)
	var mare := BODY.new(pony, "buck_mare")
	var player := PLAYER_BODY.new(_rig, _avatar)
	check(mare.buck(player), "the mare bucks the player through the affection attachment")
	check_same(attachment.last_target, _rig, "the buck receives the rig, not the avatar")
	check_eq(attachment.bucks, 1, "the game's buck is asked once")
	pony.free()


## The named attachment read looks on the shown body first and falls back to the rig the game
## moves; the player is the one handle with two nodes.
func _check_avatar_views() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_null(player.avatar_skeleton(), "an avatar without a skeleton reads null")
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	skeleton.add_bone("Head")
	_avatar.add_child(skeleton)
	check_same(player.avatar_skeleton(), skeleton, "the avatar skeleton is the desktop avatar's")
	var left := player.avatar_hand_offset("left")
	check(left.origin.is_equal_approx(Vector3(0.0, 0.0, 0.07)),
		"the palm offset falls back to 7 cm")
	var eye := player.avatar_eye_offset()
	check(eye.origin.is_finite(), "the eye offset is finite with the avatar defaults")
	player.set_avatar_presenting(false)
	check(not _avatar.visible, "parking the avatar hides it")
	check_eq(_avatar.process_mode, Node.PROCESS_MODE_DISABLED, "parking stops its process")
	player.set_avatar_presenting(true)
	check(_avatar.visible, "presenting shows the avatar")
	check_eq(_avatar.process_mode, Node.PROCESS_MODE_INHERIT, "presenting restores its process")
	_avatar.remove_child(skeleton)
	skeleton.free()


func _check_attachments() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	var on_body := Node.new()
	on_body.name = "PlayerBodyAttachment"
	_avatar.add_child(on_body)
	var on_rig := Node.new()
	on_rig.name = "PlayerRigAttachment"
	_rig.add_child(on_rig)
	var on_both := Node.new()
	on_both.name = "PlayerBothAttachment"
	_avatar.add_child(on_both)
	var rig_both := Node.new()
	rig_both.name = "PlayerBothAttachment"
	_rig.add_child(rig_both)
	check_same(player.find_attachment("PlayerBodyAttachment"), on_body,
		"the shown body's attachment answers first")
	check_same(player.find_attachment("PlayerRigAttachment"), on_rig,
		"a rig-only attachment falls back to the rig")
	check_same(player.find_attachment("PlayerBothAttachment"), on_both,
		"the shown body wins when both nodes carry the name")
	check_null(player.find_attachment("PlayerMissingAttachment"),
		"a missing attachment reads none")
	check_null(player.find_attachment(""), "an empty attachment name reads none")
	check_same(PLAYER_BODY.new(_rig).find_attachment("PlayerRigAttachment"), on_rig,
		"a rig-only handle resolves its own attachment")
	on_body.free()
	on_rig.free()
	on_both.free()
	rig_both.free()


func _check_camera() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_same(player.camera(), _camera, "the player camera is the bound rig's own")


func _check_player_view() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_same(player.avatar(), _avatar, "the desktop avatar is the AnonBody under the rig")
	check_null(player.form_driver(), "a plain rig has no form driver")
	check(not player.is_pony(), "a plain human rig is not a pony")
	check(not player.is_young(), "a plain human rig is not young")
	var pony := FakePony.new()
	root.add_child(pony)
	pony.rig = _rig
	check(not PLAYER_BODY.is_player_pony(pony),
		"a pony with no live player form is not the player's own")
	_form.form = {"kind": "pony", "race": "earth", "sex": "mare", "age": "young", "eyes": "blue"}
	_form.add_to_group("player_pony_form")
	check(player.is_pony(), "the live pony form answers the player predicate")
	check(player.is_young(), "the live young form answers the age predicate")
	_form.form = {"kind": "pony", "race": "earth", "sex": "mare", "age": "adult", "eyes": "blue"}
	check(not player.is_young(), "the adult form is not young")
	check_null(player.form_driver(), "a form for another rig is not this rig's driver")
	_form.rig = _rig
	check_same(player.form_driver(), _form, "the form driver is the live rig's own form")
	check(PLAYER_BODY.is_player_pony(pony),
		"the live form's shared rig names the player's own pony")
	pony.rig = null
	check(not PLAYER_BODY.is_player_pony(pony),
		"a pony outside the live form's rig is not the player's own")
	check(not PLAYER_BODY.is_player_pony(null), "no pony is not the player's own")
	player.clamp_view()
	check_eq(_form.clamps, 1, "the form's own view limit takes the call")
	_form.rig = null
	player.clamp_view()
	check_eq(_form.clamps, 1, "a form for another rig takes no lock call")
	_form.remove_from_group("player_pony_form")
	check(not player.is_pony(), "a removed form is not a pony")
	root.remove_child(pony)
	pony.free()


func _check_busy_reason() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	_rig.controls_locked = false
	_rig.flying = false
	_rig.wing_flight = null
	_rig.swimming = null
	_inventory.held = {}
	_inventory.holding_case = ""
	_desktop.is_busy = false
	_desktop.accepts = true
	_desktop.refusal_word = "none"
	check_eq(player.busy_reason(), "", "a free player has no busy reason")
	check_eq(PLAYER_BODY.new().busy_reason(), "no_player", "a handle with no rig has no player")
	_rig.controls_locked = true
	check_eq(player.busy_reason(), "controls", "a locked rig reports controls")
	_rig.controls_locked = false
	_rig.flying = true
	check_eq(player.busy_reason(), "flying", "a flying rig reports flying")
	_rig.flying = false
	var active := FakeActive.new()
	active.active = true
	_rig.wing_flight = active
	check_eq(player.busy_reason(), "flying", "an active wing flight reports flying")
	_rig.wing_flight = null
	_rig.swimming = active
	check_eq(player.busy_reason(), "swimming", "an active swim reports swimming")
	_rig.swimming = null
	_rig.set_meta("knocked_down", true)
	check_eq(player.busy_reason(), "knocked", "a knocked-down rig reports knocked")
	_rig.remove_meta("knocked_down")
	paused = true
	check_eq(player.busy_reason(), "paused", "a paused tree reports paused")
	paused = false
	var panel := FakePanel.new()
	_game.add_child(panel)
	panel.opened = true
	_game.save_menu = panel
	check_eq(player.busy_reason(), "menu", "an open menu panel reports menu")
	_game.save_menu = null
	_game.remove_child(panel)
	panel.free()
	var previous_mouse := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	check_eq(player.busy_reason(), "",
		"the headless display server skips the desktop mouse gate")
	Input.mouse_mode = previous_mouse
	_desktop.is_busy = true
	check_eq(player.busy_reason(), "busy", "the desktop node's busy read blocks the player")
	check_eq(player.busy_reason(true), "",
		"the cradle's allow_carry lifts only the carry hold")
	_desktop.is_busy = false
	_desktop.accepts = false
	var mapping := {
		"paused": "paused",
		"controls locked": "controls",
		"knocked down": "knocked",
		"flying": "flying",
		"no camera/body/inventory": "unavailable",
		"hand holds apple": "held",
		"holding the case": "case",
		"typing in chat": "typing",
		"desktop owned by /x": "busy",
		"not in human form": "",
		"mouse not captured": "",
		"none": "",
	}
	for word: String in mapping:
		_desktop.refusal_word = word
		check_eq(player.busy_reason(), str(mapping[word]),
			"the desktop refusal word %s maps to its stable reason" % word)
	_desktop.accepts = true
	_desktop.refusal_word = "hand holds apple"
	check_eq(player.busy_reason(), "",
		"an accepting desktop ignores its refusal word")
	_desktop.refusal_word = "none"
	_inventory.held = {"desktop": "apple"}
	check_eq(player.busy_reason(), "held", "a held inventory item reports held")
	_inventory.held = {}
	_inventory.holding_case = "desktop"
	check_eq(player.busy_reason(), "case", "a held case reports case")
	_inventory.holding_case = ""


func _check_controls() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check(not player.controls_locked(), "a fresh rig reads unlocked")
	player.set_controls_locked(true)
	check(_rig.controls_locked, "the control lock writes the rig")
	check(player.controls_locked(), "the lock read follows the rig")


func _check_eye_line() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_approx(player.eye_height(), 1.72, "the eye height is the rig's own report")
	check_approx(player.eye_placement(), 1.7, "the eye placement is the rig's live field")
	check_approx(player.stand_eye(), 1.7, "the standing eye line is the rig's own field")
	check_approx(player.look_sensitivity(), 0.0025, "the look sensitivity is the rig's own")
	check(player.invert_y(), "the inverted-look flag is the rig's own")
	player.set_stand_eye(1.65)
	check_approx(_rig._stand_eye, 1.65, "the stand eye writes the rig")
	player.set_eye_height(1.66)
	check_approx(_rig._eye_height, 1.66, "the eye height write reaches the rig")
	player.set_eye_y(1.67)
	check_approx(_rig.eye_y, 1.67, "the eye placement write reaches the rig")
	check_approx(player.pitch(), 0.2, "the pitch is the rig's own look")
	player.set_pitch(0.4)
	check_approx(_rig._pitch, 0.4, "the pitch write reaches the rig")
	player.force_stand_up()
	check_eq(_rig.stood_up, 1, "the stand-up is the rig's own verb")
	var plain := Node3D.new()
	root.add_child(plain)
	var bare := PLAYER_BODY.new(plain)
	check(is_nan(bare.stand_eye()), "a rig without a standing line answers NAN")
	check(is_nan(bare.look_sensitivity()), "a rig without a look sensitivity answers NAN")
	check(not bare.invert_y(), "a rig without the inverted flag reads false")
	check(not bare.controls_locked(), "a rig without the controls flag reads unlocked")
	check(not bare.q_held(), "a rig without the Q flag reads false")
	plain.free()


func _check_knockdown() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_null(player.knockdown(), "a rig without a knockdown handle reads none")
	check(not player.start_knockdown(Vector3.FORWARD), "a missing handle refuses the push")
	var handle := FakeKnockdown.new()
	_rig.add_child(handle)
	_rig.knockdown = handle
	check_same(player.knockdown(), handle, "the knockdown handle is the rig's own")
	check(player.start_knockdown(Vector3.FORWARD), "the push reaches the handle")
	check_eq(handle.starts, 1, "the handle starts once")
	_rig.knockdown = null
	_rig.remove_child(handle)
	handle.free()


func _check_pose_and_hand_targets() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_same(player.pose_driver(), _driver, "the pose driver is the shown body's own")
	player.set_pose_driver(null)
	check_null(_avatar.desktop_pose_driver, "the pose driver write reaches the shown body")
	player.apply_torso_pose(_driver, _space_pose, Basis.IDENTITY)
	check_eq(_driver.torso, 1, "the torso pose reaches the driver")
	player.set_rest_hand_targets(_driver, _rest_left, _rest_right)
	check_eq(_driver.rest_sets, 1, "the rest hand targets reach the driver")
	player.clear_rest_hand_targets(_driver, _rest_left, _rest_right)
	check_eq(_driver.rest_clears, 1, "the rest hand release reaches the driver")
	player.set_hold_target(_driver, "left", Transform3D.IDENTITY, "rub")
	check_eq(_driver.holds, ["left"], "the hold target reaches the driver")
	player.clear_hold_target(_driver, "left")
	check_eq(_driver.released, ["left"], "the hold release reaches the driver")
	check_eq(player.hand_frame(_driver, "left"), Transform3D.IDENTITY,
		"the hand frame read reaches the driver")


func _check_seat_and_markers() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	check_null(player.seat(), "a standing rig has no seat")
	var seat := Node3D.new()
	_rig.add_child(seat)
	_rig.seat = seat
	check_same(player.seat(), seat, "the seat is the rig's own")
	check(player.sit_on(_space_pose), "the seat write is the rig's own verb")
	check_eq(_rig.sat, [_space_pose], "the seat op receives the seat")
	check(player.toggle_couch_sleep(), "the couch toggle is the rig's own verb")
	check_eq(_rig.couch_toggles, 1, "the couch toggle reaches the rig")
	check(not player.couch_sleeping(), "a fresh rig has no couch marker")
	player.set_couch_sleeping(true)
	check(_rig.get_meta("couch_sleeping", false), "the couch marker lives on the rig")
	player.set_couch_sleeping(false)
	check(not _rig.has_meta("couch_sleeping"), "clearing the couch marker removes it")
	check(not player.kiss_hold(), "a fresh rig has no kiss hold")
	player.set_kiss_hold(true)
	check(not player.has_meta("kiss_hold"), "the kiss marker is not written on the visible body")
	player.set_kiss_hold(false)
	check(not _rig.has_meta("kiss_hold"), "clearing the kiss hold removes it")
	check(not player.q_held(), "a fresh rig holds no Q")
	player.set_q_held(true)
	player.set_space_hold(0.25)
	check_approx(_rig._space_hold, 0.25, "the space hold reaches the rig")
	player.set_rest_held(true)
	check(_rig._rest_held, "the rest hold reaches the rig")
	_rig.remove_child(seat)
	seat.free()


func _check_rig_writes() -> void:
	var player := PLAYER_BODY.new(_rig, _avatar)
	player.set_velocity(Vector3(1.0, 0.0, 2.0))
	check_eq(_rig.velocity, Vector3(1.0, 0.0, 2.0), "the velocity write reaches the rig")
	player.reset_physics_interpolation()
	check_eq(player.rig_transform(), _rig.global_transform, "the rig transform is the rig's own")
	player.set_rig_transform(Transform3D(Basis.IDENTITY, Vector3(2.0, 0.0, 3.0)))
	check(_rig.global_position.is_equal_approx(Vector3(2.0, 0.0, 3.0)),
		"the rig transform write reaches the rig")
	player.set_rig_yaw(1.25)
	check(is_equal_approx(_rig.rotation.y, 1.25), "the rig yaw write reaches the rig")
	_rig.set_physics_process(true)
	check(player.park_physics(), "the park answers the rig's physics state")
	check(not _rig.is_physics_processing(), "the park stops the rig's physics")
	check_eq(_rig.velocity, Vector3.ZERO, "the park stills the rig")
	player.resume_physics(true)
	check(_rig.is_physics_processing(), "the resume gives a running rig its physics back")
	player.resume_physics(false)
	check(not _rig.is_physics_processing(), "the resume restores a stopped rig")
	player.reset_motion(Transform3D(Basis.IDENTITY, Vector3(4.0, 0.0, 5.0)))
	check_eq(_rig.motions, 1, "the motion reset is the rig's own verb")
	check(_rig.global_position.is_equal_approx(Vector3(4.0, 0.0, 5.0)),
		"the motion reset puts the rig at the transform")


## The desktop avatar lease: the game's own drivers, modifiers and frame are parked and given back.
func _check_presentation_lease() -> void:
	var ik := SkeletonModifier3D.new()
	ik.name = "BodyIK"
	_avatar.add_child(ik)
	var leg := SkeletonModifier3D.new()
	leg.name = "LegHide"
	_avatar.add_child(leg)
	leg.influence = 0.7
	var player := PLAYER_BODY.new(_rig, _avatar)
	player.set_pose_driver(_driver)
	_avatar.top_level = false
	_avatar.set_process(true)
	var before := _avatar.transform
	check_null(PLAYER_BODY.new().take_presentation(), "a handle with no avatar takes no lease")
	var lease := player.take_presentation()
	check(lease != null, "the lease takes the desktop avatar")
	check(not _avatar.is_processing(), "the lease stops the avatar's own process")
	check(_avatar.top_level, "the lease puts the avatar in world space")
	check_null(player.pose_driver(), "the lease parks the game's pose driver")
	check(not ik.active, "the lease parks the body IK")
	check(is_equal_approx(leg.influence, 0.0), "the lease parks the leg hide")
	player.return_presentation(lease)
	check(_avatar.is_processing(), "the return restores the avatar's process")
	check(not _avatar.top_level, "the return restores the avatar's frame")
	check_eq(_avatar.transform, before, "the return restores the avatar's pose")
	check_same(player.pose_driver(), _driver, "the return gives the pose driver back")
	check(ik.active, "the return re-arms the body IK")
	check(is_equal_approx(leg.influence, 0.7), "the return restores the leg hide")
	_avatar.remove_child(ik)
	_avatar.remove_child(leg)
	ik.free()
	leg.free()


## The world-side fallback: one handle per bound pair, re-pointed when the shown body or the rig
## changes, and the typed zeroes while unbound.
func _check_bound() -> void:
	WORLD.bind_player(_rig)
	var player := PLAYER_BODY.bound()
	check_same(player.rig(), _rig, "the bound handle answers the world's rig")
	check_same(PLAYER_BODY.bound(), player, "the bound handle is stable")
	check_same(player.visible_body(), _rig, "a rig without a Body child is its own shown body")
	var shown := Node3D.new()
	shown.name = "Body"
	_rig.add_child(shown)
	check_same(PLAYER_BODY.bound(), player, "a changed shown body keeps the same handle")
	check_same(player.visible_body(), shown, "the handle follows the newly shown body")
	_rig.remove_child(shown)
	shown.free()
	check_same(PLAYER_BODY.bound(), player, "the handle stays after the shown body leaves")
	check_same(player.visible_body(), _rig, "the shown body falls back to the rig")
	check_same(player.node(), _rig, "the presented body is rebuilt on the fallback")
	var other := CharacterBody3D.new()
	root.add_child(other)
	WORLD.bind_player(other)
	var next := PLAYER_BODY.bound()
	check(next != player, "a new bound rig gets a new handle")
	check_same(next.rig(), other, "the new handle answers the new rig")
	WORLD.bind_player(null)
	var gone := PLAYER_BODY.bound()
	check_null(gone.rig(), "an unbound world answers a handle with no rig")
	check_null(gone.avatar(), "an unbound handle has no avatar")
	check(is_nan(gone.stand_eye()), "an unbound handle answers the typed zeroes")
	other.free()
