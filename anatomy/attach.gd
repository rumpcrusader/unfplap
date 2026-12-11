extends RefCounted
## Persistent anatomy attachment: the mesh, anchor, dock, fluid and visibility. One per
## controller. It owns nodes only; the controller still owns placement, shapes, coat and
## appearance setup and teardown.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const CLIMAX_FLUID := preload("res://mods/unfplap/anatomy/fluid.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/controller.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("anatomy/attach")

const ANATOMY_NAME := "UnfplapAnatomy"
const ANCHOR_NAME := "UnfplapAnatomyAnchor"
const FLUID_NAME := "UnfplapAnatomyFluid"
const VISIBILITY_POLL_S := 0.2
const IDLE_FLUID_COLOR := Color(0.9, 0.93, 1.0, 0.72)
## Idle heat discharge: drops leave the vulva along the ground under the fluid node's gravity.
## Count and speed follow the fixed discharge value.
const IDLE_FLUID_SPEED := 0.9
## Ignore the body ellipsoid for this long after a discharge spawn, so a drop leaving the vulva
## flies instead of sticking to the rump and creeping down to the tail.
const IDLE_FLUID_CLEAR_S := 0.2
## The fixed idle-heat droplet and discharge values; no settings row produces them.
const DRIP := 0.2
const FLUID_SIZE := 0.01
const FLUID_Y_SPEED := -0.03

var controller: CONTROLLER
var pony: Node3D

var mesh: MeshInstance3D
var skeleton: Skeleton3D
var bone_inverse := Transform3D.IDENTITY
var attached := false
## The game's dock, cached so detach restores its original visibility.
var dock: MeshInstance3D
var dock_was_visible := true
var fluid_node: CLIMAX_FLUID
var last_error := ""

var _visibility_init := false
var _shown := false
var _teats_shown := false
var _strip_shown := false
var _dock_style := ""
## True once the anatomy meshes carry the body's ownership marker, if it has one.
var _owned_marked := false


func setup(controller_node: CONTROLLER, pony_node: Node3D) -> void:
	controller = controller_node
	pony = pony_node


## Load the mare bits mesh and install it under `pony_hips`. The controller refines the mesh and
## wires placement/shapes/coat/appearance after this returns true.
func attach(mesh_path: String) -> bool:
	last_error = ""
	if attached:
		return true
	if not is_instance_valid(pony):
		last_error = "no pony"
		return false
	var skeleton_value := controller.handle().skeleton() if controller.handle() != null else null
	if skeleton_value == null:
		last_error = "no skeleton"
		return false
	skeleton = skeleton_value
	var bone := skeleton.find_bone("pony_hips")
	if bone < 0:
		last_error = "no pony_hips bone"
		return false
	var scene: PackedScene = load(mesh_path)
	if scene == null:
		last_error = "cannot load " + mesh_path
		L.error("%s", [last_error])
		return false
	var instance: Node = scene.instantiate()
	var found: MeshInstance3D = instance as MeshInstance3D
	if found == null:
		for child: Node in instance.find_children("*", "MeshInstance3D", true, false):
			found = child as MeshInstance3D
			break
	if found == null:
		instance.queue_free()
		last_error = "no mesh in asset"
		return false
	found.owner = null
	if found.get_parent() != null:
		found.get_parent().remove_child(found)
	if instance != found:
		instance.queue_free()
	found.name = ANATOMY_NAME
	var anchor := BoneAttachment3D.new()
	anchor.name = ANCHOR_NAME
	anchor.bone_name = "pony_hips"
	skeleton.add_child(anchor)
	anchor.add_child(found)
	mesh = found
	bone_inverse = skeleton.get_bone_global_rest(bone).affine_inverse()
	dock = controller.handle().dock() if controller.handle() != null else null
	if is_instance_valid(dock):
		dock_was_visible = dock.visible
	attached = true
	_visibility_init = false
	_owned_marked = false
	mark_owned()
	return true


## The body's far-mesh pass hides every mesh without its ownership marker, so anatomy parts
## carry it; they share the body's skeleton and need the same mark.
func mark_owned() -> void:
	if not attached or not is_instance_valid(pony) or not is_instance_valid(skeleton):
		return
	var key := str(pony.get_meta("anatomy_owned_meta", "")).strip_edges()
	if key.is_empty():
		return
	for node: Node in skeleton.find_children("UnfplapAnatomy*", "MeshInstance3D", true, false):
		(node as MeshInstance3D).set_meta(key, true)
	_owned_marked = true


func detach() -> void:
	_apply_dock(false)
	if is_instance_valid(fluid_node):
		fluid_node.queue_free()
	fluid_node = null
	if is_instance_valid(mesh):
		var anchor := mesh.get_parent()
		mesh.queue_free()
		mesh = null
		if is_instance_valid(anchor):
			anchor.queue_free()
	skeleton = null
	bone_inverse = Transform3D.IDENTITY
	attached = false
	_visibility_init = false
	_shown = false
	_teats_shown = false
	_strip_shown = false
	_owned_marked = false
	dock = null


func is_attached() -> bool:
	return attached


## Re-cache the presented body's dock after a same-body form revision. A form that swaps the drawn
## body can swap the game dock too; the old mesh must not stay the visibility target.
func refresh_dock() -> void:
	if not attached:
		return
	var next := controller.handle().dock() if controller.handle() != null else null
	if is_same(next, dock):
		return
	dock = next
	if is_instance_valid(dock):
		dock_was_visible = dock.visible


## True when the current poll has the mesh visible. Far meshes and act-only hiding both skip the
## idle heat display.
func visible() -> bool:
	return _shown


## Re-evaluate the mesh, dock and part visibility. The controller calls this at its visibility
## poll cadence and after attach/settings changes. A far mesh toggles visibility only: the
## attachment and its skeleton binding survive the near/far swap.
func apply_visibility(act_visible: bool) -> void:
	if not attached or not is_instance_valid(pony):
		return
	if not _owned_marked:
		mark_owned()
	var far := controller.handle().far_mesh_shown() if controller.handle() != null else false
	var teats_on := C.teats
	var strip_on := C.skin_strip
	var show := not far and act_visible
	var teats_show := show and teats_on
	var strip_show := show and strip_on
	var dock_style := C.dock_style
	var style_changed := dock_style != _dock_style
	_dock_style = dock_style
	if _visibility_init and show == _shown and teats_show == _teats_shown \
			and strip_show == _strip_shown and not style_changed:
		return
	_visibility_init = true
	_shown = show
	_teats_shown = teats_show
	_strip_shown = strip_show
	if is_instance_valid(mesh):
		mesh.visible = show
	_apply_dock(show)
	if is_instance_valid(controller):
		controller.apply_part_visibility(show, teats_on, strip_on)


## One persistent fluid node per pony, reused by every act and the idle heat discharge.
func fluid() -> CLIMAX_FLUID:
	if not attached or not is_instance_valid(pony):
		return null
	if not is_instance_valid(fluid_node):
		fluid_node = CLIMAX_FLUID.new()
		fluid_node.name = FLUID_NAME
		pony.add_child(fluid_node)
	fluid_node.skeleton = controller.handle().skeleton() if controller.handle() != null else null
	fluid_node.body_scale = controller.handle().scale() if controller.handle() != null else 1.0
	return fluid_node


func idle_discharge(count: int) -> void:
	if not C.anatomy_fluid:
		return
	if not is_instance_valid(pony) or not pony.is_inside_tree() or not is_instance_valid(mesh):
		return
	var amount := DRIP
	var node := fluid()
	if not is_instance_valid(node):
		return
	node.ground_y = pony.global_position.y
	var shots := maxi(1, int(round(float(count) * amount)))
	node.spray(_hole_point(), _discharge_direction(), shots,
		IDLE_FLUID_SPEED * amount, FLUID_SIZE,
		IDLE_FLUID_COLOR, IDLE_FLUID_CLEAR_S, FLUID_Y_SPEED)


func _apply_dock(anatomy_shown: bool) -> void:
	if not is_instance_valid(dock):
		return
	if not anatomy_shown:
		dock.visible = dock_was_visible
		return
	# A dock the game hid before anatomy attached (the princesses' fitted body hides it) stays
	# hidden: the anatomy must not re-show a dock the body art does not use.
	dock.visible = dock_was_visible and C.dock_style != "hide"


func _hole_point() -> Vector3:
	if is_instance_valid(controller):
		return controller.hole_point(0.0)
	return Vector3.ZERO


func _hole_rear() -> Vector3:
	if is_instance_valid(controller):
		return controller.hole_rear(0.0)
	return Vector3.BACK


## Horizontal direction away from the body. The anatomy mesh's own rear axis is used unless it
## points back into the body; the vertical speed is the fixed fluid value.
func _discharge_direction() -> Vector3:
	var rear := _hole_rear()
	var out := Vector3(rear.x, 0.0, rear.z)
	if out.length_squared() < 0.000001:
		out = Vector3.BACK
	out = out.normalized()
	if is_instance_valid(pony):
		var away := _hole_point() - pony.global_position
		away.y = 0.0
		if away.length_squared() > 0.000001 and out.dot(away.normalized()) < 0.0:
			out = -out
	return out
