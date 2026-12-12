extends "res://mods/unfplap/tests/support/suite.gd"
## The act command vocabulary: the continuous/discrete partition of `ALL`, the pure helpers and the
## reserved `end`. Run:
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/test_act_commands.gd

const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")

const VOCABULARY := ["thrust", "lean", "caress", "kiss", "oral", "hole", "end"]


func run() -> void:
	_check_vocabulary()
	_check_partition()
	_check_helpers()
	if failures == 0:
		print("ACT_COMMANDS_PASS")
	finish()


## The shipped ids are the protocol's fixed vocabulary.
func _check_vocabulary() -> void:
	check(ACT_COMMANDS.ALL == VOCABULARY, "the vocabulary is the seven shipped ids")


## `CONTINUOUS` and `DISCRETE` together cover every id exactly once.
func _check_partition() -> void:
	var seen := {}
	for value: Variant in ACT_COMMANDS.CONTINUOUS:
		var id := str(value)
		check(ACT_COMMANDS.ALL.has(id), "continuous id %s is in ALL" % id)
		check(not seen.has(id), "continuous id %s appears once" % id)
		seen[id] = true
	for value: Variant in ACT_COMMANDS.DISCRETE:
		var id := str(value)
		check(ACT_COMMANDS.ALL.has(id), "discrete id %s is in ALL" % id)
		check(not seen.has(id), "discrete id %s does not repeat a continuous one" % id)
		seen[id] = true
	check(seen.size() == ACT_COMMANDS.ALL.size(), "continuous and discrete partition ALL")
	check(not ACT_COMMANDS.CONTINUOUS.is_empty() and not ACT_COMMANDS.DISCRETE.is_empty(),
		"both halves are declared")


## The helpers answer the vocabulary; `end` is the one reserved id.
func _check_helpers() -> void:
	check(ACT_COMMANDS.is_command(ACT_COMMANDS.THRUST), "a shipped id is a command")
	check(not ACT_COMMANDS.is_command(""), "an empty id is not a command")
	check(not ACT_COMMANDS.is_command("nonsense"), "an unknown id is not a command")
	check(not ACT_COMMANDS.is_command("Thrust"), "the ids are case-sensitive")
	check(ACT_COMMANDS.is_continuous(ACT_COMMANDS.THRUST), "a continuous id is continuous")
	check(not ACT_COMMANDS.is_continuous(ACT_COMMANDS.END), "the reserved id is not continuous")
	check(not ACT_COMMANDS.is_reserved(ACT_COMMANDS.THRUST), "only end is reserved")
	check(ACT_COMMANDS.is_reserved(ACT_COMMANDS.END), "end is reserved")
