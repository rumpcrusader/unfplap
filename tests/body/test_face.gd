extends "res://mods/unfplap/tests/support/suite.gd"
## The body's face: the controller, mouth and blush reads it reaches, the static one-shot face and
## the relationship key the held mood face reads from the handle.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/body/test_face.gd

const BODY := preload("res://mods/unfplap/body/body.gd")
const BODY_FORM := preload("res://mods/unfplap/body/form.gd")
const FACE := preload("res://mods/unfplap/body/face.gd")
const GameExpressions := preload("res://world/characters/hybrid_mare/hybrid_expressions.gd")
const GameBoop := preload("res://world/characters/hybrid_mare/hybrid_boop.gd")
const GameMouth := preload("res://world/characters/openpony/pony_mouth.gd")


## The game's expression controller as the face writes it: the touch layer, the stare, the fluster
## and the dialogue face a line owns.
class FakeExpressions extends GameExpressions:
	var touches: Array[String] = []
	var releases: Array[String] = []
	var stares: Array[String] = []
	var dialogue_set: Array[String] = []
	var dialogue_end: Array[float] = []
	var clears := 0
	var flusters := 0

	func touch(source: String, _smile: float, _lids: float) -> void:
		touches.append(source)

	func release_touch(source: String) -> void:
		releases.append(source)

	func stare(on: bool, lids := NAN) -> void:
		stares.append("%s:%.2f" % [str(on), lids])

	func set_dialogue(face: String) -> void:
		dialogue_face = face
		dialogue_set.append(face)

	func finish_dialogue(seconds: float = 3.0) -> void:
		dialogue_end.append(seconds)

	func clear_dialogue() -> void:
		dialogue_face = ""
		clears += 1

	func fluster(_seconds: float, _peeks := true) -> void:
		flusters += 1


## The head's mouth rig the kiss's two shapes and the viseme hold are written on.
class FakeMouth extends GameMouth:
	var writes: Array[String] = []
	var visemes: Array[String] = []
	var clears := 0

	func set_expression(name: String, amount: float, _blend := -1.0) -> void:
		writes.append("%s=%.2f" % [name, amount])

	func set_viseme(letter: String, _blend := -1.0) -> void:
		visemes.append(letter)

	func clear(_blend := -1.0) -> void:
		clears += 1


class FakeHead extends Node:
	var mouth: Variant = null


## The blush sustainer: the sustained amount, its own heart burst and the nose the mouth point reads.
class FakeBoop extends GameBoop:
	var amount := -1.0
	var bursts := 0
	var nose := Vector3.INF

	func sustain_blush(value: float = 1.0) -> void:
		amount = value

	func celebrate() -> void:
		bursts += 1

	func nose_world() -> Vector3:
		return nose


class FakePony extends Node3D:
	var expressions: Variant = null
	var head: Variant = null
	var boop_node: Variant = null


var _ponies: Array[FakePony] = []


func run() -> void:
	_check_body_view()
	_check_methods()
	_check_react()
	_check_relationship_id()
	if failures == 0:
		print("BODY_FACE_PASS")
	finish()


func teardown() -> void:
	for pony: FakePony in _ponies:
		if is_instance_valid(pony):
			pony.free()


## A fake body with its controller, head, mouth and sustainer already attached.
func _make_pony(label: String) -> FakePony:
	var pony := FakePony.new()
	pony.name = label
	var expressions := FakeExpressions.new()
	pony.expressions = expressions
	var mouth := FakeMouth.new()
	pony.add_child(mouth)
	var head := FakeHead.new()
	head.mouth = mouth
	pony.head = head
	pony.add_child(head)
	var boop := FakeBoop.new()
	pony.boop_node = boop
	pony.add_child(boop)
	root.add_child(pony)
	_ponies.append(pony)
	return pony


func _expressions_of(pony: FakePony) -> FakeExpressions:
	return pony.expressions as FakeExpressions


func _boop_of(pony: FakePony) -> FakeBoop:
	return pony.boop_node as FakeBoop


func _check_body_view() -> void:
	var pony := _make_pony("FaceMare")
	var body := BODY.new(pony, "face_mare", null)
	var view := body.face()
	check_not_null(view, "a bound body answers a face view")
	check_same(view, body.face(), "the body keeps one face view instance")
	check(view.apply_face("shy"), "the view holds a free dialogue face")
	check_eq(_expressions_of(pony).dialogue_face, "shy", "the view reaches her controller")
	check(view.clear_face("shy"), "the view clears its own dialogue face")
	check(body.face().line_faces().has("shy"), "the view hands back the game's line-face table")
	var mouth := pony.head.mouth as FakeMouth
	body.face().set_viseme("D")
	check_eq(mouth.visemes, ["D"], "the body face holds the authored viseme")
	mouth.visemes.clear()
	body.face().hold_viseme()
	check_eq(mouth.visemes, ["D"], "the body face re-asserts the held viseme after a speech stop")
	body.face().clear_viseme()
	check_eq(mouth.clears, 1, "the body face clears the held viseme")
	mouth.visemes.clear()
	body.face().hold_viseme()
	check(mouth.visemes.is_empty(), "a cleared body face holds no viseme")

	var other := _make_pony("FaceOther")
	body._bind(other, BODY_FORM.default_form(other))
	check_not_null(body.face(), "a retarget keeps a face view")
	check(body.face().apply_face("shy"), "the retarget reaches the new body's controller")
	check_eq(_expressions_of(other).dialogue_face, "shy",
		"the retarget reaches the new body's controller")
	check(body.face().clear_face("shy"), "the retarget clears its own dialogue face")
	check_ne(body.face(), view, "the retarget rebuilds the face view")

	body._clear()
	check_null(body.face(), "a cleared handle answers no face view")
	check_null(BODY.new().face(), "an unbound handle answers no face view")

	var gone := _make_pony("FaceGone")
	var gone_body := BODY.new(gone, "face_gone", null)
	var kept := gone_body.face()
	gone.free()
	check(not kept.apply_face("shy"), "a freed body holds no dialogue face")
	check_eq(kept.dialogue_face(), "", "a freed body answers no dialogue face")
	check(not kept.celebrate(), "a freed body has no heart burst")
	kept.sustain_blush(0.5)
	check(not kept.apply_face("shy"), "a freed body's blush write still holds no face")


func _check_methods() -> void:
	var pony := _make_pony("FaceMethods")
	var expressions := _expressions_of(pony)
	var boop := _boop_of(pony)
	var mouth := pony.head.mouth as FakeMouth
	var view := FACE.new(pony)

	check_eq(view.dialogue_face(), "", "a fresh view holds no dialogue face")
	view.touch("unfplap", 0.4, 0.1)
	check_eq(expressions.touches, ["unfplap"], "the touch reaches the controller")
	view.release_touch("unfplap")
	check_eq(expressions.releases, ["unfplap"], "the touch release reaches the controller")
	view.stare(true, 0.2)
	check_eq(expressions.stares.back(), "true:0.20", "the stare reaches the controller")
	var stares := expressions.stares.size()
	view.stare(false)
	check_eq(expressions.stares.size(), stares + 1, "a bare stare keeps the game's own lids")
	view.fluster(1.5, false)
	check_eq(expressions.flusters, 1, "the fluster reaches the controller")
	expressions.fluster_amount = 0.6
	check_approx(view.fluster_amount(), 0.6, "the fluster amount is read")

	check(view.apply_face("smile"), "a dialogue face is set")
	check(not view.apply_face("relaxed"), "a held face refuses another owner")
	check(view.apply_face("smile", 2.5, "smile"), "the same owner may replace its face")
	check_eq(expressions.dialogue_end.back(), 2.5, "the dialogue finish reaches the controller")
	check(view.clear_face("smile"), "the dialogue clear reaches the controller")
	check_eq(expressions.clears, 1, "the dialogue clear reaches the controller")
	check_eq(view.dialogue_face(), "", "the cleared dialogue face reads empty")

	view.sustain_blush(0.5)
	check_approx(boop.amount, 0.5, "the blush reaches the sustainer")
	check(view.celebrate(), "a sustainer with celebrate answers true")
	check_eq(boop.bursts, 1, "the celebrate op fires once")
	view.set_expression("pout", 0.2)
	check_eq(mouth.writes, ["pout=0.20"], "the mouth expression reaches the rig")
	view.set_viseme("D")
	check_eq(mouth.visemes, ["D"], "the viseme reaches the rig")
	mouth.visemes.clear()
	view.hold_viseme()
	check_eq(mouth.visemes, ["D"], "a speech stop re-asserts the held viseme")
	view.clear_viseme()
	check_eq(mouth.clears, 1, "the clear returns the rig to its rest shape")
	mouth.visemes.clear()
	view.hold_viseme()
	check(mouth.visemes.is_empty(), "a cleared view asserts no viseme")
	view.set_viseme("")
	check_eq(mouth.visemes, [""], "the empty letter releases the hold through the rig")
	boop.nose = Vector3(0.1, 1.3, 0.4)
	check(view.mouth_point(0.03).is_equal_approx(Vector3(0.1, 1.27, 0.4)),
		"the mouth point sits the caller's offset under her nose")
	boop.nose = Vector3.INF
	check((view.mouth_point(0.03) as Vector3) == Vector3.INF,
		"a nose that cannot answer leaves the mouth point infinite")
	check(view.line_faces().has("shy"), "the line-face table is the game's own")

	var bare := FACE.new(null)
	check(not bare.apply_face("shy"), "an absent body holds no face")
	check_eq(bare.dialogue_face(), "", "an absent body has no dialogue face")
	check_approx(bare.fluster_amount(), 0.0, "an absent body has no fluster")
	check(not bare.celebrate(), "an absent body has no heart burst")
	bare.touch("unfplap", 0.1, 0.0)
	bare.release_touch("unfplap")
	bare.stare(true)
	bare.fluster(1.0)
	check(not bare.apply_face("smile", 1.0), "an absent body applies no face")
	check(not bare.clear_face("smile"), "an absent body clears no face")
	bare.sustain_blush(0.5)
	bare.set_expression("pout", 0.2)
	bare.set_viseme("D")
	bare.hold_viseme()
	bare.clear_viseme()
	check((bare.mouth_point(0.03) as Vector3) == Vector3.INF,
		"an absent body has no mouth point")
	check_eq(bare.dialogue_face(), "", "every absent-body write leaves the typed empty answers")


func _check_react() -> void:
	var pony := _make_pony("FaceReact")
	var expressions := _expressions_of(pony)
	check(FACE.react(pony, "relaxed", 3.0), "the one-shot face writes")
	check(expressions.dialogue_set.has("relaxed"), "the one-shot face sets the game's line face")
	check_eq(expressions.dialogue_end.back(), 3.0, "the one-shot face holds its seconds")
	expressions.dialogue_face = "happy"
	check(not FACE.react(pony, "angry", 3.0), "a line-owned face refuses the one-shot face")
	check(not FACE.react(null, "angry", 3.0), "an absent pony has no one-shot face")
	check(not FACE.react(pony, "not_a_face", 3.0), "an unknown face is refused")
	expressions.dialogue_face = ""
	var holds := expressions.dialogue_end.size()
	check(FACE.react(pony, "relaxed", 0.0), "a zero hold still writes the face")
	check_eq(expressions.dialogue_end.size(), holds,
		"a zero hold asks for no finish")


func _check_relationship_id() -> void:
	var pony := _make_pony("FaceRelationship")
	var body := BODY.new(pony, "caller_key", null)
	check_eq(body.relationship_id(), "", "a body without the metadata has no relationship id")
	pony.set_meta("relationship_id", "twilight_sparkle")
	check_eq(body.relationship_id(), "twilight_sparkle", "the presented metadata is the id")
	check_eq(body.id(), "caller_key", "the caller's identity key stays separate")
	pony.set_meta("relationship_id", 7)
	check_eq(body.relationship_id(), "", "a non-string relationship id reads empty")
	check_eq(BODY.new().relationship_id(), "", "an unbound handle has no relationship id")

	var gone := _make_pony("FaceRelationshipGone")
	var gone_body := BODY.new(gone, "gone", null)
	gone.free()
	check_eq(gone_body.relationship_id(), "", "a freed body has no relationship id")
