extends RefCounted
## The Mare Initiation Reasoning request: the option list she may choose from, each row indexed,
## in the exact keys the dialogue service reads back. The dialogue owns the instruction, the
## transport and the reply; this module owns only the question's shape.

const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const MODE := "mare_offer"


## The request. `scope` is the route epoch's name, so a reply from an abandoned scan lands on a
## scope nobody reads again instead of forming a late offer. `context` is the relationship and
## mood read the instruction reasons from.
static func payload(id: String, scope: String, options: Array[POSE_OPTIONS.Option],
		privacies: Array[bool], context: Dictionary) -> Dictionary:
	var rows: Array = []
	for index: int in range(options.size()):
		rows.append(_option_row(index, options[index], privacies[index]))
	return {
		"id": id,
		"mode": MODE,
		"scope": scope,
		"context": context,
		"options": rows,
	}


static func _option_row(index: int, option: POSE_OPTIONS.Option,
		private: bool) -> Dictionary:
	var bed := "none"
	if is_instance_valid(option.bed):
		bed = str((option.bed as Node).name)
	return {
		"index": index,
		"pose": option.pose,
		"source": option.source,
		"bed": bed,
		"cuddle": option.cuddle,
		"private": private,
	}
