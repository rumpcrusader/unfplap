extends "res://mods/unfplap/tests/support/suite.gd"
## The stable presented-body handle: construction without a node, retarget and clear, the stable id
## and form, the direct body reads, the physical part read, and the body-state reads and writes.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_body.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const PONY_AFFECTION := preload("res://world/relationships/pony_affection.gd")
const PONY_WARDROBE := preload("res://world/characters/accessories/pony_wardrobe.gd")
const GAME_MOUTH := preload("res://world/characters/openpony/pony_mouth.gd")
const HYBRID_NEAR_MESH := preload("res://world/characters/hybrid_mare/hybrid_near_mesh.gd")
const HYBRID_FAR_MESH := preload("res://world/characters/hybrid_mare/hybrid_far_mesh.gd")


## A body with the members the game's typed reads ask for.
class FakePony extends Node3D:
	var body_scale := 1.25
	var sleeping := true
	var held := false
	var on_ground := true
	var skeleton: Skeleton3D = null
	var head: Node = null
	var hair: Node3D = null
	var hair_skeleton: Skeleton3D = null
	var _model: Node = null
	var eye_motion: Node = null
	var boop_node: Node = null
	var hair_link: Node = null
	var attention: Variant = null
	var identity: Resource = null
	var posture := "stand"
	var settled := true
	var posture_requests: Array[String] = []
	var velocity := Vector3.ZERO
	var joint_limits: Resource = null
	var profile: Variant = null
	var interrupt := ""
	var face_turn_rate := 0.4
	var spoken := false
	var motion_paused := false
	var awareness_facing := Vector3.FORWARD
	var head_width := 0.22
	var head_width_factor := 1.0
	var reference_face_enabled := false
	var shading_version := 0
	var near_mesh_enabled := true
	var far_mesh_enabled := true
	var near_calls: Array[bool] = []
	var far_mesh: MeshInstance3D = null
	var impostor: MeshInstance3D = null
	var variant_calls: Array[String] = []

	func refresh_geometry_variant(variant: String) -> void:
		var previous := str(get_meta("geometry_variant", ""))
		if previous == variant:
			return
		set_meta("geometry_variant", variant)
		variant_calls.append(variant)

	func is_held() -> bool:
		return held

	func grounded() -> bool:
		return on_ground

	func posture_status() -> Dictionary:
		return {"requested": posture, "settled": settled}

	func request_posture(value: String) -> void:
		posture = value
		posture_requests.append(value)

	func action_interruption_reason() -> String:
		return interrupt

	func is_speaking() -> bool:
		return spoken

	func stop_speaking() -> void:
		spoken = false

	func awareness_forward() -> Vector3:
		return awareness_facing

	func set_near_mesh(on: bool) -> void:
		near_calls.append(on)
		near_mesh_enabled = on

	func listen_point() -> Vector3:
		return global_position + Vector3.UP * 1.6


## The identity op the body's wing read asks for.
class FakeIdentity extends Resource:
	var id := "fake"
	var wings := false

	func has_wings() -> bool:
		return wings


## The mouth rig's two ops: a viseme and the game's clear name.
class FakeMouth extends GAME_MOUTH:
	var viseme := ""
	var cleared := 0

	func set_viseme(letter: String, _blend := -1.0) -> void:
		viseme = letter

	func clear(_blend := -1.0) -> void:
		cleared += 1
		viseme = ""


## The head node's mouth rig.
class FakeHead extends Node:
	var mouth: Node = null


## The blush sustainer's head skeleton and its two world points.
class FakeBoop extends Node:
	var head_skeleton: Skeleton3D = null

	func skull_world() -> Vector3:
		return Vector3(0.2, 1.5, 0.1)

	func nose_world() -> Vector3:
		return Vector3(0.1, 1.4, 0.4)


## The native eye modifier's two target members.
class FakeEye extends Node:
	var target_world := Vector3.ZERO
	var target_weight := 0.0


## The game's attention target the focus write also feeds.
class FakeAttention extends RefCounted:
	var eye_target := Vector3.ZERO
	var interest := 0.0


## The hair link's pelvis offset and update op.
class FakeHairLink extends Node:
	var pelvis_offset := Transform3D.IDENTITY
	var updates := 0

	func _body_updated() -> void:
		updates += 1


## A secondary gaze that records the turn it is asked for.
class FakeSecondary extends RefCounted:
	var turns: Array = []

	func look_toward(angles: Vector3, weight: float) -> void:
		turns.append([angles, weight])


## The stock affection's held mouth point.
class FakeMouthPoint extends Node:
	func mouth_point() -> Vector3:
		return Vector3(0.1, 0.2, 0.3)


## The joint-limit table's clamp op.
class LimitSpy extends Resource:
	var bones: Array[int] = []

	func constrain(bone: int, _basis: Basis) -> Basis:
		bones.append(bone)
		return Basis(Vector3.UP, 0.5)


## The stock attachment node's typed read.
class FakeAffection extends Node:
	var kind := "kiss"


## Her carry rest: the doze the game tracks while Anon holds her.
class FakeCradleRest extends Node:
	var drowse := 0.0


## The game's own wardrobe node with its answers scripted, so the handle's reads and calls are
## observable without the game's scene.
class FakeWardrobe extends PONY_WARDROBE:
	var worn: Dictionary = {}
	var wanted_ids: Array[String] = []
	var removals: Array[String] = []
	var dress_id := ""
	var dress_season := ""
	var dressed_with: Node3D = null
	var season_reads := 0

	func _init() -> void:
		add_to_group("pony_wardrobe")

	func wanted(id: String, _season: String) -> Dictionary:
		wanted_ids.append(id)
		return worn

	func set_worn(id: String, kind: String, on: bool) -> String:
		removals.append("%s %s %s" % [id, kind, str(on)])
		if not on:
			worn.erase(kind)
		return ""

	func dress(pony: Node3D, id: String, season: String) -> void:
		dressed_with = pony
		dress_id = id
		dress_season = season

	func _season() -> String:
		season_reads += 1
		return "autumn"


## The game's own affection node with the buck scripted, so the handle's answer is observable. The
## game's ready wants a real pony skeleton, which this fixture does not build.
class BuckingAffection extends PONY_AFFECTION:
	var bucks := 0
	var last_target: CharacterBody3D = null

	func _ready() -> void:
		pass

	func buck(player: CharacterBody3D) -> bool:
		bucks += 1
		last_target = player
		return true


func _make_pony(scale := 1.0) -> FakePony:
	var pony := FakePony.new()
	pony.body_scale = scale
	root.add_child(pony)
	return pony


func run() -> void:
	_check_construction()
	_check_retarget()
	_check_of()
	_check_form()
	_check_clear()
	_check_direct_reads()
	_check_dock_seat()
	_check_lod()
	_check_state()
	_check_awareness_query()
	_check_rest_eye()
	_check_face_point()
	_check_capsule()
	_check_buck()
	_check_velocity()
	_check_attach_node()
	_check_wardrobe()
	_check_outline_noop()
	_check_cradle_drowse()
	if failures == 0:
		print("ACT_BODY_HANDLE_PASS")
	finish()


func _check_construction() -> void:
	var empty := BODY.new()
	check_not_null(empty.form(), "a handle with no node still carries a form")
	check_null(empty.node(), "a handle with no node has no node")
	check(not empty.live(), "a handle with no node is not live")
	check_eq(empty.form_id(), "", "an unbound handle has no form id")
	check_eq(empty.display_name(), "", "an unbound handle has no name")
	check_approx(empty.scale(), 1.0, "an unbound handle reads the ordinary scale")
	check_eq(empty.position(), Vector3.ZERO, "an unbound handle has no position")
	check_eq(empty.basis(), Basis.IDENTITY, "an unbound handle has no basis")
	check_null(empty.identity(), "an unbound handle has no identity")
	check_null(empty.skeleton(), "an unbound handle has no skeleton")
	check(empty.joint_constrain(2, Basis.IDENTITY) == Basis.IDENTITY,
		"an unbound handle leaves a clamped basis alone")
	check_not_null(empty.physical(), "every handle constructs its physical sub-view")
	check(not empty.is_held() and not empty.grounded(), "an unbound handle reports no body state")
	check(not empty.sleeping(), "an unbound handle reports no body state")


func _check_retarget() -> void:
	var first := _make_pony(1.4)
	var body := BODY.new(first, "stable_id", BODY_FORM.default_form(first))
	check_same(body.node(), first, "the handle binds the presented node")
	check(body.presented_is(first), "the presented node answers its own compare")
	check(not body.presented_is(null), "a missing node matches no presented body")
	check(body.live(), "a bound node inside the tree is live")
	check_approx(body.scale(), 1.4, "the live scale follows the body")
	var first_id := body.presented_id()
	check_eq(first_id, first.get_instance_id(), "the presented token is the presented node")
	check_same(body.navigator()._bound(), first, "the typed navigator view follows the body")
	check_same(body.physical(), body.physical(), "the physical sub-view is one stable instance")
	var second := _make_pony(0.8)
	check(not body.presented_is(second), "another node does not match the presented body")
	body._bind(second, BODY_FORM.default_form(second))
	check_same(body.node(), second, "the handle retargets the node")
	check(body.presented_is(second) and not body.presented_is(first),
		"the compare follows the retarget")
	check(body.presented_id() != first_id, "the presented token follows the retarget")
	check_same(body.navigator()._bound(), second, "the typed navigator view retargets")
	check_same(body.physical(), body.physical(), "the physical sub-view survives the retarget")
	check_approx(body.scale(), 0.8, "the live scale follows the retarget")
	check_eq(body.id(), "stable_id", "the id survives the retarget")
	# A freed node is not a usable state: the handle reads its zeroes, not a dangling pointer.
	var third := _make_pony()
	body._bind(third, BODY_FORM.default_form(third))
	third.free()
	check_null(body.node(), "a freed node reads null")
	check(not body.live(), "a freed node is not live")
	check_eq(body.position(), Vector3.ZERO, "a freed body has no position")
	second.free()
	first.free()


func _check_of() -> void:
	var identity := FakeIdentity.new()
	identity.id = "of_id"
	var first := _make_pony()
	first.identity = identity
	var body := BODY.of(first)
	check_same(BODY.of(first), body, "the node resolves the one identity handle")
	check_same(body.identity(), identity, "the handle carries her identity")
	var second := _make_pony()
	second.identity = identity
	check_same(BODY.of(second), body, "of never retargets an existing handle")
	check(body.presented_is(first), "the existing handle stays on its presented body")
	var empty := BODY.of(null)
	check_not_null(empty, "a null node answers an unbound handle")
	check_null(empty.identity(), "the unbound handle answers a typed zero")
	var other := BODY.new(first, "another")
	check_eq(other.presented_id(), body.presented_id(),
		"two handles on one node share the presented token")
	second.free()
	first.free()


func _check_direct_reads() -> void:
	var pony := _make_pony()
	var identity := FakeIdentity.new()
	pony.identity = identity
	var body := BODY.new(pony, "reads")
	check(not body.has_wings(), "an identity without wings has none")
	identity.wings = true
	check(body.has_wings(), "the wing read follows the identity")
	var head := FakeHead.new()
	pony.add_child(head)
	var mouth := FakeMouth.new()
	head.add_child(mouth)
	head.mouth = mouth
	pony.head = head
	check_same(body.head(), head, "the head is read")
	check_same(body.mouth(), mouth, "the mouth follows the head")
	var model := Node3D.new()
	pony.add_child(model)
	var drawn := MeshInstance3D.new()
	drawn.name = "MareBody"
	model.add_child(drawn)
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	model.add_child(dock)
	pony._model = model
	check_same(body.model(), model, "the model root is read")
	check_same(body.body_mesh(), drawn, "the drawn body mesh is read")
	check_same(body.dock(), dock, "the dock mesh is read")
	var sustainer := FakeBoop.new()
	pony.add_child(sustainer)
	var head_skeleton := Skeleton3D.new()
	sustainer.add_child(head_skeleton)
	sustainer.head_skeleton = head_skeleton
	pony.boop_node = sustainer
	check_same(body.boop(), sustainer, "the blush sustainer is read")
	check_same(body.head_skeleton(), head_skeleton, "the sustainer's head skeleton is read")
	check_eq(body.skull_world(), Vector3(0.2, 1.5, 0.1), "the skull point is read")
	check_eq(body.nose_world(), Vector3(0.1, 1.4, 0.4), "the nose point is read")
	var eye := FakeEye.new()
	pony.add_child(eye)
	pony.eye_motion = eye
	var attention := FakeAttention.new()
	pony.attention = attention
	body.focus_eyes(Vector3(1.0, 2.0, 3.0))
	check_eq(eye.target_world, Vector3(1.0, 2.0, 3.0), "the focus reaches the eye modifier")
	check_eq(attention.eye_target, Vector3(1.0, 2.0, 3.0), "the focus reaches the attention")
	var secondary := FakeSecondary.new()
	check(body.look_toward(secondary, Vector3(0.1, 0.2, 0.0), 0.4),
		"a secondary gaze takes the turn")
	check_eq(secondary.turns.size(), 1, "the secondary gaze is asked once")
	check_eq(body.listen_point(), pony.global_position + Vector3.UP * 1.6,
		"the body's own listen point answers")
	pony.global_position = Vector3(0.0, 1.0, 0.0)
	var affection := FakeMouthPoint.new()
	affection.name = "Affection"
	pony.add_child(affection)
	check_eq(body.mouth_point(), Vector3(0.1, 0.2, 0.3), "her affection answers the mouth point")
	check(not body.can_hear(null) and not body.can_see(null),
		"a non-body partner is out of earshot and sight")
	check_eq(body.awareness(), Vector3.FORWARD, "the awareness facing is read")
	var link := FakeHairLink.new()
	pony.add_child(link)
	pony.hair_link = link
	check(body.hair_link_ready(), "a hair link with an offset is ready")
	check_eq(body.hair_link_pelvis(), Transform3D.IDENTITY, "the pelvis offset is read")
	body.set_hair_link_pelvis(Transform3D(Basis.IDENTITY, Vector3.ONE))
	check_eq(link.pelvis_offset, Transform3D(Basis.IDENTITY, Vector3.ONE),
		"the pelvis write reaches the link")
	body.notify_hair_link()
	check_eq(link.updates, 1, "the hair link is told to re-read her body")
	pony.free()


func _check_dock_seat() -> void:
	var pony := _make_pony()
	var identity := FakeIdentity.new()
	identity.id = "dock_seat_body"
	pony.identity = identity
	var dock := MeshInstance3D.new()
	dock.name = "OpenPonyDock"
	pony.add_child(dock)
	var body := BODY.new(pony, "dock_seat_body")
	check(not body.dock_seat().seated, "an unseated body has no game seat")
	check(not body.set_dock_seat(Vector3.UP, 0.2, 0.01, 1.2),
		"the seat write never creates a missing game seat")
	pony.set_meta("tail_seated", {"collar": 0.65, "shift": Vector3(0.0, 0.02, -0.01),
		"dock_y": 0.01, "dock_scale": 1.2})
	var seat := body.dock_seat()
	check(seat.seated, "the game seat is read")
	check(seat.shift.is_equal_approx(Vector3(0.0, 0.02, -0.01)), "the seat shift is read")
	check_approx(seat.collar, 0.65, "the seat collar is read")
	check_approx(seat.dock_y, 0.01, "the seat dock trim is read")
	check_approx(seat.dock_scale, 1.2, "the seat dock scale is read")
	check(body.set_dock_seat(Vector3(0.0, 0.03, -0.02), 0.67, 0.02, 1.3),
		"a seated body accepts the placement overlay")
	var updated := body.dock_seat()
	check(updated.shift.is_equal_approx(Vector3(0.0, 0.03, -0.02)), "the seat shift is updated")
	check_approx(updated.collar, 0.67, "the seat collar is updated")
	check_approx(updated.dock_y, 0.02, "the seat dock trim is updated")
	check_approx(updated.dock_scale, 1.3, "the seat dock scale is updated")
	body.refresh_dock()
	check(dock.mesh != null, "the game dock builder refreshes the dock mesh")
	pony.free()


func _check_lod() -> void:
	var pony := _make_pony()
	var identity := FakeIdentity.new()
	identity.id = "lod_fake_%d" % Time.get_ticks_usec()
	pony.identity = identity
	pony.set_meta("geometry_variant", "changeling=applejack|wardrobe-hat")
	var form := BODY_FORM.default_form(pony)
	form.fit_id = "shape_a"
	form.rig_id = "shape_a"
	var body := BODY.new(pony, "lod", form)
	body.use_rig_meshes()
	check(not pony.near_mesh_enabled, "use_rig_meshes switches off the game's near mesh")
	check(not pony.far_mesh_enabled, "use_rig_meshes switches off the game's far mesh")
	check(pony.near_calls.has(false), "use_rig_meshes goes through the game's near-mesh switch")
	pony.near_mesh_enabled = true
	pony.far_mesh_enabled = true
	BODY.use_rig_meshes_on(pony)
	check(not pony.near_mesh_enabled and not pony.far_mesh_enabled,
		"the static rig-mesh helper switches off the node's merged LOD")
	body.refresh_lod()
	var first_variant := str(pony.get_meta("geometry_variant", ""))
	check(first_variant.begins_with("changeling=applejack|wardrobe-hat|unfplap="),
		"the geometry variant keeps foreign tokens and adds the mod token")
	check_eq(pony.variant_calls.size(), 1, "the refresh goes through the game's variant hook")
	var calls_after_first := pony.variant_calls.size()
	body.refresh_lod()
	check_eq(pony.variant_calls.size(), calls_after_first,
		"an unchanged geometry is a steady-state no-op")
	var first_far_key: String = HYBRID_FAR_MESH._id(pony)
	var first_near_key: String = HYBRID_NEAR_MESH.key(pony)
	var stale := _test_mesh()
	HYBRID_FAR_MESH.cache[first_far_key] = stale
	HYBRID_FAR_MESH.shadow_cache[first_far_key] = stale
	HYBRID_FAR_MESH.eyes_cache[first_far_key] = null
	HYBRID_NEAR_MESH.cache[first_near_key] = {"stale": true}
	var disk_paths := PackedStringArray()
	if HYBRID_FAR_MESH._disk_on:
		DirAccess.make_dir_recursive_absolute(HYBRID_FAR_MESH.DISK_DIR)
		for part: String in ["far", "shadow", "eyes"]:
			var path: String = HYBRID_FAR_MESH._disk_path(first_far_key, part)
			disk_paths.append(path)
			ResourceSaver.save(stale, path)
	# A form change moves the geometry and refreshes through the public variant hook.
	form.fit_id = "shape_b"
	form.rig_id = "shape_b"
	body.apply_form(form)
	var second_variant := str(pony.get_meta("geometry_variant", ""))
	check(second_variant != first_variant, "a geometry change gets a new variant")
	check(second_variant.contains("changeling=applejack|wardrobe-hat"),
		"the geometry change keeps the foreign variant tokens")
	var second_far_key: String = HYBRID_FAR_MESH._id(pony)
	var second_near_key: String = HYBRID_NEAR_MESH.key(pony)
	check(second_far_key != first_far_key, "the far cache id changes with the geometry")
	check(second_near_key != first_near_key, "the near cache key changes with the geometry")
	check(HYBRID_FAR_MESH.cache.get(first_far_key) == stale,
		"the old geometry's far cache entry is left untouched")
	check(HYBRID_NEAR_MESH.cache.has(first_near_key),
		"the old geometry's near cache entry is left untouched")
	check(not HYBRID_FAR_MESH.cache.has(second_far_key), "no far entry exists for the new geometry")
	check(not HYBRID_NEAR_MESH.cache.has(second_near_key), "no near entry exists for the new geometry")
	if HYBRID_FAR_MESH._disk_on:
		HYBRID_FAR_MESH._disk_missing.erase(second_far_key)
		HYBRID_FAR_MESH.cache.erase(second_far_key)
		check_null(HYBRID_FAR_MESH.cached(pony),
			"the disk cache cannot resurrect the old geometry's far mesh")
		for path: String in disk_paths:
			check(FileAccess.file_exists(path),
				"the old geometry's disk cache file is left untouched")
	# The hair link pose is part of the geometry digest.
	var link := FakeHairLink.new()
	pony.add_child(link)
	pony.hair_link = link
	body.refresh_lod()
	var third_variant := str(pony.get_meta("geometry_variant", ""))
	check(third_variant != second_variant, "a hair link change gets a new variant")
	link.pelvis_offset = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.01, 0.0))
	body.refresh_lod()
	var fourth_variant := str(pony.get_meta("geometry_variant", ""))
	check(fourth_variant != third_variant, "a hair pose change gets a new variant")
	link.pelvis_offset = Transform3D.IDENTITY
	body.refresh_lod()
	check_eq(str(pony.get_meta("geometry_variant", "")), third_variant,
		"returning to the same geometry returns to its cached variant")
	# The far presentation is read from the game's public nodes.
	var far := MeshInstance3D.new()
	pony.far_mesh = far
	far.visible = true
	check(body.far_mesh_shown(), "a visible far mesh answers shown")
	far.visible = false
	var impostor := MeshInstance3D.new()
	pony.impostor = impostor
	impostor.visible = true
	check(body.far_mesh_shown(), "a visible impostor answers shown")
	impostor.visible = false
	check(not body.far_mesh_shown(), "a hidden far presentation answers not shown")
	# Clean up the cache entries and disk files this test seeded.
	HYBRID_FAR_MESH.cache.erase(first_far_key)
	HYBRID_FAR_MESH.shadow_cache.erase(first_far_key)
	HYBRID_FAR_MESH.eyes_cache.erase(first_far_key)
	HYBRID_FAR_MESH._disk_missing.erase(second_far_key)
	HYBRID_NEAR_MESH.cache.erase(first_near_key)
	for path: String in disk_paths:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	far.free()
	impostor.free()
	pony.free()


func _test_mesh() -> ArrayMesh:
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([
		Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([
		Vector3.BACK, Vector3.BACK, Vector3.BACK])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _check_form() -> void:
	var pony := _make_pony(1.0)
	pony.name = "BodyName"
	var own := BODY.new(pony, "identity_id")
	check_eq(own.form_id(), "identity_id", "the own form reads as the identity")
	check_eq(own.display_name(), "BodyName", "a form without a name falls back to the node")
	var form := BODY_FORM.BodyForm.new()
	form.form_id = "shape_b"
	form.form_name = "Shape B"
	form.body_scale = 1.4
	var borrowed := BODY.new(pony, "identity_id", form)
	check_eq(borrowed.form_id(), "shape_b", "a borrowed form keeps its provider id")
	check_eq(borrowed.display_name(), "Shape B", "a borrowed form keeps its display name")
	borrowed._set_form(BODY_FORM.default_form(pony))
	check_eq(borrowed.form_id(), "identity_id", "a same-body form revision re-reads the id")
	pony.free()


func _check_clear() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "kept_id")
	body._clear()
	check_null(body.node(), "the clear drops the node")
	check_eq(body.presented_id(), 0, "the clear drops the presented token")
	check_null(body.navigator(), "the clear drops the typed navigator view")
	check_eq(body.id(), "kept_id", "the clear keeps the identity id")
	check_not_null(body.form(), "the clear keeps a form")
	check(not body.live(), "a cleared handle is not live")
	pony.free()


func _check_state() -> void:
	var pony := _make_pony(2.0)
	var body := BODY.new(pony, "state")
	body.request_posture("lie_down")
	check_eq(body.posture(), "lie_down", "a posture request reaches the body")
	check_eq(pony.posture_requests, ["lie_down"], "the request is the body's own write")
	var limits := LimitSpy.new()
	pony.joint_limits = limits
	var held := body.joint_constrain(2, Basis.IDENTITY)
	check(held.is_equal_approx(Basis(Vector3.UP, 0.5)), "the body's limits clamp the basis")
	check_eq(limits.bones, [2], "the clamp reaches the limits with the bone")
	pony.held = true
	pony.on_ground = true
	check(body.is_held(), "the held read follows the body")
	check(body.grounded(), "the grounded read follows the body")
	pony.settled = false
	check(not body.posture_settled(), "the settled read follows the body")
	pony.interrupt = "busy"
	check_eq(body.interruption_reason(), "busy", "the interruption read follows the body")
	pony.face_turn_rate = 0.7
	check_approx(body.face_turn_rate(), 0.7, "the face-turn read follows the body")
	body.set_face_turn_rate(0.0)
	check_approx(pony.face_turn_rate, 0.0, "the face-turn write reaches the body")
	pony.spoken = true
	check(body.speaking(), "the speaking read follows the body")
	body.stop_speaking()
	check(not pony.spoken, "the speech stop reaches the body")
	pony.motion_paused = false
	body.set_motion_paused(true)
	check(pony.motion_paused, "the motion pause reaches the body")
	pony.sleeping = true
	check(body.sleeping(), "the sleeping read follows the body")
	check(not body.available(), "a sleeping body is not available")
	body.wake()
	check(not pony.sleeping, "the wake clears the game's sleeping flag")
	check(not body.available(), "a held body is not available")
	pony.held = false
	check(body.available(), "an awake unheld body is available")
	check(not BODY.new().available(), "an unbound handle is not available")
	body.set_flag("sex_active", true)
	check(pony.has_meta("sex_active"), "the flag is set on the body")
	body.set_flag("sex_active", false)
	check(not pony.has_meta("sex_active"), "clearing the flag removes the key")
	body.set_flag("", true)
	check(pony.get_meta("", null) == null, "an empty flag name writes nothing")
	var affection := FakeAffection.new()
	affection.name = "Affection"
	pony.add_child(affection)
	check_same(body.affection(), affection, "the stock attachment is a typed read")
	check_eq(body.affection_kind(), "kiss", "the attachment kind is read from the node")
	var before := body.transform()
	body.set_basis(Basis(Vector3.UP, 0.5))
	check_eq(body.position(), before.origin, "a basis write leaves the position alone")
	body.set_position(Vector3(2.0, 0.0, 5.0))
	check(body.position().is_equal_approx(Vector3(2.0, 0.0, 5.0)),
		"a position write moves the body and keeps its basis")
	check(body.basis().is_equal_approx(Basis(Vector3.UP, 0.5)),
		"the position write leaves the basis alone")
	body.reset_motion(Transform3D(Basis.IDENTITY, Vector3(3.0, 0.0, 4.0)))
	check(body.position().is_equal_approx(Vector3(3.0, 0.0, 4.0)),
		"a reset motion puts the body at the full transform")
	check_same(body.node(), pony, "the node read stays the presented body")
	# A retarget drops the cached table; the new body's limits answer the next write.
	var second := _make_pony(2.0)
	var second_limits := LimitSpy.new()
	second.joint_limits = second_limits
	BODY.for_id("state", second)
	body.joint_constrain(3, Basis.IDENTITY)
	check_eq(second_limits.bones, [3], "a retarget caches the new body's limits")
	check_eq(limits.bones, [2], "the old body's limits are not asked again")
	pony.free()
	second.free()


## Perception shares one query object: constructing one resets the game's town-wide
## mind-your-head cache, so a can-hear or can-see call must leave it alone.
func _check_awareness_query() -> void:
	var observer := _make_pony()
	var source := Node3D.new()
	root.add_child(source)
	source.global_position = observer.global_position
	var body := BODY.new(observer, "awareness")
	check(body.can_hear(source), "a co-located body is heard")
	check(body.can_see(source), "a co-located body is seen")
	observer.free()
	source.free()


## The rest eye line is the head rest bone in world space, not the live eye a bow would move.
func _check_rest_eye() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "eye")
	check(is_nan(body.rest_eye_height()), "a body with no skeleton has no rest eye line")
	var skeleton := Skeleton3D.new()
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	var head := skeleton.add_bone("pony_head")
	skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 1.65, 0.0)))
	pony.global_position = Vector3(0.0, 0.3, 0.0)
	check(is_equal_approx(body.rest_eye_height(), 1.95),
		"the rest eye line is the head rest in world space")
	skeleton.set_bone_rest(head, Transform3D(Basis.IDENTITY, Vector3(0.0, 1000.0, 0.0)))
	check(is_nan(body.rest_eye_height()), "a corrupted rest head reads no rest eye line")
	pony.free()


## The face point is her head carried forward from the neck by a share of her body scale; a
## headless skeleton falls back to the neck midpoint.
func _check_face_point() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "face")
	check(not body.face_point(0.25).is_finite(), "a body with no skeleton has no face point")
	var skeleton := Skeleton3D.new()
	pony.add_child(skeleton)
	pony.skeleton = skeleton
	var lower := skeleton.add_bone("pony_neck1")
	var upper := skeleton.add_bone("pony_neck2")
	skeleton.set_bone_pose_position(lower, Vector3(0.0, 1.0, 0.0))
	skeleton.set_bone_pose_position(upper, Vector3(0.0, 1.2, 0.0))
	check(body.face_point(0.25).is_equal_approx(Vector3(0.0, 1.1, 0.0)),
		"a headless skeleton falls back to the neck midpoint")
	var head := skeleton.add_bone("pony_head")
	skeleton.set_bone_pose_position(head, Vector3(0.0, 1.4, 0.0))
	var carried := Vector3(0.0, 0.2, 0.0).normalized() * 0.25 * body.scale()
	check(body.face_point(0.25).is_equal_approx(Vector3(0.0, 1.4, 0.0) + carried),
		"the face point is the head carried forward by the asked share")
	skeleton.set_bone_pose_position(head, Vector3(0.0, 1000.0, 0.0))
	check(not body.face_point(0.25).is_finite(), "a corrupted head pose reads no face point")
	pony.free()


## The body-to-body buck: no attachment and a dead target never reach the game, and a live one
## hands the game the target's presented physics body.
func _check_capsule() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "capsule")
	check_approx(body.capsule_clearance(), 1.2,
		"a body without a profile uses the clearance fallback")
	check_approx(body.capsule_radius(), 0.25,
		"a body without a profile uses the radius fallback")
	pony.profile = {"clearance": 1.5, "radius": 0.3}
	check_approx(body.capsule_clearance(), 1.5, "the clearance reads off the collision profile")
	check_approx(body.capsule_radius(), 0.3, "the radius reads off the collision profile")
	pony.free()


func _check_buck() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "buck")
	var target := CharacterBody3D.new()
	root.add_child(target)
	var other := BODY.new(target, "target")
	check(not body.buck(null), "a null target is not bucked")
	check(not body.buck(other), "a body with no affection attachment does not buck")
	var attachment := BuckingAffection.new()
	attachment.name = "Affection"
	pony.add_child(attachment)
	check(body.buck(other), "the affection buck answers through the handle")
	check_eq(attachment.bucks, 1, "the game's buck is asked once")
	check_same(attachment.last_target, target, "the buck receives the target's presented body")
	check(not body.buck(BODY.new()), "a target with no body is not bucked")
	check_eq(attachment.bucks, 1, "a target with no body never reaches the game")
	pony.free()
	target.free()


func _check_velocity() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "velocity")
	body.set_velocity(Vector3(1.0, 0.0, 2.0))
	check_eq(pony.velocity, Vector3(1.0, 0.0, 2.0), "the velocity write reaches the body")
	var loose := FakePony.new()
	var detached := BODY.new(loose, "detached")
	detached.set_velocity(Vector3.ONE)
	check_eq(loose.velocity, Vector3.ZERO, "a body outside the tree is not written")
	loose.free()
	var gone := _make_pony()
	var dead := BODY.new(gone, "dead")
	gone.free()
	dead.set_velocity(Vector3.ONE)
	check_null(dead.node(), "a velocity write on a dead body is ignored")
	pony.free()


func _check_attach_node() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "attach")
	var helper := Node.new()
	check(body.attach_node(helper, "Helper"), "a helper attaches to the presented body")
	check_eq(str(helper.name), "Helper", "the helper takes the name the handle is asked for")
	check_same(helper.get_parent(), pony, "the helper is parented to her body")
	var second := Node.new()
	check(not body.attach_node(second, "Helper"),
		"a second helper under that name is refused")
	check_null(second.get_parent(), "a refused helper stays unparented")
	second.free()
	var empty := BODY.new()
	var orphan := Node.new()
	check(not empty.attach_node(orphan, "Orphan"), "an unbound handle attaches nothing")
	check_null(orphan.get_parent(), "an unbound helper stays unparented")
	orphan.free()
	pony.free()


func _check_wardrobe() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "wardrobe_mare")
	check(body.worn().is_empty(), "a body with no wardrobe reports nothing worn")
	check(not body.undress(["pantyhose_sheer"]),
		"a body with no wardrobe has nothing to take off")
	var empty := BODY.new()
	check(empty.worn().is_empty(), "an unbound handle reports nothing worn")
	check(not empty.undress(["pantyhose_sheer"]), "an unbound handle takes nothing off")
	var wardrobe := FakeWardrobe.new()
	wardrobe.worn = {"pantyhose_sheer": 2, "socks": 1}
	root.add_child(wardrobe)
	var worn := body.worn()
	check_eq(worn.size(), 2, "the worn kinds are the wardrobe's")
	check(worn.has("pantyhose_sheer"), "a worn kind is named by the wardrobe")
	check_eq(str(wardrobe.wanted_ids), str(["wardrobe_mare"]),
		"the wardrobe is asked for her own id")
	check(body.undress(["pantyhose_sheer"]), "the wardrobe takes the kind off")
	check_eq(str(wardrobe.removals), str(["wardrobe_mare pantyhose_sheer false"]),
		"the kind is set off before the re-dress")
	check_eq(wardrobe.dress_id, "wardrobe_mare", "the re-dress takes her own id")
	check_eq(wardrobe.dress_season, "autumn", "the re-dress takes the wardrobe's season")
	check_same(wardrobe.dressed_with, pony, "the re-dress gets the presented body")
	var remaining := body.worn()
	check_eq(remaining.size(), 1, "the worn kinds follow the removal")
	check(not remaining.has("pantyhose_sheer"), "a removed kind is no longer worn")
	check_eq(wardrobe.season_reads, 3, "the season is read once per wardrobe read and removal")
	check(not body.undress([]), "an empty kind list takes nothing off")
	# A canonical id reaches the game wardrobe by its game-facing spelling, so the act-start
	# undress taps the same gifts and taken-off rows the game itself reads.
	var canon := BODY.new(pony, "fluttershy")
	wardrobe.wanted_ids.clear()
	wardrobe.removals.clear()
	var canon_worn := canon.worn()
	check_eq(canon_worn.size(), 1, "the canonical body reads the game wardrobe's worn kinds")
	check_eq(str(wardrobe.wanted_ids), str(["flustershy"]),
		"the game-facing wardrobe is asked with the game id")
	check(canon.undress(["socks"]), "the canonical body takes the worn kind off")
	check_eq(str(wardrobe.removals), str(["flustershy socks false"]),
		"the canonical body removes the kind under the game id")
	check_eq(wardrobe.dress_id, "flustershy", "the re-dress uses the game id")
	root.remove_child(wardrobe)
	wardrobe.free()
	var gone := _make_pony()
	var dead := BODY.new(gone, "wardrobe_dead")
	gone.free()
	check(dead.worn().is_empty(), "a dead body reports nothing worn")
	check(not dead.undress(["pantyhose_sheer"]), "a dead body takes nothing off")
	pony.free()


func _check_outline_noop() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "outline")
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	pony.add_child(mesh)
	body.exclude_from_outline(mesh)
	check(mesh.material_overlay == null, "the outline exclusion leaves no material overlay")
	check(not mesh.has_meta("post_outline_exclusion"),
		"the outline exclusion adds no outline-mask metadata")
	pony.free()


func _check_cradle_drowse() -> void:
	var pony := _make_pony()
	var body := BODY.new(pony, "cradle")
	check_approx(body.cradle_drowse(), 0.0, "a body without a carry rest has no doze")
	var rest := FakeCradleRest.new()
	rest.name = "CradleRest"
	rest.drowse = 0.4
	pony.add_child(rest)
	check_approx(body.cradle_drowse(), 0.4, "the carry rest's doze value is read")
	rest.drowse = 0.7
	check_approx(body.cradle_drowse(), 0.7, "the full numeric doze is preserved")
	pony.free()
