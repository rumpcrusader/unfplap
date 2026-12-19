extends RefCounted
## The body's typed view of the stock flank patch and touch body. `BodyPhysical` owns it and reads
## the raw node at use, so a caller asks her body for the jiggle, the coat fold and the hull query
## instead of caching a game node itself. It reads the stock scripts as their own types; another
## script's patch, touch body or surface answers as absent.

const GameFlank := preload("res://world/characters/hybrid_mare/pony_flank_touch.gd")
const GameTouch := preload("res://world/characters/hybrid_mare/pony_touch_body.gd")
const GameSurface := preload("res://world/characters/hybrid_mare/flank_surface.gd")

## The stock jiggle decal sits on the first mark and is hidden while a caller draws its own rump.
const JIGGLE_MARK_INDEX := 0
## The stock jiggle clamps its own impulse to 0.3..1.0; this scales the resolved amount.
const JIGGLE_RUMP_SCALE := 2.8
## The decal's outward offset from the rump anchor.
const JIGGLE_DECAL_OFFSET_M := 0.015

var _node: Node
## The materials this view has given the caller's radius, cleared on restore.
var _radius_materials: Array = []
var _radius_value: float = NAN
## The stock sound player and the values it had before the caller replaced them.
var _sound_player: AudioStreamPlayer3D = null
var _sound_stream: AudioStream = null
var _sound_volume_db := 0.0
var _sound_pitch := 1.0
var _sound_installed := false


func _init(node: Node) -> void:
	_node = node


## The raw patch or touch body this view reads; null once it was freed.
func node() -> Node:
	return _node if is_instance_valid(_node) else null


## Re-sync one of her touch body's rigs after the caller moved the hulls. The stock touch body
## exposes no public hull-sync call, so this isolated adapter waits for one.
func sync(rig: int) -> void:
	var touch := _touch()
	if touch != null:
		touch._unprofiled_sync(rig, true)


## Skin the patch on `surface` to the posed skeleton before its faces are read.
func update_surface(surface: GameSurface, skeleton: Skeleton3D, frame: Transform3D) -> void:
	if surface != null:
		surface.update_pose(skeleton, frame)


## The flank patch's contact query at a local point; empty when it has no query.
func surface_contact(surface: GameSurface, point: Vector3, palm: Vector3,
		reach: float) -> Dictionary:
	return surface.contact(point, point, palm, reach) if surface != null else {}


## The touch body's nearest hull at a world point; empty when it keeps no query.
func touch_nearest(point: Vector3) -> Dictionary:
	var touch := _touch()
	return touch.nearest(point) if touch != null else {}


## The touch body's own hull entry table, for a query that filters by region; empty without one.
## It is the body's live table: read it while filtering, never write it.
func touch_entries() -> Array:
	var touch := _touch()
	return touch.entries() if touch != null else []


## True while the stock patch can take an impact.
func impact_ready() -> bool:
	var flank := _flank()
	return flank != null and flank.has_method("impact")


func impact(index: int, at: Vector3, strength: float) -> void:
	var flank := _flank()
	if flank != null:
		flank.impact(index, at, strength)


## Impact without feeding the stock reaction listeners, so the caller's own mark is the only one.
## The stock patch has no quiet-impact hook, so the signal mute stays this one adapter.
func impact_quiet(index: int, at: Vector3, strength: float) -> void:
	var pony := _pony()
	if pony == null or not pony.has_signal("physical_reaction"):
		impact(index, at, strength)
		return
	var sig: Signal = pony.physical_reaction
	var links: Array = sig.get_connections()
	for link: Variant in links:
		var entry: Dictionary = link
		var callable: Variant = entry.get("callable")
		if callable is Callable and sig.is_connected(callable):
			sig.disconnect(callable)
	impact(index, at, strength)
	for link: Variant in links:
		var entry: Dictionary = link
		var callable: Variant = entry.get("callable")
		if callable is Callable and not sig.is_connected(callable):
			sig.connect(callable)


func wake_tick() -> void:
	var flank := _flank()
	if flank != null:
		flank.wake_tick()


## The stock patch has no public frame-step entry; this adapter advances its marked jiggle directly.
func process(delta: float) -> void:
	var flank := _flank()
	if flank != null:
		flank._process(delta)


## The stock patch's current jiggle amount; NAN when absent or another script. The patch exposes
## no public amount getter, so this isolated read stays until it does.
func jiggle_amount() -> float:
	var flank := _flank()
	return flank._jiggle_amount if flank != null else NAN


## Write the stock jiggle amount; the patch exposes no public setter, so this isolated write stays.
func set_jiggle_amount(amount: float) -> void:
	var flank := _flank()
	if flank != null:
		flank._jiggle_amount = amount


## One stock rump wobble: place and hide the stock mark, start the patch jiggle and scale the
## resolved amount. The caller re-adds its coat targets and processes the frame. The stock patch
## exposes no play-without-swapping hook, so the private start stays isolated here.
func jiggle_at(at: Vector3, weight: float, intensity: float, size_scale: float) -> bool:
	var flank := _flank()
	var pony := _pony()
	if flank == null or pony == null or not at.is_finite() or flank.marks.size() < 2:
		return false
	var back: Vector3 = pony.global_basis.z.normalized()
	if back.length_squared() < 0.001:
		return false
	var mark: Decal = flank.marks[JIGGLE_MARK_INDEX]
	var across := Vector3.UP.cross(back).normalized()
	if across.length_squared() < 0.5:
		across = Vector3.RIGHT
	mark.global_transform = Transform3D(
		Basis(across, back, across.cross(back)).orthonormalized(),
		at + back * JIGGLE_DECAL_OFFSET_M)
	mark.visible = false
	# A live wobble already owns its material targets and owned materials; a new impulse only
	# restarts its clock instead of rebuilding that target table every impact.
	if flank._jiggle_index < 0 or flank._jiggle_targets.is_empty():
		# A full impulse goes in so a small weight wobbles almost not at all after the scale.
		flank._start_jiggle(0, 1.0)
	else:
		flank._jiggle_index = 0
		flank._jiggle_age = 0.0
		flank._jiggle_amount = GameFlank.JIGGLE_MAX
		flank.set_process(true)
	var amount := jiggle_amount()
	if not is_nan(amount):
		set_jiggle_amount(amount * clampf(weight, 0.0, 1.0) * JIGGLE_RUMP_SCALE \
			* size_scale * intensity)
	return true


## Set the shared rump wobble radius on every active jiggle target material.
func set_jiggle_radius(radius: float) -> void:
	var flank := _flank()
	if flank == null:
		return
	var changed := is_nan(_radius_value) or not is_equal_approx(radius, _radius_value)
	_radius_value = radius
	for target_v: Variant in flank._jiggle_targets:
		if not target_v is Array or (target_v as Array).is_empty():
			continue
		var mat_v: Variant = (target_v as Array)[0]
		if not mat_v is ShaderMaterial:
			continue
		var mat := mat_v as ShaderMaterial
		var known := _radius_materials.has(mat)
		if changed or not known:
			mat.set_shader_parameter("jiggle_radius", radius)
		if not known:
			_radius_materials.append(mat)


## Remove the radius override so stock/base-game jiggles use the shader default again.
func clear_jiggle_radius() -> void:
	for mat_v: Variant in _radius_materials:
		if mat_v is ShaderMaterial and is_instance_valid(mat_v):
			(mat_v as ShaderMaterial).set_shader_parameter("jiggle_radius", null)
	_radius_materials.clear()
	_radius_value = NAN


## Clear the stock redness marks so a caller can draw its own.
func clear_marks() -> void:
	var flank := _flank()
	if flank == null:
		return
	for i: int in flank.marks.size():
		flank.marks[i].visible = false
		if i < flank.ages.size():
			flank.ages[i] = 1000.0


## Install one stream on the stock flank player; the saved values are put back by `restore_sound`.
func install_sound(stream: AudioStream, volume_db: float, pitch_scale: float) -> bool:
	var flank := _flank()
	if flank == null or not is_instance_valid(flank.sound):
		return false
	if not _sound_installed:
		_sound_player = flank.sound
		_sound_stream = flank.sound.stream
		_sound_volume_db = flank.sound.volume_db
		_sound_pitch = flank.sound.pitch_scale
		_sound_installed = true
	flank.sound.stream = stream
	flank.sound.volume_db = volume_db
	flank.sound.pitch_scale = pitch_scale
	return true


## Put back the stock flank player's stream, level and pitch.
func restore_sound() -> void:
	if not _sound_installed:
		return
	_sound_installed = false
	if is_instance_valid(_sound_player):
		_sound_player.stream = _sound_stream
		_sound_player.volume_db = _sound_volume_db
		_sound_player.pitch_scale = _sound_pitch
	_sound_player = null


## The stock rump blush texture; null until the game has built it.
func rump_blush_texture() -> Texture2D:
	return GameFlank.texture


## The pony node behind the stock flank or touch node, or null for another script.
func _pony() -> Node3D:
	if not is_instance_valid(_node):
		return null
	var mare: Variant = _node.get("mare")
	if not is_instance_valid(mare):
		mare = _node.get_parent()
	return mare as Node3D if is_instance_valid(mare) else null


## The raw node as the stock patch, or null for another script or an absent node.
func _flank() -> GameFlank:
	return _node as GameFlank if is_instance_valid(_node) else null


## The raw node as the stock touch body, or null for another script or an absent node.
func _touch() -> GameTouch:
	return _node as GameTouch if is_instance_valid(_node) else null
