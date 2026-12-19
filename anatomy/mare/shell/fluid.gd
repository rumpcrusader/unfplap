extends Node3D
## integration: climax droplets with real motion: they fly
## under gravity and drag, stick where they hit her body and creep down it, drop off her underside,
## and pool on the ground before fading. Her body is an ellipsoid that rides her hips, so stuck
## drops move with her.

const PERF := preload("res://mods/unfplap/shared/perf.gd")

const MAX_DROPS := 220
## The fixed opacity multiplier on every fluid droplet; no settings row produces it.
const FLUID_ALPHA := 0.4
const GRAVITY := 3.4
const DRAG := 0.5
const CREEP := 0.035
const POOL_SECONDS := 16.0
const SPREAD_SECONDS := 3.0
const FADE_SECONDS := 4.0
const LET_GO := -0.72
## integration: her rear half in the shared body's rest space, scaled by the pony's body_scale.
const BODY_CENTRE := Vector3(0.0, 0.47, 0.12)
const BODY_RADII := Vector3(0.165, 0.175, 0.215)

enum { FLYING, STUCK, POOLED }

var skeleton: Skeleton3D
var ground_y := 0.0
## integration: the shared body ellipsoid is authored at scale 1.
var body_scale := 1.0

var _hips := -1
var _drops: Array[Dictionary] = []
var _leaks: Array[Dictionary] = []
var _multi: MultiMesh
## True when every visible instance must be written: an index shifted or the first draw runs.
var _full_redraw := true
## The instance writes of the last draw, for the suite's quiet-tail check.
var _writes := 0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 5
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.roughness = 0.15
	material.metallic_specular = 0.9
	material.emission_enabled = true
	material.emission = Color(0.34, 0.34, 0.32)
	mesh.material = material
	_multi = MultiMesh.new()
	_multi.transform_format = MultiMesh.TRANSFORM_3D
	_multi.use_colors = true
	_multi.mesh = mesh
	_multi.instance_count = MAX_DROPS
	_multi.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.multimesh = _multi
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	add_child(view)
	set_physics_process(false)


func _centre() -> Vector3:
	return BODY_CENTRE * body_scale


func _radii() -> Vector3:
	return BODY_RADII * body_scale


## `clear_seconds` lets a fresh drop ignore the body ellipsoid while it leaves the vulva, and
## `y_speed` replaces the direction's vertical component verbatim.
func spray(at: Vector3, direction: Vector3, count: int, speed: float, size: float, color: Color,
		clear_seconds := 0.0, y_speed := NAN) -> void:
	set_physics_process(true)
	for i in count:
		var spread := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.2
		var along := (direction.normalized() + spread).normalized()
		var velocity := along * speed * randf_range(0.55, 1.0)
		if not is_nan(y_speed):
			velocity.y = y_speed
		_add(at, velocity, size * randf_range(0.7, 1.3), color, clear_seconds)


func drip(source: Callable, seconds: float, per_second: float, size: float, color: Color) -> void:
	_leaks.append({"source": source, "left": seconds, "rate": per_second, "due": 0.0,
		"size": size, "color": color})
	set_physics_process(true)


func clear() -> void:
	_drops.clear()
	_leaks.clear()
	_full_redraw = true
	if is_instance_valid(_multi):
		_multi.visible_instance_count = 0
	set_physics_process(false)


func _add(at: Vector3, velocity: Vector3, size: float, color: Color,
		clear_seconds := 0.0) -> void:
	color.a = clampf(color.a * FLUID_ALPHA, 0.0, 1.0)
	if color.a <= 0.0:
		return
	if _drops.size() >= MAX_DROPS:
		_drops.remove_at(0)
		_full_redraw = true
	_drops.append({"at": at, "velocity": velocity, "size": size, "color": color, "state": FLYING,
		"local": Vector3.ZERO, "age": 0.0, "clear": clear_seconds})


## integration: rest space to the world through her hips, as they are posed now.
func _body_frame() -> Transform3D:
	if not is_instance_valid(skeleton):
		return Transform3D.IDENTITY
	if _hips < 0:
		_hips = skeleton.find_bone("pony_hips")
	if _hips < 0:
		return skeleton.global_transform
	return skeleton.global_transform * skeleton.get_bone_global_pose(_hips) \
		* skeleton.get_bone_global_rest(_hips).affine_inverse()


func _physics_process(delta: float) -> void:
	if _drops.is_empty() and _leaks.is_empty():
		set_physics_process(false)
		return
	PERF.begin("climax_fluid")
	for leak: Dictionary in _leaks:
		leak.left -= delta
		leak.due += delta * float(leak.rate)
		while leak.due >= 1.0:
			leak.due -= 1.0
			var point: Vector3 = (leak.source as Callable).call()
			_add(point, Vector3(randf_range(-0.03, 0.03), -0.05, randf_range(-0.03, 0.03)),
				float(leak.size) * randf_range(0.8, 1.25), leak.color)
	var leak_write := 0
	for read in _leaks.size():
		var leak: Dictionary = _leaks[read]
		if float(leak.left) > 0.0 and (leak.source as Callable).is_valid():
			_leaks[leak_write] = leak
			leak_write += 1
	if leak_write != _leaks.size():
		_leaks.resize(leak_write)
	var frame := _body_frame()
	var inverse := frame.affine_inverse()
	var write := 0
	for read in _drops.size():
		var drop: Dictionary = _drops[read]
		drop.age += delta
		match int(drop.state):
			FLYING:
				_fly(drop, frame, inverse, delta)
			STUCK:
				_creep(drop, frame, inverse, delta)
		if int(drop.state) != POOLED or float(drop.age) < POOL_SECONDS + FADE_SECONDS:
			_drops[write] = drop
			write += 1
	if write != _drops.size():
		_drops.resize(write)
		_full_redraw = true
	_draw_drops(delta)
	if _drops.is_empty() and _leaks.is_empty():
		set_physics_process(false)
	PERF.end("climax_fluid")


func _fly(drop: Dictionary, frame: Transform3D, inverse: Transform3D, delta: float) -> void:
	var velocity: Vector3 = drop.velocity
	velocity += Vector3.DOWN * GRAVITY * delta - velocity * DRAG * delta
	var at: Vector3 = drop.at + velocity * delta
	drop.velocity = velocity
	drop.at = at
	if at.y <= ground_y + 0.002:
		drop.at = Vector3(at.x, ground_y + 0.002, at.z)
		drop.state = POOLED
		drop.age = 0.0
		return
	var clear := float(drop.get("clear", 0.0))
	if clear > 0.0:
		drop["clear"] = maxf(clear - delta, 0.0)
		return
	var local: Vector3 = inverse * at
	var inside: Vector3 = (local - _centre()) / _radii()
	if inside.length() < 1.0:
		drop.local = _centre() + inside.normalized() * _radii()
		drop.state = STUCK
		drop.at = frame * (drop.local as Vector3)


func _creep(drop: Dictionary, frame: Transform3D, inverse: Transform3D, delta: float) -> void:
	var local: Vector3 = drop.local
	var unit: Vector3 = ((local - _centre()) / _radii()).normalized()
	var normal: Vector3 = (unit / _radii()).normalized()
	var down: Vector3 = (inverse.basis * Vector3.DOWN).normalized()
	var slide := down - normal * down.dot(normal)
	local += slide * CREEP * delta
	drop.local = _centre() + ((local - _centre()) / _radii()).normalized() * _radii()
	drop.at = frame * (drop.local as Vector3)
	if normal.dot(-down) < LET_GO:
		drop.state = FLYING
		drop.velocity = Vector3.DOWN * 0.1


func _draw_drops(delta: float) -> void:
	var count := _drops.size()
	if _multi.visible_instance_count != count:
		_multi.visible_instance_count = count
	var full := _full_redraw
	_full_redraw = false
	_writes = 0
	for i in count:
		var drop: Dictionary = _drops[i]
		var state := int(drop.state)
		var age := float(drop.age)
		var write_transform := full or state != POOLED
		var write_color := full or state != POOLED
		if state == POOLED:
			# The spread settles at SPREAD_SECONDS and the fade starts at POOL_SECONDS; between
			# them the transform and color are constant.
			write_transform = full or age < SPREAD_SECONDS + delta
			write_color = full or age >= POOL_SECONDS
		var size: float = drop.size
		var shape := Basis.IDENTITY.scaled(Vector3.ONE * size)
		var color: Color = drop.color
		match state:
			FLYING:
				var velocity: Vector3 = drop.velocity
				if velocity.length() > 0.2:
					var along := velocity.normalized()
					var side := along.cross(Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT).normalized()
					shape = Basis(side, along.cross(side), along) * Basis.IDENTITY.scaled(
						Vector3(size, size, size * (1.0 + minf(velocity.length(), 2.0))))
			POOLED:
				var fade := clampf((POOL_SECONDS + FADE_SECONDS - age) / FADE_SECONDS, 0.0, 1.0)
				var spread := size * (1.8 + minf(age, SPREAD_SECONDS) * 0.4)
				shape = Basis.IDENTITY.scaled(Vector3(spread, size * 0.25, spread))
				color.a *= fade
		if write_transform:
			_multi.set_instance_transform(i, Transform3D(shape, drop.at))
			_writes += 1
		if write_color:
			_multi.set_instance_color(i, color)
			_writes += 1
