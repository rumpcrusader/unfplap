extends "res://mods/unfplap/tests/support/suite.gd"
## The anatomy roster: the presented form, the one controller per body, the revised form and the
## node's release of both the controller and its handle. The roster's mare node is the membership,
## so the locator presents whoever the roster gave a node.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_attach.gd

const Anatomy := preload("res://mods/unfplap/anatomy/api.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const WRITE := preload("res://mods/unfplap/tests/support/config_write.gd")
const ATTACH := preload("res://mods/unfplap/anatomy/mare/shell/attach.gd")
const CONTROLLER := preload("res://mods/unfplap/anatomy/mare/controller.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const BODY_HANDLE := preload("res://mods/unfplap/body/body.gd")
const BODY_RIG := preload("res://mods/unfplap/shared/body_rig.gd")
const MARE_BODY := preload("res://world/characters/hybrid_mare/body.glb")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")


class FakeIdentity extends "res://mods/unfplap/tests/support/fakes/fake_identity.gd":
	pass


class FakePony extends Node3D:
	var identity: Resource
	var skeleton: Skeleton3D
	var _model: Node3D
	var far_mesh: MeshInstance3D


func _pony(id: String) -> FakePony:
	var pony := FakePony.new()
	var identity := FakeIdentity.new()
	identity.id = id
	pony.identity = identity
	pony.set_meta("relationship_id", id)
	root.add_child(pony)
	return pony


## A body with the game's real mare rig and coat, so the anatomy can attach and be measured.
func _rigged_pony(id: String) -> FakePony:
	var pony := _pony(id)
	var scene := MARE_BODY.instantiate() as Node3D
	pony._model = scene
	pony.add_child(scene)
	for child: Node in scene.find_children("*", "Skeleton3D", true, false):
		var found := child as Skeleton3D
		if found.find_bone("pony_hips") >= 0:
			pony.skeleton = found
			break
	return pony


## The roster's presentation: one node on the body, one controller under it, one shared handle.
func _node(pony: Node3D) -> MARE:
	var node := MARE.new(pony)
	node.name = MARE.NODE_NAME
	pony.add_child(node)
	return node


func run() -> void:
	var pony := _pony("twilight_sparkle")
	check(PONY_ID.of(pony) == "twilight_sparkle", "the relationship id is the stable id")

	var anatomy: Anatomy = Anatomy.new()
	root.add_child(anatomy)
	var node := _node(pony)
	check_same(anatomy.mare(BODY_HANDLE.of(pony)), node, "the locator resolves the attached node")
	var controller := node._controller
	check(is_instance_valid(controller), "present creates one controller")
	var stored: Variant = node._handle
	check(stored != null and stored.form().is_own() and stored.id() == "twilight_sparkle",
		"a null handle presents the body's own default")
	check(node.surface() == node.surface(), "the surface handle is cached per node")
	var line := node.surface().coat_line()
	check(line != null, "a presented pony publishes a coat line")
	check(not line.active, "a line with no drawn coat stays inactive")

	# The same body with a revised form updates the existing controller instead of adding one.
	var revised := BODY_FORM.default_form(pony)
	revised.revision = 2
	var handle := BODY_HANDLE.for_id("twilight_sparkle", pony, revised)
	var surface := controller.surface()
	surface._surface_body = pony
	node._present(handle)
	check(node._controller == controller, "a revised form keeps the same controller")
	check_same(node._handle.form(), revised, "the revised form is stored")
	check(surface._surface_body == null, "a revised form drops the cached surface body")

	# A settings edit refreshes the presented body in place; it never releases it.
	node._on_config_changed()
	check(node._controller == controller, "a settings edit keeps the controller")

	# The deprecated tail key changes nothing for anatomy: the tail is the tails service's and
	# follows adulthood.
	WRITE.save_participation("twilight_sparkle", {"tail": false})
	node._present()
	check(is_instance_valid(node._controller),
		"a deprecated tail opt-out leaves the anatomy controller")
	WRITE.reset_participation("twilight_sparkle")

	# The node's exit releases the controller and its handle.
	pony.remove_child(node)
	check(node._controller == null, "the exit releases the controller")
	check(node._handle == null, "the exit forgets the handle")
	node.free()
	await process_frame
	check(not is_instance_valid(controller), "the controller is freed with the node")

	# The roster's node is the membership: a body it gave a node gets a controller, no identity ask.
	var body := _pony("rainbow_dash")
	var body_node := _node(body)
	check(is_instance_valid(body_node._controller), "the node presents the body the roster assigned")
	body.remove_child(body_node)
	body_node.free()

	# A provider form can arrive after the node presented the body's default: the change service
	# revises the same shared handle in place. The controller must refit from what it built, or the
	# anatomy keeps the ordinary placement.
	var anatomy_mode := C.anatomy_mode
	C._set_value("anatomy_mode", "always")
	var rigged := _rigged_pony("chrysalis")
	(rigged.identity as FakeIdentity).character_id = "celestia"
	rigged.set_meta("body_fit_id", "chrysalis")
	var mare_form := BODY_FORM.BodyForm.new()
	mare_form.pony_id = "chrysalis"
	mare_form.fit_id = "chrysalis"
	var rigged_handle := BODY_HANDLE.for_id("chrysalis", rigged, mare_form)
	var rigged_node := _node(rigged)
	rigged_node._present(rigged_handle)
	var rigged_controller := rigged_node._controller
	check(is_instance_valid(rigged_controller), "a rigged body attaches its controller")
	if is_instance_valid(rigged_controller):
		var coarse := rigged_node.surface().field(8, 6, 0)
		check(coarse != null and coarse.resolution_x == 8 and coarse.resolution_y == 6,
			"the surface field builds at the resolution the caller passes")
		check(rigged_node.surface().field(4, 6, 0) != coarse,
			"a different resolution asks for another field")
		check_eq(rigged_controller.placement.rig_id, "",
			"the first form builds the shared mare placement")
		var mare_scale: float = rigged_controller.placement.base_place().basis.get_scale().x
		var princess := BODY_FORM.BodyForm.new()
		princess.pony_id = "chrysalis"
		princess.fit_id = "chrysalis"
		princess.rig_id = "celestia"
		BODY_HANDLE.for_id("chrysalis", rigged, princess)
		rigged_node._present(rigged_handle)
		check(rigged_node._controller == rigged_controller,
			"an in-place revision keeps the controller")
		check_eq(rigged_controller.placement.rig_id, "celestia",
			"an in-place revision refits the princess rig")
		check_approx(rigged_controller.placement.base_place().basis.get_scale().x,
			mare_scale * BODY_RIG.size_of("celestia"),
			"the anatomy follows the princess body size")
	rigged.remove_child(rigged_node)
	rigged_node.free()
	await process_frame
	C._set_value("anatomy_mode", anatomy_mode)
	root.remove_child(rigged)
	rigged.free()

	# A form revision can replace the body's skeleton under the same handle. The anatomy mesh and
	# its shape state must survive, so the same mesh is re-anchored under the new skeleton at
	# `pony_hips` instead of staying on the old rig.
	C._set_value("anatomy_mode", "always")
	var swapped := _rigged_pony("anatomy_rig_swap")
	var swapped_handle := BODY_HANDLE.of(swapped)
	var swapped_node := _node(swapped)
	swapped_node._present(swapped_handle)
	var swapped_controller := swapped_node._controller
	check(is_instance_valid(swapped_controller) and swapped_controller.is_attached(),
		"the rig swap starts from an attached controller")
	if is_instance_valid(swapped_controller) and swapped_controller.is_attached():
		var old_skeleton: Skeleton3D = swapped_controller.attach.skeleton
		var mesh: MeshInstance3D = swapped_controller.attach.mesh
		var mesh_local := mesh.transform
		var old_anchor := mesh.get_parent()
		var replacement := MARE_BODY.instantiate() as Node3D
		swapped.add_child(replacement)
		var new_skeleton: Skeleton3D = null
		for child: Node in replacement.find_children("*", "Skeleton3D", true, false):
			var found := child as Skeleton3D
			if found.find_bone("pony_hips") >= 0:
				new_skeleton = found
				break
		check(new_skeleton != null, "the replacement rig carries pony_hips")
		swapped.skeleton = new_skeleton
		var revised_form := BODY_FORM.default_form(swapped)
		revised_form.revision = 2
		BODY_HANDLE.for_id("anatomy_rig_swap", swapped, revised_form)
		check_same(swapped_controller.attach.mesh, mesh, "a rig swap keeps the same anatomy mesh")
		check(is_instance_valid(mesh), "a rig swap never frees the anatomy mesh")
		check_same(swapped_controller.attach.skeleton, new_skeleton,
			"a rig swap re-anchors the attachment to the new skeleton")
		check(mesh.get_parent() != old_anchor, "the mesh leaves its old anchor")
		check(mesh.get_parent().get_parent() == new_skeleton,
			"the mesh's new anchor sits under the new skeleton")
		check(str((mesh.get_parent() as BoneAttachment3D).bone_name) == "pony_hips",
			"the new anchor keeps the hips bone")
		check(not old_skeleton.is_ancestor_of(mesh), "the old skeleton no longer owns the mesh")
		check(mesh.transform.is_equal_approx(mesh_local), "the mesh keeps its local transform")
		check(is_instance_valid(old_anchor) and old_anchor.is_queued_for_deletion(),
			"the old anchor is freed")
		swapped.remove_child(swapped_node)
		swapped_node.free()
		await process_frame
	C._set_value("anatomy_mode", anatomy_mode)
	root.remove_child(swapped)
	swapped.free()

	# A body change replaces the presented body. The node built for the old body releases its part
	# at once; the roster withdraws the node on its own cycle.
	C._set_value("anatomy_mode", "always")
	var replaced := _rigged_pony("anatomy_body_change")
	var replacement := _rigged_pony("anatomy_body_change")
	var replaced_handle := BODY_HANDLE.of(replaced)
	var replaced_node := _node(replaced)
	replaced_node._present(replaced_handle)
	var replaced_controller := replaced_node._controller
	check(is_instance_valid(replaced_controller) and replaced_controller.is_attached(),
		"the replaced body starts with an attached controller")
	if is_instance_valid(replaced_controller) and replaced_controller.is_attached():
		var part: MeshInstance3D = replaced_controller.attach.mesh
		check(part.visible, "the part is drawn on the body it was built for")
		replaced_handle.commit_transform(replacement, BODY_FORM.default_form(replacement))
		check(not replaced_controller.is_processing(),
			"a replaced body stops the old part's work")
		check(not part.visible, "a replaced body hides the old part at once")
		check(replaced_node._handle == null, "the node forgets the replacement handle")
	replaced.remove_child(replaced_node)
	replaced_node.free()
	await process_frame
	C._set_value("anatomy_mode", anatomy_mode)
	root.remove_child(replaced)
	replaced.free()
	root.remove_child(replacement)
	replacement.free()

	# A hidden part goes dormant: the game's far LOD and act-only hiding stop the coat, placement
	# and line work while the slow visibility probe remains the wake path.
	C._set_value("anatomy_mode", "always")
	var sleeping := _rigged_pony("anatomy_dormant")
	var far := MeshInstance3D.new()
	far.name = "FarMesh"
	sleeping.far_mesh = far
	sleeping.add_child(far)
	far.visible = true
	var sleeping_node := _node(sleeping)
	var sleeping_controller := sleeping_node._controller
	check(is_instance_valid(sleeping_controller) and sleeping_controller.is_attached(),
		"the dormant test starts from an attached controller")
	if is_instance_valid(sleeping_controller):
		check(not sleeping_controller.attach.visible(), "the far presentation hides the part")
		sleeping_controller._process(ATTACH.VISIBILITY_POLL_S * 2.0)
		check(bool(sleeping_controller.get("_dormant")), "a hidden part goes dormant")
		far.visible = false
		sleeping_controller._process(ATTACH.VISIBILITY_POLL_S * 2.0)
		check(not bool(sleeping_controller.get("_dormant")),
			"a near part wakes the dormant controller")
		check(sleeping_controller.attach.visible(), "the near part shows the mesh")
		sleeping_controller.begin_act()
		check(not bool(sleeping_controller.get("_dormant")),
			"the act edge wakes a dormant controller")
		sleeping_controller.end_act()
	sleeping.remove_child(sleeping_node)
	sleeping_node.free()
	await process_frame
	C._set_value("anatomy_mode", anatomy_mode)
	root.remove_child(sleeping)
	sleeping.free()

	# The roster attaches together, so the poll clock starts at a spread phase: a shared one would
	# poll every controller in the same frame.
	var first := CONTROLLER.new()
	first.setup(null, null)
	var second := CONTROLLER.new()
	second.setup(null, null)
	var first_clock: float = first.get("_visibility_clock")
	var second_clock: float = second.get("_visibility_clock")
	check(first_clock > 0.0 and second_clock > 0.0 \
		and first_clock <= ATTACH.VISIBILITY_POLL_S \
		and second_clock <= ATTACH.VISIBILITY_POLL_S,
		"the poll starts inside its first interval")
	check(absf(first_clock - second_clock) >= ATTACH.VISIBILITY_POLL_S * 0.1,
		"consecutive controllers start at different poll phases")
	# The load frame is seconds long and every controller shares it: the phase has to survive it or
	# the whole roster crosses together again.
	first._process(2.9)
	second._process(2.9)
	var first_polls: Array[int] = []
	var second_polls: Array[int] = []
	for frame: int in 60:
		var before: float = first.get("_visibility_clock")
		first._process(1.0 / 60.0)
		if float(first.get("_visibility_clock")) > before:
			first_polls.append(frame)
		before = float(second.get("_visibility_clock"))
		second._process(1.0 / 60.0)
		if float(second.get("_visibility_clock")) > before:
			second_polls.append(frame)
	var shared := 0
	for frame: int in first_polls:
		if second_polls.has(frame):
			shared += 1
	check(not first_polls.is_empty() and not second_polls.is_empty(),
		"the phased controllers poll")
	check(shared == 0, "a long frame does not synchronise the poll phases")
	first.free()
	second.free()

	anatomy.shutdown()
	root.remove_child(anatomy)
	anatomy.free()
	for node_in_tree: Node in [pony, body]:
		root.remove_child(node_in_tree)
		node_in_tree.free()
	finish()
