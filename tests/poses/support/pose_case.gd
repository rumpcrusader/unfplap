extends RefCounted
## Shared checks for the one-file pose and transition definition suites. Each suite names its own
## pose or edge and the policy values that belong to it; the helper reads the definition through
## the production registry and the asset through the production loader.

const DEFS := preload("res://mods/unfplap/poses/definitions.gd")
const REGISTRY := preload("res://mods/unfplap/poses/registry.gd")
const AUTHORED := preload("res://mods/unfplap/poses/authored_pose.gd")
const TRANSITION_SPEC := preload("res://mods/unfplap/poses/transition_spec.gd")


static func pose(suite: Object, id: String, expected: Dictionary) -> bool:
	var registry: Variant = REGISTRY.new()
	var spec: Variant = registry.spec(id)
	suite.check(spec != null, "%s has a valid definition" % id)
	if spec == null:
		return true
	suite.check_eq(str(spec.id), id, "%s keeps its id" % id)
	suite.check_eq(str(spec.display_name), str(expected.get("display_name", "")),
		"%s keeps its display name" % id)
	suite.check_eq(str(spec.family), str(expected.get("family", "")),
		"%s keeps its family" % id)
	suite.check_eq(str(spec.frame), str(expected.get("frame", "")),
		"%s keeps its frame" % id)
	suite.check_eq(str(spec.settings_group), str(expected.get("settings", "")),
		"%s declares its settings group" % id)
	suite.check_eq(str(spec.driver), str(expected.get("driver", "")),
		"%s declares its driver" % id)
	suite.check_eq(str(spec.delta), str(expected.get("delta", "")),
		"%s declares its delta" % id)
	suite.check_eq(str(spec.contact.get("kind", "")), str(expected.get("contact", "")),
		"%s declares its contact" % id)
	suite.check_eq(str(spec.contact.get("trims", "")), str(expected.get("trims", "")),
		"%s declares its anatomy trim" % id)
	suite.check_eq(bool(spec.contact.get("follow", true)), bool(expected.get("follow", true)),
		"%s declares its face follow" % id)
	suite.check_eq(str(spec.camera.get("eye", "")), str(expected.get("eye", "")),
		"%s declares its camera eye" % id)
	suite.check_eq(str(spec.hands.get("path", "")), str(expected.get("hands", "")),
		"%s declares its hand path" % id)
	suite.check_eq(str(spec.modifiers.get("profile", "")), str(expected.get("modifiers", "")),
		"%s declares its modifier profile" % id)
	suite.check_eq(str(spec.presentation.get("lean", "")), str(expected.get("lean", "")),
		"%s declares its lean" % id)
	suite.check_eq(bool(spec.public_pose), bool(expected.get("public", false)),
		"%s declares its public flag" % id)
	suite.check_eq(bool(spec.offerable), bool(expected.get("offerable", false)),
		"%s declares its offerable flag" % id)
	suite.check_eq(bool(spec.scene.get("requires_bed", false))
		, bool(expected.get("requires_bed", false)), "%s declares its scene" % id)
	suite.check_eq(Array(spec.forms), expected.get("forms", []), "%s declares its forms" % id)
	suite.check_eq(Array(spec.views), expected.get("views", []), "%s declares its views" % id)
	suite.check_eq(str(spec.start_setup), str(expected.get("start", "")),
		"%s declares its start setup" % id)
	var asset_path := str(spec.asset)
	if not asset_path.is_empty():
		var asset: Variant = AUTHORED.shared(asset_path)
		suite.check(asset != null and bool(asset.available),
			"%s asset loads" % id)
		if asset != null and bool(asset.available):
			suite.check(asset.usable(str(spec.frame)), "%s asset matches its frame" % id)
			suite.check(asset.path.ends_with(str(expected.get("asset_suffix", ""))),
				"%s points at its own document" % id)
	return true


static func transition(suite: Object, id: String, expected: Dictionary) -> bool:
	var registry: Variant = REGISTRY.new()
	var edge: Variant = registry.edge(id)
	suite.check(edge != null, "%s has a valid edge" % id)
	if edge == null:
		return true
	suite.check_eq(str(edge.from_id), str(expected.get("from", "")), "%s from" % id)
	suite.check_eq(str(edge.to_id), str(expected.get("to", "")), "%s to" % id)
	suite.check(absf(float(edge.data.get("duration", 0.0))
		- float(expected.get("duration", 1.0))) < 0.001, "%s duration" % id)
	var channels: Dictionary = edge.data.get("channels", {})
	suite.check(channels.has("base"), "%s blends its base" % id)
	suite.check(channels.has("contact"), "%s declares its contact channel" % id)
	var contact: Dictionary = channels.get("contact", {})
	suite.check_eq(str(contact.get("to", "")), str(expected.get("contact", "")),
		"%s switches to its contact" % id)
	suite.check_eq(str(contact.get("kind", "hold")), str(expected.get("contact_kind", "hold")),
		"%s contact kind" % id)
	var requires: Dictionary = edge.data.get("requires", {})
	suite.check_eq(Array(requires.get("forms", [])), expected.get("forms", []),
		"%s forms" % id)
	suite.check_eq(Array(requires.get("views", [])), expected.get("views", []),
		"%s views" % id)
	return true
