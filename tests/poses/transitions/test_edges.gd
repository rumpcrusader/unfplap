extends "res://mods/unfplap/tests/support/suite.gd"
## The authored pose transitions: the typed validator, the shipped documents' live channels and
## requirements, and the edge run. Plain dictionaries only: no scene, no node, no autoload.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/poses/transitions/test_edges.gd

const DEFS := preload("res://mods/unfplap/poses/definitions.gd")
const REGISTRY := preload("res://mods/unfplap/poses/registry.gd")
const TRANSITION_SPEC := preload("res://mods/unfplap/poses/transition_spec.gd")
const STATE := preload("res://mods/unfplap/poses/pose_state.gd")

const ORAL_FORWARD := "standing__standing_oral"
const ORAL_REVERSE := "standing_oral__standing"
const FACESIT_FORWARD := "missionary__bed_facesit"
const FACESIT_REVERSE := "bed_facesit__missionary"
const COWGIRL_FORWARD := "missionary__cowgirl"
const COWGIRL_REVERSE := "cowgirl__missionary"
const COWGIRL_FACESIT := "cowgirl__bed_facesit"

const EDGE := {
	ORAL_FORWARD: preload("res://mods/unfplap/poses/transitions/standing__standing_oral.gd"),
	ORAL_REVERSE: preload("res://mods/unfplap/poses/transitions/standing_oral__standing.gd"),
	FACESIT_FORWARD: preload("res://mods/unfplap/poses/transitions/missionary__bed_facesit.gd"),
	FACESIT_REVERSE: preload("res://mods/unfplap/poses/transitions/bed_facesit__missionary.gd"),
	COWGIRL_FORWARD: preload("res://mods/unfplap/poses/transitions/missionary__cowgirl.gd"),
	COWGIRL_REVERSE: preload("res://mods/unfplap/poses/transitions/cowgirl__missionary.gd"),
	COWGIRL_FACESIT: preload("res://mods/unfplap/poses/transitions/cowgirl__bed_facesit.gd"),
}


func run() -> void:
	_check_shipped()
	_check_oral()
	_check_facesit()
	_check_cowgirl()
	_check_rejections()
	if failures == 0:
		print("POSE_TRANSITIONS_PASS")
	finish()


func _document(edge_id: String) -> Dictionary:
	var script: Variant = EDGE.get(edge_id)
	if script == null:
		return {}
	var edge: Variant = (script as GDScript).new()
	return edge.document() if edge != null else {}


func _errors(document: Dictionary, edge_id := ORAL_FORWARD) -> Array[String]:
	return TRANSITION_SPEC.errors(edge_id, document, DEFS.table())


func _mutated(changes: Dictionary) -> Dictionary:
	var data := _document(ORAL_FORWARD).duplicate(true)
	for key: String in changes.keys():
		data[key] = changes[key]
	return data


func _with_channel(name: String, value: Variant) -> Dictionary:
	var data := _document(ORAL_FORWARD).duplicate(true)
	(data["channels"] as Dictionary)[name] = value
	return data


func _check_shipped() -> void:
	var registry: Variant = REGISTRY.new()
	for edge_id: String in [
		ORAL_FORWARD, ORAL_REVERSE, FACESIT_FORWARD, FACESIT_REVERSE,
		COWGIRL_FORWARD, COWGIRL_REVERSE, COWGIRL_FACESIT,
	]:
		var edge: Variant = registry.edge(edge_id)
		check(edge != null, "%s is a valid edge" % edge_id)
		if edge == null:
			continue
		var document := _document(edge_id)
		check(_errors(document, edge_id).is_empty(), "%s validates" % edge_id)
		check_eq(str(document.get("id", "")), edge_id, "%s keeps its id" % edge_id)
		check_eq(str(document.get("from", "")), str(edge.from_id), "%s from" % edge_id)
		check_eq(str(document.get("to", "")), str(edge.to_id), "%s to" % edge_id)
		check(edge.data.get("duration", 0.0) is float, "%s has a duration" % edge_id)
		var channels: Dictionary = document.get("channels", {})
		for name: String in channels.keys():
			check(name in ["base", "anon", "contact"],
				"%s carries only live channels" % edge_id)
		check(channels.has("base"), "%s blends its base" % edge_id)
		check(channels.has("contact"), "%s declares its contact" % edge_id)


func _check_oral() -> void:
	var forward := _document(ORAL_FORWARD)
	var requires: Dictionary = forward.get("requires", {})
	check_eq(Array(requires.get("features", [])), ["anatomy_oral"],
		"the oral forward needs the anatomy oral feature")
	check_eq(str(requires.get("consent", "")), "oral", "the oral forward asks for oral consent")
	var channels: Dictionary = forward.get("channels", {})
	var contact: Dictionary = channels.get("contact", {})
	check_eq(str(contact.get("to", "")), "mouth", "the oral forward switches to the mouth")
	check_eq(str(contact.get("kind", "")), "switch", "the oral forward is a contact switch")
	var run: Variant = STATE.start_edge(forward, ORAL_FORWARD.split("__")[0],
		ORAL_FORWARD.split("__")[1])
	check(run != null, "the oral forward edge starts")
	if run != null:
		run.tick(0.0)
		check(run.events().size() == 2, "the oral forward fires its speech stop and viseme")
		if run.events().size() == 2:
			check_eq(str(run.events()[0].get("kind", "")), "speech_stop",
				"the first oral event stops speech")
			check_eq(str(run.events()[1].get("kind", "")), "viseme",
				"the second oral event sets the viseme")
		run.tick(1.1)
		check(run.complete(), "the oral forward completes")
	var reverse := _document(ORAL_REVERSE)
	var reverse_contact: Dictionary = (reverse.get("channels", {}) as Dictionary).get(
		"contact", {})
	check_eq(str(reverse_contact.get("to", "")), "opening",
		"the oral reverse returns to the opening")
	var back: Variant = STATE.start_edge(reverse, ORAL_REVERSE.split("__")[0],
		ORAL_REVERSE.split("__")[1])
	check(back != null, "the oral reverse starts")
	if back != null:
		back.tick(0.0)
		check(back.events().is_empty(), "the oral reverse has no opening event")
		back.tick(1.1)
		check(back.complete(), "the oral reverse completes")


func _check_facesit() -> void:
	var forward := _document(FACESIT_FORWARD)
	var channels: Dictionary = forward.get("channels", {})
	var anon: Dictionary = channels.get("anon", {})
	check_eq(str(anon.get("profile", "")), "facesit",
		"the face-sit forward blends to the face-sit act body")
	var contact: Dictionary = channels.get("contact", {})
	check_eq(str(contact.get("to", "")), "face", "the face-sit forward switches to the face")
	check(near(float(contact.get("at", 0.0)), 0.55),
		"the face-sit contact waits for the settled base")
	var run: Variant = STATE.start_edge(forward, "missionary", "bed_facesit")
	check(run != null, "the face-sit forward starts")
	if run != null:
		run.tick(0.54)
		check(not run.switches().has("contact"), "the face-sit contact waits")
		run.tick(0.02)
		check(run.switches().has("contact"), "the face-sit contact switches at 0.55 s")
		run.tick(0.5)
		check(run.complete(), "the face-sit forward completes")
	var reverse := _document(FACESIT_REVERSE)
	var reverse_contact: Dictionary = (reverse.get("channels", {}) as Dictionary).get(
		"contact", {})
	check_eq(str(reverse_contact.get("to", "")), "opening",
		"the face-sit reverse returns to the opening")


func _check_cowgirl() -> void:
	var forward := _document(COWGIRL_FORWARD)
	var anon: Dictionary = (forward.get("channels", {}) as Dictionary).get("anon", {})
	check_eq(str(anon.get("profile", "")), "cowgirl",
		"the cowgirl forward blends to the cowgirl act body")
	var contact: Dictionary = (forward.get("channels", {}) as Dictionary).get("contact", {})
	check_eq(str(contact.get("kind", "")), "hold", "the cowgirl forward keeps the opening")
	var hop := _document(COWGIRL_FACESIT)
	var hop_contact: Dictionary = (hop.get("channels", {}) as Dictionary).get("contact", {})
	check_eq(str(hop_contact.get("to", "")), "face",
		"the cowgirl to face-sit switches to the face")
	var run: Variant = STATE.start_edge(hop, "cowgirl", "bed_facesit")
	check(run != null, "the cowgirl to face-sit edge starts")
	if run != null:
		run.tick(1.1)
		check(run.complete(), "the cowgirl to face-sit edge completes")
		check(run.switches().has("contact"), "the cowgirl to face-sit switches its contact")
	var reverse := _document(COWGIRL_REVERSE)
	var reverse_contact: Dictionary = (reverse.get("channels", {}) as Dictionary).get(
		"contact", {})
	check_eq(str(reverse_contact.get("kind", "")), "hold",
		"the cowgirl reverse keeps the opening")


func _check_rejections() -> void:
	check(not _mutated({"id": "wrong"}).get("id", "").is_empty(),
		"a wrong id is visible to the validator")
	check(not _errors(_mutated({"id": "wrong"})).is_empty(), "a wrong id is rejected")
	check(not _errors(_mutated({"from": "standing_oral"})).is_empty(),
		"from and to are the same is rejected")
	check(not _errors(_mutated({"duration": -1.0})).is_empty(),
		"a negative duration is rejected")
	check(not _errors(_mutated({"easing": "spring"})).is_empty(),
		"an unknown easing is rejected")
	check(not _errors(_with_channel("contact", {"kind": "teleport"})).is_empty(),
		"an unknown contact kind is rejected")
	check(not _errors(_with_channel("base", {"kind": "blend", "duration": -1.0})).is_empty(),
		"a negative channel duration is rejected")
	var missing_from := _document(ORAL_FORWARD).duplicate(true)
	missing_from.erase("from")
	check(not _errors(missing_from).is_empty(), "a missing from is rejected")
	var missing_to := _document(ORAL_FORWARD).duplicate(true)
	missing_to.erase("to")
	check(not _errors(missing_to).is_empty(), "a missing to is rejected")
	var missing_channels := _document(ORAL_FORWARD).duplicate(true)
	missing_channels.erase("channels")
	check(not _errors(missing_channels).is_empty(), "a missing channel map is rejected")
	var bad_event := _document(ORAL_FORWARD).duplicate(true)
	bad_event["events"] = [{"at": 2.0, "kind": "speech_stop"}]
	check(not _errors(bad_event).is_empty(), "an event after the edge is rejected")
	var bad_requires := _document(ORAL_FORWARD).duplicate(true)
	(bad_requires["requires"] as Dictionary)["forms"] = ["unicorn"]
	check(not _errors(bad_requires).is_empty(), "an unknown form is rejected")
