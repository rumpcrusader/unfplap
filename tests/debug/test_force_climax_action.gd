extends "res://mods/unfplap/tests/support/suite.gd"
## The force-climax debug action: the readiness part's fill and signal, the act's refusals and
## the table dispatch. Pure fakes; no game scene.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/debug/test_force_climax_action.gd

const TABLE := preload("res://mods/unfplap/debug/table.gd")
const EXECUTOR := preload("res://mods/unfplap/debug/executor.gd")
const HOST := preload("res://mods/unfplap/debug/host.gd")
const TYPES := preload("res://mods/unfplap/act/types.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")


## The Act node the debug host returns: a real Act type, kept out of the tree, with the typed
## context the action reads.
class FakeAct extends "res://mods/unfplap/act/node.gd":
	func _init() -> void:
		_act = TYPES.Act.new()
		_parts = TYPES.Parts.new()


func run() -> void:
	_check_action()
	if failures == 0:
		print("FORCE_CLIMAX_ACTION_PASS")
	finish()


func _check_action() -> void:
	var executor := EXECUTOR.new()
	root.add_child(executor)
	var act := FakeAct.new()
	var body := Node3D.new()
	body.name = "Rarity"
	act._act.mare = BODY.new(body, "test_mare", null)
	executor.host = HOST.new()
	executor.host.act = func() -> Node: return act

	var no_act := TABLE.run("force_climax", executor)
	check(no_act == "No act is active.", "a context without a meter is refused")

	var readiness := READINESS.new()
	check(not readiness.debug_force_climax(), "a meter at rest refuses the forced climax")
	readiness.start("test_mare", act._act.metrics)
	check(not readiness.debug_force_climax(), "a closed scoring window refuses the forced climax")
	readiness.activate()
	act._parts.readiness = readiness

	var started := TABLE.run("force_climax", executor)
	check(started == "Climax triggered for Rarity.", "the live act takes the forced climax")
	check(readiness.climaxed(), "the action raises the meter's climax signal")
	check_approx(readiness.satisfaction(), READINESS.READINESS_MAX,
		"the action fills the meter")
	check_eq(readiness.climaxes(), 0, "the action leaves the count to Progress")

	readiness.begin_climax(5.0)
	act._act.climax = true
	var during := TABLE.run("force_climax", executor)
	check(during == "She is already climaxing.", "the climax phase is refused")
	check_eq(readiness.climaxes(), 1, "the phase owns the one climax")

	readiness.end_climax()
	act._act.climax = false
	var again := TABLE.run("force_climax", executor)
	check(again == "Climax triggered for Rarity.", "the next stretch takes another")
	check(readiness.climaxed(), "the next stretch raises the signal again")

	readiness.end_act()
	var ended := TABLE.run("force_climax", executor)
	check(ended == "She cannot climax now.", "an ended act refuses the force")

	act._act.mare = null
	body.free()
	act.free()
	root.remove_child(executor)
	executor.free()
