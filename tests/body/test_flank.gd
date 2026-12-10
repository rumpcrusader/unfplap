extends "res://mods/unfplap/tests/support/suite.gd"
## The body's flank view: the patch jiggle, the surface skin and contact query, the touch-hull
## reads, the physical sub-view's per-raw-node cache and its typed miss answers.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_flank.gd

const BODY := preload("res://mods/unfplap/body/handle.gd")
const BODY_FLANK := preload("res://mods/unfplap/body/flank.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const FLANK_TOUCH := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")
const TOUCH_BODY := preload("res://world/characters/hybrid_mare/pony_touch_body.gd")
const SURFACE := preload("res://world/characters/hybrid_mare/flank_surface.gd")


## The flank patch the act jiggles: the stock ops and the fields it reads.
class FakeFlankTouch extends FLANK_TOUCH:
	var impacts: Array = []
	var wakes := 0
	var jiggles: Array = []
	var frames := 0

	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

	func impact(index: int, at: Vector3 = Vector3.INF, strength: float = 0.8) -> void:
		impacts.append([index, at, strength])

	func wake_tick() -> void:
		wakes += 1

	func _start_jiggle(index: int, strength: float) -> void:
		jiggles.append([index, strength])

	func _process(_delta: float) -> void:
		frames += 1


## The touch body's hull sync and its live entry table.
class FakeTouchBody extends TOUCH_BODY:
	var synced: Array[int] = []

	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

	func _unprofiled_sync(rig: int, _all: bool) -> void:
		synced.append(rig)

	func nearest(point: Vector3) -> Dictionary:
		return {"point": point}

	## The stock teardown walks hull entries the fake never creates; drop the fixture table alone.
	func _exit_tree() -> void:
		_entries.clear()


## The posed patch's skinning call and its contact query.
class FakeSurface extends SURFACE:
	var skins: Array = []
	var contacts: Array = []
	var reply := {}

	## The stock surface gathers a real skinned mesh in its constructor; the fake only answers queries.
	func _init() -> void:
		pass

	func update_pose(skeleton: Skeleton3D, frame: Transform3D) -> void:
		skins.append([skeleton, frame])

	func contact(point: Vector3, second: Vector3, palm: Vector3, reach: float) -> Dictionary:
		contacts.append([point, second, palm, reach])
		return reply


class FakePony extends Node3D:
	var touch_body: Node = null


func run() -> void:
	_check_patch()
	_check_surface()
	_check_touch()
	_check_physical_views()
	_check_missing()
	_check_rump_blush()
	if failures == 0:
		print("BODY_FLANK_PASS")
	finish()


func _check_patch() -> void:
	var patch := FakeFlankTouch.new()
	root.add_child(patch)
	var view := BODY_FLANK.new(patch)
	check_same(view.node(), patch, "the view binds the raw patch")
	view.impact(1, Vector3.ONE, 0.5)
	check_eq(patch.impacts, [[1, Vector3.ONE, 0.5]], "the impact reaches the patch")
	view.wake_tick()
	check_eq(patch.wakes, 1, "the wake tick reaches the patch")
	check(view.start_jiggle(0, 0.8), "a patch with the jiggle op answers true")
	check_eq(patch.jiggles, [[0, 0.8]], "the jiggle start reaches the patch")
	view.process(0.016)
	check_eq(patch.frames, 1, "the jiggle frame reaches the patch")
	patch._jiggle_amount = 0.25
	check_approx(view.jiggle_amount(), 0.25, "the jiggle amount is read")
	view.set_jiggle_amount(0.5)
	check_approx(patch._jiggle_amount, 0.5, "the jiggle amount is written")
	patch.free()


func _check_surface() -> void:
	var skeleton := Skeleton3D.new()
	root.add_child(skeleton)
	var surface := FakeSurface.new()
	var view := BODY_FLANK.new(null)
	view.update_surface(surface, skeleton, Transform3D.IDENTITY)
	check_eq(surface.skins, [[skeleton, Transform3D.IDENTITY]],
		"the patch is skinned through the view")
	surface.reply = {"position": Vector3.ONE, "normal": Vector3.RIGHT}
	var hit := view.surface_contact(surface, Vector3.ZERO, Vector3.UP, 0.2)
	check_eq(hit, surface.reply, "the contact query answers the surface's hit")
	check_eq(surface.contacts, [[Vector3.ZERO, Vector3.ZERO, Vector3.UP, 0.2]],
		"the contact query passes the local point, palm and reach")
	check_eq(view.surface_contact(null, Vector3.ZERO, Vector3.UP, 0.2), {},
		"a missing surface answers an empty contact")
	skeleton.free()


func _check_touch() -> void:
	var touch := FakeTouchBody.new()
	root.add_child(touch)
	touch._entries = [{"region": "flank"}]
	var view := BODY_FLANK.new(touch)
	view.sync(2)
	check_eq(touch.synced, [2], "the hull sync reaches the touch body")
	check_eq(view.touch_entries(), touch._entries, "the live hull table is read")
	var near := view.touch_nearest(Vector3.ONE)
	check_eq(near.get("point"), Vector3.ONE, "the nearest hull read reaches the touch body")
	touch.free()


func _check_physical_views() -> void:
	var pony := FakePony.new()
	root.add_child(pony)
	var patch := FakeFlankTouch.new()
	patch.name = "FlankTouch"
	pony.add_child(patch)
	var touch := FakeTouchBody.new()
	pony.touch_body = touch
	pony.add_child(touch)
	var body := BODY.new(pony, "flank_body", null)
	var flank_view := body.physical().flank()
	check_not_null(flank_view, "a body with a flank answers a view")
	check_same(flank_view, body.physical().flank(), "one raw flank keeps its view")
	check_same(flank_view.node(), patch, "the flank view binds the raw child")
	var touch_view := body.physical().touch()
	check_not_null(touch_view, "a body with a touch body answers a view")
	check_same(touch_view, body.physical().touch(), "one raw touch body keeps its view")
	check_same(touch_view.node(), touch, "the touch view binds the raw child")

	var other := FakePony.new()
	root.add_child(other)
	var other_patch := FakeFlankTouch.new()
	other_patch.name = "FlankTouch"
	other.add_child(other_patch)
	body._bind(other, BODY_FORM.default_form(other))
	check_ne(body.physical().flank(), flank_view, "a retarget rebuilds the flank view")
	check_same(body.physical().flank().node(), other_patch,
		"the rebuilt view binds the new flank child")
	check_null(body.physical().touch(), "a body without a touch body answers no touch view")

	body._clear()
	check_null(body.physical().flank(), "a cleared handle answers no flank view")
	check_null(body.physical().touch(), "a cleared handle answers no touch view")

	var missing := FakePony.new()
	root.add_child(missing)
	var bare := BODY.new(missing, "no_flank", null)
	check_null(bare.physical().flank(), "a body without a flank child answers null")
	check_null(bare.physical().touch(), "a body without a touch child answers null")
	pony.free()
	other.free()
	missing.free()


func _check_missing() -> void:
	var view := BODY_FLANK.new(null)
	check_null(view.node(), "a null view has no raw node")
	check(is_nan(view.jiggle_amount()), "a null view answers NAN for the jiggle")
	check(not view.start_jiggle(0, 1.0), "a null view refuses the jiggle")
	check_eq(view.touch_entries(), [], "a null view has no hull table")
	check_eq(view.touch_nearest(Vector3.ZERO), {}, "a null view has no nearest hull")
	check_eq(view.surface_contact(null, Vector3.ZERO, Vector3.UP, 0.1), {},
		"a null surface answers an empty contact")
	view.sync(0)
	view.impact(0, Vector3.ZERO, 1.0)
	view.wake_tick()
	view.process(0.0)
	view.set_jiggle_amount(1.0)
	view.update_surface(null, null, Transform3D.IDENTITY)
	check_null(view.node(), "a null view's writes leave it unbound")

	var plain := Node.new()
	root.add_child(plain)
	var bare := BODY_FLANK.new(plain)
	check(not bare.start_jiggle(0, 1.0), "a plain node refuses the jiggle")
	check(is_nan(bare.jiggle_amount()), "a plain node has no jiggle amount")
	check_eq(bare.touch_entries(), [], "a plain node has no hull table")
	plain.free()


func _check_rump_blush() -> void:
	var was_texture: Variant = FLANK_TOUCH.texture
	if FLANK_TOUCH.texture == null:
		var image := Image.create(2, 2, false, Image.FORMAT_RGBA8)
		FLANK_TOUCH.texture = ImageTexture.create_from_image(image)
	var view := BODY_FLANK.new(null)
	check_same(view.rump_blush_texture(), FLANK_TOUCH.texture,
		"the stock rump blush texture is read")
	FLANK_TOUCH.texture = was_texture
