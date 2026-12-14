extends "res://mods/unfplap/tests/support/suite.gd"
## The pose registry: the shipped spec table, the authored edge table, the unchanged public
## catalog and the table rules.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/pose/test_pose_registry.gd

const REGISTRY := preload("res://mods/unfplap/act/pose/registry.gd")
const SPECS := preload("res://mods/unfplap/shared/pose_specs.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const SHIPPED_DATA := preload("res://mods/unfplap/shared/shipped_data.gd")

const ORAL_FORWARD := "standing__standing_oral"
const ORAL_REVERSE := "standing_oral__standing"
const FACESIT_FORWARD := "missionary__bed_facesit"
const FACESIT_REVERSE := "bed_facesit__missionary"
const COWGIRL_FORWARD := "missionary__cowgirl"
const COWGIRL_REVERSE := "cowgirl__missionary"
const COWGIRL_FACESIT := "cowgirl__bed_facesit"



func run() -> void:
	_check_shipped()
	_check_edges()
	_check_catalog()
	_check_defaults()
	if failures == 0:
		print("POSE_REGISTRY_PASS")
	finish()


func _check_shipped() -> void:
	var registry: RefCounted = REGISTRY.new()
	check(SPECS.ids() == [
		"missionary", "standing", "standing_oral", "bed_facesit", "cowgirl",
	], "the spec table has the two public poses and the three internal poses")
	for id: String in SPECS.ids():
		check(registry.spec(id) != null, "the registry builds a typed spec for %s" % id)
	check(registry.spec("not_a_pose") == null, "an unknown id has no spec")
	check(is_same(registry.spec(CATALOG.MISSIONARY), registry.spec(CATALOG.MISSIONARY)),
		"the registry caches one spec per id")
	# Every shipped row declares the closed start contract; missionary and standing are the two
	# public starts, and the internal rows keep the placement of the pose they are reached from.
	for id: String in SPECS.ids():
		var row: Variant = registry.spec(id)
		check(row != null and row.start_setup in SPECS.START_SETUPS,
			"%s declares a known start setup" % id)
	var missionary: Variant = registry.spec(CATALOG.MISSIONARY)
	var facesit: Variant = registry.spec(CATALOG.BED_FACESIT)
	var cowgirl: Variant = registry.spec(CATALOG.COWGIRL)
	check(facesit != null and missionary != null
		and facesit.start_setup == missionary.start_setup,
		"the bed face-sit keeps the bed placement")
	check(facesit != null and facesit.driver == "poses/facesit_recipe.gd",
		"the bed face-sit owns its head recipe")
	check(missionary != null and str(missionary.camera.get("eye", "")) == "rig",
		"missionary keeps the placed rig camera base")
	check(facesit != null and str(facesit.camera.get("eye", "")) == "act_body",
		"the bed face-sit reads the live act body eye")
	check(facesit != null and not bool(facesit.contact.get("follow", true)),
		"the bed face-sit keeps the authored seat instead of chasing the live mouth")
	check(facesit != null and str(facesit.contact.get("trims", "")) == "sitting",
		"the bed face-sit uses the sitting anatomy trim")
	check(facesit != null and str(facesit.modifiers.get("profile", "")) == "facesit",
		"the bed face-sit uses the sitting modifier profile")
	check(facesit != null and str(facesit.presentation.get("lean", "")) == "forward",
		"the bed face-sit takes the forward lean pair")
	check(cowgirl != null and not (cowgirl.public_pose or cowgirl.offerable),
		"the bed cowgirl is internal")
	check(cowgirl != null and cowgirl.family == "bed" and cowgirl.frame == "bed",
		"the bed cowgirl is a bed pose")
	check(cowgirl != null and cowgirl.asset == "poses/cowgirl_pose.json",
		"the bed cowgirl declares its authored asset")
	check(cowgirl != null and cowgirl.driver == "poses/missionary_recipe.gd",
		"the bed cowgirl rides the missionary recipe")
	check(cowgirl != null and Array(cowgirl.forms) == ["human"]
		and Array(cowgirl.views) == ["desktop"],
		"the bed cowgirl is human Anon on the desktop")
	check(cowgirl != null and str(cowgirl.camera.get("eye", "")) == "act_body",
		"the bed cowgirl reads the live act body eye")
	check(cowgirl != null and str(cowgirl.anon.get("profile", "")) == "cowgirl",
		"the bed cowgirl anon profile")
	check(cowgirl != null and str(cowgirl.modifiers.get("profile", "")) == "cowgirl",
		"the bed cowgirl modifier profile")
	check(not (SPECS.MODIFIER_PROFILES.get("cowgirl", []) as Array).has("tail_lay"),
		"the cowgirl does not lay the lying tail")
	var facesit_mods: Array = SPECS.MODIFIER_PROFILES.get("facesit", ["missing"])
	check(not facesit_mods.has("prone_sway") and not facesit_mods.has("tail_lay"),
		"the face-sit installs no lying sway or tail lay")
	check(facesit_mods.has("tail"), "the face-sit keeps the game tail aside")
	check(cowgirl != null and str(cowgirl.contact.get("trims", "")) == "cowgirl",
		"the bed cowgirl uses its own anatomy trim word")
	var control_set := str(cowgirl.controls.get("set", "")) if cowgirl != null else ""
	check(SPECS.CONTROL_SETS.has(control_set), "the bed cowgirl control set exists")
	check(cowgirl != null and str(cowgirl.presentation.get("lean", "")) == "forward",
		"the bed cowgirl takes only the forward lean")
	if SPECS.CONTROL_SETS.has(control_set):
		check((SPECS.CONTROL_SETS[control_set] as Array).has(ACT_COMMANDS.LEAN),
			"the bed cowgirl control set keeps the forward lean")
	check(cowgirl != null and missionary != null
		and cowgirl.start_setup == missionary.start_setup,
		"the bed cowgirl keeps the bed placement")


func _check_edges() -> void:
	var registry: RefCounted = REGISTRY.new()
	for edge_id: String in [
		ORAL_FORWARD, ORAL_REVERSE, FACESIT_FORWARD, FACESIT_REVERSE,
		COWGIRL_FORWARD, COWGIRL_REVERSE, COWGIRL_FACESIT,
	]:
		var edge: Variant = registry.edge(edge_id)
		check(edge != null, "%s is cached" % edge_id)
		check(is_same(edge, registry.edge(edge_id)), "%s lookup is the same instance" % edge_id)
	check(registry.edge(CATALOG.STANDING) == null, "a pose id is not an edge id")
	check(registry.edge("no_such_edge") == null, "an unknown edge is null")


func _check_catalog() -> void:
	check_eq(CATALOG.next_bed_cycle(CATALOG.MISSIONARY), CATALOG.COWGIRL,
		"the Z cycle enters the cowgirl from missionary")
	check_eq(CATALOG.next_bed_cycle(CATALOG.COWGIRL), CATALOG.BED_FACESIT,
		"the Z cycle enters the face-sit from the cowgirl")
	check_eq(CATALOG.next_bed_cycle(CATALOG.BED_FACESIT), CATALOG.MISSIONARY,
		"the Z cycle returns to missionary from the face-sit")
	check_empty(CATALOG.next_bed_cycle(CATALOG.STANDING),
		"the standing pose is outside the bed cycle")
	check(CATALOG.all() == ["missionary", "standing"], "CATALOG.all() is unchanged")
	var public_ids: Array = CATALOG.all().duplicate()
	public_ids.sort()
	var blocks: Array = SHIPPED_DATA.characters_block("default.poses").keys()
	blocks.sort()
	check(blocks == public_ids, "every default.poses block is a public spec")
	var keys: Array = CATALOG.POSE_KEYS.keys()
	keys.sort()
	check(keys == public_ids, "POSE_KEYS stays the public schema")


## The catalog schema: each public row's shipped defaults carry exactly its `POSE_KEYS`, the
## standing gaps cover every `GAP_KEYS` entry, only public rows are offerable and an unknown id
## fails closed.
func _check_defaults() -> void:
	for id: String in CATALOG.all():
		var defaults: Dictionary = CATALOG.defaults(id)
		check(not defaults.is_empty(), "the shipped defaults exist for " + id)
		var keys: Array = defaults.keys()
		keys.sort()
		var expected: Array = CATALOG.POSE_KEYS[id].duplicate()
		expected.sort()
		check(keys == expected, "the shipped defaults match the pose schema for " + id)
	var gaps: Variant = CATALOG.defaults(CATALOG.STANDING).get("gaps", {})
	check(gaps is Dictionary and (gaps as Dictionary).size() == CATALOG.GAP_KEYS.size(),
		"the standing size gaps cover GAP_KEYS")
	var missing: Array = []
	for key: String in CATALOG.GAP_KEYS:
		if not (gaps is Dictionary and (gaps as Dictionary).has(key)):
			missing.append(key)
	check(missing.is_empty(), "the standing size gaps carry every key: %s" % str(missing))
	check(CATALOG.defaults("no_such_pose").is_empty(), "an unknown pose reads no defaults")
	for id: String in CATALOG.all():
		check(SPECS.is_public(id) and SPECS.is_offerable(id),
			"a public pose is offerable: " + id)
	for id: String in [CATALOG.STANDING_ORAL, CATALOG.BED_FACESIT, CATALOG.COWGIRL]:
		check(not SPECS.is_public(id) and not SPECS.is_offerable(id),
			"an internal pose is not offerable: " + id)
		check(CATALOG.defaults(id).is_empty() and not CATALOG.POSE_KEYS.has(id),
			"an internal pose has no settings template: " + id)

