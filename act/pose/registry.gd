extends RefCounted
## The pose registry: the validated spec table and the edge table. Private to `act/pose/`; the
## session caches one registry and the suites read its `spec()` and `edge()` lookups. It reads the
## authored edge documents once, on the first lookup, and never mutates the catalog or settings.

const SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const POSE_SPEC := preload("res://mods/unfplap/act/pose/pose_spec.gd")
const TRANSITION_SPEC := preload("res://mods/unfplap/act/pose/transition_spec.gd")

const TRANSITIONS_DIR := "res://mods/unfplap/act/pose/transitions"

var _specs: Dictionary = {}
var _edges: Dictionary = {}
var _built := false


## One typed spec per shipped id, then the authored edges. An invalid row or edge stays out of the
## cache. The files are read here once, never on a tick.
func _build() -> void:
	if _built:
		return
	_built = true
	_specs.clear()
	for id: String in SPECS.ids():
		var spec: Variant = POSE_SPEC.from_dict(id, SPECS.spec(id), SPECS.SPECS)
		if spec != null:
			_specs[id] = spec
	_load_edges()


## Read each `act/pose/transitions/*.json` in sorted filename order, validate it against the raw spec
## table and cache the wrapper by id.
func _load_edges() -> void:
	_edges.clear()
	if not DirAccess.dir_exists_absolute(TRANSITIONS_DIR):
		return
	var names := DirAccess.get_files_at(TRANSITIONS_DIR)
	names.sort()
	for name: String in names:
		if not name.ends_with(".json"):
			continue
		var path := TRANSITIONS_DIR.path_join(name)
		var text := FileAccess.get_file_as_string(path)
		if text.is_empty():
			continue
		var parser := JSON.new()
		if parser.parse(text) != OK:
			continue
		var data: Variant = parser.data
		if not (data is Dictionary):
			continue
		var edge_id := name.trim_suffix(".json")
		var found := TRANSITION_SPEC.errors(edge_id, data, SPECS.SPECS)
		if not found.is_empty():
			continue
		var edge: Variant = TRANSITION_SPEC.from_dict(edge_id, data, SPECS.SPECS)
		if edge == null:
			continue
		if _edges.has(edge.id):
			continue
		_edges[edge.id] = edge


func spec(id: String) -> Variant:
	_build()
	return _specs.get(id, null)


## One cached edge wrapper, or null when the id has no valid document.
func edge(id: String) -> Variant:
	_build()
	return _edges.get(id, null)
