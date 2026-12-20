extends "res://mods/unfplap/tests/support/suite.gd"
## The config catalogue contract: one declaration per field, one shipped value per declaration,
## the declared kind and bounds, and the internal catalogue's page order.
##
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/config/test_catalog.gd

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const TYPES := preload("res://mods/unfplap/config/types.gd")
const PROFILE := preload("res://mods/unfplap/config/profile.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")

## The four game mirrors and the bookkeeping fields are not catalogue entries.
const NOT_SETTINGS := ["pony_size", "caption_mode", "anon_height_scale", "tts_enabled",
	"provider_revision", "generation", "placement_revision", "chars", "updated"]


func run() -> void:
	_check_field_parity()
	_check_shipped_schema()
	_check_page_order()
	_check_tab_placement()
	_check_color_rows()
	_check_groups()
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
	var paths: Dictionary = {}
	for setting: TYPES.Declaration in C._decl_order:
		check(not declared.has(setting.name), "declaration names are unique: %s" % setting.name)
		check(not paths.has(setting.path), "declaration paths are unique: %s" % setting.path)
		declared[setting.name] = true
		paths[setting.path] = true
		check(fields.has(setting.name), "declaration %s has a field" % setting.name)
		check(setting.tab in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD,
			TYPES.INTEGRATIONS], "declaration %s names a tab" % setting.name)
		check(not setting.label.is_empty(), "declaration %s has a label" % setting.name)
	for name: String in fields:
		check(declared.has(name), "field %s has a declaration" % name)
	check(not fields.is_empty(), "the service declares settings")


## The shipped document is the schema contract: exactly one value per declaration, of its kind.
func _check_shipped_schema() -> void:
	var document := SHIPPED_DATA.settings()
	check(SHIPPED_DATA.valid(), "the shipped settings document parses")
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
	var order: Array[String] = []
	for setting: TYPES.Declaration in C._decl_order:
		tabs[setting.tab] = int(tabs.get(setting.tab, 0)) + 1
		if not order.has(setting.tab):
			order.append(setting.tab)
	for tab: String in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD,
			TYPES.INTEGRATIONS]:
		check(int(tabs.get(tab, 0)) > 0, "%s tab has settings" % tab)
	check_eq(order, [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD,
		TYPES.INTEGRATIONS], "the catalogue keeps the panel tab order")


## A row belongs to the tab its behaviour belongs to: pose rows to Poses, Auto Thrust to General,
## and a hidden hand-built control stays reachable by name and by path.
func _check_tab_placement() -> void:
	# Poses holds every pose row: the two player switches at the top and the debug tuning blocks.
	# A feature flag that belongs to a pose section follows that section into Poses.
	var not_in_poses: Array = []
	var not_debug: Array = []
	var misrouted: Array = []
	for setting: Variant in C._decl_order:
		var path := str(setting.path)
		var pose_row := path.begins_with("presentation.missionary.") \
			or path.begins_with("presentation.standing.")
		if pose_row:
			if str(setting.tab) != TYPES.POSES:
				not_in_poses.append(path)
			if not bool(setting.debug):
				not_debug.append(path)
		elif path.begins_with("features.") and (str(setting.group) == "Missionary"
				or str(setting.group).begins_with("Standing")):
			if str(setting.tab) != TYPES.POSES:
				misrouted.append(path)
	check(not_in_poses.is_empty(), "every pose row is in Poses: %s" % str(not_in_poses))
	check(not_debug.is_empty(), "every pose row is debug-only in Poses: %s" % str(not_debug))
	check(misrouted.is_empty(), "every pose feature follows its section to Poses: %s" % str(misrouted))
	var facesit := C._decl("facesit_sit_mm")
	check(facesit != null and str(facesit.group) == "Face-sit" and bool(facesit.debug),
		"the face-sit sit row keeps its own debug section")
	# Auto Thrust is a player section, not part of the Debug block.
	var misplaced_thrust: Array = []
	for name: String in ["min_depth", "max_depth", "pace", "curve"]:
		var row: Variant = C._decl(name)
		if row == null or str(row.tab) != TYPES.GENERAL \
				or str(row.group) != "Auto Thrust" or bool(row.debug):
			misplaced_thrust.append(name)
	check(misplaced_thrust.is_empty(),
		"Auto Thrust stays a player section in General: %s" % str(misplaced_thrust))
	check(C._decl("hud_readouts") != null, "a setting is reachable by name")
	check(_decl_by_path("features.hud_readouts") != null, "a setting is reachable by path")


## The player colour settings live as ordinary rows in the Anatomy You section, and the mare colour
## rows returned to their original Mare section and paths.
func _check_color_rows() -> void:
	var expected := {
		"part_color": ["anatomy.part_color", "You", TYPES.KIND_COLOR],
		"part_tip_color": ["anatomy.part_tip_color", "You", TYPES.KIND_COLOR],
		"part_rainbow": ["anatomy.part_rainbow", "You", TYPES.KIND_FLAG],
		"vulva_inner_color": ["anatomy.vulva_inner_color", "Mare", TYPES.KIND_COLOR],
		"clitoris_color": ["anatomy.clitoris_color", "Mare", TYPES.KIND_COLOR],
	}
	for name: String in expected:
		var row: Variant = C._decl(name)
		check(row != null, "the Anatomy tab declares %s" % name)
		if row == null:
			continue
		var setting := row as TYPES.Declaration
		var spec: Array = expected[name]
		check_eq(setting.path, spec[0], "%s keeps its saved path" % name)
		check_eq(setting.tab, TYPES.ANATOMY, "%s belongs to Anatomy" % name)
		check_eq(setting.group, spec[1], "%s sits in its section" % name)
		check_eq(setting.kind, spec[2], "%s keeps its kind" % name)
		check(not bool(setting.hidden) and not bool(setting.debug),
			"%s is a drawn player row" % name)
		check(setting.default != null, "%s has a shipped default" % name)
	var names := _decls_in(TYPES.ANATOMY)
	var mare := names.find(C._decl("skin_tone"))
	var inner := names.find(C._decl("vulva_inner_color"))
	var clitoris := names.find(C._decl("clitoris_color"))
	var coat := names.find(C._decl("body_coat_deform"))
	check(mare < inner and inner < clitoris and clitoris < coat,
		"the mare colour rows keep their old order in Mare")
	var throb := names.find(C._decl("part_throb"))
	var pole := names.find(C._decl("part_color"))
	var tip := names.find(C._decl("part_tip_color"))
	var rainbow := names.find(C._decl("part_rainbow"))
	check(throb < pole and pole < tip and tip < rainbow,
		"the player colour rows follow Throb in You")


## A group needs at least three related settings. Fewer, and the setting belongs directly in the
## tab (or its Debug block) with no heading; a subgroup that small merges into its parent. A pose
## feature flag moved to Poses keeps its pose section. The internal face-sit pose has one tuning
## row and keeps its own section so the row is not read as a missionary setting.
const ONE_ROW_SECTIONS := ["Face-sit"]


func _check_groups() -> void:
	for tab: String in [TYPES.GENERAL, TYPES.ANATOMY, TYPES.POSES, TYPES.WORLD]:
		for debug: bool in [false, true]:
			var sections := {}
			var subs := {}
			for setting: Variant in _decls_in(tab):
				if bool(setting.hidden) or bool(setting.debug) != debug:
					continue
				var group := str(setting.group)
				if group.is_empty():
					continue
				var parts := group.split("›", true, 1)
				var top := parts[0].strip_edges()
				sections[top] = int(sections.get(top, 0)) + 1
				if parts.size() > 1:
					subs[group] = int(subs.get(group, 0)) + 1
			for name: String in sections:
				if tab == TYPES.POSES and debug and name in ONE_ROW_SECTIONS:
					check(int(sections[name]) == 1,
						"the %s section keeps its one row" % name)
					continue
				check(int(sections[name]) >= 3,
					"%s %s section %s has at least 3 settings (%d)" % [
						tab, "debug" if debug else "player", name, int(sections[name])])
			for name: String in subs:
				check(int(subs[name]) >= 3,
					"%s %s subgroup %s has at least 3 settings (%d)" % [
						tab, "debug" if debug else "player", name, int(subs[name])])
	check(PROFILE.pose("", "standing_oral", C._read()).is_empty(),
		"the internal oral pose has no settings block of its own")
	check(PROFILE.pose("", "bed_facesit", C._read()).is_empty(),
		"the internal face-sit pose has no settings block of its own")


## The declaration behind a dotted path, for a test that names a path rather than a member.
func _decl_by_path(path: String) -> TYPES.Declaration:
	for setting: TYPES.Declaration in C._decl_order:
		if setting.path == path:
			return setting
	return null


## One tab's declarations, in page order.
func _decls_in(tab: String) -> Array[TYPES.Declaration]:
	var out: Array[TYPES.Declaration] = []
	for setting: TYPES.Declaration in C._decl_order:
		if setting.tab == tab:
			out.append(setting)
	return out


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
