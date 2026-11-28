extends RefCounted
## The typed values the config service hands out: one declaration, a read-only document block and
## the page's typed context. The JSON edge is `Block.of` and `Block.raw`: the service stores plain
## dictionaries and wraps them here.

## The page's tabs, in panel order. A declaration names one of these as its tab.
const GENERAL := "general"
const ANATOMY := "anatomy"
const POSES := "poses"
const WORLD := "world"
const INTEGRATIONS := "integrations"

## The missionary size rows are one group the page draws as a size picker, one preset at a time.
const MISSIONARY_SIZE_GROUP := "Missionary › Size"
const MISSIONARY_SIZE_BASES: Array[String] = ["vulva_shift_mm", "vulva_pitch_deg",
	"vulva_depth_shift_mm", "vulva_hug_mm", "head_clearance_mm", "gaze_offset_mm"]

## The declaration kinds. A kind fixes the stored JSON shape and the typed read.
const KIND_FLAG := 0
const KIND_NUM := 1
const KIND_CHOICE := 2
const KIND_LIST := 3
const KIND_COLOR := 4

const PLACEMENT := preload("res://mods/unfplap/shared/anatomy_placement.gd")


## One setting, declared once in a catalog module. It carries the page's words, the JSON path and
## the bounds or options; its value lives in the one `Config` field of the same name.
class Declaration extends RefCounted:
	var name: String
	var path: String
	var label: String
	var help: String
	var tab: String
	var group: String
	var kind := KIND_FLAG
	## The shipped value, filled from the shipped document once the catalogue is built.
	var default: Variant
	var debug := false
	## A hidden declaration is still real and persisted; a hand-built control draws it.
	var hidden := false
	var options: Array[String] = []
	var labels: Array[String] = []
	var unit := ""
	var step := 0.0
	var scale := 1.0
	var low := -1000000.0
	var high := 1000000.0
	var slider := false
	## A weak handle on the service that owns the value, so a declaration never keeps it alive.
	var _owner: WeakRef


	func get_value() -> Variant:
		var service: Variant = _owner.get_ref() if _owner != null else null
		if service == null:
			return default
		return service.get(name)


	func set_value(value: Variant) -> void:
		var service: Variant = _owner.get_ref() if _owner != null else null
		if service != null:
			service._store_by_name(name, value)


	## Back to the shipped value.
	func reset() -> void:
		set_value(default)


	func get_bool() -> bool:
		return bool(get_value())


	func set_bool(on: bool) -> void:
		set_value(on)


	## A debug declaration keeps whatever was stored; every other number stays in range.
	func get_num() -> float:
		var value: Variant = get_value()
		var number := float(value) if value is float or value is int else float(default)
		if not is_finite(number):
			return float(default)
		return number if debug else clampf(number, low, high)


	func set_num(value: float) -> void:
		set_value(value)


	func get_choice() -> String:
		var value := str(get_value())
		return value if options.has(value) else str(default)


	func set_choice(value: String) -> void:
		set_value(value)


	func get_list() -> Array[String]:
		var value: Variant = get_value()
		var out: Array[String] = []
		if value is Array:
			for raw: Variant in value:
				out.append(str(raw))
		return out


	func set_list(values: Array) -> void:
		set_value(values)


	func get_color() -> Color:
		var value: Variant = get_value()
		if value is Color:
			return value
		return Color.from_string(str(value), Color.from_string(str(default), Color.WHITE))


	func set_color(value: Color) -> void:
		set_value(value)


	## A debug declaration is shown only behind debug mode and never clamps its own value.
	func as_debug() -> Declaration:
		debug = true
		return self


	## Keep the declaration out of the drawn rows; a hand-built control owns the widget.
	func as_hidden() -> Declaration:
		hidden = true
		return self


	func with_unit(value: String) -> Declaration:
		unit = value
		return self


	func with_step(value: float) -> Declaration:
		step = value
		return self


	func with_scale(value: float) -> Declaration:
		scale = value
		return self


	func with_range(lo: float, hi: float) -> Declaration:
		low = lo
		high = hi
		return self


	func with_slider() -> Declaration:
		slider = true
		return self


## A read-only view of one stored document block, so a caller never indexes a raw dictionary.
class Block extends RefCounted:
	## The wrapped document; shared, never copied, and treated as read-only.
	var _data: Dictionary


	static func of(data: Dictionary) -> Block:
		var out := Block.new()
		out._data = data
		return out


	func raw() -> Dictionary:
		return _data


	func has(key: String) -> bool:
		return _data.has(key)


	func bool_value(key: String, fallback := false) -> bool:
		var value: Variant = _data.get(key)
		return value if value is bool else fallback


	func num(key: String, fallback := 0.0) -> float:
		var value: Variant = _data.get(key)
		return float(value) if value is float or value is int else fallback


	func str_value(key: String, fallback := "") -> String:
		var value: Variant = _data.get(key)
		return str(value) if value is String else fallback


	## A nested document, or an empty view when the key is absent or not a document.
	func rows(key: String) -> Block:
		var value: Variant = _data.get(key)
		return Block.of(value if value is Dictionary else {})


	func keys() -> Array[String]:
		var out: Array[String] = []
		for key: Variant in _data.keys():
			out.append(str(key))
		return out


## One mare's complete resolved configuration: the global default, her shipped template, provider
## layers and the player's saved differences, already merged. Getter-only properties, so a consumer
## can read it but never edit the service through it.
class CharacterConfiguration extends RefCounted:
	var _id := ""
	var _name := ""
	var _known := false
	var _default := false
	var _sources: Array[String] = []
	var _has_assertion := false
	var _eligible := false
	var _preferences: Block
	var _consent: Block
	var _participation: Block
	var _identity: Block
	var _poses: Dictionary[String, Block] = {}
	var _placement: Block
	var _cue_gap := 12.0
	var _aftercare_min := 10
	var _smack_zone_radius := 0.035
	var _raw: Dictionary = {}
	## The placement read for a body fit, since a disguise can borrow another body's row.
	var _placement_for: Callable
	## The override question for a body fit, read from the player's saved placement rows.
	var _placement_override_for: Callable

	var id: String:
		get:
			return _id

	var name: String:
		get:
			return _name

	## Whether the mod knows the id at all: a base mare, a provider mare or a live one.
	var known: bool:
		get:
			return _known

	## The one global-profile entry, which enumerators skip.
	var default: bool:
		get:
			return _default

	## Provider mod ids that wrote a layer for her, in resolution order.
	var sources: Array[String]:
		get:
			return _sources

	var has_assertion: bool:
		get:
			return _has_assertion

	var eligible: bool:
		get:
			return _eligible

	var preferences: Block:
		get:
			return _preferences

	var consent: Block:
		get:
			return _consent

	var participation: Block:
		get:
			return _participation

	var identity: Block:
		get:
			return _identity

	var poses: Dictionary[String, Block]:
		get:
			return _poses

	var placement: Block:
		get:
			return _placement

	var cue_gap: float:
		get:
			return _cue_gap

	var aftercare_min: int:
		get:
			return _aftercare_min

	var smack_zone_radius: float:
		get:
			return _smack_zone_radius

	## The placement row her actual body fit uses.
	func placement_for(fit_id: String) -> Block:
		if _placement_for.is_valid():
			return _placement_for.call(fit_id)
		return _placement

	## Whether the player saved a placement row for her body fit that differs from its default.
	func has_placement_override(fit_id: String) -> bool:
		return bool(_placement_override_for.call(fit_id)) \
			if _placement_override_for.is_valid() else false

	## The whole merged template, detached; the JSON edge for a caller that needs a raw block.
	func raw() -> Dictionary:
		return _raw


## One page section: the tab and group that name it, and whether the player left it open.
class Section extends RefCounted:
	var tab: String
	var group: String
	var open := true


## What the settings page needs from the service, built once per bound page. The page never preloads
## the facade: it reads the declaration list and calls these handles.
class UiContext extends RefCounted:
	var declarations: Array[Declaration] = []
	var store: Callable
	var section_open: Callable
	var set_section_open: Callable
	var reload: Callable
	var debug: Callable
	var debug_builder: Callable
	## The Characters form reads the merged cast and writes one mare through these handles.
	var chars: Dictionary[String, CharacterConfiguration] = {}
	var save_character: Callable
	var reset_character: Callable
	var default_preferences: Callable
	var preferences_match: Callable


## A flag declaration.
static func flag(n: String, path: String, label: String, help: String,
		tab: String, group: String) -> Declaration:
	var d := Declaration.new()
	d.kind = KIND_FLAG
	_bind(d, n, path, label, help, tab, group)
	return d


## A numeric declaration; its bounds are the player-facing contract unless it is debug.
static func num(n: String, path: String, label: String, help: String,
		tab: String, group: String) -> Declaration:
	var d := Declaration.new()
	d.kind = KIND_NUM
	_bind(d, n, path, label, help, tab, group)
	return d


## A one-of declaration; a stored value outside `options` falls back to the shipped value.
static func choice(n: String, path: String, options: Array[String],
		labels: Array[String], label: String, help: String, tab: String,
		group: String) -> Declaration:
	var d := Declaration.new()
	d.kind = KIND_CHOICE
	d.options = options
	d.labels = labels
	_bind(d, n, path, label, help, tab, group)
	return d


## A multi-select declaration; the stored list keeps only the declared options.
static func list(n: String, path: String, options: Array[String],
		label: String, help: String, tab: String, group: String) -> Declaration:
	var d := Declaration.new()
	d.kind = KIND_LIST
	d.options = options
	_bind(d, n, path, label, help, tab, group)
	return d


## A colour declaration; a malformed stored value falls back to the shipped value.
static func color(n: String, path: String, label: String, help: String,
		tab: String, group: String) -> Declaration:
	var d := Declaration.new()
	d.kind = KIND_COLOR
	_bind(d, n, path, label, help, tab, group)
	return d


static func _bind(d: Declaration, n: String, path: String, label: String, help: String,
		tab: String, group: String) -> void:
	d.name = n
	d.path = path
	d.label = label
	d.help = help
	d.tab = tab
	d.group = group


## One provider registration result: the documented shape the cross-mod API returns.
class ProviderResult extends RefCounted:
	var ok := false
	var id := ""
	var source := ""
	var replaced := false
	var warnings: Array[String] = []
	var errors: Array[String] = []

	func to_dict() -> Dictionary:
		return {
			"ok": ok, "id": id, "source": source, "replaced": replaced,
			"warnings": warnings, "errors": errors,
		}


## The anatomy operations the debug placement editor calls, bound by the debug executor.
class PlacementPort extends RefCounted:
	## (Node pony) -> the body fit a placement row is keyed by.
	var body_fit_id: Callable
	## (Node pony) -> whether her tail has a dock.
	var can_dock: Callable
	## (Node pony) -> whether her tail has a seat.
	var can_seat: Callable
	## -> the anatomy tail report, empty without one.
	var tail_report: Callable
	## Re-apply the live placement and reseat the tails after an edit.
	var refresh: Callable


## The debug placement editor the service hands out: the actions and the text report, with no
## public draft. The implementation stays inside `config/ui/placement.gd`.
class PlacementEditor extends RefCounted:
	var _debug: Callable
	var _show: Callable

	## One placement action; `tail_owned` is the body-change answer for a source-owned tail.
	func debug(pony: Node, op: String, value: float, tail_owned: bool) -> String:
		return str(_debug.call(pony, op, value, tail_owned))


	## The placement text plus the anatomy tail report.
	func show(pony: Node) -> String:
		return str(_show.call(pony))
