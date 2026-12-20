extends RefCounted
## The body's reactions: thrust and climax presentation, the rump jiggle, its coat target, the
## smack, the rump blush and the heart bursts. It is one of the body presentation modules
## `BodyPresentation` owns; the Act names the moment and never sees this file.
##
## `BodyPresentation` binds the stable body handle and re-points it on a body change; the module
## reads the current body through that handle at use and reads the camera's size preset so the
## jiggle follows the body.

const Context := preload("reactions_context.gd")
const Camera := preload("../camera/camera.gd")
const Body := preload("../../body/body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const RUMP_BLUSH_MIN_STRENGTH := 0.55
const RUMP_BLUSH_STEP := 0.0525
const RUMP_BLUSH_MAX := 0.375
const RUMP_BLUSH_DECAY := 0.006

## The stable body this part presents; a retarget re-points it through `bind_body`.
var body: Body = null
## The standing tail handle, null outside a standing act. The pose part owns its type.
var tail: Variant = null

## Per-act configuration. `configure()` receives the act's reaction tuning.
var pose_family := ""
var size_scale := 1.0
var jiggle_radius_m: float
var jiggle_center_height_m: float
var jiggle_center_back_m: float
var jiggle_intensity: float
var jiggle_smack_intensity: float
var climax_seconds: float

## Live reaction state.
var rump_blush := 0.0
var _rump_decal: Decal
var _heart_elapsed := 0.0
var _heart_index := 0
var _heart_times: Array[float] = []
var _heart_counts: Array[int] = []


## The part starts empty; `BodyPresentation` binds the body once the parts it reads exist.
func _init(body_in: Body = null) -> void:
	body = body_in


## Re-point the part at the presented body and start its per-body state clean. A body change must
## not leave the old decal, radius override, stock marks or blush behind.
func bind_body(body_in: Body) -> void:
	if body_in == null:
		return
	var old_view := body.physical().flank() if body != null else null
	if old_view != null:
		old_view.clear_jiggle_radius()
	body = body_in
	var new_view := body.physical().flank()
	if new_view != null and new_view != old_view:
		new_view.clear_jiggle_radius()
	if is_instance_valid(_rump_decal):
		_rump_decal.queue_free()
	_rump_decal = null
	clear_stock_marks()
	body_coat_target()
	apply_radius()
	rump_blush = 0.0


## Enter the act: take the reaction tuning from the settings and the size preset, apply the
## jiggle radius, clear the stock marks and start a fresh per-act state. `span_seconds` is
## Progress's fixed climax span.
func enter(family: String, span_seconds: float) -> void:
	var tuning := Context.new()
	tuning.fill({
		"radius": C.radius,
		"center_height_m": C.center_height_m,
		"center_back_m": C.center_back_m,
		"intensity": C.intensity,
		"smack_intensity": C.smack_intensity,
	}, family, Camera.jiggle_size_scale_for(C.pony_size, C.anon_height_scale), span_seconds)
	configure(tuning)
	apply_radius()
	begin_act()
	if pose_family == "standing":
		# The decal is hidden until a strong thrust brightens it; creating it now keeps the
		# first strong impact from paying the node and texture setup.
		_ensure_rump_decal()
	# Warm the flank jiggle targets and body coat registration with a zero impulse; the first real
	# impact then only updates the already-built surfaces.
	thrust(0.0)
	clear_stock_marks()


## One fixed step: the standing blush decays and the climax hearts pulse.
func update(dt: float) -> void:
	hearts_tick(dt)
	blush_tick(dt)


## Leave the act: free the decal, drop the tail and put the stock radius back.
func exit() -> void:
	end_act()


## The standing tail handle changes with the pose, so `BodyPresentation` binds it when the pose
## builds.
func bind_tail(tail_ctl: Variant) -> void:
	tail = tail_ctl


## Take the act's reaction tuning.
func configure(context: Context) -> void:
	pose_family = context.pose_family
	size_scale = context.size_scale
	climax_seconds = context.climax_seconds
	jiggle_radius_m = context.jiggle_radius
	jiggle_center_height_m = context.jiggle_center_height
	jiggle_center_back_m = context.jiggle_center_back
	jiggle_intensity = context.jiggle_intensity
	jiggle_smack_intensity = context.jiggle_smack_intensity


## Start a fresh act. Clears the per-act visual state; the configuration survives.
func begin_act() -> void:
	rump_blush = 0.0
	_heart_elapsed = 0.0
	_heart_index = 0
	_heart_times.clear()
	_heart_counts.clear()
	if is_instance_valid(_rump_decal):
		_rump_decal.visible = false
		_rump_decal.albedo_mix = 0.0


## Teardown: free the decal, drop the tail and put the stock radius back.
func end_act() -> void:
	if is_instance_valid(_rump_decal):
		_rump_decal.queue_free()
	_rump_decal = null
	rump_blush = 0.0
	tail = null
	_heart_elapsed = 0.0
	_heart_index = 0
	_heart_times.clear()
	_heart_counts.clear()
	restore_radius()


## The runtime's patched coat no longer matches the game's shader check, so re-add the targets on
## every thrust; the setting is read live so a smack outside an act still reaches them. The stock
## flank touch clears and rebuilds its target list on every slap, so each re-add must follow a start.
func body_coat_target() -> void:
	if not C.body_coat_deform:
		return
	if body != null:
		body.coat().refresh_targets()


## The thrust's rump wobble. `FlankTouch` holds one jiggle at a time, so both flanks share the
## one center.
func thrust(weight: float) -> void:
	if body == null or not body.live():
		return
	var view := body.physical().flank()
	if view == null:
		return
	view.wake_tick()
	var at := body.rump_point(jiggle_center_height_m, jiggle_center_back_m)
	if not view.jiggle_at(at, weight, jiggle_intensity, size_scale):
		return
	body_coat_target()
	# The stock jiggle already ran a frame at the full amount; refresh it so a soft thrust does
	# not pop.
	view.process(0.0)
	apply_radius()


## The tail impulse that rides the same thrust wave. Standing only.
func tail_thrust(weight: float) -> void:
	if pose_family != "standing" or tail == null:
		return
	tail.thrust(weight * size_scale * jiggle_intensity)


## A smack has already started the native cheek jiggle. Carry it into the same tail-base
## propagation as a thrust.
func smack() -> void:
	if body == null or not body.live():
		return
	var view := body.physical().flank()
	if view != null:
		body_coat_target()
		var amount := view.jiggle_amount()
		if not is_nan(amount):
			view.set_jiggle_amount(amount * jiggle_smack_intensity)
	apply_radius()
	if pose_family == "standing" and tail != null:
		tail.thrust(size_scale * jiggle_smack_intensity)


## Set the shared rump wobble radius on every active jiggle target material.
func apply_radius() -> void:
	if body == null:
		return
	var view := body.physical().flank()
	if view != null:
		view.set_jiggle_radius(jiggle_radius_m)


## Remove the radius override so stock/base-game jiggles use the shader default again.
func restore_radius() -> void:
	if body == null:
		return
	var view := body.physical().flank()
	if view != null:
		view.clear_jiggle_radius()


## The act has its own rump blush and smack mark, so the stock redness mark is cleared at act
## start; a smack outside the act keeps it.
func clear_stock_marks() -> void:
	if body == null:
		return
	var view := body.physical().flank()
	if view != null:
		view.clear_marks()


## A strong thrust builds the standing rump blush. The decal is created on the first step.
func add_blush(impact: float) -> void:
	if pose_family != "standing":
		return
	if impact < RUMP_BLUSH_MIN_STRENGTH:
		return
	rump_blush = minf(RUMP_BLUSH_MAX, rump_blush + RUMP_BLUSH_STEP)
	_ensure_rump_decal()


## Decay and place the standing rump blush decal.
func blush_tick(delta: float) -> void:
	if pose_family != "standing":
		return
	if rump_blush > 0.0:
		rump_blush = maxf(0.0, rump_blush - RUMP_BLUSH_DECAY * delta)
	if not is_instance_valid(_rump_decal):
		return
	if rump_blush <= 0.001:
		if _rump_decal.visible:
			_rump_decal.visible = false
		return
	if body == null:
		return
	var point := body.rump_point()
	var back: Vector3 = body.basis().z.normalized()
	var across := Vector3.UP.cross(back).normalized()
	if not point.is_finite() or across.length_squared() < 0.5:
		return
	var basis := Basis(across, back, across.cross(back)).orthonormalized()
	_rump_decal.global_transform = Transform3D(basis, point + back * 0.015)
	if _rump_decal.albedo_mix != rump_blush:
		_rump_decal.albedo_mix = rump_blush
	if not _rump_decal.visible:
		_rump_decal.visible = true


func _ensure_rump_decal() -> void:
	if is_instance_valid(_rump_decal):
		return
	if body == null:
		return
	var view := body.physical().flank()
	var texture: Variant = view.rump_blush_texture() if view != null else null
	if not texture is Texture2D:
		return
	var decal := Decal.new()
	decal.texture_albedo = texture
	decal.modulate = Color("de5263")
	decal.size = Vector3(0.16, 0.10, 0.18)
	decal.upper_fade = 0.2
	decal.lower_fade = 0.25
	decal.normal_fade = 0.6
	decal.cull_mask = 1 << 19
	decal.albedo_mix = 0.0
	decal.visible = false
	if not body.attach_node(decal, "UnfplapRumpBlush"):
		decal.free()
		return
	_rump_decal = decal


## Three pulses: four bursts at the start, two after at least one second, one after at least
## another second. The dock burst is separate and fires from the Act's climax transition.
func schedule_hearts() -> void:
	_heart_elapsed = 0.0
	_heart_index = 0
	_heart_times.clear()
	_heart_counts.clear()
	_heart_times.append(0.0)
	_heart_counts.append(4)
	var latest := maxf(1.0, climax_seconds - 0.4)
	var second := randf_range(1.0, minf(2.4, latest))
	var third := randf_range(second + 1.0, maxf(second + 1.0, latest))
	_heart_times.append(second)
	_heart_counts.append(2)
	_heart_times.append(third)
	_heart_counts.append(1)


func hearts_tick(delta: float) -> void:
	if _heart_times.is_empty():
		return
	_heart_elapsed += delta
	while _heart_index < _heart_times.size() and _heart_elapsed >= _heart_times[_heart_index]:
		var count := _heart_counts[_heart_index] if _heart_index < _heart_counts.size() else 1
		_heart_index += 1
		for i: int in count:
			hearts_burst()


## Same effect as a boop (five drifting hearts, her heart colours) without counting a boop or
## restarting the blush/squeak reaction.
func hearts_burst() -> void:
	if body == null or not body.live():
		return
	var face_view := body.face()
	if face_view != null:
		face_view.celebrate()


## A boop-heart burst moved to `origin` while keeping its random spread and drift.
func hearts_burst_at(origin: Vector3) -> void:
	if body == null or not body.live():
		return
	var face_view := body.face()
	if face_view != null:
		face_view.celebrate_at(origin)
