extends "res://mods/unfplap/tests/support/suite.gd"
## The player part and the internal act shell: prepare/encounter, the tip and root, the bed holder,
## `reset_state`, the throb/girth/length shaping, the shell's thrust/wink/fluid response and its
## opening reads.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_part.gd

const ANATOMY := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const ANATOMY_ACT := preload("res://mods/unfplap/anatomy/mare/shell/response.gd")
const PLAYER_PART := preload("res://mods/unfplap/anatomy/anon/part.gd")
const SHAPES := preload("res://mods/unfplap/anatomy/mare/shell/shapes.gd")
const FLUID := preload("res://mods/unfplap/anatomy/mare/shell/fluid.gd")
const WORLD := preload("res://mods/unfplap/world/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass

class FakePony extends Node3D:
	var identity: Resource
	var rig: Node
	var skeleton: Skeleton3D
	var hair_skeleton: Skeleton3D
	var hair_link: Node
	var head_width := 1.0
	var head_width_factor := 1.0


## The shell's host: records the shape calls and returns a live winking mesh. The opening is
## fixed, so the shell's own reads are observable.
class FakeFaceAnatomy extends "res://mods/unfplap/anatomy/mare/controller.gd":
	var calls: Array = []
	var mesh: MeshInstance3D
	var opening := Vector3(0.1, 0.2, 0.3)
	var part_node: PLAYER_PART = null
	var tracks: Array = []
	var fluid_node: FLUID = null

	func fluid() -> FLUID:
		return fluid_node

	func clear_part() -> void:
		calls.append("clear")

	func part() -> PLAYER_PART:
		return part_node

	func player_track(target: Vector3, rear: Vector3,
			penetration_m: float, delta: float) -> void:
		tracks.append([target, rear, penetration_m, delta])

	func animate(_closed: float, _seconds: float) -> void:
		calls.append(["animate"])

	func winking_mesh() -> MeshInstance3D:
		return mesh

	func set_fill(value: float) -> void:
		calls.append(["fill", value])

	func set_grip(value: float) -> void:
		calls.append(["grip", value])

	func set_anal_grip(value: float) -> void:
		calls.append(["anal_grip", value])

	func clear_penetration_params() -> void:
		calls.append(["clear_penetration_params"])

	func drive(value: float) -> void:
		calls.append(["drive", value])

	func hole_point(_mix := 0.0) -> Vector3:
		return opening

	func hole_rear() -> Vector3:
		return Vector3(0.0, 0.0, 1.0)


## The persistent fluid node, as the shell's climax path calls it.
class FakeFluid extends FLUID:
	var sprays: Array = []
	var drips: Array = []

	func _init() -> void:
		pass

	func spray(at: Vector3, direction: Vector3, count: int, speed: float, size: float,
			color: Color, clear_seconds := 0.0, y_speed := NAN) -> void:
		sprays.append([at, direction, count, speed, size, color, clear_seconds, y_speed])

	func drip(source: Callable, seconds: float, per_second: float, size: float,
			color: Color) -> void:
		drips.append([source, seconds, per_second, size, color])


## The last call recorded for a shape/aim name, or an empty array.
func _last_call(calls: Array, name: String) -> Array:
	for i: int in range(calls.size() - 1, -1, -1):
		var row: Variant = calls[i]
		if row is Array and not (row as Array).is_empty() and str((row as Array)[0]) == name:
			return row as Array
	return []


func _pony(id: String, filly := false, stallion := false) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	identity.filly = filly
	identity.stallion = stallion
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	return pony


## The last call recorded for a shape/aim name, or an empty array.


## The act's part state carries Anon's shaft mask: a shaft left published keeps projecting the
## closed shell onto its last world cylinder, so clearing the part must clear it too.
func _check_shaft_mask() -> void:
	var pony := _pony("twilight_sparkle")
	var host := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var material := ShaderMaterial.new()
	mesh.set_surface_override_material(0, material)
	root.add_child(pony)
	root.add_child(host)
	host.add_child(mesh)
	var shapes := SHAPES.new()
	shapes.setup(host)
	shapes.set_mesh(mesh)
	var radii := PackedFloat32Array([0.03, 0.03, 0.03, 0.03, 0.03, 0.03, 0.03, 0.02])
	shapes.set_shaft(Vector3(0.1, 0.2, 0.3), Vector3.FORWARD, 0.17, radii)
	check(is_equal_approx(float(material.get_shader_parameter("shaft_length")), 0.17),
		"the shaft is published to the material")
	shapes.clear_part()
	check(is_zero_approx(float(material.get_shader_parameter("shaft_length"))),
		"clearing the part clears the published shaft")
	var pivot: Variant = material.get_shader_parameter("shaft_pivot")
	check(pivot is Vector3 and (pivot as Vector3).is_zero_approx(),
		"clearing the part clears the shaft pivot")
	var cleared: Variant = material.get_shader_parameter("shaft_radii")
	check(not (cleared is PackedFloat32Array) or not (cleared as PackedFloat32Array).has(0.03),
		"clearing the part clears the shaft radii")

	root.remove_child(pony)
	pony.free()
	root.remove_child(host)
	host.free()


## The body coat's vulva spread reads the solved hole target, not the raw grip, so the solve must
## land even when the anatomy mesh carries no material yet.
func _check_hole_target() -> void:
	var pony := _pony("twilight_sparkle")
	var host := Node3D.new()
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	root.add_child(pony)
	root.add_child(host)
	host.add_child(mesh)
	var shapes := SHAPES.new()
	shapes.setup(host)
	shapes.set_mesh(mesh)
	shapes.set_grip(0.02)
	check(shapes.hole_target() > 0.0, "the grip solves the hole target with no material")
	shapes.clear_part()
	check(is_zero_approx(shapes.hole_target()), "the part reset clears the hole target")

	root.remove_child(pony)
	pony.free()
	root.remove_child(host)
	host.free()


## The shell's pure shape math: the vulva share, the eased hole swap and the closed blend value.
func _check_shape_math() -> void:
	check(near(ANATOMY_ACT._front(0.0), 1.0), "the vulva owns the shape at rest")
	check(near(ANATOMY_ACT._front(1.0), 0.0), "the anal mix removes the vulva share")
	check(near(ANATOMY_ACT._hole_mix_step(0.0, true, 0.9, 0.45), 0.5),
		"the hole swap moves halfway in half its time")
	check(near(ANATOMY_ACT._hole_mix_step(0.0, true, 0.0, 0.016), 1.0),
		"a zero swap time is guarded")
	check(near(ANATOMY_ACT._closed_for(0.0, 0.0, ANATOMY_ACT.WINKING_REST_OPEN),
		ANATOMY_ACT.WINKING_REST_OPEN), "the resting shape opens to the shell's rest")
	check(near(ANATOMY_ACT._closed_for(1.0, 0.0, ANATOMY_ACT.WINKING_REST_OPEN), 0.0),
		"a full fill opens the lips")
	check(near(ANATOMY_ACT._closed_for(0.0, 1.0, ANATOMY_ACT.WINKING_REST_OPEN), 1.0),
		"the anal turn closes the vulva drive")
	check(near(ANATOMY_ACT._wink_beat(0.5, 1.0, 1.0), 1.0), "the beat peaks halfway")
	check(near(ANATOMY_ACT._wink_beat(0.0, 1.0, 1.0), 0.0), "the beat ends closed")
	check(near(ANATOMY_ACT._wink_beat(0.0, 0.0, 1.0), 0.0), "a zero-length beat is guarded")


## The anatomy mesh's own +Z is the outward normal. It must not be flipped by the hips sign: a
## body fit or a shape can put the opening in front of the hip bone as the measurement sees it.
func _check_normal_source() -> void:
	var anatomy := FakeFaceAnatomy.new()
	anatomy.opening = Vector3(0.0, 0.5, -0.3)
	anatomy.set_process(false)
	root.add_child(anatomy)
	var pony := _pony("twilight_sparkle")
	root.add_child(pony)
	var act: Node = ANATOMY_ACT.new()
	root.add_child(act)
	act.setup(anatomy)
	var axis: Vector3 = act.opening_axis()
	check(axis.is_equal_approx(Vector3(0.0, 0.0, 1.0)),
		"the anatomy rear stays outward even with the opening in front of the hips")
	act.teardown()
	act.free()
	root.remove_child(pony)
	pony.free()
	root.remove_child(anatomy)
	anatomy.free()


## A positive aim pitch turns the shaft toward his head; a rig without a head direction keeps the
## old world-up lateral axis.
func _check_pitch_axis() -> void:
	var axis: Vector3 = PLAYER_PART.aim_pitch_axis(Vector3.UP, Vector3.FORWARD)
	var turned := Basis(axis, 0.2) * Vector3.UP
	check(turned.z < -0.001, "a positive aim pitch turns the shaft toward his head")
	var fallback: Vector3 = PLAYER_PART.aim_pitch_axis(Vector3.UP, Vector3.ZERO)
	check(fallback.is_equal_approx(Vector3.RIGHT),
		"a missing head direction keeps the world-up lateral axis")


## A body swap clears the pelvis handshake without touching the act's mesh or throb state.
func _check_pelvis_reset() -> void:
	var part: Node = PLAYER_PART.new()
	part.set("hip_offset_applied", Vector3(0.1, 0.0, 0.2))
	part.set("aim_normal", Vector3.BACK)
	part.set("aim_opening", Vector3.ONE)
	part.set("aim_pitch_deg", 3.0)
	part.set("_p_smooth", 0.12)
	part.set("_p_started", true)
	part.call("reset_pelvis")
	check((part.get("hip_offset_applied") as Vector3).is_zero_approx(),
		"the pelvis reset clears the applied offset")
	check((part.call("hip_offset_wanted") as Vector3).is_zero_approx(),
		"the pelvis reset clears the wanted offset")
	check((part.get("aim_normal") as Vector3).is_zero_approx()
		and (part.get("aim_opening") as Vector3).is_zero_approx(),
		"the pelvis reset clears the aim")
	check(not bool(part.get("_p_started")), "the pelvis reset reseeds the next penetration")
	part.free()


## The shader palette reads the config fields and derives each shadow tone from its own colour;
## a live edit paints the existing material without touching the shaping uniforms.
func _check_palette() -> void:
	var saved_pole := C.part_color
	var saved_tip := C.part_tip_color
	var saved_rainbow := C.part_rainbow
	check_eq(C.part_color.to_html(false), "57a857", "the pole colour ships at its default")
	check_eq(C.part_tip_color.to_html(false), "9ebd6b", "the tip colour ships at its default")
	check(not C.part_rainbow, "Rainbow ships off")
	var host := Node3D.new()
	root.add_child(host)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var material := ShaderMaterial.new()
	mesh.set_surface_override_material(0, material)
	host.add_child(mesh)
	var part: Node = PLAYER_PART.new()
	part.set("_mesh", mesh)
	part.call("apply_live")
	_check_palette_uniforms(material, C.part_color, C.part_tip_color, "defaults")
	var pole := Color("336699")
	var tip := Color("996633")
	C._set_value("part_color", pole)
	C._set_value("part_tip_color", tip)
	part.call("apply_live")
	_check_palette_uniforms(material, pole, tip, "config edit")
	material.set_shader_parameter("bend_turn", Vector3(1.0, 2.0, 3.0))
	part.call("_apply_palette")
	var bend: Variant = material.get_shader_parameter("bend_turn")
	check(bend is Vector3 and (bend as Vector3).is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"the palette leaves the shaping uniforms alone")
	root.remove_child(host)
	host.free()
	part.free()
	C._set_value("part_color", saved_pole)
	C._set_value("part_tip_color", saved_tip)
	C._set_value("part_rainbow", saved_rainbow)


## Rainbow steps the hue at its own rate from the visible part ticks, starts again at zero when
## switched on and returns to the configured colours when switched off.
func _check_rainbow() -> void:
	var saved_pole := C.part_color
	var saved_tip := C.part_tip_color
	var saved_rainbow := C.part_rainbow
	var host := Node3D.new()
	root.add_child(host)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	var material := ShaderMaterial.new()
	mesh.set_surface_override_material(0, material)
	host.add_child(mesh)
	var part: Node = PLAYER_PART.new()
	part.set("_mesh", mesh)
	var pole := Color("4080c0")
	var tip := Color("c08040")
	C._set_value("part_color", pole)
	C._set_value("part_tip_color", tip)
	C._set_value("part_rainbow", false)
	part.call("apply_live")
	_check_palette_uniforms(material, pole, tip, "Rainbow off")
	C._set_value("part_rainbow", true)
	part.call("apply_live")
	_check_palette_uniforms(material, Color.from_hsv(0.0, 0.75, 1.0),
		Color.from_hsv(0.08, 0.6, 1.0), "Rainbow start")
	mesh.visible = true
	part.call("rest_tick", 0.02)
	part.call("rest_tick", 0.02)
	check_approx(float(part.get("_rainbow_hue")), 0.0,
		"Rainbow waits below its step rate", 0.00001)
	part.call("rest_tick", 0.03)
	var hue := 0.07 * 0.08
	check_approx(float(part.get("_rainbow_hue")), hue,
		"Rainbow advances its hue on its step", 0.00001)
	_check_palette_uniforms(material, Color.from_hsv(hue, 0.75, 1.0),
		Color.from_hsv(fposmod(hue + 0.08, 1.0), 0.6, 1.0), "Rainbow step")
	var before_hue := float(part.get("_rainbow_hue"))
	var before_color: Variant = material.get_shader_parameter("color")
	mesh.visible = false
	part.call("rest_tick", 1.0)
	check_approx(float(part.get("_rainbow_hue")), before_hue,
		"a hidden part does not advance Rainbow at rest", 0.00001)
	check_eq(material.get_shader_parameter("color"), before_color,
		"a hidden part keeps its palette colour at rest")
	mesh.visible = true
	part.set("_rainbow_accum", 0.0)
	before_hue = float(part.get("_rainbow_hue"))
	part.call("track", Vector3(0.0, 0.3, 0.2), Vector3.BACK, 0.05, 0.07)
	var tracked_hue := fposmod(before_hue + 0.07 * 0.08, 1.0)
	check_approx(float(part.get("_rainbow_hue")), tracked_hue,
		"track advances Rainbow on its step", 0.00001)
	_check_palette_uniforms(material, Color.from_hsv(tracked_hue, 0.75, 1.0),
		Color.from_hsv(fposmod(tracked_hue + 0.08, 1.0), 0.6, 1.0), "Rainbow track")
	mesh.visible = false
	before_hue = float(part.get("_rainbow_hue"))
	part.call("track", Vector3(0.0, 0.3, 0.2), Vector3.BACK, 0.05, 1.0)
	check_approx(float(part.get("_rainbow_hue")), before_hue,
		"a hidden part does not advance Rainbow in track", 0.00001)
	mesh.visible = true
	C._set_value("part_rainbow", false)
	part.call("apply_live")
	_check_palette_uniforms(material, pole, tip, "Rainbow off again")
	C._set_value("part_rainbow", true)
	part.call("apply_live")
	_check_palette_uniforms(material, Color.from_hsv(0.0, 0.75, 1.0),
		Color.from_hsv(0.08, 0.6, 1.0), "Rainbow restart")
	root.remove_child(host)
	host.free()
	part.free()
	C._set_value("part_color", saved_pole)
	C._set_value("part_tip_color", saved_tip)
	C._set_value("part_rainbow", saved_rainbow)


func _check_palette_uniforms(material: ShaderMaterial, pole: Color, tip: Color,
		context: String) -> void:
	_check_material_color(material, "color", pole, "%s pole" % context)
	_check_material_color(material, "shadow_color", pole.darkened(0.2),
		"%s pole shadow" % context)
	_check_material_color(material, "tip_color", tip, "%s tip" % context)
	_check_material_color(material, "tip_shadow", tip.darkened(0.1),
		"%s tip shadow" % context)


func _check_material_color(material: ShaderMaterial, name: String, want: Color,
		label: String) -> void:
	var value: Variant = material.get_shader_parameter(name)
	check(value is Color and (value as Color).is_equal_approx(want),
		"%s uniform matches the colour" % label)


## The internal shell: a shaft radius fills and grips, the anus follows the hole mix, a no-opening
## frame relaxes, the wink pulse overlays the live drive and the fluid uses the old climax values.
func _check_shell() -> void:
	var anatomy := FakeFaceAnatomy.new()
	anatomy.set_process(false)
	root.add_child(anatomy)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	anatomy.add_child(mesh)
	anatomy.mesh = mesh
	var fluid := FakeFluid.new()
	anatomy.fluid_node = fluid
	var act: Node = ANATOMY_ACT.new()
	root.add_child(act)
	act.setup(anatomy)
	check(not _last_call(anatomy.calls, "clear_penetration_params").is_empty(),
		"the shell's reset drops the shaft mask")
	act.advance(0.016, ANATOMY_ACT.Opening.VULVA, 0.4, 0.02)
	var fill := _last_call(anatomy.calls, "fill")
	var grip := _last_call(anatomy.calls, "grip")
	var anal := _last_call(anatomy.calls, "anal_grip")
	check(not fill.is_empty() and float(fill[1]) > 0.0, "a shaft fills the shell")
	check(not grip.is_empty() and float(grip[1]) > 0.0, "a shaft opens the lips")
	check(not anal.is_empty() and is_zero_approx(float(anal[1])),
		"the vulva target leaves the anus closed")
	act.advance(0.2, ANATOMY_ACT.Opening.ANUS, 0.4, 0.02)
	act.advance(0.2, ANATOMY_ACT.Opening.ANUS, 0.4, 0.02)
	act.advance(0.2, ANATOMY_ACT.Opening.ANUS, 0.4, 0.02)
	act.advance(0.2, ANATOMY_ACT.Opening.ANUS, 0.4, 0.02)
	act.advance(0.2, ANATOMY_ACT.Opening.ANUS, 0.4, 0.02)
	anal = _last_call(anatomy.calls, "anal_grip")
	check(not anal.is_empty() and float(anal[1]) > 0.0, "the anus grip follows the hole mix")
	act.advance(0.016, ANATOMY_ACT.Opening.NONE, 0.0, 0.0)
	fill = _last_call(anatomy.calls, "fill")
	grip = _last_call(anatomy.calls, "grip")
	anal = _last_call(anatomy.calls, "anal_grip")
	var drive := _last_call(anatomy.calls, "drive")
	check(is_zero_approx(float(fill[1])), "the no-opening frame relaxes the fill")
	check(is_zero_approx(float(grip[1])), "the no-opening frame relaxes the grip")
	check(is_zero_approx(float(anal[1])), "the no-opening frame relaxes the anus")
	check(is_equal_approx(float(drive[1]), ANATOMY_ACT.WINKING_REST_OPEN),
		"the no-opening frame holds the resting lips")
	act.wink(1)
	act.advance(0.225, ANATOMY_ACT.Opening.NONE, 0.0, 0.0)
	drive = _last_call(anatomy.calls, "drive")
	check(float(drive[1]) < ANATOMY_ACT.WINKING_REST_OPEN,
		"the armed beat opens the resting shell")
	check(act.opening_point().is_equal_approx(anatomy.opening), "the opening is the shell's")
	check(act.opening_axis().is_equal_approx(Vector3.BACK), "the axis is the coat line's rear")
	var fluid_on := C.anatomy_fluid
	C._set_value("anatomy_fluid", true)
	act.fluid_burst(Vector3(0.1, 0.2, 0.3), Vector3.BACK)
	C._set_value("anatomy_fluid", fluid_on)
	check_eq(fluid.sprays.size(), 1, "one burst sprays once")
	var spray: Array = fluid.sprays[0]
	check((spray[0] as Vector3).is_equal_approx(Vector3(0.1, 0.2, 0.3)),
		"the burst leaves the live point")
	check_eq(int(spray[2]), 26, "the burst keeps the old droplet count")
	check_approx(float(spray[3]), 1.0, "the burst keeps the old speed")
	check_approx(float(spray[4]), 0.0075, "the burst keeps the old droplet size")
	check((spray[1] as Vector3).is_equal_approx(Vector3.BACK),
		"the burst follows the direction the act passes")
	check_eq(fluid.drips.size(), 1, "one burst arms one drip")
	var drip: Array = fluid.drips[0]
	check_approx(float(drip[1]), 2.5, "the drip keeps its old duration")
	check_approx(float(drip[2]), 7.0, "the drip keeps its old rate")
	check_approx(float(drip[3]), 0.007, "the drip keeps its old size")
	act.end()
	check(not _last_call(anatomy.calls, "animate").is_empty(),
		"the act end animates the shell closed")
	act.teardown()
	act.free()
	root.remove_child(anatomy)
	anatomy.free()
	fluid.free()


func run() -> void:
	_check_normal_source()
	_check_pitch_axis()
	_check_pelvis_reset()
	_check_palette()
	_check_rainbow()
	_check_shaft_mask()
	_check_hole_target()
	_check_shape_math()
	_check_shell()

	# The shaped length and head profile are reported from the same values the shader uses.
	var part: Node = PLAYER_PART.new()
	part.set("_part_length_scale", 1.5)
	part.set("_girth_head", 1.5)
	check(absf(float(part.call("_part_length")) - PLAYER_PART.PART_LENGTH * 1.5) < 0.0001,
		"part length scales")
	check(absf(float(part.call("_head_scale_at", 0.0)) - 1.0) < 0.0001,
		"head scale leaves the base alone")
	check(absf(float(part.call("_head_scale_at", 1.0)) - 1.5) < 0.0001,
		"head scale reaches the full glans value")
	part.set("_ready_amount", 1.0)
	part.set("_throb_gain", 1.0)
	part.set("_throb_clock", 0.099)
	part.call("_throb_tick", 0.001, 1.0)
	check(float(part.get("_throb_amount")) > 0.0, "the heartbeat produces a pulse at its peak")
	# The same beat lifts the visible shaft while it is out of her, and the rise dies at full depth.
	part.set("_throb_depth", 0.0)
	part.call("_throb_tick", 0.001, 0.0)
	check(float(part.get("_throb_lift")) > 0.0, "the heartbeat lifts the shaft while it is outside")
	part.set("_throb_depth", 1.0)
	part.call("_throb_tick", 0.001, 1.0)
	check(is_zero_approx(float(part.get("_throb_lift"))), "the upward beat fades at full thrust")
	# The act's throb scale: 0 silences the beat, 1 is the configured Throb, 2 doubles its
	# amplitude and lift. The pre-beat state is restored so the two beats are the same one.
	part.set("_throb_gain", 1.0)
	part.set("_ready_amount", 1.0)
	part.set("_throb_clock", 0.099)
	part.set("_throb_depth", 0.0)
	part.call("set_throb", 1.0)
	part.call("_throb_tick", 0.001, 0.0)
	var amplitude := float(part.get("_throb_amount"))
	var lift := float(part.get("_throb_lift"))
	check(amplitude > 0.0 and lift > 0.0, "the configured throb produces a beat")
	part.set("_throb_clock", 0.099)
	part.set("_throb_depth", 0.0)
	part.call("set_throb", 2.0)
	part.call("_throb_tick", 0.001, 0.0)
	check(is_equal_approx(float(part.get("_throb_amount")), amplitude * 2.0) \
		and is_equal_approx(float(part.get("_throb_lift")), lift * 2.0),
		"a doubled throb scale doubles the beat")
	part.set("_throb_clock", 0.099)
	part.set("_throb_depth", 0.0)
	part.call("set_throb", 0.0)
	part.call("_throb_tick", 0.001, 0.0)
	check(is_zero_approx(float(part.get("_throb_amount"))) \
		and is_zero_approx(float(part.get("_throb_lift"))),
		"a zero throb scale silences the beat")
	part.call("set_throb", 0.5)
	part.call("reset_state")
	check(is_equal_approx(float(part.get("_throb_scale")), 1.0),
		"the state reset restores the configured throb")
	part.call("set_throb", 0.5)
	part.call("encounter", false)
	check(is_equal_approx(float(part.get("_throb_scale")), 1.0),
		"an encounter restores the configured throb")
	part.call("set_throb", 0.5)
	part.call("_drop_mesh")
	check(is_equal_approx(float(part.get("_throb_scale")), 1.0),
		"dropping the mesh restores the configured throb")
	check(not (part.call("root_now") as Vector3).is_finite(),
		"the player root is invalid before the part mesh is prepared")
	part.free()

	# A closing world removes the player body, and the part under its Hips, from the tree before
	# `world_closed` reaches the facade. That teardown reset must not read or write world
	# transforms.
	var detached_host := Node3D.new()
	root.add_child(detached_host)
	var detached_part: Node = PLAYER_PART.new()
	root.add_child(detached_part)
	var detached_mesh := MeshInstance3D.new()
	detached_mesh.mesh = BoxMesh.new()
	detached_mesh.set_surface_override_material(0, ShaderMaterial.new())
	detached_host.add_child(detached_mesh)
	detached_part.set("_mesh", detached_mesh)
	detached_part.set("_ready_amount", 1.0)
	var detached_place := detached_mesh.transform
	root.remove_child(detached_host)
	check(not bool(detached_part.call("showing")), "a parted-out mesh is not showing")
	check(not (detached_part.call("root_now") as Vector3).is_finite(),
		"a parted-out part reports no root")
	check(is_zero_approx(float(detached_part.call("shaft_length_m"))),
		"a parted-out part reports no visible shaft")
	detached_part.call("reset_state")
	check(detached_mesh.transform.is_equal_approx(detached_place),
		"a parted-out reset leaves the mesh placement alone")
	detached_part.queue_free()
	detached_host.free()

	# A part built on a body that has left the tree is dropped and rebuilt on the current body,
	# so a following act is not handed a mesh that can never be seen.
	var stale_part: Node = PLAYER_PART.new()
	root.add_child(stale_part)
	var stale_host := Node3D.new()
	var stale_mesh := MeshInstance3D.new()
	stale_mesh.mesh = BoxMesh.new()
	stale_host.add_child(stale_mesh)
	stale_part.set("_mesh", stale_mesh)
	var fake_body := Node3D.new()
	var fake_skeleton := Skeleton3D.new()
	fake_skeleton.add_bone("Hips")
	fake_body.add_child(fake_skeleton)
	root.add_child(fake_body)
	WORLD.bind_player(fake_body)
	check(bool(stale_part.call("prepare")), "a parted-out part rebuilds on the current body")
	var rebuilt: Variant = stale_part.get("_mesh")
	check(rebuilt is MeshInstance3D and rebuilt != stale_mesh
		and (rebuilt as MeshInstance3D).is_inside_tree(),
		"the rebuilt part is a new in-tree mesh")
	var rebuilt_id := (rebuilt as Node).get_instance_id()
	check(bool(stale_part.call("prepare")), "prepare stays true for a built part")
	check((stale_part.get("_mesh") as Node).get_instance_id() == rebuilt_id,
		"prepare is idempotent and keeps the built mesh")
	WORLD.unbind()
	stale_host.free()
	stale_part.queue_free()
	fake_body.queue_free()

	# The act's controller handle is the concrete controller script: its fluid answer is typed,
	# and a detached controller answers null rather than an untyped object.
	var detached := ANATOMY.new()
	check(detached.fluid() == null, "a detached controller answers no fluid node")
	detached.free()

	finish()
