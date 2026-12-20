extends RefCounted
## Persistent anatomy shape state: the mare bits mesh, the closed/idle/fill/grip drive, Anon's
## shaft mask and the anal keys. It owns the tweens on the anatomy node and exposes the
## opening queries the act and coat use.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const GEOMETRY := preload("res://mods/unfplap/anatomy/mare/shell/geometry.gd")

const WINKING_CUT_DEPTH := 0.07
const WINKING_CUT_FILLED := 0.9
## The clitoris hood's own blend band: shut from the act's resting openness up, out below it.
const CLIT_HOOD_FROM := 0.3
const CLIT_HOOD_TO := 0.6
## The fixed idle-wink opening and timing; no settings row produces them.
const WINK_OPEN := 0.9
const WINK_TIMING := 1.3
## The soft-touch reaction's beat, split into one opening and one closing half.
const REACT_BEAT_S := 0.45

var host: Node
var mesh: MeshInstance3D

var _anal_local := 0.0
var _anal_mouth := GEOMETRY.V2_ANAL_RING_BASE
var _shaft_pivot := Vector3.ZERO
var _shaft_axis := Vector3.ZERO
var _shaft_length := 0.0
var _shaft_radii := PackedFloat32Array()
var _closed := 1.0
var _rest := 1.0
## The idle rest, pushed by the heat node and never read from Settings here.
var _idle_rest_open := 0.0
var _wink_amount := 0.0
## External shape overrides, negative when none; the live base keeps updating underneath them.
var _wink_override := -1.0
var _clench_override := -1.0
var _idle_wink := false
var _fill := 0.0
var _wide := 0.0
var _hole_target := 0.0
var _lip_radius := GEOMETRY.WINKING_LIP_RADIUS
## The derived clitoris shapes, resolved with the mesh; -1 when it has none.
var _clit_open_shape := -1
var _clit_hood_shape := -1
var _clit_out_shape := -1
## The remaining blend-shape indices resolved with the mesh; -1 when a shape is absent. Looking
## them up by name each step was the shell's hottest fixed-step work.
var _closed_shape := -1
var _wink_shape := -1
var _stretch_shape := -1
var _anal_open_shape := -1
var _anal_stretch_shape := -1
var _anal_over_shape := -1
var _anal_extreme_shape := -1
var _ponut_scale_shape := -1
var _stretch_cleared := false
## The last anal radius applied to the mesh; a repeated radius writes nothing.
var _anal_local_valid := false
## The last main blend-shape values written; a repeated drive writes no blend shape.
var _closed_written := -1.0
var _wink_written := -1.0
var _hole_written := -1.0
var _hole_material_id := 0
## The live depth-cut value applied to the inner wall; the clit/folds keep true raster depth.
var _cut := 0.0
var _cut_written := -1.0
var _cut_material_id := 0
## The published shaft mask state, so repeated clears write nothing.
var _shaft_on := false
var _zero_radii := PackedFloat32Array()
var _tween: Tween
## The grip and anal tuning, read on setup/live and never on the per-frame shape drive.
var _vulva_hug_mm := 0.0
var _anal_hug_mm := 0.0
var _anal_aim_mm := 0.0
var _anal_scale := 1.0


func setup(host_node: Node) -> void:
	host = host_node


## Read the shape tuning once; a live edit applies on the next refresh.
func read_settings() -> void:
	_vulva_hug_mm = C.vulva_hug_mm
	_anal_hug_mm = C.anal_hug_mm
	_anal_aim_mm = C.anal_aim_mm
	_anal_scale = C.anal_scale


func set_mesh(mesh_node: MeshInstance3D) -> void:
	read_settings()
	mesh = mesh_node
	_anal_mouth = GEOMETRY.V2_ANAL_RING_BASE
	_anal_local = 0.0
	_lip_radius = _measure_lip_radius()
	_clit_open_shape = mesh.find_blend_shape_by_name("clit_open")
	_clit_hood_shape = mesh.find_blend_shape_by_name("clit_hood")
	_clit_out_shape = mesh.find_blend_shape_by_name("clit_out")
	_closed_shape = mesh.find_blend_shape_by_name("closed")
	_wink_shape = mesh.find_blend_shape_by_name("wink")
	_stretch_shape = mesh.find_blend_shape_by_name("stretch")
	_anal_open_shape = mesh.find_blend_shape_by_name("anal_open")
	_anal_stretch_shape = mesh.find_blend_shape_by_name("anal_stretch")
	_anal_over_shape = mesh.find_blend_shape_by_name("anal_overstretch")
	_anal_extreme_shape = mesh.find_blend_shape_by_name("anal_extreme")
	_ponut_scale_shape = mesh.find_blend_shape_by_name("ponut_scale")
	_stretch_cleared = false
	_anal_local_valid = false
	_closed_written = -1.0
	_wink_written = -1.0
	_hole_written = -1.0
	_hole_material_id = 0
	_cut_written = -1.0
	_cut_material_id = 0
	_shaft_on = false
	_apply_winking_shape()
	_apply_anal_shape(0.0)
	_anal_local_valid = true


func clear_mesh() -> void:
	mesh = null
	_anal_local = 0.0
	_anal_mouth = GEOMETRY.V2_ANAL_RING_BASE
	_lip_radius = GEOMETRY.WINKING_LIP_RADIUS
	_clit_open_shape = -1
	_clit_hood_shape = -1
	_clit_out_shape = -1
	_closed_shape = -1
	_wink_shape = -1
	_stretch_shape = -1
	_anal_open_shape = -1
	_anal_stretch_shape = -1
	_anal_over_shape = -1
	_anal_extreme_shape = -1
	_ponut_scale_shape = -1
	_stretch_cleared = false
	_anal_local_valid = false
	_cut = 0.0
	_cut_written = -1.0
	_cut_material_id = 0
	_closed_written = -1.0
	_wink_written = -1.0
	_hole_written = -1.0
	_hole_material_id = 0
	_shaft_on = false
	_closed = 1.0
	_rest = 1.0
	_wink_amount = 0.0
	_wink_override = -1.0
	_clench_override = -1.0
	_idle_wink = false
	_fill = 0.0
	_wide = 0.0
	_hole_target = 0.0
	_shaft_pivot = Vector3.ZERO
	_shaft_axis = Vector3.ZERO
	_shaft_length = 0.0
	_shaft_radii = PackedFloat32Array()
	if _tween != null:
		_tween.kill()
	_tween = null


func winking_mesh() -> MeshInstance3D:
	return mesh


func lip_radius() -> float:
	return _lip_radius


func anal_local() -> float:
	return _anal_local


func anal_mouth() -> Vector3:
	return _anal_mouth


func hole_target() -> float:
	return _hole_target


func wink_amount() -> float:
	return applied_wink()


## The rendered closed weight driving the coat cut: the override when set, else the live base.
func closed_amount() -> float:
	return applied_clench()


## Set the external shape overrides; a negative value clears that layer. The base drive, tween
## and idle phase keep updating underneath, so clearing returns to the live state.
func set_overrides(wink: float, clench: float) -> void:
	_wink_override = -1.0 if wink < 0.0 else clampf(wink, 0.0, 1.0)
	_clench_override = -1.0 if clench < 0.0 else clampf(clench, 0.0, 1.0)
	_apply_winking_shape()


## The wink weight currently rendered: the override when set, else the live base.
func applied_wink() -> float:
	if _wink_override >= 0.0:
		return _wink_override
	return clampf(_wink_amount, 0.0, 1.0)


## The closed weight currently rendered: the override when set, else the live base.
func applied_clench() -> float:
	if _clench_override >= 0.0:
		return _clench_override
	return clampf(_closed, 0.0, 1.0)


func wide() -> float:
	return _wide


func tween_running() -> bool:
	return _tween != null and _tween.is_running()


## Reapply the blend shapes and the shader cut after the material is rebuilt.
func refresh_winking() -> void:
	_closed_written = -1.0
	_wink_written = -1.0
	_cut_written = -1.0
	_cut_material_id = 0
	_apply_winking_shape()


## Reapply the current anal keys after the mesh or material is rebuilt.
func refresh_anal() -> void:
	_apply_anal_shape(_anal_local)


func hole_local(mix: float) -> Vector3:
	var t := clampf(mix, 0.0, 1.0)
	var local := GEOMETRY.WINKING_OPENING.lerp(_anal_mouth, t)
	if is_instance_valid(mesh):
		var scale := maxf(mesh.global_transform.basis.get_scale().y, 0.0001)
		local += Vector3(0.0, _anal_aim_mm / 1000.0 * t / scale, 0.0)
	return local


func hole_point(mix := 0.0) -> Vector3:
	if not is_instance_valid(mesh):
		return Vector3.ZERO
	var point := mesh.global_transform * GEOMETRY.WINKING_OPENING
	var t := clampf(mix, 0.0, 1.0)
	var anal := mesh.global_transform * _anal_mouth
	anal += mesh.global_transform.basis.y.normalized() * (_anal_aim_mm / 1000.0)
	return point.lerp(anal, t)


func hole_rear() -> Vector3:
	if not is_instance_valid(mesh):
		return Vector3.BACK
	return mesh.global_basis.z.normalized()


func set_closed(value: float) -> void:
	_idle_wink = false
	_closed = clampf(value, 0.0, 1.0)
	_apply_winking_shape()


## Idle heat crossfade: 0 is resting closed, 1 the authored open shape.
## The cut stays off here: it pulls the pink interior, clitoris included, through the lips.
func set_idle_wink(amount: float) -> void:
	_wink_amount = clampf(amount, 0.0, 1.0)
	_idle_wink = true
	_closed = 1.0 - _wink_amount
	_apply_winking_shape()


## The heat node's resting openness. It applies on the next idle beat, not mid-tween.
func set_idle_rest(open: float) -> void:
	_idle_rest_open = clampf(open, 0.0, 1.0)
	if tween_running():
		return
	if not is_equal_approx(_wink_amount, _idle_rest_open):
		set_idle_wink(_idle_rest_open)


func drive(closed: float) -> void:
	_idle_wink = false
	_wink_amount = 0.0
	_rest = clampf(closed, 0.0, 1.0)
	if _tween != null:
		_tween.kill()
	set_closed(_rest)


func animate(target: float, seconds: float) -> void:
	if not is_instance_valid(mesh) or not is_instance_valid(host):
		return
	_idle_wink = false
	_wink_amount = 0.0
	_rest = clampf(target, 0.0, 1.0)
	if _tween != null:
		_tween.kill()
	_apply_winking_shape()
	_tween = host.create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(set_closed, _closed, _rest, seconds)


## Idle heat wink: each beat gets its own depth and timing, so a double or triple reads as
## separate beats. `on_peak` fires at the first beat's peak, not at the start of the opening.
func wink_burst(count: int, on_peak: Callable) -> void:
	if not is_instance_valid(mesh) or not is_instance_valid(host):
		return
	if _tween != null:
		_tween.kill()
	# AFTERGLOW/RESTORE can still hold the act's grip. Clear it so the idle wink reads as a wink.
	if _fill > 0.0 or _wide > 0.0:
		clear_part()
	var beats := maxi(count, 1)
	var open := WINK_OPEN
	var timing := WINK_TIMING
	_tween = host.create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var from := _wink_amount
	for i in beats:
		var peak := open
		var opening := _tween.tween_method(set_idle_wink, from, peak,
			randf_range(0.18, 0.38) * timing)
		opening.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if i == 0 and on_peak.is_valid():
			_tween.tween_callback(on_peak.bind(beats))
		_tween.tween_interval(randf_range(0.08, 0.18) * timing)
		var closing := _tween.tween_method(set_idle_wink, peak, _idle_rest_open,
			randf_range(0.22, 0.45) * timing)
		closing.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		if i < beats - 1:
			_tween.tween_interval(randf_range(0.08, 0.18) * timing)
		from = _idle_rest_open


## Open the lips to the shaft's actual radius: world metres in, solved against the measured lip
## radius so the opening reaches it while the outer silhouette keeps its shape.
func set_grip(shaft_radius: float) -> void:
	_wide = maxf(shaft_radius, 0.0)
	if not is_instance_valid(mesh):
		_hole_target = 0.0
		return
	var scale := maxf(mesh.global_transform.basis.get_scale().x, 0.0001)
	var hug := _vulva_hug_mm / 1000.0 if shaft_radius > 0.0 else 0.0
	var local := maxf(shaft_radius + hug, 0.0) / scale
	# The coat spread reads this, so it clears even when the material is not there yet.
	_hole_target = local
	# No blend shape at all: it scales the whole mesh. The shader opens the hole by translating
	# the rim band outward to the measured shaft radius.
	if _stretch_shape >= 0 and not _stretch_cleared:
		mesh.set_blend_shape_value(_stretch_shape, 0.0)
		_stretch_cleared = true
	var material := mesh.get_surface_override_material(0) as ShaderMaterial
	if material == null:
		_hole_material_id = 0
		_hole_written = -1.0
		return
	var material_id := material.get_instance_id()
	if _hole_material_id == material_id and is_equal_approx(_hole_written, local):
		return
	_hole_material_id = material_id
	_hole_written = local
	material.set_shader_parameter("hole_target", local)


## Publish Anon's shaft; `radii` are world metres from base to tip.
func set_shaft(pivot: Vector3, axis: Vector3, length: float, radii: PackedFloat32Array) -> void:
	_shaft_pivot = pivot
	_shaft_axis = axis
	_shaft_length = length
	_shaft_radii = radii
	_shaft_on = true
	if not is_instance_valid(mesh):
		return
	var material := mesh.get_surface_override_material(0) as ShaderMaterial
	if material == null:
		return
	material.set_shader_parameter("shaft_pivot", _shaft_pivot)
	material.set_shader_parameter("shaft_axis", _shaft_axis)
	material.set_shader_parameter("shaft_length", _shaft_length)
	material.set_shader_parameter("shaft_radii", _shaft_radii)


func clear_shaft() -> void:
	if not _shaft_on:
		return
	_shaft_on = false
	_shaft_pivot = Vector3.ZERO
	_shaft_axis = Vector3.ZERO
	_shaft_length = 0.0
	if _zero_radii.size() != 8:
		_zero_radii.resize(8)
	_shaft_radii = _zero_radii
	if not is_instance_valid(mesh):
		return
	var material := mesh.get_surface_override_material(0) as ShaderMaterial
	if material == null:
		return
	material.set_shader_parameter("shaft_pivot", Vector3.ZERO)
	material.set_shader_parameter("shaft_axis", Vector3.ZERO)
	material.set_shader_parameter("shaft_length", 0.0)
	material.set_shader_parameter("shaft_radii", _zero_radii)


func set_fill(fill: float) -> void:
	_fill = clampf(fill, 0.0, 1.0)
	# The blend shapes read the closed/wink values; only the shader cut reads the fill.
	_apply_winking_cut()


func _apply_winking_shape() -> void:
	if not is_instance_valid(mesh):
		return
	var closed := applied_clench()
	# The lips read `closed` directly; the clitoris needs its own shapes so the shared weight cannot
	# leave it half-tucked: the open form cancels the rest, the hood adds the tucked form, and the
	# out shape clears the fold surface while it is out.
	if not is_equal_approx(_closed_written, closed):
		_closed_written = closed
		if _closed_shape >= 0:
			mesh.set_blend_shape_value(_closed_shape, closed)
		var hood := smoothstep(CLIT_HOOD_FROM, CLIT_HOOD_TO, closed)
		if _clit_open_shape >= 0:
			mesh.set_blend_shape_value(_clit_open_shape, maxf(closed - hood, 0.0))
		if _clit_hood_shape >= 0:
			mesh.set_blend_shape_value(_clit_hood_shape, maxf(hood - closed, 0.0))
		if _clit_out_shape >= 0:
			mesh.set_blend_shape_value(_clit_out_shape, maxf(1.0 - hood, 0.0))
	var wink := applied_wink()
	if not is_equal_approx(_wink_written, wink):
		_wink_written = wink
		if _wink_shape >= 0:
			mesh.set_blend_shape_value(_wink_shape, wink)
	_apply_winking_cut()


## The depth cut depends on the live fill and the mesh scale, not on the blend-shape writes.
func _apply_winking_cut() -> void:
	if not is_instance_valid(mesh):
		return
	var material := mesh.get_surface_override_material(0) as ShaderMaterial
	_cut = 0.0
	if material != null:
		# The depth cut is the act's shaft opening only. The idle wink drives the base closed
		# weight too, so keep the cut fully off while the idle crossfade owns the shapes; an
		# explicit override owns the cut instead.
		var override_on := _wink_override >= 0.0 or _clench_override >= 0.0
		var open := 0.0 if _idle_wink and not override_on \
			else smoothstep(0.0, 0.4, 1.0 - applied_clench())
		var filled := lerpf(1.0, WINKING_CUT_FILLED, smoothstep(0.5, 1.0, _fill))
		_cut = WINKING_CUT_DEPTH * open * filled * mesh.global_transform.basis.get_scale().x
		var material_id := material.get_instance_id()
		if _cut_material_id == material_id and is_equal_approx(_cut_written, _cut):
			return
		_cut_material_id = material_id
		_cut_written = _cut
		material.set_shader_parameter("cut_depth", _cut)


## Drive the anal blend shapes from the real shaft radius. Each key starts where the
## previous one ends, so the hole grows continuously into the overstretch and extreme scales.
func set_anal_grip(shaft_radius: float) -> void:
	if not is_instance_valid(mesh):
		return
	var scale := maxf(mesh.global_transform.basis.get_scale().x, 0.0001)
	var hug := _anal_hug_mm / 1000.0 if shaft_radius > 0.0 else 0.0
	var next := maxf(shaft_radius + hug, 0.0) / scale
	if _anal_local_valid and is_equal_approx(next, _anal_local):
		return
	_anal_local = next
	_anal_local_valid = true
	_apply_anal_shape(_anal_local)


## Set the anal keys and the independent ponut scale, which fades as the extreme key takes over.
func _apply_anal_shape(local: float) -> void:
	if not is_instance_valid(mesh):
		return
	var weights := GEOMETRY.anal_ring_weights(local, _anal_scale)
	_anal_mouth = GEOMETRY.anal_ring_centre(weights)
	if _anal_open_shape >= 0:
		mesh.set_blend_shape_value(_anal_open_shape, float(weights.get("open", 0.0)))
	if _anal_stretch_shape >= 0:
		mesh.set_blend_shape_value(_anal_stretch_shape, float(weights.get("stretch", 0.0)))
	if _anal_over_shape >= 0:
		mesh.set_blend_shape_value(_anal_over_shape, float(weights.get("over", 0.0)))
	if _anal_extreme_shape >= 0:
		mesh.set_blend_shape_value(_anal_extreme_shape, float(weights.get("extreme", 0.0)))
	if _ponut_scale_shape >= 0:
		mesh.set_blend_shape_value(_ponut_scale_shape, float(weights.get("ponut", 0.0)))


## The soft touch reaction: two quick pecks on the persistent mesh, outside the act's state.
func react() -> void:
	if not is_instance_valid(mesh) or not is_instance_valid(host):
		return
	_idle_wink = false
	var peak := 0.25 if _rest > 0.5 else 0.85
	if _tween != null:
		_tween.kill()
	_tween = host.create_tween()
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var from := _closed
	for _i in 2:
		_tween.tween_method(set_closed, from, peak, REACT_BEAT_S * 0.5)
		_tween.tween_method(set_closed, peak, _rest, REACT_BEAT_S * 0.5)
		from = _rest


## Clear every act-driven part state, the shaft mask included.
func clear_part() -> void:
	set_fill(0.0)
	set_grip(0.0)
	set_anal_grip(0.0)
	clear_shaft()
	_apply_winking_shape()


## Debug only: the clitoris shape weights and the closed drive the shell is rendering.
func debug_rows() -> Array[String]:
	if not is_instance_valid(mesh):
		return ["shell=absent"]
	return ["clit closed=%.2f open=%.2f hood=%.2f out=%.2f cut=%.3f" % [
		applied_clench(), _shape_value(_clit_open_shape), _shape_value(_clit_hood_shape),
		_shape_value(_clit_out_shape), _cut]]


func _shape_value(index: int) -> float:
	return mesh.get_blend_shape_value(index) if index >= 0 else 0.0


func _measure_lip_radius() -> float:
	return GEOMETRY.stable_lip_radius(GEOMETRY.measure_ring_radius(mesh,
		GEOMETRY.WINKING_OPENING, GEOMETRY.WINKING_LIP_RADIUS))
