extends "res://mods/unfplap/tests/support/suite.gd"
## The body's face module: the act's smile and lids, the kiss expression layer, the beat table's
## line-face rule, the pony-view bind, the act clock and the post-act face that still lands after
## the part released its claims.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/body/test_face.gd

const FACE := preload("res://mods/unfplap/act/body/face.gd")
const BODY_FACE := preload("res://mods/unfplap/body/face.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const KISS := preload("res://mods/unfplap/act/body/kiss.gd")
const BEAT := preload("res://mods/unfplap/act/face_beat.gd")
const PT := preload("res://mods/unfplap/act/pose/types.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const GameExpressions := preload("res://world/characters/hybrid_mare/hybrid_expressions.gd")
const GameMouth := preload("res://world/characters/openpony/pony_mouth.gd")

const MARE_ID := "face_mare"


## The game's expression controller as the face writes it: the touch layer, the stare, the two
## mouth shapes and the dialogue face a line owns.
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


## The head's mouth rig the kiss's two shapes and the held viseme are written on.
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


class FakePony extends Node3D:
	var expressions: Variant = null
	var head: Variant = null


## The kiss reads the face layer takes; a test scripts the amount and the shown latch.
class FakeKiss extends KISS:
	var shown_value := false
	var amount_value := 0.0

	func _init() -> void:
		pass

	func shown() -> bool:
		return shown_value

	func amount() -> float:
		return amount_value


## The pose family the face's kiss layer gates on, with the full abstract surface a suite builds.
class FakePose extends PT.Pose:
	var handle := POSE_VIEW.new()
	var family_name := "bed"
	var pose := ""

	func request(_pose_id: String) -> bool:
		return true
	func exit() -> bool:
		return false
	func update(_dt: float) -> void:
		pass
	func present() -> void:
		pass
	func steady() -> bool:
		return true
	func idle() -> bool:
		return true
	func view() -> PT.PoseView:
		return handle
	func family() -> String:
		return family_name
	func pose_id() -> String:
		return pose
	func sway_offset() -> Vector3:
		return Vector3.ZERO
	func rebuild(_pose_id := "", _look := Vector3.ZERO, _camera_at := Vector3.INF) -> bool:
		return false
	func set_start(_look: Vector3, _camera_at: Vector3) -> void:
		pass
	func bind_body(_mare: Node3D) -> void:
		pass
	func unmount_body() -> void:
		pass
	func rebind_contacts(_view: PT.PoseView) -> void:
		pass
	func bind_ctx(_ctx: T.Context) -> void:
		pass
	func tail() -> PT.PoseTail:
		return null
	func act_body() -> PT.PoseActBody:
		return null
	func readiness() -> PT.PoseReadiness:
		return null
	func diagnostics() -> PT.PoseDiagnostics:
		return null
	func request_pose(_target_id: String, _consent := "") -> PT.PoseResult:
		return null
	func request_command(_command_id: String) -> bool:
		return false
	func snapshot_bones() -> void:
		pass
	func restore_bones() -> void:
		pass
	func write_render_frame(_body_scale: float) -> void:
		pass
	func follow_space(_family: String) -> void:
		pass
	func set_head_back(_value: float) -> void:
		pass
	func aim_look(_point: Vector3, _climaxing: bool) -> void:
		pass
	func trigger_ear_twitch(_impact: float) -> void:
		pass
	func stance_neck_point() -> Vector3:
		return Vector3.INF
	func settle() -> void:
		pass
	func fade_out() -> void:
		pass
	func apply_live_settings() -> void:
		pass
	func reload_authored(_candidate := "") -> String:
		return ""
	func release_mouth_contact() -> void:
		pass
	func pose_changed() -> void:
		pass
	func leave_pose_start() -> void:
		pass
	func leave_pose_body() -> void:
		pass
	func release_pose() -> void:
		pass


var _pony: FakePony
var _expressions: FakeExpressions
var _head: FakeHead
var _mouth: FakeMouth
var _kiss: FakeKiss
var _pose: FakePose


func before() -> void:
	_pony = FakePony.new()
	_pony.name = "FaceMare"
	root.add_child(_pony)
	_expressions = FakeExpressions.new()
	_pony.expressions = _expressions
	_mouth = FakeMouth.new()
	_head = FakeHead.new()
	_head.mouth = _mouth
	_pony.head = _head
	root.add_child(_head)
	root.add_child(_mouth)
	_kiss = FakeKiss.new()
	_pose = FakePose.new()
	_pose.pose = "missionary"
	_pose.handle.family = "bed"
	_pose.handle.glance_face = 0.0


func teardown() -> void:
	for node: Node in [_mouth, _head, _pony]:
		if is_instance_valid(node):
			node.free()


func run() -> void:
	_check_enter()
	_check_clock()
	_check_kiss_layer()
	_check_mouth_hold()
	_check_glance_face()
	_check_pose_face()
	_check_line_face()
	_check_bind()
	_check_post_act_face()
	_check_update()
	_check_world_react()
	if failures == 0:
		print("ACT_BODY_FACE_PASS")
	finish()


func _face() -> FACE:
	return FACE.new(BODY.new(_pony, MARE_ID, null), root, _kiss, _pose, Callable(self, "_clock"))


func _clock() -> float:
	return 12.5


func _check_enter() -> void:
	var face := _face()
	check(face.body != null and face.body.node() == _pony, "the face binds the presented body")
	check_same(face.host, root, "the face keeps the host it writes under")
	var sets := _expressions.dialogue_set.size()
	face.enter()
	check(_expressions.touches.has("unfplap_state"), "the act's own touch source is set")
	check_eq(_expressions.stares.back(), "true:0.45", "the act's lids are applied")
	check_eq(face.phase, FACE.Phase.ACTIVE, "the face enters its active phase")
	check_eq(_expressions.dialogue_set.size(), sets + 1, "the missionary act sets its resting face")
	check_eq(_expressions.dialogue_set.back(), "affectionate", "the resting face is the heart eyes")
	check_eq(face.act_face, "affectionate", "the act holds the resting face")
	face.climax()
	check_eq(_expressions.stares.back(), "true:0.00", "the climax closes the lids")
	check_eq(face.phase, FACE.Phase.CLIMAX, "the face enters the climax phase")
	face.afterglow(true)
	check_eq(_expressions.stares.back(), "true:0.95", "a rewarded close keeps the tighter lids")
	face.afterglow(false)
	check_eq(_expressions.stares.back(), "true:0.90", "an unrewarded close relaxes the lids")
	face.end_face()
	face.reset_act_face()
	check_eq(_expressions.stares.back(), "true:0.45", "a retarget re-applies the act's lids")
	check_eq(face.act_face, "", "the face reset holds no spoken face")


## The act's processed clock is the face's time source; the moved `ctx.face.clock` assertion.
func _check_clock() -> void:
	var face := _face()
	check(face.clock.is_valid(), "the face reads the act's processed clock")
	check_approx(face._now(), 12.5, "the face reads the act clock's value")
	var bare := FACE.new()
	check_approx(bare._now(), 0.0, "an unbound face clock reads as zero")


func _check_kiss_layer() -> void:
	var face := _face()
	face.kiss_face(1.0)
	check(_expressions.touches.has("affection"), "the kiss adds its smile source")
	check(_mouth.writes.has("pout=0.18"), "the kiss sets the pout shape")
	check(_mouth.writes.has("open_soft=0.03"), "the kiss sets the open mouth shape")
	var before := _expressions.releases.size()
	face.kiss_face(0.0)
	check(_expressions.releases.has("affection"), "the kiss releases its smile source at zero")
	check(_mouth.writes.has("pout=0.00"), "the kiss releases the pout shape at zero")
	check_eq(_expressions.releases.size(), before + 1, "the release runs once at zero")
	face.kiss_face(0.0)
	check_eq(_expressions.releases.size(), before + 1, "a second zero writes nothing")


func _check_mouth_hold() -> void:
	var face := _face()
	face.set_mouth_viseme("D")
	check_eq(_mouth.visemes, ["D"], "the act face holds the letter on her body face")
	_mouth.visemes.clear()
	face.hold_mouth()
	check_eq(_mouth.visemes, ["D"], "the act face re-asserts the held viseme")
	face.set_mouth_viseme("")
	check_eq(_mouth.clears, 1, "the empty letter releases the viseme through her body face")
	_mouth.visemes.clear()
	face.hold_mouth()
	check(_mouth.visemes.is_empty(), "a released act face holds no viseme")
	face.set_mouth_viseme("A")
	face.exit()
	check_eq(_mouth.clears, 2, "exit clears the held viseme")
	_mouth.visemes.clear()
	face.hold_mouth()
	check(_mouth.visemes.is_empty(), "an exited act face re-asserts nothing")


## A glance wears the game's affectionate face without the act's stare covering its eyes. A spoken
## line owns the expression; clearing the glance returns the act's own face and lids.
func _check_glance_face() -> void:
	_pose.pose = "standing"
	_pose.handle.family = "standing"
	_pose.handle.glance_face = 1.0
	var face := _face()
	face.enter()
	face.update(0.016)
	check(_expressions.dialogue_set.has("affectionate"),
		"the glance wears the affectionate face")
	check_eq(face.act_face, "affectionate", "the glance owns the affectionate face")
	check(face.act_eyes_released, "the glance releases the act's stare for the expression")
	var sets_before := _expressions.dialogue_set.size()
	_expressions.dialogue_face = "happy"
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), sets_before,
		"a spoken line keeps the glance from taking the face")
	check_eq(face.act_face, "", "the line takes the glance's face claim")
	_expressions.dialogue_face = ""
	_pose.handle.glance_face = 0.0
	face.update(0.016)
	check_eq(_expressions.dialogue_face, "", "the cleared glance leaves no spoken face")
	check(not face.act_eyes_released, "the cleared glance returns the act's lids")
	_pose.handle.glance_face = 1.0
	face.update(0.016)
	face.exit()
	check_eq(face.act_face, "", "exit drops the glance's affectionate face")
	check_eq(_expressions.dialogue_face, "", "exit clears the affectionate dialogue face")
	_pose.handle.glance_face = 0.0
	_pose.pose = "missionary"
	_pose.handle.family = "bed"


## The missionary act holds the game's affection face between beats; a spoken line and the
## climax and afterglow keep their own faces, and the other poses hold none.
func _check_pose_face() -> void:
	_pose.pose = "missionary"
	_pose.handle.family = "bed"
	var face := _face()
	var sets := _expressions.dialogue_set.size()
	face.enter()
	check_eq(_expressions.dialogue_set.size(), sets + 1, "the active act sets its resting face")
	check_eq(_expressions.dialogue_set.back(), "affectionate", "the resting face is the heart eyes")
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), sets + 1, "a held resting face is written once")
	# A spoken line owns the expression for its hold; the heart eyes return after it ends.
	_expressions.dialogue_face = "happy"
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), sets + 1, "a spoken line keeps the resting face off")
	_expressions.dialogue_face = ""
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), sets + 2, "the resting face returns after a line")
	check_eq(_expressions.dialogue_set.back(), "affectionate", "the returned face is the heart eyes")
	# A warning owns the act face for its hold; the heart eyes come back when it clears.
	check(face.set_act_face("annoyed", 3.0), "a warning takes the act face")
	face.update(0.016)
	check_eq(face.act_face, "annoyed", "the resting face does not overwrite the warning")
	_expressions.dialogue_face = ""
	face.update(0.016)
	check_eq(_expressions.dialogue_set.back(), "affectionate", "the heart eyes return after a warning")
	# The climax and the afterglow name their own faces.
	face.climax()
	face.act_beat("climax", BEAT.new())
	var climaxed := _expressions.dialogue_set.size()
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), climaxed, "the climax does not re-hold the heart eyes")
	face.afterglow(false)
	face.act_beat("afterglow", BEAT.new())
	var closed := _expressions.dialogue_set.size()
	face.update(0.016)
	check_eq(_expressions.dialogue_set.size(), closed, "the afterglow does not re-hold the heart eyes")
	# The active act restores it, and a pose change drops only this part's face.
	face.enter()
	check_eq(_expressions.dialogue_set.back(), "affectionate", "the active act restores the heart eyes")
	face.reset_act_face()
	check_eq(face.act_face, "affectionate", "a retarget keeps the resting face")
	# The glance and the resting face share a name; the glance release must not clear the resting
	# claim or the face would depend on a later re-hold.
	_pose.handle.glance_face = 1.0
	face.update(0.016)
	_pose.handle.glance_face = 0.0
	face.update(0.016)
	check_eq(face.act_face, "affectionate", "the glance release keeps the resting face")
	check_eq(_expressions.dialogue_face, "affectionate",
		"the resting face stays on the controller after the glance")
	_pose.pose = "bed_facesit"
	face.update(0.016)
	check_eq(face.act_face, "", "the internal face-sit drops the heart eyes")
	check_eq(_expressions.dialogue_face, "", "the face-sit drop clears the face it owned")
	_pose.pose = "missionary"
	face.update(0.016)
	check_eq(_expressions.dialogue_set.back(), "affectionate", "missionary restores the heart eyes")
	face.exit()
	# A standing act holds no resting face.
	_pose.pose = "standing"
	_pose.handle.family = "standing"
	face = _face()
	var standing := _expressions.dialogue_set.size()
	face.enter()
	check_eq(_expressions.dialogue_set.size(), standing, "a standing act sets no resting face")
	check_eq(face.act_face, "", "a standing act holds no face")
	face.exit()
	_pose.pose = "missionary"
	_pose.handle.family = "bed"


## A spoken line always wins; the act's own face applies only when it owns the expression.
func _check_line_face() -> void:
	var face := _face()
	_expressions.dialogue_face = "happy"
	check(not face.set_act_face("angry", 3.0), "a line-owned face refuses the act's face")
	check(not face.set_act_face("happy", 3.0), "a line that owns the expression keeps it")
	check_eq(face.act_face, "", "a refused face is not remembered")
	_expressions.dialogue_face = ""
	check(face.set_act_face("happy", 3.0), "an unowned face applies")
	check_eq(face.act_face, "happy", "the applied face is remembered")
	var clears := _expressions.clears
	face.end_face()
	check_eq(face.act_face, "", "the act's face is dropped")
	check_eq(_expressions.clears, clears + 1,
		"the act's face clears the controller's dialogue face")



## The bind is the retarget seam: it restarts the held face; a same-body refresh never reaches it.
func _check_bind() -> void:
	var face := _face()
	face.start_mood_face("", "relaxed", 0.0, false)
	check_not_null(face.mood_face, "the post-act face starts on the bound body")
	face.bind(BODY.new(_pony, MARE_ID, null), root)
	check_null(face.mood_face, "a bind drops the held face at the retarget seam")
	var other := FakePony.new()
	other.name = "FaceOther"
	root.add_child(other)
	face.bind(BODY.new(other, MARE_ID, null), root)
	check_null(face.mood_face, "a new-node bind drops the old body's held face")
	check(face.body.node() == other, "the bind re-points the face at the new body")
	var handle := BODY.new(_pony, MARE_ID, null)
	var retarget := FACE.new(handle, root, _kiss, _pose, Callable(self, "_clock"))
	retarget.start_mood_face("", "relaxed", 0.0, false)
	handle._bind(other, null)
	retarget.bind(handle, root)
	check_null(retarget.mood_face, "a retargeted handle drops the old body's held face")
	root.remove_child(other)
	other.free()
	face.end_mood_face()


## `exit` keeps the body and the host: Finish still runs the post-act face after the release.
func _check_post_act_face() -> void:
	var face := _face()
	face.enter()
	face.exit()
	check(face.body != null and face.body.node() == _pony, "exit retains the body")
	check_same(face.host, root, "exit retains the host")
	check_null(face.mood_face, "exit drops the held post-act face")
	face.start_mood_face("", "relaxed", 0.0, true)
	check_not_null(face.mood_face, "the post-act face lands after the part exited")
	check(face.warm_note, "a warm post-act face keeps its note")
	face.start_upset("annoyed")
	check_not_null(face.mood_face, "the refusal face lands after the part exited")
	check_eq(face.mood_face.face, "annoyed", "the refusal face is the mood's own")
	face.end_mood_face()


## The no-act fallback is the body's one-shot face: a debug preview or a witness reaction with
## no body session to call. It reads the same line-face table the body's face does.
func _check_world_react() -> void:
	_expressions.dialogue_face = ""
	var ends_before := _expressions.dialogue_end.size()
	check(BODY_FACE.react(_pony, "relaxed", 3.0), "the no-act fallback writes a one-shot face")
	check(_expressions.dialogue_set.has("relaxed"), "the fallback sets the game's line face")
	check_eq(_expressions.dialogue_end.size(), ends_before + 1, "the fallback holds the face once")
	_expressions.dialogue_face = "happy"
	check(not BODY_FACE.react(_pony, "angry", 3.0), "a line-owned face refuses the fallback")
	check(not BODY_FACE.react(null, "angry", 3.0), "an absent pony has no fallback")
	check(not BODY_FACE.react(_pony, "not_a_face", 3.0), "an unknown face is refused")
	_expressions.dialogue_face = ""


## The fixed step reads the body's kiss and ages the held face without a scene crash.
func _check_update() -> void:
	var face := _face()
	face.enter()
	_kiss.amount_value = 1.0
	face.update(0.016)
	check(_expressions.touches.has("affection"), "the bed kiss layer follows the kiss amount")
	_kiss.amount_value = 0.0
	face.update(0.016)
	check(_expressions.releases.has("affection"), "the kiss layer releases with the kiss")
	_pose.family_name = "standing"
	_pose.pose = "standing"
	face.update(0.016)
	check_eq(face.phase, FACE.Phase.ACTIVE, "a standing update keeps the active lids")
	var unbound := FACE.new(null, root, null, null, Callable())
	unbound.update(0.016)
	check_null(unbound.body, "an unbound face stays inert")
