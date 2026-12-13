extends Node
## Debug: collapse every loaded pony's tail bones while `debug_hide_tails` is on.
##
## Hiding the rig tail mesh alone is not enough, because the near and far LOD meshes merge it into
## a larger skinned mesh. The debug executor owns this node and pushes the switch, so nothing reads
## Settings here per frame. The inner modifier is appended to each skeleton after the game's tail
## solver; act tail modifiers added later only rotate or translate, so they cannot undo its scale.

const Body := preload("res://mods/unfplap/body/body.gd")
const PERF := preload("res://mods/unfplap/shared/perf.gd")
const GROUP := "ai_characters"
## Only the chain root is collapsed; every child bone inherits its scale, so the whole tail shrinks
## without stacking tiny scales down the chain.
const HAIR_BONES: Array[StringName] = [&"mTail1"]
const BODY_BONES: Array[StringName] = [&"pony_tail_01"]


## The per-skeleton modifier: only the scale changes; each bone keeps its origin and rotation, so
## the skin follows and the mane is untouched.
class TailHide extends SkeletonModifier3D:
	const HIDE_SCALE := 0.001

	var bones: Array[StringName] = []

	var _ids: Array[int] = []
	var _saved: Array[Vector3] = []
	var _resolved := false
	var _active := false

	func _ready() -> void:
		process_priority = 1000

	func set_hiding(on: bool) -> void:
		_active = on
		if not on:
			restore()

	func restore() -> void:
		if not _resolved:
			return
		var sk := get_skeleton()
		if sk == null:
			return
		for i: int in _ids.size():
			var id := _ids[i]
			if id < 0 or id >= sk.get_bone_count():
				continue
			var pose := sk.get_bone_pose(id)
			sk.set_bone_pose(id,
				Transform3D(pose.basis.orthonormalized().scaled(_saved[i]), pose.origin))

	func _process_modification() -> void:
		PERF.begin("tail_hide")
		_apply()
		PERF.end("tail_hide")

	func _apply() -> void:
		if not _active:
			return
		var sk := get_skeleton()
		if sk == null:
			return
		if not _resolved:
			_resolved = true
			for bone_name: StringName in bones:
				var id := sk.find_bone(bone_name)
				if id < 0:
					continue
				_ids.append(id)
				_saved.append(sk.get_bone_pose(id).basis.get_scale())
		if _ids.is_empty():
			return
		for i: int in _ids.size():
			var id := _ids[i]
			if id < 0 or id >= sk.get_bone_count():
				continue
			var pose := sk.get_bone_pose(id)
			sk.set_bone_pose(id, Transform3D(
				pose.basis.orthonormalized().scaled(_saved[i] * HIDE_SCALE), pose.origin))

	func _exit_tree() -> void:
		restore()


var _clock := 0.0
## True while the Debug switch is on. The debug executor pushes it, so nothing reads Settings
## here per frame.
var _on := false
## pony -> the modifiers installed on its hair and body skeletons (`Array[TailHide]`).
var _pairs: Dictionary[Node, Array] = {}
## pony -> the handle its skeletons are read through, kept so a poll does not re-resolve it.
var _bodies: Dictionary[Node, Body] = {}


func _ready() -> void:
	set_process(false)
	set_enabled(false)


## The Debug switch. The debug executor pushes it on every settings refresh and a world enter.
func set_enabled(on: bool) -> void:
	if on == _on:
		return
	_on = on
	_clock = 0.0
	if on:
		_sync()
	else:
		_clear()
	set_process(on)


func _process(delta: float) -> void:
	PERF.begin("tail_visibility_process")
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.25
		_sync()
	PERF.end("tail_visibility_process")


func _body_for(pony: Node) -> Body:
	var body: Body = _bodies.get(pony)
	if body == null:
		body = Body.of(pony)
		_bodies[pony] = body
	return body


func _sync() -> void:
	for pony: Node in get_tree().get_nodes_in_group(GROUP):
		if not is_instance_valid(pony):
			continue
		if not _pairs.has(pony):
			var fresh: Array[TailHide] = []
			_pairs[pony] = fresh
		var pair: Array[TailHide] = _pairs[pony]
		var body := _body_for(pony)
		if body == null:
			continue
		_attach(pair, body.hair_skeleton(), HAIR_BONES)
		_attach(pair, body.skeleton(), BODY_BONES)
	for pony: Node in _pairs.keys():
		if not is_instance_valid(pony):
			_pairs.erase(pony)
			_bodies.erase(pony)


func _attach(pair: Array[TailHide], skeleton: Skeleton3D,
		bones: Array[StringName]) -> void:
	if skeleton == null:
		return
	for entry: TailHide in pair:
		if is_instance_valid(entry) and entry.get_parent() == skeleton:
			return
	var modifier := TailHide.new()
	modifier.name = "UnfplapTailHide"
	modifier.bones = bones
	skeleton.add_child(modifier)
	modifier.set_hiding(true)
	pair.append(modifier)


func _clear() -> void:
	_bodies.clear()
	for pair: Array[TailHide] in _pairs.values():
		for entry: TailHide in pair:
			if not is_instance_valid(entry):
				continue
			entry.set_hiding(false)
			entry.queue_free()
	_pairs.clear()


func _exit_tree() -> void:
	_clear()
