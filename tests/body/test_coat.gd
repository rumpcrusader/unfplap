extends "res://mods/unfplap/tests/support/suite.gd"
## The coat view: one stable instance per handle, every patch read following a retarget, the
## query's flank and hull branches, the radial normal and the region filter.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_coat.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const Coat := preload("res://mods/unfplap/body/coat.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const GameFlank := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")
const GameSurface := preload("res://world/characters/hybrid_mare/flank_surface.gd")
const GameTouch := preload("res://world/characters/hybrid_mare/pony_touch_body.gd")


## A flank patch with the members the game's patch exposes.
class FakeFlank extends GameFlank:
	var impacts: Array[Vector3] = []

	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

	func impact(_index: int, at: Vector3 = Vector3.INF, _strength: float = 0.8) -> void:
		impacts.append(at)


## A posed patch surface with the one query the view asks for.
class FakeSurface extends GameSurface:
	## The stock surface gathers a real skinned mesh in its constructor; the fake only answers queries.
	func _init() -> void:
		pass

	func contact(_local: Vector3, _entry: Vector3, _palm: Vector3,
			_reach: float) -> Dictionary:
		return {"position": Vector3.ZERO, "normal": Vector3.FORWARD}


## A touch body with the nearest answer and the hull table the filtered walk reads.
class FakeTouch extends GameTouch:
	var answer: Dictionary = {}
	var table: Array = []

	func _ready() -> void:
		set_process(false)
		set_physics_process(false)

	func entries() -> Array:
		return table

	func nearest(_point: Vector3) -> Dictionary:
		return answer

	## The stock teardown walks hull entries the fake never creates; drop the fixture table alone.
	func _exit_tree() -> void:
		_entries.clear()


## A body with the optional physical parts, each named as the game exposes it.
class FakePony extends Node3D:
	var body_scale := 1.0
	var touch_body: Node = null
	var skeleton: Skeleton3D = null
	var _model: Node3D = null


func _make_pony() -> FakePony:
	var pony := FakePony.new()
	root.add_child(pony)
	return pony


func _add_flank(pony: FakePony) -> FakeFlank:
	var flank := FakeFlank.new()
	flank.name = "FlankTouch"
	pony.add_child(flank)
	return flank


func _add_touch(pony: FakePony) -> FakeTouch:
	var touch := FakeTouch.new()
	touch.name = "TouchBody"
	pony.add_child(touch)
	pony.touch_body = touch
	return touch


## A drawn coat under the model root, with the one triangle surface the resolver needs.
func _add_body_mesh(pony: FakePony) -> MeshInstance3D:
	var model := Node3D.new()
	model.name = "Model"
	pony.add_child(model)
	pony._model = model
	var mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK])
	arrays[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body_mesh := MeshInstance3D.new()
	body_mesh.name = "MareBody"
	body_mesh.mesh = mesh
	model.add_child(body_mesh)
	var skeleton := Skeleton3D.new()
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	return body_mesh


func _entry(region: String, radius: float) -> Dictionary:
	return {"region": region, "world": Transform3D.IDENTITY, "a": Vector3.ZERO,
		"b": Vector3.ZERO, "r": radius}


func run() -> void:
	_check_stable_view()
	_check_weak_owner()
	_check_patch()
	_check_retarget()
	_check_mesh_memo()
	_check_flank_contact()
	_check_hull_contact()
	_check_filtered_hull()
	_check_outward()
	if failures == 0:
		print("ACT_BODY_COAT_PASS")
	finish()


func _check_stable_view() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	check_not_null(view, "a body always exposes a coat view")
	check_same(view, body.coat(), "the body keeps one coat view instance")
	body._bind(pony, BODY_FORM.default_form(pony))
	check_same(view, body.coat(), "a retarget keeps the same coat view")
	pony.free()


func _check_weak_owner() -> void:
	var pony := _make_pony()
	var view := _view_for(pony)
	check_null(view._owner(), "the coat view does not keep its owning body alive")
	check(not view.present(), "a collected owner has no patch")
	check(view.centers().is_empty(), "a collected owner has no patch centres")
	check(not view.impact_ready(), "a collected owner takes no hit")
	check(view.contact(Vector3.ONE, Vector3.UP).source == "fallback",
		"a collected owner answers the fallback contact")
	check(view.stable_outward(Vector3.ONE, Vector3.RIGHT).is_equal_approx(Vector3.RIGHT),
		"a collected owner keeps the hint as the normal")
	pony.free()


func _check_patch() -> void:
	var pony := _make_pony()
	var flank := _add_flank(pony)
	flank.frame = Transform3D(Basis(), Vector3(0.0, 1.0, 0.0))
	flank.centers = [Vector3(0.2, 0.0, 0.0), Vector3(-0.2, 0.0, 0.0)]
	flank.normals = [Vector3.RIGHT]
	flank.position = Vector3(0.0, 2.0, 0.0)
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	check(view.present(), "a body with the patch reports it")
	check_eq(view.centers().size(), 2, "the patch centres are read in order")
	check_eq(view.normals().size(), 1, "a hull without a normal is skipped")
	check(view.frame().origin.is_equal_approx(Vector3(0.0, 1.0, 0.0)),
		"the posed frame wins over the node transform")
	check(view.transform().origin.is_equal_approx(Vector3(0.0, 2.0, 0.0)),
		"the node transform stays the authored space")
	check(not view.has_surface(), "a patch without a surface says so")
	check(view.faces().is_empty(), "a patch without a surface has no faces")
	check_null(view.contact_local(Vector3.ZERO, Vector3.UP),
		"a patch without a surface cannot refine a point")
	check(view.impact_ready(), "a patch with the hit op takes one")
	view.impact(1, Vector3.ONE, 0.5)
	check_eq(flank.impacts.size(), 1, "the hit reaches the patch once")
	pony.free()


func _check_retarget() -> void:
	var first := _make_pony()
	var second := _make_pony()
	_add_flank(first).centers = [Vector3(0.1, 0.0, 0.0)]
	var next := _add_flank(second)
	next.centers = [Vector3(0.2, 0.0, 0.0), Vector3(0.3, 0.0, 0.0)]
	var body := BODY.new(first, "coat")
	var view := body.coat()
	check_eq(view.centers().size(), 1, "the view reads the first body's patch")
	body._bind(second, BODY_FORM.default_form(second))
	check_eq(view.centers().size(), 2, "a retarget reads the new body's patch")
	first.free()
	second.free()


## The resolved region mesh is memoized for the hot caress path and dropped when the LOD hides it,
## the handle retargets, or the same body revises its form.
func _check_mesh_memo() -> void:
	var pony := _make_pony()
	var body_mesh := _add_body_mesh(pony)
	var body := BODY.new(pony, "coat_memo")
	var view := body.coat()
	var first := view.mesh("torso")
	check_not_null(first, "the drawn coat resolves for a region")
	check_same(view.mesh("torso"), first, "the resolved region mesh is memoized")
	body_mesh.visible = false
	check_null(view.mesh("torso"), "the hidden LOD drops the memo and resolves nothing")
	body_mesh.visible = true
	var second := view.mesh("torso")
	check_not_null(second, "the visible coat resolves again")
	check(second != first, "the memo is rebuilt after the LOD switch")
	body.apply_form(BODY_FORM.default_form(pony))
	check(view.mesh("torso") != second, "a form revision drops the region memo")
	pony.free()


func _check_flank_contact() -> void:
	var pony := _make_pony()
	var flank := _add_flank(pony)
	flank.frame = Transform3D(Basis(), Vector3(0.0, 1.0, 0.0))
	flank.surface = FakeSurface.new()
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	var hit := view.contact(Vector3(0.5, 1.0, 0.0), Vector3.FORWARD)
	check(hit.source == "flank", "a reachable patch answers the flank query")
	check(hit.point.is_equal_approx(Vector3(0.0, 1.0, 0.0)),
		"the patch answer is mapped through the posed frame")
	check(hit.normal.is_equal_approx(Vector3.FORWARD),
		"the patch normal keeps the outward side")
	check_eq(view.faces().size(), 0, "an empty patch reports no triangles")
	check(view.has_surface(), "a patch with a surface says so")
	check_not_null(view.contact_local(Vector3.ZERO, Vector3.UP),
		"a patch with a surface refines a point")
	pony.free()


func _check_hull_contact() -> void:
	var pony := _make_pony()
	var touch := _add_touch(pony)
	touch.answer = {"entry": _entry("torso", 0.1), "distance": 0.05,
		"local": Vector3(0.1, 0.0, 0.0), "normal": Vector3.RIGHT}
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	var hit := view.contact(Vector3(0.2, 0.0, 0.0), Vector3.RIGHT)
	check(hit.source == "hull", "a body without a patch answers from the hulls")
	check(hit.point.is_equal_approx(Vector3(0.15, 0.0, 0.0)),
		"the hull answer steps the point onto the surface")
	check(hit.normal.is_equal_approx(Vector3.RIGHT), "the hull normal keeps the outward side")
	pony.free()


func _check_filtered_hull() -> void:
	var pony := _make_pony()
	var touch := _add_touch(pony)
	touch.table = [_entry("head_snout", 0.1), _entry("torso", 0.5)]
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	var near := view.contact(Vector3(1.0, 0.0, 0.0), Vector3.RIGHT, ["head"])
	check(near.source == "hull", "an ignored region falls through to the table")
	check(near.point.is_equal_approx(Vector3(0.5, 0.0, 0.0)),
		"the nearest allowed hull answers")
	var head := view.contact(Vector3(1.0, 0.0, 0.0), Vector3.RIGHT, [], ["head"])
	check(head.point.is_equal_approx(Vector3(0.1, 0.0, 0.0)),
		"an allowed set keeps only its own regions")
	var none := view.contact(Vector3(1.0, 0.0, 0.0), Vector3.RIGHT, ["torso", "head"])
	check(none.source == "fallback", "a point outside every allowed region falls back")
	pony.free()


func _check_outward() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "coat")
	var view := body.coat()
	check(view.stable_outward(Vector3.ONE, Vector3.RIGHT, false).is_equal_approx(Vector3.RIGHT),
		"a hint without the radial pass is normalized and kept")
	var point := Vector3(1.0, 0.0, 0.0)
	var radial := (point - Vector3(0.0, 0.55, 0.0)).normalized()
	check(view.stable_outward(point, Vector3.ZERO).is_equal_approx(radial),
		"an empty hint takes the torso radial")
	check(view.stable_outward(point, Vector3.UP).is_equal_approx(radial),
		"a hint at a wide angle to the coat yields to the radial")
	check(view.stable_outward(point, radial).is_equal_approx(radial),
		"a hint that already agrees with the coat is kept")
	pony.free()


## A coat view whose owning handle is already gone.
func _view_for(pony: FakePony) -> Coat:
	var body := BODY.new(pony, "coat")
	return body.coat()
