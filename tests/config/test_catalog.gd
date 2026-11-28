extends "res://mods/unfplap/tests/support/suite.gd"
## The config catalogue contract: one declaration per field, one shipped value per declaration,
## the declared kind and bounds, and the internal catalogue's page order.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_catalog.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const DOCUMENT := preload("res://mods/unfplap/config/document.gd")
const DEFAULTS := preload("res://mods/unfplap/shared/defaults_data.gd")

## The four game mirrors and the bookkeeping fields are not catalogue entries.
const NOT_SETTINGS := ["pony_size", "caption_mode", "anon_height_scale", "tts_enabled",
	"provider_revision", "generation", "placement_revision", "chars", "updated"]


func run() -> void:
	_check_field_parity()
	_check_shipped_schema()
	_check_page_order()
	if failures == 0:
		print("CONFIG_CATALOG_PASS")
	finish()


## Every declared setting field has a declaration and every declaration has a field.
func _check_field_parity() -> void:
	var fields: Dictionary = {}
	for row: Dictionary in C.get_property_list():
		if int(row.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE == 0:
			continue
		var name := str(row.get("name", ""))
		if name.begins_with("_") or name in NOT_SETTINGS:
			continue
		fields[name] = true
	var declared: Dictionary = {}
	for setting: TYPES.Declaration in C._decl_order:
		check(not declared.has(setting.name), "declaration names are unique: %s" % setting.name)
		declared[setting.name] = true
		check(fields.has(setting.name), "declaration %s has a field" % setting.name)
		check(setting.tab in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD,
			TYPES.INTEGRATIONS], "declaration %s names a tab" % setting.name)
		check(not setting.label.is_empty(), "declaration %s has a label" % setting.name)
	for name: String in fields:
		check(declared.has(name), "field %s has a declaration" % name)
	check(not fields.is_empty(), "the service declares settings")
	check(C._decl_order.size() == fields.size(),
		"one declaration per setting field (%d)" % fields.size())


## The shipped document is the schema contract: exactly one value per declaration, of its kind.
func _check_shipped_schema() -> void:
	var document := DEFAULTS.document()
	check(DEFAULTS.valid(), "the shipped settings document parses")
	var leaves: Dictionary = {}
	_flatten(document, "", leaves)
	var declared: Dictionary = {}
	for setting: TYPES.Declaration in C._decl_order:
		declared[setting.path] = setting
	var missing: Array = []
	var dead: Array = []
	for path: String in declared:
		if not leaves.has(path):
			missing.append(path)
	for path: String in leaves:
		if not declared.has(path):
			dead.append(path)
	check(missing.is_empty(), "every declaration has a shipped value: %s" % str(missing))
	check(dead.is_empty(), "the shipped document holds no undeclared path: %s" % str(dead))
	for path: String in declared:
		if not leaves.has(path):
			continue
		var setting: TYPES.Declaration = declared[path]
		var value: Variant = leaves[path]
		match setting.kind:
			TYPES.KIND_FLAG:
				check(value is bool, "%s is a flag" % path)
			TYPES.KIND_NUM:
				check(value is int or value is float, "%s is a number" % path)
				if value is int or value is float:
					check(float(value) >= setting.low and float(value) <= setting.high,
						"%s is inside its declared bounds" % path)
			TYPES.KIND_CHOICE:
				check(value is String and setting.options.has(str(value)),
					"%s is one of its declared options" % path)
			TYPES.KIND_LIST:
				var ok := value is Array
				if ok:
					for item: Variant in value:
						ok = ok and item is String and setting.options.has(str(item))
				check(ok, "%s holds only its declared options" % path)
			TYPES.KIND_COLOR:
				check(value is String and _is_hex_color(str(value)), "%s is a hex colour" % path)
			_:
				fail("%s has a known declaration kind" % path)


## The catalogue's page order: every tab has rows and a declaration keeps its tab.
func _check_page_order() -> void:
	var tabs: Dictionary = {}
	for setting: TYPES.Declaration in C._decl_order:
		tabs[setting.tab] = int(tabs.get(setting.tab, 0)) + 1
	for tab: String in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD, TYPES.INTEGRATIONS]:
		check(int(tabs.get(tab, 0)) > 0, "%s tab has settings" % tab)
	check(DOCUMENT.SCHEMA_VERSION > 0, "the player document has a schema version")


func _flatten(value: Variant, prefix: String, out: Dictionary) -> void:
	if value is Dictionary:
		for key: Variant in (value as Dictionary).keys():
			var name := str(key)
			_flatten((value as Dictionary)[key],
				name if prefix.is_empty() else prefix + "." + name, out)
		return
	if not prefix.is_empty():
		out[prefix] = value


func _is_hex_color(value: String) -> bool:
	var re := RegEx.new()
	re.compile("^[0-9a-f]{6}([0-9a-f]{2})?$")
	return re.search(value.strip_edges().lstrip("#").to_lower()) != null
