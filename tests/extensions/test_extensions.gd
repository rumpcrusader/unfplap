extends "res://mods/unfplap/tests/support/suite.gd"
## The cross-mod extension registry: owner-scoped member and anatomy layers, the act's depth hold
## and climax-face request, owner tree-exit release and act-scoped clearing.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/extensions/test_extensions.gd

const EXT := preload("res://mods/unfplap/extensions/api.gd")
const CONTROL := preload("res://mods/unfplap/shared/act_control.gd")

var _ext: EXT
var _owner_a: Node
var _owner_b: Node


func before() -> void:
	_ext = EXT.new()
	root.add_child(_ext)
	_owner_a = Node.new()
	_owner_b = Node.new()
	root.add_child(_owner_a)
	root.add_child(_owner_b)


func teardown() -> void:
	for owner: Node in [_owner_a, _owner_b]:
		if is_instance_valid(owner):
			owner.free()
	if is_instance_valid(_ext):
		_ext.shutdown()
		_ext.free()


func run() -> void:
	_check_owner_validation()
	_check_member_layers()
	_check_anatomy_layers()
	_check_hold()
	_check_climax_face()
	_check_world_and_shutdown()
	if failures == 0:
		print("EXTENSIONS_PASS")
	finish()


func _check_owner_validation() -> void:
	var result := _ext.toggle_member(null, true)
	check(not result.ok and not result.errors.is_empty(), "a null owner is refused")
	var loose := Node.new()
	result = _ext.toggle_member(loose, true)
	check(not result.ok, "an owner outside the scene tree is refused")
	check(result.errors is Array, "the result carries its error list")
	loose.free()
	check(not _ext.set_member_throb(_owner_a, -1.0).ok, "a negative throb is refused")
	check(not _ext.set_member_throb(_owner_a, NAN).ok, "a non-finite throb is refused")


func _check_member_layers() -> void:
	check(not _ext.member_shown() and near(_ext.member_throb(), 1.0),
		"the member layer starts hidden at the configured throb")
	var result := _ext.toggle_member(_owner_a, true)
	check(result.ok, "toggling a member layer succeeds")
	check(_ext.member_shown() and near(_ext.member_throb(), 1.0),
		"the first owner shows the member at the default throb")
	_ext.toggle_member(_owner_b, false)
	_ext.set_member_throb(_owner_b, 2.5)
	check(not _ext.member_shown(), "a later owner's hidden layer wins")
	check(near(_ext.member_throb(), 2.5), "a later owner's throb wins")
	_ext.toggle_member(_owner_b, true)
	check(_ext.member_shown(), "the later owner shows the member")
	root.remove_child(_owner_b)
	_owner_b.free()
	check(_ext.member_shown() and near(_ext.member_throb(), 1.0),
		"owner exit reveals the earlier owner layer")
	_owner_b = Node.new()
	root.add_child(_owner_b)


func _check_anatomy_layers() -> void:
	var start := _ext.anatomy_revision()
	check(_ext.wink_override("mare_a") < 0.0 and _ext.clench_override("mare_a") < 0.0,
		"a mare without overrides answers the clear sentinel")
	check(_ext.set_mare_wink(_owner_a, "mare_a", 0.4).ok, "an owner sets a wink override")
	check(_ext.anatomy_revision() > start, "an anatomy edit bumps the revision")
	check(near(_ext.wink_override("mare_a"), 0.4), "the wink override is readable")
	_ext.set_mare_clench(_owner_a, "mare_a", 0.25)
	check(near(_ext.clench_override("mare_a"), 0.25), "the clench override is readable")
	check(not _ext.set_mare_wink(_owner_a, "mare_a", 1.5).ok, "a wink over one is refused")
	check(not _ext.set_mare_clench(_owner_a, "mare_a", NAN).ok, "a non-finite clench is refused")
	check(near(_ext.wink_override("mare_a"), 0.4), "a refused edit leaves the override intact")
	_ext.set_mare_wink(_owner_b, "mare_a", 0.8)
	_ext.set_mare_clench(_owner_b, "mare_a", 0.9)
	check(near(_ext.wink_override("mare_a"), 0.8) and near(_ext.clench_override("mare_a"), 0.9),
		"later owner layers win")
	check(_ext.set_mare_wink(_owner_b, "mare_a", -1.0).ok, "a negative value clears one key")
	check(near(_ext.wink_override("mare_a"), 0.4),
		"clearing the later layer reveals the earlier one")
	check(near(_ext.clench_override("mare_a"), 0.9),
		"clearing one key leaves the other layer in place")
	root.remove_child(_owner_b)
	_owner_b.free()
	check(near(_ext.clench_override("mare_a"), 0.25),
		"owner exit drops every override the owner held")
	_ext.set_mare_wink(_owner_a, "mare_a", -0.5)
	check(_ext.wink_override("mare_a") < 0.0, "clearing the last layer restores the base")
	_owner_b = Node.new()
	root.add_child(_owner_b)


func _check_hold() -> void:
	check(is_nan(_ext.held_depth(7)), "no hold answers NAN")
	check(_ext.hold_depth(_owner_a, 7, -0.02).ok, "an owner holds a signed depth")
	check(near(_ext.held_depth(7), -0.02), "the held depth is readable")
	check(is_nan(_ext.held_depth(8)), "a hold is scoped to its act")
	check(not _ext.hold_depth(_owner_b, 7, 0.1).ok, "a second owner is refused while held")
	check(_ext.hold_depth(_owner_a, 7, 0.1).ok, "the same owner updates the hold")
	check(near(_ext.held_depth(7), 0.1), "the updated depth lands")
	check(not _ext.release_depth(_owner_b, 7).ok, "a non-holder cannot release the hold")
	check(near(_ext.held_depth(7), 0.1), "the refused release keeps the hold")
	var result := _ext.release_depth(_owner_a, 7)
	check(result.ok, "release succeeds for the holder")
	check(is_nan(_ext.held_depth(7)), "releasing clears the hold")
	_ext.hold_depth(_owner_a, 9, 0.05)
	root.remove_child(_owner_a)
	_owner_a.free()
	check(is_nan(_ext.held_depth(9)), "owner exit releases the hold")
	_owner_a = Node.new()
	root.add_child(_owner_a)
	_ext.hold_depth(_owner_a, 10, 0.05)
	_ext.clear_act(10)
	check(is_nan(_ext.held_depth(10)), "act end clears its hold")
	check(CONTROL.STANDOFF_M > 0.0 and CONTROL.HOLD_RATE_MPS > 0.0,
		"the shared control bounds are positive")


func _check_climax_face() -> void:
	check(not _ext.request_climax_face(12, 0.0).ok, "a zero face hold is refused")
	check(not _ext.request_climax_face(12, -1.0).ok, "a negative face hold is refused")
	var result := _ext.request_climax_face(12, 1.5)
	check(result.ok, "a climax face request succeeds")
	check(near(_ext.take_climax_face(11), 0.0), "the face request is scoped to its act")
	check(near(_ext.take_climax_face(12), 1.5), "the face request is consumed once")
	check(near(_ext.take_climax_face(12), 0.0), "a consumed face request is gone")
	_ext.request_climax_face(12, 2.0)
	_ext.clear_act(12)
	check(near(_ext.take_climax_face(12), 0.0), "act end clears a pending face request")


func _check_world_and_shutdown() -> void:
	_ext.toggle_member(_owner_a, true)
	_ext.set_mare_wink(_owner_a, "mare_a", 0.5)
	_ext.hold_depth(_owner_a, 3, 0.1)
	_ext.request_climax_face(3, 1.0)
	_ext.on_world_closed()
	check(is_nan(_ext.held_depth(3)), "world close clears the act hold")
	check(near(_ext.take_climax_face(3), 0.0), "world close clears the face request")
	check(_ext.member_shown() and near(_ext.wink_override("mare_a"), 0.5),
		"owner layers survive a world close with their owner")
	_ext.shutdown()
	check(not _ext.member_shown() and _ext.wink_override("mare_a") < 0.0,
		"shutdown drops every record")
