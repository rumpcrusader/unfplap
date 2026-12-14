extends RefCounted
## The pose registry: the validated spec table and the edge table. Private to `poses/`; the
## session caches one registry and the suites read its `spec()` and `edge()` lookups. It reads the
## authored edge documents once, on the first lookup, and never mutates the catalog or settings.

const SPECS := preload("res://mods/unfplap/poses/definitions.gd")
const POSE_SPEC := preload("res://mods/unfplap/poses/pose_spec.gd")
const TRANSITION_SPEC := preload("res://mods/unfplap/poses/transition_spec.gd")
const TRANSITION_MANIFEST := preload("res://mods/unfplap/poses/transition_manifest.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("poses/registry")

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
		var spec: Variant = POSE_SPEC.from_dict(id, SPECS.spec(id), SPECS.table())
		if spec != null:
			_specs[id] = spec
		else:
			L.error("invalid pose definition %s" % id)
	_load_edges()


## Build every authored edge from its one class file. The manifest is the explicit preload list;
## an invalid document stays out of the cache.
func _load_edges() -> void:
	_edges.clear()
	for script: Variant in TRANSITION_MANIFEST.CLASSES:
		var made: Variant = (script as GDScript).new()
		if made == null or not made.has_method("document"):
			continue
		var data: Variant = made.document()
		if not (data is Dictionary):
			continue
		var document: Dictionary = data
		var edge_id := str(document.get("id", ""))
		if edge_id.is_empty():
			continue
		var found := TRANSITION_SPEC.errors(edge_id, document, SPECS.table())
		if not found.is_empty():
			L.error("invalid transition %s: %s" % [edge_id, ", ".join(found)])
			continue
		var edge: Variant = TRANSITION_SPEC.from_dict(edge_id, document, SPECS.table())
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
