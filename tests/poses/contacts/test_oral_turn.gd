extends "res://mods/unfplap/tests/support/suite.gd"
## The pose-owned oral turn: the forward capture, the eased root and facing, the opening anchor
## while turning and the live mouth once settled, the reverse weight mapping, the soft-kiss timer
## and the one restore. The turn is pure scene math with host callables.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/contacts/test_oral_turn.gd

const TURN := preload("res://mods/unfplap/poses/oral_turn.gd")
const VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PT := preload("res://mods/unfplap/poses/types.gd")
const BINDINGS := preload("res://mods/unfplap/act/pose_host.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const SESSION := preload("res://mods/unfplap/act/body/session.gd")
const BODY_TYPES := preload("res://mods/unfplap/act/body/types.gd")
const PRESENTATION := preload("res://mods/unfplap/act/body/presentation.gd")
const FAKE_MOUTH := preload("res://mods/unfplap/tests/support/fakes/fake_mouth.gd")
const FAKE_FACE_NODES := preload("res://mods/unfplap/tests/support/fakes/fake_face_nodes.gd")

const FakeMouth := FAKE_MOUTH
const FakeHead := FAKE_FACE_NODES.FakeHead
const FakeBoop := FAKE_FACE_NODES.FakeBoop

## The local point on her face the suite treats as the desired mouth.
const MOUTH_LOCAL := Vector3(0.0, 1.3, 0.5)


class FakePony extends Node3D:
	var head: Variant = null
	var boop_node: Variant = null


## The anatomy part as this suite needs it: the one fixed opening the turn reads.
class FakeStage extends STAGE:
	var opening_at := Vector3(3.0, 0.0, 4.0)

	func opening() -> Vector3:
		return opening_at


## The presentation the soft kiss reaches; only the audio beat is counted.
class FakePresentation extends PRESENTATION:
	var kisses: Array = []

	func _init(kisses_in: Array) -> void:
		kisses = kisses_in
		super(null, null, null, null, null, null, null, "", "bed")

	func mouth_kiss() -> void:
		kisses.append(true)


## The body part the oral turn reaches for the kiss; the presentation is the suite's own.
class FakeBodySession extends SESSION:
	var _presentation_fake: PRESENTATION = null

	func _init(presentation: PRESENTATION) -> void:
		_presentation_fake = presentation
		super(BODY_TYPES.BodyBindings.new(), null)

	func presentation() -> PRESENTATION:
		return _presentation_fake


func _live(scale := 1.0) -> Dictionary:
	var pony := FakePony.new()
	pony.position = Vector3(1.0, 0.0, 2.0)
	pony.basis = Basis(Vector3.UP, 0.6)
	pony.scale = Vector3.ONE * scale
	root.add_child(pony)
	var mouth := FakeMouth.new()
	pony.add_child(mouth)
	var head := FakeHead.new()
	head.mouth = mouth
	pony.head = head
	pony.add_child(head)
	var boop := FakeBoop.new()
	pony.boop_node = boop
	pony.add_child(boop)
	var view: RefCounted = VIEW.new()
	view.from_config = {"marker": 1}
	view.to_config = {"marker": 2}
	view.contact_kind = "opening"
	var kisses: Array = []
	var stage := FakeStage.new()
	var camera := CAMERA.new(null, null)
	camera.size_scale = scale
	var bindings := BINDINGS.new()
	bindings.body = BODY.new(pony, "", null)
	bindings.camera = camera
	bindings.anatomy_stage = stage
	bindings.body_session = FakeBodySession.new(FakePresentation.new(kisses))
	var turn: RefCounted = TURN.new()
	turn.bind(bindings)
	var made := {"pony": pony, "view": view, "turn": turn, "kisses": kisses, "stage": stage,
		"boop": boop, "scale": scale, "bindings": bindings}
	_aim_boop(made)
	return made


## Put her nose the caller's mouth offset above the desired mouth, at the camera's size scale.
func _aim_boop(made: Dictionary) -> Vector3:
	var pony: FakePony = made["pony"]
	var boop: FakeBoop = made["boop"]
	var scale: float = made["scale"]
	var mouth: Vector3 = pony.to_global(MOUTH_LOCAL)
	boop.nose = mouth + Vector3.UP * TURN.ORAL_BELOW_NOSE_M * scale
	return mouth


func _free(made: Dictionary) -> void:
	var pony: FakePony = made["pony"]
	root.remove_child(pony)
	pony.free()


func run() -> void:
	_check_forward()
	_check_size()
	_check_reverse()
	if failures == 0:
		print("ORAL_TURN_PASS")
	finish()


func _check_forward() -> void:
	var made := _live()
	var pony: FakePony = made["pony"]
	var view: RefCounted = made["view"]
	var turn: RefCounted = made["turn"]
	var kisses: Array = made["kisses"]
	var from: Vector3 = pony.global_position
	var from_basis: Basis = pony.global_transform.basis.orthonormalized()
	check(turn.begin(true, view), "the forward turn captures the pony")
	check(turn.active, "the forward turn is live")
	check(pony.global_position.is_equal_approx(from), "the capture does not move her")

	turn.tick(0.4, view, 0.0)
	check(pony.global_position.is_equal_approx(from), "weight zero holds the captured root")
	check(is_zero_approx(view.facing_amount), "weight zero holds the identity facing")
	check((view.contact_target as Vector3).is_equal_approx(Vector3(3.0, 0.0, 4.0)),
		"the opening anchors the turn")

	turn.tick(0.4, view, 0.5)
	check(pony.global_position.distance_to(from) > 0.01,
		"the turn moves her toward the mirrored anchor")
	check(near(view.facing_amount, 0.5, 0.001), "the half weight is the half facing")
	check(view.facing.is_equal_approx(Basis(Vector3.UP, PI * 0.5) * from_basis),
		"the facing is the halved UP turn from the capture")
	check((view.contact_target as Vector3).is_equal_approx(Vector3(3.0, 0.0, 4.0)),
		"the opening still anchors while she turns")
	check(view.from_config.has("oral_pitch") and view.to_config.has("oral_pitch"),
		"the style keys reach both config sides")

	turn.tick(0.2, view, 1.0)
	check(is_equal_approx(view.facing_amount, 1.0), "full weight holds the half turn")
	check(pony.global_position.distance_to(from) > 0.01,
		"full weight has carried her to the mirrored anchor")
	var mouth: Vector3 = _aim_boop(made)
	var opening_distance: float = (view.contact_target as Vector3).distance_to(mouth)
	view.contact_kind = "mouth"
	for i in 8:
		turn.tick(0.25, view, 1.0)
	check((view.contact_target as Vector3).distance_to(mouth)
		< opening_distance, "a settled mouth contact follows the live mouth")
	check((view.contact_target as Vector3).is_finite(), "the mouth anchor is finite")

	check(kisses.is_empty(), "the kiss timer waits before the first beat")
	turn.tick(5.0, view, 1.0)
	check(kisses.size() == 1, "the soft kiss fires after the idle interval")
	_free(made)


## The same turn at a non-canon body size: the mouth anchor scales with her, the root and facing
## still restore exactly, and the contact target stays finite.
func _check_size() -> void:
	var made := _live(1.7)
	var pony: FakePony = made["pony"]
	var view: RefCounted = made["view"]
	var turn: RefCounted = made["turn"]
	var from: Vector3 = pony.global_position
	var from_basis: Basis = pony.global_transform.basis.orthonormalized()
	turn.begin(true, view)
	turn.tick(1.0, view, 1.0)
	view.contact_kind = "mouth"
	var mouth: Vector3 = _aim_boop(made)
	var opening_distance: float = (view.contact_target as Vector3).distance_to(mouth)
	for i: int in 20:
		turn.tick(0.25, view, 1.0)
	check((view.contact_target as Vector3).distance_to(mouth) < opening_distance,
		"the mouth anchor follows the non-canon size")
	check((view.contact_target as Vector3).is_finite(), "the scaled mouth anchor is finite")
	turn.begin(false, view)
	turn.tick(1.0, view, 1.0)
	check(pony.global_position.is_equal_approx(from),
		"the reverse restores the non-canon root")
	check(pony.global_transform.basis.orthonormalized().is_equal_approx(from_basis),
		"the reverse restores the non-canon facing")
	turn.restore(view)
	check(not turn.active and is_zero_approx(view.facing_amount),
		"the non-canon restore clears the turn")
	_free(made)


func _check_reverse() -> void:
	var made := _live()
	var pony: FakePony = made["pony"]
	var view: RefCounted = made["view"]
	var turn: RefCounted = made["turn"]
	var from: Vector3 = pony.global_position
	var from_basis: Basis = pony.global_transform.basis.orthonormalized()
	turn.begin(true, view)
	turn.tick(1.0, view, 1.0)
	var turned: Vector3 = pony.global_position
	var turned_basis: Basis = view.facing
	view.contact_kind = "mouth"
	turn.begin(false, view)
	turn.tick(0.0, view, 0.0)
	check(pony.global_position.distance_to(turned) < 0.001,
		"the reverse starts from the turned frame")
	check(near(view.facing_amount, 1.0, 0.001), "the reverse starts at full facing")
	turn.tick(1.0, view, 1.0)
	check(pony.global_position.is_equal_approx(from),
		"the reverse returns the captured root at full weight")
	check(is_zero_approx(view.facing_amount), "the reverse returns the identity facing")
	turn.restore(view)
	check(pony.global_position.is_equal_approx(from), "the restore keeps the captured root")
	check(pony.global_transform.basis.orthonormalized().is_equal_approx(from_basis),
		"the restore returns the captured facing")
	check(not turn.active, "the restore clears the live turn")
	check(not view.from_config.has("oral_pitch") and not view.to_config.has("oral_pitch"),
		"the restore erases the oral keys")
	check(view.facing.is_equal_approx(Basis.IDENTITY) and is_zero_approx(view.facing_amount),
		"the restore clears the view facing")
	check((view.contact_target as Vector3) == Vector3.INF,
		"the restore clears the contact target")
	var before: Vector3 = pony.global_position
	turn.restore(view)
	check(pony.global_position.is_equal_approx(before), "a second restore is a no-op")
	check(turned_basis.is_equal_approx(Basis(Vector3.UP, PI) * from_basis),
		"the forward turn reached the half turn")
	_free(made)
