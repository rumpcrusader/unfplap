extends RefCounted
## The game's mods registry, with the autoload host already bound.

var _host: Node


## One mod's live state section: the Dictionary the registry keeps, read and written in place.
class ModState:
	var rows: Dictionary = {}


func _init(host: Node) -> void:
	_host = host


func _bound() -> Node:
	return _host


## The host as the reader takes it: a freed registry is the same as no registry.
func _host_node() -> Node:
	return _host if is_instance_valid(_host) else null


## True while the game's mods registry autoload is live.
func present() -> bool:
	return _host_node() != null


## One mod's live section, as the registry keeps the dictionary; empty rows without a reader.
func state(id: String) -> ModState:
	var out := ModState.new()
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("state"):
		return out
	var state: Variant = host.call("state", id)
	if state is Dictionary:
		out.rows = state
	return out


## Whether the registry reports one mod installed and enabled.
func active(id: String) -> bool:
	var host := _host_node()
	if not is_instance_valid(host) or id.is_empty() or not host.has_method("is_active"):
		return false
	return bool(host.call("is_active", id))


## Ask the registry to persist its state; nothing is saved without its writer.
func save() -> void:
	var host := _host_node()
	if is_instance_valid(host) and host.has_method("save_changed"):
		host.call("save_changed")


## The registry's installed pack rows, as a typed copy.
func pack_rows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("pack_rows"):
		return out
	var rows: Variant = host.call("pack_rows")
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			out.append(row)
	return out


## The hook API number `id` declares in its own mod.json; zero when it declares none or is unknown.
func api_of(id: String) -> int:
	var host := _host_node()
	if not is_instance_valid(host) or id.is_empty() or not host.has_method("api_of"):
		return 0
	var value: Variant = host.call("api_of", id)
	return int(value) if value is int or value is float else 0


## The version `id` declares in its own mod.json, or its pack's version when that is all the
## loader carries; empty when no row names the mod or the row has no readable version.
func version_of(id: String) -> String:
	var fallback := ""
	for row: Dictionary in pack_rows():
		if not _carries(row, id):
			continue
		var version := _row_version(row, id)
		if version.is_empty():
			continue
		if bool(row.get("mounted", false)):
			return version
		if fallback.is_empty():
			fallback = version
	return fallback


## True when `id` is installed at a readable version no older than `minimum`, whether or not it is
## switched on; a missing, unreadable or older pack answers false and a newer one answers true.
func at_least(id: String, minimum: String) -> bool:
	var installed := version_of(id)
	if installed.is_empty() or minimum.is_empty():
		return false
	return not _version_older(installed, minimum)


## True when `id` is active and its readable version is no older than `minimum`.
func compatible(id: String, minimum: String) -> bool:
	return active(id) and at_least(id, minimum)


## Claim one press for `mod_id`; the router keeps the text-field guard and the press-only rule.
func claim_input(mod_id: String, input: String, callback: Callable, priority: int = 0,
		reason: String = "") -> void:
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("claim_input"):
		return
	host.call("claim_input", mod_id, input, callback, priority, reason)


## Drop one claim a mod made; no-op when the registry or the claim is gone.
func release_input(mod_id: String, input: String) -> void:
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("release_input"):
		return
	host.call("release_input", mod_id, input)


## Offer one input event to the registry's claimed mod inputs; true when a claim took it.
func route_input(event: InputEvent) -> bool:
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("route_input"):
		return false
	return bool(host.call("route_input", event))


## The registry's old per-mod rows; kept for the legacy reader, prefer `pack_rows()`.
func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var host := _host_node()
	if not is_instance_valid(host) or not host.has_method("list"):
		return out
	var rows: Variant = host.call("list")
	if not rows is Array:
		return out
	for row: Variant in rows:
		if row is Dictionary:
			out.append(row)
	return out


static func _carries(row: Dictionary, id: String) -> bool:
	var ids: Variant = row.get("ids", [])
	if ids is Array:
		return (ids as Array).has(id)
	if ids is PackedStringArray:
		return (ids as PackedStringArray).has(id)
	return false


static func _row_version(row: Dictionary, id: String) -> String:
	var declared: Variant = row.get("declared", {})
	if declared is Dictionary:
		var info: Variant = (declared as Dictionary).get(id)
		if info is Dictionary:
			var declared_version := str((info as Dictionary).get("version", "")).strip_edges()
			if not declared_version.is_empty():
				return declared_version
	return str(row.get("version", "")).strip_edges()


static func _version_older(a: String, b: String) -> bool:
	var x := _version_numbers(a)
	var y := _version_numbers(b)
	# An unreadable version is not compatible; the caller's gate then falls back off.
	if x.is_empty() or y.is_empty():
		return true
	for i in maxi(x.size(), y.size()):
		var p: int = x[i] if i < x.size() else 0
		var q: int = y[i] if i < y.size() else 0
		if p != q:
			return p < q
	return false


static func _version_numbers(text: String) -> Array[int]:
	var found := RegEx.create_from_string("^\\s*v?(\\d+(?:\\.\\d+)*)").search(text)
	if found == null:
		return []
	var out: Array[int] = []
	for part: String in found.get_string(1).split("."):
		out.append(int(part))
	return out
