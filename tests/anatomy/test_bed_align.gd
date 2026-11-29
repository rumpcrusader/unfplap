extends "res://mods/unfplap/tests/support/suite.gd"
## The bed holder's placement, measured on the real part mesh. A lying act puts her opening's rear
## axis steeply upward, so the holder's roll reference must still put the shaft's dorsal side up off
## the mattress. The pivot sits `shaft - penetration` behind her lips and the tip lands exactly
## `penetration` past them.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_bed_align.gd

const PLAYER := preload("res://mods/unfplap/anatomy/player.gd")

## Her opening and rear axis as the live bed act reported them, in world metres: up and back over
## her hips, which is what makes the world up a nearly parallel roll reference.
const TARGET := Vector3(0.0, 0.2, 0.0)
const REAR := Vector3(0.0, 0.588, -0.809)
const PENETRATION := 0.08


func _make_part() -> PLAYER:
	var part := PLAYER.new()
	root.add_child(part)
	part.set_process(false)
	part.set_physics_process(false)
	var scene: PackedScene = load(PLAYER.MESH_PATH)
	var instance: Node = scene.instantiate()
	var meshes: Array = instance.find_children("*", "MeshInstance3D", true, false)
	var mesh: MeshInstance3D = meshes[0] if not meshes.is_empty() else instance as MeshInstance3D
	if instance != mesh:
		instance.queue_free()
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(mesh)
	mesh.visible = true
	part._mesh = mesh
	part._scale = 1.0
	part._setting_scale = 1.0
	part._part_length_scale = 1.0
	return part


func run() -> void:
	var part := _make_part()
	var anchor := Node3D.new()
	root.add_child(anchor)
	var rear := REAR.normalized()
	part.track(TARGET, rear, Vector3.UP, true, PENETRATION, 0.016, anchor)
	var length := part.shaft_length_m()
	var pivot := part.root_now()
	var tip := part.tip_center()
	var want_pivot := TARGET + rear * (length - PENETRATION)
	var want_tip := TARGET - rear * PENETRATION
	check(pivot.distance_to(want_pivot) < 0.001,
		"the bed pivot sits shaft - penetration behind her lips: want %s got %s (len %.4f)" % [
			str(want_pivot), str(pivot), length])
	check(tip.distance_to(want_tip) < 0.001,
		"the bed tip lands penetration past her lips: want %s got %s" % [str(want_tip), str(tip)])
	# The dorsal side is the mesh's own up after the shaft is straightened onto the holder's axis:
	# square to the shaft and on the up side of it, and the holder's roll follows the up it is given.
	var dorsal: Vector3 = part._mesh.global_transform.basis.y.normalized()
	check(dorsal.dot(rear) < 0.2, "the dorsal side is square to the shaft: %.3f" % dorsal.dot(rear))
	check(dorsal.dot(Vector3.UP) > 0.3,
		"the shaft's dorsal side faces up off the mattress: dot=%.3f" % dorsal.dot(Vector3.UP))
	part.track(TARGET, rear, -Vector3.UP, true, PENETRATION, 0.016, anchor)
	var flipped: Vector3 = part._mesh.global_transform.basis.y.normalized()
	check(flipped.dot(Vector3.UP) < -0.3,
		"the holder's roll follows the up it is handed: dot=%.3f" % flipped.dot(Vector3.UP))
	check(part.hip_offset_wanted().is_zero_approx(),
		"a bed-held part asks for no pelvis offset: got %s" % str(part.hip_offset_wanted()))
	check(part.hip_offset_applied.is_zero_approx(),
		"a bed-held part records no applied pelvis offset: got %s" % str(part.hip_offset_applied))
	finish()
