extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's anatomy stage: node resolution at enter, the per-step phase, stroke and shot values,
## the opening target, the contact rules, throb levels, wink cadence, one climax per act and the
## command gates. Fake mare/player nodes record the purpose-neutral values they receive.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_anatomy_stage.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const POSE_TYPES := preload("res://mods/unfplap/poses/types.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
const FAKE_ANATOMY := preload("res://mods/unfplap/tests/support/fakes/fake_anatomy.gd")
const FAKE_POSE := preload("res://mods/unfplap/tests/support/fakes/fake_pose.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

const FakeMare := FAKE_ANATOMY.FakeMare
const FakeAnon := FAKE_ANATOMY.FakeAnon
const FakeAnatomy := FAKE_ANATOMY.FakeAnatomy
const Metered := FAKE_ANATOMY.Metered


## The stage's own case bag: the handles it is bound with, without the state machine.
class Fixture extends RefCounted:
	var camera: CAMERA = null
	var readiness: Metered = null
	var input: ACT_INPUT = null
	var pose: Variant = null
	var consent: Variant = null
	var mare: BODY = null
	var player: PLAYER_BODY = null
	var hud: Variant = null
	var anatomy_stage: Variant = null


## The fake nodes this suite creates; the stage never owns or frees the real roster's nodes.
var _owned: Array[Node] = []
var _oral_default := false


func before() -> void:
	_oral_default = C.anatomy_oral
	C._set_value("anatomy_oral", true)


## The pose part the anatomy command reaches: its live view id and the one request it records.
class FakePose extends FAKE_POSE.FakePose:
	var requests := 0
	var last_target := ""
	var last_consent := ""
	var reply := "ok"

	func request_pose(target_id: String, consent := "") -> POSE_TYPES.PoseResult:
		requests += 1
		last_target = target_id
		last_consent = consent
		return POSE_TYPES.PoseResult.make(reply, "refused")


## The consent part the command reads: one grant table, no stored config.
class FakeConsent extends CONSENT:
	var granted := {"anal": true, "oral": true}

	func _init() -> void:
		pass

	func allows(key: String) -> bool:
		return bool(granted.get(key, false))


## The HUD toast a refusal writes.
class StatusHud extends HUD:
	var toasts: Array[String] = []

	func _init() -> void:
		pass

	func anatomy_status(text: String, _seconds := 2.0) -> void:
		toasts.append(text)


func run() -> void:
	_check_enter()
	_check_step()
	_check_face_contact()
	_check_trim()
	_check_climax()
	_check_commands()
	_check_wink_cadence()
	_check_exit()
	_check_late_attach()
	_check_phases()
	if failures == 0:
		print("ACT_ANATOMY_STAGE_PASS")
	finish()


func teardown() -> void:
	C._set_value("anatomy_oral", _oral_default)
	for node: Node in _owned:
		if is_instance_valid(node):
			node.free()
	_owned.clear()


## Enter resolves both nodes through the locator and opens their act edges; either may be absent.
func _check_enter() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	check_eq(mare.begins, 1, "enter opens her act edge once")
	check_eq(anon.enters, 1, "enter opens his act edge once")
	check_eq(anon.resets, 1, "a new act clears the old pelvis handshake")
	check_same(stage.anon(), anon, "the stage exposes his live node")
	check_eq(mare.pose_frames.size(), 1, "the pose family reaches the placement")
	check_eq(str(mare.pose_frames[0][0]), "standing", "the standing family is passed through")
	stage.exit(true)
	check_eq(mare.ends, 1, "the exit closes her act edge once")
	check_eq(anon.exits, 1, "the exit closes his act edge once")
	check_null(stage.anon(), "the exit drops his node")
	check(stage.opening() == Vector3.ZERO, "the exit drops the opening")
	check(not stage.hole_ready() and not stage.oral_ready(), "the exit drops the targets")
	var empty := _stage(_context())
	check_null(empty.anon(), "a missing anatomy resolves no node")
	empty.exit(true)
	check_eq(empty.opening(), Vector3.ZERO, "a stage without anatomy still exits cleanly")


## One fixed step carries the phase, the stroke, the shot size and the purpose-neutral node values.
func _check_step() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var meter := ctx.readiness as Metered
	meter.live_depth = 0.4
	meter.live_penetration = 0.12
	var stage := _stage(ctx, mare, anon)
	stage.step(0.02, _view(), "Progress", false)
	check_eq(int(stage._stage.phase), STAGE.Phase.ACTIVE, "the stage carries the live phase")
	check_approx(stage._stage.depth, 0.4, "the stage carries the stroke depth")
	check_approx(stage._stage.penetration_m, 0.12, "the stage carries the penetration")
	check_approx(stage._stage.size_scale, ctx.camera.size_scale, "the stage carries the shot size")
	check_eq(mare.thrusts.size(), 1, "one step thrusts her once")
	var thrust: Array = mare.thrusts[0]
	check_eq(int(thrust[0]), MARE.Opening.VULVA, "the body contact selects the vulva")
	check_approx(float(thrust[1]), 0.4, "the thrust carries the depth")
	check_approx(float(thrust[2]), anon.girth, "the thrust carries his live girth")
	check_eq(mare.params.size(), 1, "the shaft mask is published once")
	var params: Array = mare.params[0]
	check((params[0] as Vector3).is_equal_approx(anon.root), "the mask pivot is his root")
	check((params[1] as Vector3).is_equal_approx(Vector3.BACK), "the mask axis is base to tip")
	check_approx(float(params[2]), 0.2, "the mask carries the visible length")
	check_eq(params[3], anon.radii, "the mask carries his radii")
	check_eq(anon.tracks.size(), 1, "one step tracks his part once")
	var track: Array = anon.tracks[0]
	check((track[0] as Vector3).is_equal_approx(mare.point_now), "the track targets her opening")
	check((track[1] as Vector3).is_equal_approx(mare.axis_now), "the track carries her axis")
	check_approx(float(track[2]), 0.12, "the track carries the penetration")
	check_approx(float(track[3]), 0.02, "the track carries the fixed step")
	check_eq(anon.aims.size(), 1, "one step aims his part once")
	var aim: Array = anon.aims[0]
	check((aim[0] as Vector3).is_equal_approx(mare.axis_now), "the aim normal is her axis")
	check((aim[1] as Vector3).is_equal_approx(mare.point_now), "the aim opening is her point")
	check_eq(anon.throbs, [1.0], "an active contact uses the configured throb")
	check(stage.opening().is_equal_approx(mare.point_now), "the opening reaches the owners")
	check(stage.hole_ready(), "the hole reads ready while the act may target it")
	check(stage.oral_ready(), "the mouth reads ready while the standing pose allows it")

	# The cowgirl's cock angle reaches the part; every other body contact keeps the aim neutral.
	var cowgirl_view := _view()
	cowgirl_view.contact = {"trims": "cowgirl"}
	var pitch_before := C.cowgirl_cock_pitch_deg
	C._set_value("cowgirl_cock_pitch_deg", 12.0)
	stage.pose(cowgirl_view)
	stage.step(0.02, cowgirl_view, "Progress", false)
	var cowgirl_aim: Array = anon.aims[anon.aims.size() - 1]
	check_approx(float(cowgirl_aim[2]), 12.0, "the cowgirl passes the cock angle")
	cowgirl_view.contact = {"trims": "missionary"}
	stage.pose(cowgirl_view)
	stage.step(0.02, cowgirl_view, "Progress", false)
	var body_aim: Array = anon.aims[anon.aims.size() - 1]
	check_approx(float(body_aim[2]), 0.0, "a non-cowgirl body contact keeps the aim neutral")
	C._set_value("cowgirl_cock_pitch_deg", pitch_before)

	# The afterglow keeps the part at the entrance with no thrust, no mask and no beat.
	var cleared := mare.clears
	stage.step(0.02, _view(), "Afterglow", false)
	check_eq(int(stage._stage.phase), STAGE.Phase.AFTERGLOW, "the afterglow phase reaches the stage")
	var last: Array = mare.thrusts[mare.thrusts.size() - 1]
	check_eq(int(last[0]), MARE.Opening.NONE, "the afterglow relaxes the shell")
	check_eq(mare.clears, cleared + 1, "the afterglow clears the shaft mask")
	check_approx(float((anon.tracks[anon.tracks.size() - 1] as Array)[2]), 0.0,
		"the afterglow rests the part at her entrance")
	check_eq(anon.throbs[anon.throbs.size() - 1], 0.0, "the afterglow silences the beat")
	check_eq(mare.winks.size(), 0, "the afterglow runs no stage wink")

	# A hidden part relaxes the shell and writes no track; a missing opening writes the sentinel.
	anon.showing_now = false
	stage.step(0.02, _view(), "Progress", false)
	last = mare.thrusts[mare.thrusts.size() - 1]
	check_eq(int(last[0]), MARE.Opening.NONE, "a hidden part relaxes the shell")
	check_eq(anon.throbs[anon.throbs.size() - 1], 0.0, "a hidden part has no beat")
	anon.showing_now = true
	mare.point_now = Vector3.INF
	stage.step(0.02, _view(), "Progress", false)
	check_eq(stage.opening(), Vector3.ZERO, "a missing opening writes the zero sentinel")


## The spec's contact trim reaches the mare with the family, so a sitting pose does not get the
## lying vulva trim.
func _check_trim() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var stage := _stage(_context(), mare, anon)
	var view := _view("bed", "bed", "face")
	view.contact = {"trims": "sitting"}
	stage.step(0.02, view, "Progress", false)
	var last: Array = mare.pose_frames[mare.pose_frames.size() - 1]
	check_eq(str(last[0]), "bed", "the sitting pose keeps the bed family")
	check_eq(str(last[2]), "sitting", "the sitting trim reaches the placement")


## Face contact parks the part once and keeps the shell neutral; the first opening frame restores
## it. Mouth contact keeps the part showing but relaxes the shell.
func _check_face_contact() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	var face := _view("bed", "bed", "face")
	face.contact_target = Vector3(0.4, 0.5, 0.6)
	stage.step(0.02, face, "Progress", false)
	check_eq(anon.exits, 1, "the first face frame parks the part once")
	check_eq(anon.enters, 1, "the face contact does not re-enter a parked part")
	check_eq(anon.tracks.size(), 0, "the face contact never tracks the part")
	check_eq(anon.aims.size(), 0, "the face contact writes no aim")
	check_eq(anon.throbs, [0.0], "the face contact silences the beat")
	check_eq(int((mare.thrusts[0] as Array)[0]), MARE.Opening.NONE,
		"the face contact relaxes the shell")
	check(stage.opening().is_equal_approx(mare.anus_now),
		"the face contact targets her anus instead of the vulva opening")
	check(stage.debug_targets_anus(), "the face contact reports the anus target to debug")
	check(stage.vulva_point().is_equal_approx(mare.vulva_now),
		"the face contact publishes her vulva point")
	check(stage.anus_point().is_equal_approx(mare.anus_now),
		"the face contact publishes her anus target")
	check(stage.anus_axis().is_equal_approx(mare.axis_now),
		"the face contact publishes the opening axis")
	stage.step(0.02, face, "Progress", false)
	check_eq(anon.exits, 1, "a second face frame does not park the part again")
	var cleared := mare.clears
	stage.step(0.02, _view("bed", "bed"), "Progress", false)
	check_eq(anon.enters, 2, "the first opening frame restores the part once")
	check_eq(mare.clears, cleared, "the opening frame does not clear the mask it published")
	check_eq(anon.tracks.size(), 1, "the opening contact resumes the track")
	check_eq(anon.throbs[anon.throbs.size() - 1], 1.0, "the opening contact resumes the beat")

	# The mouth target: his part stays showing at the pose's mouth point and the shell relaxes.
	var mouth_ctx := _context()
	var mouth_mare := FakeMare.new()
	var mouth_anon := FakeAnon.new()
	var mouth_stage := _stage(mouth_ctx, mouth_mare, mouth_anon)
	mouth_stage.step(0.02, _view(), "Progress", false)
	var mouth := _view("standing", "standing", "mouth")
	mouth.contact_target = Vector3(0.3, 0.9, 1.1)
	mouth_stage.pose(mouth)
	check_eq(mouth_stage._target, STAGE.Target.MOUTH, "the mouth contact selects the mouth target")
	mouth_stage.step(0.02, mouth, "Progress", false)
	check_eq(int((mouth_mare.thrusts[mouth_mare.thrusts.size() - 1] as Array)[0]),
		MARE.Opening.NONE, "the mouth contact relaxes the shell")
	check_eq(mouth_anon.exits, 0, "the mouth contact keeps the part showing")
	var track: Array = mouth_anon.tracks[mouth_anon.tracks.size() - 1]
	check((track[0] as Vector3).is_equal_approx(mouth.contact_target),
		"the mouth anchor is the pose's own point")
	check((track[1] as Vector3).is_zero_approx(), "the mouth anchor drops her rear axis")
	var aim: Array = mouth_anon.aims[mouth_anon.aims.size() - 1]
	check((aim[0] as Vector3).is_zero_approx(), "the mouth anchor uses the auto aim")
	check_eq(mouth_anon.throbs[mouth_anon.throbs.size() - 1], 1.0,
		"an active mouth contact keeps the beat")


## Her climax fires once per act, across a node re-entry: a resume in CLIMAX must not fire twice.
func _check_climax() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	stage.step(0.02, _view(), "Progress", true)
	check_eq(mare.winks.size(), 1, "one act arms one climax pulse train")
	check_eq(mare.winks[0], STAGE.CLIMAX_BEATS, "the climax pulse is the act's beat count")
	check_eq(mare.fluids.size(), 1, "one act fires one fluid event")
	check((mare.fluids[0][0] as Vector3).is_equal_approx(mare.point_now),
		"the fluid leaves the live opening")
	check((mare.fluids[0][1] as Vector3).is_equal_approx(mare.axis_now),
		"the fluid follows the opening axis")
	check_eq(anon.throbs[anon.throbs.size() - 1], 1.5, "the climax moment hardens the beat")
	stage.step(0.02, _view(), "Progress", true)
	check_eq(mare.winks.size(), 1, "a second climax frame arms no second pulse")
	check_eq(mare.fluids.size(), 1, "a second climax frame fires no second fluid")
	stage.exit(false)

	var resumed_mare := FakeMare.new()
	var resumed_anon := FakeAnon.new()
	_owned.append(resumed_mare)
	_owned.append(resumed_anon)
	(stage._anatomy as FakeAnatomy).mare_value = resumed_mare
	(stage._anatomy as FakeAnatomy).player_value = resumed_anon
	stage.enter("standing")
	stage.step(0.02, _view(), "Progress", true)
	check_empty(resumed_mare.winks, "a resumed act gets no second climax")
	check_eq(resumed_anon.throbs[resumed_anon.throbs.size() - 1], 1.5,
		"the resumed act still reports the climax throb")


## V toggles the opening after her consent and N requests the standing oral edge while the stage
## allows it; a refusal leaves the pose and names her answer.
func _check_commands() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	stage.step(0.02, _view(), "Progress", false)
	check(ctx.input.request_command(ACT_COMMANDS.HOLE), "the hole command is queued")
	stage.command("Progress", false)
	check_eq(stage._target, STAGE.Target.ANUS, "V turns the stage to the anus")
	stage.command("Progress", false)
	check_eq(stage._target, STAGE.Target.ANUS, "a command is consumed once")
	ctx.input.request_command(ACT_COMMANDS.HOLE)
	stage.command("Progress", false)
	check_eq(stage._target, STAGE.Target.VULVA, "V turns the stage back")
	ctx.input.request_command(ACT_COMMANDS.HOLE)
	stage.command("Progress", false)
	stage.step(0.02, _view(), "Progress", false)
	check_eq(int((mare.thrusts[mare.thrusts.size() - 1] as Array)[0]), MARE.Opening.ANUS,
		"the anus target reaches the shell on the next step")

	var pose := ctx.pose as FakePose
	stage._target = STAGE.Target.VULVA
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.requests, 1, "N asks the pose part once")
	check_eq(pose.last_target, CATALOG.STANDING_ORAL, "N requests the standing oral edge")
	check_eq(pose.last_consent, "oral", "her oral consent travels with the request")
	check_eq(stage._target, STAGE.Target.MOUTH, "N targets the mouth")
	check_eq(str(stage._view.contact_kind), "body",
		"the mouth target leaves the live contact alone")
	pose.handle.id = CATALOG.STANDING_ORAL
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.last_target, CATALOG.STANDING, "N returns from the oral edge")
	check_eq(pose.last_consent, "", "the return edge needs no consent")
	pose.handle.id = CATALOG.STANDING
	stage.pose(_view())
	check_eq(stage._target, STAGE.Target.VULVA, "leaving the mouth contact clears the target")

	var closed := _view("standing", "standing", "face")
	stage.pose(closed)
	check(not stage.can_target_mouth(), "a face contact blocks the oral gate")
	var closed_requests := pose.requests
	ctx.input.request_command(ACT_COMMANDS.ORAL)
	stage.command("Progress", false)
	check_eq(pose.requests, closed_requests, "a closed oral gate leaves the pose alone")

	var refused := _context()
	var refused_hud := StatusHud.new()
	refused.hud = refused_hud
	var refused_mare := FakeMare.new()
	var refused_stage := _stage(refused, refused_mare, FakeAnon.new())
	refused_stage.step(0.02, _view(), "Progress", false)
	(refused.consent as FakeConsent).granted["oral"] = false
	refused.input.request_command(ACT_COMMANDS.ORAL)
	refused_stage.command("Progress", false)
	check_eq((refused.pose as FakePose).requests, 0, "her oral refusal asks for no pose")
	check_eq(refused_stage._target, STAGE.Target.VULVA, "her oral refusal leaves the target")
	check(refused_hud.toasts.has(_refusal(refused)), "her oral refusal is shown")
	var refused_again := _context()
	var again_hud := StatusHud.new()
	refused_again.hud = again_hud
	var again_mare := FakeMare.new()
	var again_stage := _stage(refused_again, again_mare, FakeAnon.new())
	again_stage.step(0.02, _view(), "Progress", false)
	(refused_again.consent as FakeConsent).granted["anal"] = false
	refused_again.input.request_command(ACT_COMMANDS.HOLE)
	again_stage.command("Progress", false)
	check_eq(again_stage._target, STAGE.Target.VULVA, "her anal refusal leaves the opening")
	check(again_hud.toasts.has(_refusal(refused_again)), "her anal refusal is shown")
	(refused_again.consent as FakeConsent).granted["anal"] = true
	refused_again.input.request_command(ACT_COMMANDS.HOLE)
	again_stage.command("Progress", false)
	check_eq(again_stage._target, STAGE.Target.ANUS, "her anal consent opens the anus")
	refused_hud.free()
	again_hud.free()

	var dry := _context()
	var dry_stage := _stage(dry)
	dry.input.request_command(ACT_COMMANDS.HOLE)
	dry_stage.command("Progress", false)
	check_empty(dry.input.take_command(), "a command without an anatomy is consumed")
	check_eq(dry_stage._target, STAGE.Target.VULVA, "a hole command without an anatomy changes nothing")
	dry.input.request_command(ACT_COMMANDS.ORAL)
	dry_stage.command("Progress", false)
	check_eq((dry.pose as FakePose).requests, 1,
		"the oral edge still runs with the anatomy absent")
	check_eq(dry_stage._target, STAGE.Target.MOUTH, "the oral target survives an absent shell")


## The stage owns the wink schedule: touching winks softly, a pulled-out climax winks faster, a
## deep stroke, the anus and the mouth run no stage wink.
func _check_wink_cadence() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	anon.tip_now = mare.point_now
	stage.step(0.02, _view(), "Progress", false)
	check_eq(int(stage._act_wink_mode), 1, "her lips touching the tip select the touch cadence")
	stage.step(7.0, _view(), "Progress", false)
	check_eq(mare.winks.size(), 1, "a touch interval fires one stage wink")
	check_eq(mare.winks[0], 1, "the touch cadence arms one beat")
	anon.tip_now = Vector3.INF
	stage.step(0.02, _view(), "Progress", false)
	check_eq(int(stage._act_wink_mode), 0, "a parted tip stops the touch cadence")
	var before := mare.winks.size()
	stage.step(7.0, _view(), "Progress", false)
	check_eq(mare.winks.size(), before, "a parted pre-climax tip winks on no schedule")

	stage._climax_fired = true
	stage.step(0.02, _view(), "Progress", false)
	check_eq(int(stage._act_wink_mode), 2, "a pulled-out post-climax shaft selects the fast cadence")
	stage.step(2.0, _view(), "Progress", false)
	check_eq(mare.winks.size(), before + 1, "a fast interval fires one stage wink")

	stage._act_wink_mode = 0
	var deep_ctx := _context()
	(deep_ctx.readiness as Metered).live_depth = 0.6
	var deep_mare := FakeMare.new()
	var deep_stage := _stage(deep_ctx, deep_mare, FakeAnon.new())
	deep_stage.step(0.02, _view(), "Progress", false)
	check_eq(int(deep_stage._act_wink_mode), 0, "a deep stroke winks on no schedule")
	var deep := deep_mare.winks.size()
	deep_stage.step(7.0, _view(), "Progress", false)
	check_eq(deep_mare.winks.size(), deep, "a deep stroke never reaches a wink interval")
	deep_stage._target = STAGE.Target.ANUS
	deep_stage.step(0.02, _view(), "Progress", false)
	deep_stage.step(7.0, _view(), "Progress", false)
	check_eq(deep_mare.winks.size(), deep, "the anus target runs no stage wink")

	# The face-sit has its own strong wink every three to five seconds.
	var face_mare := FakeMare.new()
	var face_stage := _stage(_context(), face_mare, FakeAnon.new())
	var face := _view("bed", "bed", "face")
	face_stage.step(0.02, face, "Progress", false)
	check_eq(int(face_stage._act_wink_mode), 3, "the face contact selects the face wink cadence")
	check(face_stage._act_wink_next >= STAGE.FACE_WINK_MIN_S - 0.02 \
		and face_stage._act_wink_next <= STAGE.FACE_WINK_MAX_S,
		"the first face wink waits three to five seconds")
	check_empty(face_mare.winks, "no face wink fires before the first interval")
	face_stage.step(STAGE.FACE_WINK_MAX_S, face, "Progress", false)
	check_eq(face_mare.winks.size(), 1, "the face contact fires a wink")
	if face_mare.winks.size() == 1:
		check(face_mare.winks[0] >= STAGE.FACE_WINK_BEATS_MIN \
			and face_mare.winks[0] <= STAGE.FACE_WINK_BEATS_MAX,
			"the face wink is a single or double beat")
	check(face_stage._act_wink_next >= STAGE.FACE_WINK_MIN_S \
		and face_stage._act_wink_next <= STAGE.FACE_WINK_MAX_S,
		"the next face wink waits three to five seconds")
	face_stage.step(STAGE.FACE_WINK_MAX_S, face, "Progress", false)
	check_eq(face_mare.winks.size(), 2, "the face contact repeats its wink")


## The part never ends the nodes itself and drops the body handles only on the release route.
func _check_exit() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	stage.exit(false)
	check_eq(mare.ends, 1, "the suspend exit ends her edge once")
	check_eq(anon.exits, 1, "the suspend exit ends his edge once")
	check_not_null(stage._body, "the suspend exit keeps the act's body handle")
	check(stage._climax_fired == false, "a fresh act has not climaxed")
	stage.enter("standing")
	stage.step(0.02, _view(), "Progress", true)
	stage.exit(false)
	check(stage._climax_fired, "the suspend exit keeps the per-act climax flag")
	stage.exit(true)
	check_null(stage._body, "the release route drops the act's body handle")
	check(not stage._climax_fired, "the release route clears the per-act climax flag")


## A replaced body's anatomy node can reach the roster after the act's swap grace. The stage binds
## it on its slow re-ask without resetting the act's phase, climax or wink state.
func _check_late_attach() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var anatomy := FakeAnatomy.new()
	_owned.append(anatomy)
	_owned.append(mare)
	_owned.append(anon)
	var stage := STAGE.new()
	_bind(stage, ctx)
	stage.bind_anatomy(anatomy)
	ctx.anatomy_stage = stage
	stage.enter("standing")
	check_null(stage._mare, "an absent replacement node enters unresolved")
	check_null(stage._anon, "an absent replacement part enters unresolved")
	stage.step(0.02, _view(), "Progress", true)
	check(stage._climax_fired, "the act fires its climax without the late node")
	check_eq(int(stage._stage.phase), STAGE.Phase.CLIMAX, "the act holds its climax phase")
	anatomy.mare_value = mare
	anatomy.player_value = anon
	stage.step(0.02, _view(), "Progress", true)
	check_null(stage._mare, "the late lookup waits for its cadence")
	stage.step(0.5, _view(), "Progress", true)
	check_same(stage._mare, mare, "the late tick binds her node")
	check_same(stage._anon, anon, "the late tick binds his node")
	check_eq(mare.begins, 1, "the late bind opens her act edge once")
	check_eq(anon.enters, 1, "the late bind opens his act edge once")
	check_eq(anon.resets, 1, "the late bind clears the stale pelvis once")
	check_eq(mare.pose_frames.size(), 1, "the late bind sets the pose frame once")
	check_eq(str(mare.pose_frames[0][0]), "standing", "the late bind passes the live family")
	check_null(mare.pose_frames[0][1], "a standing act passes no bed frame")
	check(stage._climax_fired, "the late bind keeps the act's climax flag")
	check_eq(mare.winks.size(), 0, "the late bind fires no second climax pulse")
	check_eq(mare.fluids.size(), 0, "the late bind fires no second fluid")
	stage.step(0.02, _view(), "Progress", true)
	stage.step(0.5, _view(), "Progress", true)
	check_eq(mare.begins, 1, "a bound mare is never begun twice")
	check_eq(anon.enters, 1, "a bound part is never entered twice")
	check_eq(anon.resets, 1, "a bound part's pelvis is never reset twice")
	stage.exit(true)


## The act's state names and climax phase map onto the stage's own phase values.
func _check_phases() -> void:
	check_eq(STAGE.phase_of("Start"), STAGE.Phase.POSING_IN, "the entrance maps")
	check_eq(STAGE.phase_of("Progress"), STAGE.Phase.ACTIVE, "the live act maps")
	check_eq(STAGE.phase_of("Progress", true), STAGE.Phase.CLIMAX, "the climax maps")
	check_eq(STAGE.phase_of("Afterglow"), STAGE.Phase.AFTERGLOW, "the afterglow maps")
	check_eq(STAGE.phase_of("Finish(COMPLETED)"), STAGE.Phase.RESTORE, "the restore maps")
	check_eq(STAGE.phase_of("IDLE"), STAGE.Phase.POSING_IN, "an unknown name is the entrance")


## The one refusal line a command writes, named by the body the stage was bound with.
func _refusal(ctx: Fixture) -> String:
	return "%s is not into that" % ctx.mare.display_name()


func _context() -> Fixture:
	var ctx := Fixture.new()
	ctx.camera = CAMERA.new(null, null)
	ctx.readiness = Metered.new()
	ctx.input = ACT_INPUT.new()
	ctx.input.bind()
	var pose := FakePose.new()
	pose.handle.id = CATALOG.STANDING
	ctx.pose = pose
	ctx.consent = FakeConsent.new()
	# The stage resolves its anatomy nodes through the stable body handles.
	var body := Node3D.new()
	body.name = "StagePony"
	root.add_child(body)
	_owned.append(body)
	ctx.mare = BODY.new(body, "stage_mare", null)
	ctx.player = PLAYER_BODY.new()
	return ctx


## The typed handles the Act binds once the body parts exist.
func _bind(stage: STAGE, ctx: Fixture) -> void:
	stage.bind_act(ctx.mare, ctx.player, ctx.pose, ctx.readiness, ctx.camera, ctx.input,
		ctx.consent, ctx.hud)


func _stage(ctx: Fixture, mare: FakeMare = null, anon: FakeAnon = null) -> STAGE:
	var anatomy := FakeAnatomy.new()
	anatomy.mare_value = mare
	anatomy.player_value = anon
	_owned.append(anatomy)
	if mare != null:
		_owned.append(mare)
	if anon != null:
		_owned.append(anon)
	var stage := STAGE.new()
	_bind(stage, ctx)
	stage.bind_anatomy(anatomy)
	ctx.anatomy_stage = stage
	stage.enter("standing")
	return stage


func _view(family := "standing", frame := "standing", contact := "body") -> STAGE.PoseView:
	var view := STAGE.PoseView.new()
	view.family = family
	view.frame = frame
	view.contact_kind = contact
	view.contact_target = Vector3(0.5, 0.0, 0.25)
	return view
