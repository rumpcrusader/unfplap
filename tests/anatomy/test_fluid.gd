extends "res://mods/unfplap/tests/support/suite.gd"
## The climax fluid's pooled tail: static drops are not redrawn, the fade and a removal are, and
## the in-place compaction keeps the drops that survive.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_fluid.gd

const FLUID := preload("res://mods/unfplap/anatomy/mare/shell/fluid.gd")


func run() -> void:
	var fluid := FLUID.new()
	root.add_child(fluid)
	_check_spray(fluid)
	_check_tail(fluid)
	_check_compaction(fluid)
	_check_leak(fluid)
	fluid.clear()
	root.remove_child(fluid)
	fluid.free()
	if failures == 0:
		print("ANATOMY_FLUID_PASS")
	finish()


## A spray becomes visible and the first pooled tick draws the settled shape.
func _check_spray(fluid: FLUID) -> void:
	fluid.spray(Vector3(0.0, 10.0, 0.0), Vector3.BACK, 3, 0.1, 0.01, Color.WHITE)
	check_eq(fluid._drops.size(), 3, "a spray adds its drops")
	check(fluid.is_physics_processing(), "a spray turns the node on")
	fluid._physics_process(1.0 / 60.0)
	check_eq(fluid._multi.visible_instance_count, 3, "the draw shows every drop")
	check(fluid._writes > 0, "a flying drop writes its instance")
	for index in 3:
		var drop: Dictionary = fluid._drops[index]
		drop.state = FLUID.POOLED
		drop.age = 0.0
		drop.at = Vector3(float(index), 0.002, 0.0)
		fluid._drops[index] = drop
	fluid._physics_process(1.0 / 60.0)
	check(fluid._writes > 0, "a pooled drop settles its shape")


## A settled pool is static: only the fade and a removal write.
func _check_tail(fluid: FLUID) -> void:
	for index in fluid._drops.size():
		var drop: Dictionary = fluid._drops[index]
		drop.age = 5.0
		fluid._drops[index] = drop
	fluid._physics_process(1.0 / 60.0)
	check_eq(fluid._writes, 0, "a settled pool writes nothing")
	var fading: Dictionary = fluid._drops[0]
	fading.age = fluid.POOL_SECONDS + 0.1
	fluid._drops[0] = fading
	fluid._physics_process(1.0 / 60.0)
	check(fluid._writes > 0, "the fade writes its alpha")
	var expiring: Dictionary = fluid._drops[0]
	expiring.age = fluid.POOL_SECONDS + fluid.FADE_SECONDS + 0.1
	fluid._drops[0] = expiring
	fluid._physics_process(1.0 / 60.0)
	check_eq(fluid._drops.size(), 2, "an expired pool is removed")
	check(fluid._writes > 0, "a removal rewrites the shifted instances")


## Compaction keeps the survivors in order when a middle drop expires.
func _check_compaction(fluid: FLUID) -> void:
	fluid.clear()
	fluid.spray(Vector3.ZERO, Vector3.BACK, 3, 0.0, 0.01, Color.WHITE)
	for index in 3:
		var drop: Dictionary = fluid._drops[index]
		drop.state = FLUID.POOLED
		drop.age = 5.0
		drop.at = Vector3(float(index), 0.002, 0.0)
		fluid._drops[index] = drop
	var middle: Dictionary = fluid._drops[1]
	middle.age = fluid.POOL_SECONDS + fluid.FADE_SECONDS + 0.1
	fluid._drops[1] = middle
	fluid._physics_process(1.0 / 60.0)
	check_eq(fluid._drops.size(), 2, "the middle drop is removed")
	check_approx(float(fluid._drops[0].at.x), 0.0, "the first drop keeps its place")
	check_approx(float(fluid._drops[1].at.x), 2.0, "the last drop shifts into the middle")


## A drip that runs out is removed in place while its drops stay.
func _check_leak(fluid: FLUID) -> void:
	fluid.clear()
	fluid.drip(func() -> Vector3: return Vector3(0.0, 10.0, 0.0), 0.05, 10.0, 0.01, Color.WHITE)
	check_eq(fluid._leaks.size(), 1, "a drip arms one leak")
	fluid._physics_process(0.1)
	check_eq(fluid._leaks.size(), 0, "the finished leak is removed")
	check(fluid._drops.size() > 0, "the finished leak leaves its drops")
