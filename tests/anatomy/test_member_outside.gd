extends "res://mods/unfplap/tests/support/suite.gd"
## The player member outside acts: the anatomy mode gate, the owner layer through the real
## extension registry, the act ownership handoff and the part's resting tick/transform reads.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/anatomy/test_member_outside.gd

const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const ANATOMY := preload("res://mods/unfplap/anatomy/api.gd")
const PART := preload("res://mods/unfplap/anatomy/anon/part.gd")
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG


## The part as the node sees it: recording instead of building the rig-backed mesh.
class FakePart extends PART:
	var encounters: Array[bool] = []
	var throbs: Array[float] = []
	var rest_ticks: Array[float] = []
	var visible_now := false
	var world := Transform3D.IDENTITY

	func showing() -> bool:
		return visible_now

	func encounter(on: bool) -> void:
		encounters.append(on)
		visible_now = on

	func set_throb(scale: float) -> void:
		throbs.append(scale)

	func rest_tick(delta: float) -> void:
		rest_ticks.append(delta)

	func transform_world() -> Transform3D:
		return world if visible_now else Transform3D.IDENTITY


func run() -> void:
	var saved_mode: String = C.anatomy_mode
	C._set_value("anatomy_mode", "never")
	var ext := EXT.new()
	root.add_child(ext)
	var owner := Node.new()
	root.add_child(owner)
	var body := PLAYER_BODY.new()
	var node := ANON.new(body, ext)
	root.add_child(node)
	check(not node.available(), "never mode owns no part on a bare player")
	var part := FakePart.new()
	node.add_child(part)
	node._part = part

	check(ext.toggle_member(owner, true).ok, "the owner shows the member")
	check(ext.set_member_throb(owner, 2.0).ok, "the owner sets the throb")

	# Never mode keeps him hidden even with an owner layer asking to show him.
	node._process(0.016)
	check(not node._outside_shown, "never mode keeps the outside member hidden")
	check(part.encounters.is_empty() and part.rest_ticks.is_empty(),
		"never mode never drives the part outside an act")
	check(node.available(), "the part stays available while hidden")
	check(node.transform_world() == Transform3D.IDENTITY,
		"a hidden part answers an identity transform")

	# Act mode is also hidden outside an act.
	C._set_value("anatomy_mode", "act")
	node._process(0.016)
	check(not node._outside_shown and part.encounters.is_empty(),
		"act mode keeps the outside member hidden")

	# During an act the act owns presentation and throb; the outside layer writes nothing.
	node.enter_act()
	check(node._act_owned, "enter_act marks the act as the owner")
	check(not node._outside_shown, "enter_act clears the outside presentation")
	check(part.encounters == [true] and part.visible_now, "enter_act shows the part")
	part.encounters.clear()
	ext.set_member_throb(owner, 3.0)
	node._process(0.016)
	check(part.encounters.is_empty() and part.throbs.is_empty()
		and part.rest_ticks.is_empty(), "the act owns the part while presented")
	node.exit_act()
	check(node._act_owned and not part.visible_now, "face park hides the part but keeps act ownership")
	part.encounters.clear()
	node.leave_act()
	check(not node._act_owned, "leave_act releases the act ownership")
	check(part.encounters == [false], "leave_act parks and hides the part in act mode")
	check(not node._outside_shown, "act mode does not hand the part to the outside layer")

	# Always mode follows the owner layer: show once, tick each frame, throb as written.
	C._set_value("anatomy_mode", "always")
	ext.set_member_throb(owner, 2.0)
	part.encounters.clear()
	part.throbs.clear()
	part.rest_ticks.clear()
	part.world = Transform3D(Basis.IDENTITY, Vector3(1.0, 2.0, 3.0))
	node._process(0.016)
	check(node._outside_shown and part.visible_now, "always mode shows the member when the owner asks")
	check(part.encounters == [true], "the outside layer enters the encounter once")
	check(part.throbs == [2.0], "the owner throb reaches the part")
	check(part.rest_ticks == [0.016], "the outside layer runs the resting tick")
	check(node.showing(), "the presented part shows")
	check(node.transform_world().origin.is_equal_approx(Vector3(1.0, 2.0, 3.0)),
		"a shown part answers its world transform")
	node._process(0.032)
	check(part.encounters.size() == 1, "a steady outside frame does not re-enter the encounter")
	check(part.rest_ticks.size() == 2, "the resting tick runs every outside frame")
	ext.set_member_throb(owner, 0.5)
	node._process(0.016)
	check(near(part.throbs.back(), 0.5), "a throb edit reaches the part on the next frame")

	# Toggling the layer hides and re-shows him.
	ext.toggle_member(owner, false)
	node._process(0.016)
	check(not node._outside_shown and not part.visible_now, "toggling the member off hides him")
	check(part.encounters.back() == false, "hiding runs the encounter exit once")
	var hidden_count := part.encounters.size()
	node._process(0.016)
	check(part.encounters.size() == hidden_count, "a hidden member stays hidden")
	ext.toggle_member(owner, true)
	node._process(0.016)
	check(node._outside_shown and part.visible_now and part.encounters.back() == true,
		"toggling the member back on shows him again")

	# A mode edit while he is shown hides him through the same exit path.
	C._set_value("anatomy_mode", "act")
	node._process(0.016)
	check(not node._outside_shown and not part.visible_now,
		"switching to act mode hides an outside-shown member")
	C._set_value("anatomy_mode", "always")
	node._process(0.016)
	check(node._outside_shown and part.visible_now, "switching back to always shows him again")
	C._set_value("anatomy_mode", "never")
	node._process(0.016)
	check(not node._outside_shown and not part.visible_now,
		"switching to never mode hides an outside-shown member")
	C._set_value("anatomy_mode", "always")
	node._process(0.016)

	# The owner leaving the tree releases its layer and hides him.
	root.remove_child(owner)
	owner.free()
	check(not ext.member_shown(), "owner tree exit clears the member layer")
	node._process(0.016)
	check(not node._outside_shown and not part.visible_now and part.encounters.back() == false,
		"owner tree exit hides the outside member")

	# Without a registry the outside layer never shows him.
	var bare := ANON.new(body)
	root.add_child(bare)
	bare._process(0.016)
	check(not bare._outside_shown, "no registry keeps the outside member hidden")
	C._set_value("anatomy_mode", "always")
	bare._process(0.016)
	check(not bare._outside_shown, "no registry never presents the outside member even in always")

	# The anatomy locator passes its registry into the player node it creates.
	C._set_value("anatomy_mode", "never")
	var svc: ANATOMY = ANATOMY.new(ext)
	root.add_child(svc)
	var holder := Node3D.new()
	root.add_child(holder)
	svc.on_player(holder)
	var made := holder.get_node_or_null(ANON.NODE_NAME) as ANON
	check(made != null and made._extensions == ext,
		"the locator creates its player node with the registry")
	svc.shutdown()
	root.remove_child(svc)
	svc.free()
	root.remove_child(holder)
	holder.free()
	root.remove_child(bare)
	bare.free()
	root.remove_child(node)
	node.free()
	root.remove_child(ext)
	ext.shutdown()
	ext.free()

	# The part itself: rest_tick only writes an in-tree visible mesh, and transform_world follows it.
	var real := PART.new()
	root.add_child(real)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	root.add_child(mesh)
	real.set("_mesh", mesh)
	real.set("_pos", Vector3(0.0, 1.0, 0.0))
	real.set("_scale", 1.0)
	real.set("_setting_scale", 1.0)
	real.set("_throb_gain", 1.0)
	real.set("_ready_amount", 1.0)
	real.set("_throb_clock", 0.099)
	mesh.visible = false
	var hidden_place := mesh.transform
	real.rest_tick(0.016)
	check(mesh.transform.is_equal_approx(hidden_place), "a hidden part ignores the resting tick")
	check(real.transform_world() == Transform3D.IDENTITY, "a hidden part answers identity")
	mesh.visible = true
	real.rest_tick(0.001)
	check(mesh.transform.is_equal_approx(real.call("_placed") as Transform3D)
		or mesh.transform.origin.is_equal_approx(Vector3(0.0, 1.0, 0.0)),
		"the resting tick reapplies the placement")
	check(real.transform_world().is_equal_approx(mesh.global_transform),
		"a visible in-tree part answers its world transform")
	check(float(real.get("_throb_amount")) > 0.0 or float(real.get("_throb_lift")) > 0.0,
		"the resting tick advances the heartbeat with no act depth")
	root.remove_child(mesh)
	mesh.free()
	root.remove_child(real)
	real.free()

	C._set_value("anatomy_mode", saved_mode)
	finish()
