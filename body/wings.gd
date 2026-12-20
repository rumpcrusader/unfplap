extends RefCounted
## The wing drive behind the body handle: the game's open-wing meshes and the Beat that animates
## them, reached through the stock script types. It weak-refs the handle, resolves the pair from the
## current body and drops it on a retarget or a freed node. Another script's wing, another Beat and
## an unbound body answer as absent; that loss is the price of staying typed.

const GameWing := preload("res://world/characters/hybrid_mare/hybrid_open_wings.gd")
const GameBeat := preload("res://world/characters/hybrid_mare/excitement.gd")
const WingTuck := preload("wing_tuck.gd")

var _owner_ref: WeakRef = null
## The Beat and the wing node it owns for the current body; a retarget or a freed node resets them.
var _beat: GameBeat = null
var _wing: GameWing = null
## The body token the cached Beat came from, so a retarget re-resolves it once.
var _beat_body_id := 0
## Cached open/folded mesh pair per wing side, keyed "L"/"R".
var _side_cache: Dictionary = {}


## `body` is the owning Body/PlayerBody; stored weakly so the pair can collect.
func _init(body: RefCounted) -> void:
	_owner_ref = weakref(body)


## The owning handle, or null once it was collected.
func _owner() -> Variant:
	return _owner_ref.get_ref() if _owner_ref != null else null


## The current Beat, or null when the body has none or it is not the game's own excitement script.
func _beat_now() -> GameBeat:
	var owner: Variant = _owner()
	if owner == null:
		_beat = null
		_wing = null
		_beat_body_id = 0
		_side_cache.clear()
		return null
	var body_id := int(owner.presented_id())
	if is_instance_valid(_beat) and body_id == _beat_body_id:
		return _beat
	var raw: Node = owner.physical().excitement()
	var excitement := raw as GameBeat if is_instance_valid(raw) else null
	if excitement != _beat or not is_instance_valid(_beat):
		_beat = excitement
		_wing = null
		_side_cache.clear()
	_beat_body_id = body_id
	return _beat


## Her wing node, read through the typed Beat; null until it exists or for another script. The
## stock Beat has no public wing-node accessor, so this private call stays isolated here.
func _wing_now() -> GameWing:
	var beat := _beat_now()
	if beat == null:
		return null
	if not is_instance_valid(_wing):
		var found: Node = beat._wings()
		_wing = found as GameWing if is_instance_valid(found) else null
	return _wing


## True when her identity carries wings; the owning handle's identity answers, not her raw node.
func has_wings() -> bool:
	var owner: Variant = _owner()
	return owner != null and bool(owner.has_wings())


## Her wing node; null when absent or another script's.
func node() -> Node:
	return _wing_now()


## True while the wing node exists and is inside the tree.
func live() -> bool:
	var wing := _wing_now()
	return wing != null and wing.is_inside_tree()


## Take the half-open hold `owner` asks for; false without the node or when it refuses.
func hold(owner: String, value: float) -> bool:
	var wing := _wing_now()
	return wing != null and wing.hold_at(owner, value)


func release_hold(owner: String) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.release_hold(owner)


func set_open(open: bool) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.set_open(open)


## The Beat's stock spread, the act's fallback when the half-open hold is unavailable.
func spread(seconds: float) -> void:
	var beat := _beat_now()
	if beat != null:
		beat.spread(seconds)


func flutter() -> void:
	var beat := _beat_now()
	if beat != null:
		beat.flutter()


func opened() -> bool:
	var wing := _wing_now()
	return wing != null and wing.opened


func set_opened(open: bool) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.opened = open


func set_tuck(value: float) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.tuck = value


func set_half(value: float) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.half = value


func tuck() -> float:
	var wing := _wing_now()
	return wing.tuck if wing != null else 0.0


func half() -> float:
	var wing := _wing_now()
	return wing.half if wing != null else 0.0


## The wing node's own process switch, the one engine frame the act parks and gives back.
func set_process(on: bool) -> void:
	var wing := _wing_now()
	if wing != null:
		wing.set_process(on)


## The authored tuck pose's rows, keyed by wing bone name, from the game's own document.
func tuck_offsets() -> WingTuck:
	var rows := WingTuck.new()
	var text := FileAccess.get_file_as_string(GameWing.TUCK)
	if text.is_empty():
		return rows
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return rows
	var document := parsed as Dictionary
	if not document.has("rest_offsets"):
		return rows
	var offsets: Variant = document["rest_offsets"]
	if not offsets is Dictionary:
		return rows
	for bone_name: String in offsets:
		var values: Variant = offsets[bone_name]
		if not values is Array:
			continue
		var row := values as Array
		if row.size() < 4:
			continue
		rows.names.append(bone_name)
		rows.rotations.append(Quaternion(float(row[0]), float(row[1]), float(row[2]),
			float(row[3])))
	return rows


## Show or hide the near side's folded mesh, leaving the far side to the wing node.
func set_side_folded(side: float, folded: bool) -> void:
	var wing := _wing_now()
	if wing == null or absf(side) < 0.5:
		return
	var suffix := "_L" if side > 0.0 else "_R"
	var pair: Variant = _side_cache.get(suffix)
	if not pair is Array or (pair as Array).size() != 2:
		pair = [_side_mesh(wing.meshes, suffix), _side_mesh(wing.folded, suffix)]
		_side_cache[suffix] = pair
	var rows := pair as Array
	var open_mesh := rows[0] as MeshInstance3D
	var folded_mesh := rows[1] as MeshInstance3D
	if not is_instance_valid(open_mesh) or not is_instance_valid(folded_mesh):
		pair = [_side_mesh(wing.meshes, suffix), _side_mesh(wing.folded, suffix)]
		_side_cache[suffix] = pair
		rows = pair as Array
		open_mesh = rows[0] as MeshInstance3D
		folded_mesh = rows[1] as MeshInstance3D
		if not is_instance_valid(open_mesh) or not is_instance_valid(folded_mesh):
			return
	if open_mesh.visible != (not folded):
		open_mesh.visible = not folded
	if folded_mesh.visible != folded:
		folded_mesh.visible = folded


func _side_mesh(rows: Array[MeshInstance3D], suffix: String) -> MeshInstance3D:
	for mesh: MeshInstance3D in rows:
		if String(mesh.name).ends_with(suffix):
			return mesh
	return null
