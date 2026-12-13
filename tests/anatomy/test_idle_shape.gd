extends "res://mods/unfplap/tests/support/suite.gd"
## The idle shape animation: the cached resting openness, one wink burst and the act suppression.
## The heat node owns the schedule; `tests/heat` pins that half.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_idle_shape.gd

const HEAT_NODE := preload("res://mods/unfplap/heat/node.gd")
const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")


func run() -> void:
	var pony := Node3D.new()
	var host := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	root.add_child(pony)
	root.add_child(host)
	host.add_child(mesh)
	var shapes := SHAPES.new()
	shapes.setup(host)
	shapes.set_mesh(mesh)

	var rest_open := HEAT_NODE.REST_OPEN
	shapes.set_idle_rest(rest_open)
	check(is_equal_approx(shapes.wink_amount(), rest_open),
		"the idle rest opens the closed lips by the same share")

	shapes.wink_burst(2, Callable())
	check(shapes.tween_running(), "an idle burst builds its tween")
	shapes.drive(0.5)
	check(is_equal_approx(float(shapes.wink_amount()), 0.0), "the act's drive clears the idle wink")

	root.remove_child(pony)
	pony.free()
	root.remove_child(host)
	host.free()
	finish()
