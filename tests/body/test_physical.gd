extends "res://mods/unfplap/tests/support/suite.gd"
## The passive physical sub-view: one stable instance, a weak parent reference, no cached node, and
## every read following the owning handle's current body, with null when a raw part is absent.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_physical.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const PHYSICAL := preload("res://mods/unfplap/body/physical.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const GameFlank := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")


## A body with the optional physical parts, each named as the game exposes it.
class FakePony extends Node3D:
	var touch_body: Node = null
	var excitement: Node = null
	var secondary: Object = null


## The game touch body's petting flag.
class FakeTouch extends Node:
	var petting := false


## A stock flank patch that only holds the target table the radius write follows.
class FakeFlank extends GameFlank:
	func _ready() -> void:
		set_process(false)
		set_physics_process(false)


## The live cuddle session the physical view reads with its active flag and blend weight.
class FakeCuddleSession extends Node:
	var enabled := false
	var blend := 0.0


func _make_pony() -> FakePony:
	var pony := FakePony.new()
	root.add_child(pony)
	return pony


func _add_part(pony: FakePony, node_name: String) -> Node3D:
	var part := Node3D.new()
	part.name = node_name
	pony.add_child(part)
	return part


func _add_flank(pony: FakePony) -> FakeFlank:
	var flank := FakeFlank.new()
	flank.name = "FlankTouch"
	pony.add_child(flank)
	return flank


func run() -> void:
	_check_stable_view()
	_check_weak_parent()
	_check_retarget()
	_check_retarget_releases_radius()
	_check_nulls()
	_check_cuddle()
	_check_petting_beat()
	if failures == 0:
		print("ACT_BODY_PHYSICAL_PASS")
	finish()


func _check_stable_view() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "physical")
	var view := body.physical()
	check_not_null(view, "a body always exposes a physical view")
	check_same(view, body.physical(), "the body keeps one physical view instance")
	body._bind(pony, BODY_FORM.default_form(pony))
	check_same(view, body.physical(), "a retarget keeps the same physical view")
	pony.free()


func _check_weak_parent() -> void:
	var pony := _make_pony()
	var view := _view_for(pony)
	check_null(view._owner(), "the physical view does not keep its owning body alive")
	check_null(view._node(), "a collected owner reads no body")
	check_null(view.flank(), "a collected owner has no flank view")
	check_null(view.touch_body(), "a collected owner has no touch body")
	check(not view.cuddle_active(), "a collected owner has no cuddle marker")
	pony.free()


## A body bound to `pony` and dropped as soon as its physical view is taken.
func _view_for(pony: FakePony) -> PHYSICAL:
	var body := BODY.new(pony, "weak")
	return body.physical()


func _check_retarget() -> void:
	var first := _make_pony()
	var first_flank := _add_part(first, "FlankTouch")
	var first_touch := _add_part(first, "TouchBody")
	first.touch_body = first_touch
	var first_excitement := _add_part(first, "Excitement")
	first.excitement = first_excitement
	var first_secondary := Node.new()
	first.add_child(first_secondary)
	first.secondary = first_secondary
	var first_cuddle := _add_part(first, "CuddleSession")
	var body := BODY.new(first, "physical")
	var view := body.physical()
	check_same(view.flank_node(), first_flank, "the flank node follows the current body")
	check_same(view.flank().node(), first_flank, "the flank view binds the raw flank node")
	check_same(view.touch_body(), first_touch, "the touch body follows the current body")
	check_same(view.touch().node(), first_touch, "the touch view binds the raw touch body")
	check_same(view.excitement(), first_excitement, "the excitement node follows the current body")
	check_same(view.secondary(), first_secondary, "the secondary gaze follows the current body")
	check_same(view.cuddle_session(), first_cuddle, "the cuddle session follows the current body")
	var second := _make_pony()
	var second_flank := _add_part(second, "FlankTouch")
	var second_touch := _add_part(second, "TouchBody")
	second.touch_body = second_touch
	body._bind(second, BODY_FORM.default_form(second))
	check_same(view.flank_node(), second_flank, "a retarget re-reads the flank child")
	check_same(view.touch_body(), second_touch, "a retarget re-reads the touch body")
	check_null(view.excitement(), "a part the new body lacks reads null")
	check_null(view.secondary(), "a gaze object the new body lacks reads null")
	check_same(view, body.physical(), "the retarget does not replace the sub-view")
	first.free()
	second.free()


## A same-handle retarget still drops the old flank view and gives its radius override back; the
## old body can outlive the retarget, so the material is the only place the override exists.
func _check_retarget_releases_radius() -> void:
	var first := _make_pony()
	var first_flank := _add_flank(first)
	var material := ShaderMaterial.new()
	var mesh := MeshInstance3D.new()
	root.add_child(mesh)
	first_flank._jiggle_targets = [[material, mesh]]
	var body := BODY.new(first, "physical_radius")
	var view := body.physical()
	var old_view := view.flank()
	check_not_null(old_view, "the first body answers a flank view")
	old_view.set_jiggle_radius(0.3)
	check_approx(float(material.get_shader_parameter("jiggle_radius")), 0.3,
		"the first body carries the caller's radius")
	var second := _make_pony()
	var second_flank := _add_flank(second)
	body._bind(second, BODY_FORM.default_form(second))
	var new_view := view.flank()
	check_not_null(new_view, "the retarget answers the new body's flank view")
	check(new_view != old_view, "the retarget replaces the stale flank view")
	check_same(new_view.node(), second_flank, "the new view binds the new patch")
	check_null(material.get_shader_parameter("jiggle_radius"),
		"the old body's radius override is given back")
	root.remove_child(mesh)
	mesh.free()
	first.free()
	second.free()


func _check_nulls() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "empty")
	var view := body.physical()
	check_null(view.flank_node(), "a body with no flank child reads no flank node")
	check_null(view.flank(), "a missing raw flank answers no view")
	check_null(view.touch_body(), "a body with no touch body reads none")
	check_null(view.touch(), "a missing raw touch body answers no view")
	check_null(view.excitement(), "a body with no excitement reads none")
	check_null(view.secondary(), "a body with no gaze reads none")
	pony.free()


func _check_cuddle() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "cuddle")
	var view := body.physical()
	check(not view.cuddle_active(), "a fresh body has no cuddle marker")
	pony.set_meta("cuddle_active", true)
	check(view.cuddle_active(), "the marker is read off the current body")
	check(body.cuddling(), "the body reports the marker")
	view.clear_cuddle()
	check(not pony.has_meta("cuddle_active"), "the clear drops the marker")
	check(not view.cuddle_active(), "the cleared body reads no cuddle")
	var session := FakeCuddleSession.new()
	session.name = "CuddleSession"
	pony.add_child(session)
	check_same(view.cuddle_session(), session, "the cuddle session child is read")
	check(not view.cuddle_active() and not body.cuddling(), "an idle cuddle session reads inactive")
	session.enabled = true
	check(view.cuddle_active() and body.cuddling(), "an enabled cuddle session reads active")
	session.enabled = false
	session.blend = 0.5
	check(view.cuddle_active(), "a blending cuddle session reads active")
	session.blend = 0.0
	check(not view.cuddle_active(), "a stopped cuddle session reads inactive")
	pony.free()

	var meta_pony := _make_pony()
	var meta_body := BODY.new(meta_pony, "cuddle_meta")
	var meta_view := meta_body.physical()
	var meta_session := FakeCuddleSession.new()
	meta_session.enabled = true
	meta_pony.set_meta("cuddle_session", meta_session)
	check_same(meta_view.cuddle_session(), meta_session, "the meta cuddle session is read without a child")
	check(meta_view.cuddle_active(), "the meta session's enabled flag reads active")
	meta_session.enabled = false
	meta_session.blend = 0.5
	check(meta_view.cuddle_active(), "the meta session's blend reads active")
	meta_pony.free()
	meta_session.free()


func _check_petting_beat() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "petting")
	var view := body.physical()
	check(not view.petting(), "no touch body reads no petting")
	check_null(view.excitement_beat(), "no excitement reads no beat")
	var touch := FakeTouch.new()
	touch.name = "TouchBody"
	pony.add_child(touch)
	pony.touch_body = touch
	check(not view.petting(), "a resting touch body does not pet")
	touch.petting = true
	check(view.petting(), "the petting flag reads off the touch body")
	var excitement := Node.new()
	excitement.name = "Excitement"
	pony.add_child(excitement)
	pony.excitement = excitement
	check_null(view.excitement_beat(), "an excitement without a Beat reads null")
	var beat := Timer.new()
	beat.name = "Beat"
	excitement.add_child(beat)
	check_same(view.excitement_beat(), beat, "the excitement Beat follows the current body")
	pony.free()



