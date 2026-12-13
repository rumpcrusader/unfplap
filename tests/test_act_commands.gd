extends "res://mods/unfplap/tests/support/suite.gd"
## The act command vocabulary: the seven shipped ids, and the pose control profiles that may only
## name them. Run:
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_act_commands.gd

const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const POSE_SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")

const VOCABULARY := ["thrust", "lean", "caress", "kiss", "oral", "hole", "end"]


func run() -> void:
	_check_vocabulary()
	_check_control_sets()
	if failures == 0:
		print("ACT_COMMANDS_PASS")
	finish()


## The shipped ids are the protocol's fixed vocabulary, each declared once.
func _check_vocabulary() -> void:
	var ids: Array = [
		ACT_COMMANDS.THRUST, ACT_COMMANDS.LEAN, ACT_COMMANDS.CARESS, ACT_COMMANDS.KISS,
		ACT_COMMANDS.ORAL, ACT_COMMANDS.HOLE, ACT_COMMANDS.END,
	]
	check(ids == VOCABULARY, "the vocabulary is the seven shipped ids")
	var seen := {}
	for id: String in ids:
		check(not seen.has(id), "%s is declared once" % id)
		seen[id] = true


## A pose's control profile may only name the vocabulary, and every profile ends with the exit id.
func _check_control_sets() -> void:
	for pose: String in POSE_SPECS.CONTROL_SETS:
		var ids: Array = POSE_SPECS.CONTROL_SETS[pose]
		check(not ids.is_empty(), "%s declares a control profile" % pose)
		for id: Variant in ids:
			check(VOCABULARY.has(str(id)), "%s names the vocabulary id %s" % [pose, str(id)])
		check(str(ids[ids.size() - 1]) == ACT_COMMANDS.END, "%s ends with the exit id" % pose)
