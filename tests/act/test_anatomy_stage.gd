extends "res://mods/unfplap/tests/support/suite.gd"
## The Act's anatomy stage: node resolution at enter, the per-step phase, stroke and shot values,
## the opening target, the contact rules, throb levels, wink cadence, one climax per act and the
## command gates. Fake mare/player nodes record the purpose-neutral values they receive.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/act/test_anatomy_stage.gd

const STAGE := preload("res://mods/unfplap/act/anatomy_stage.gd")
const T := preload("res://mods/unfplap/act/types.gd")
const POSE_TYPES := preload("res://mods/unfplap/act/pose/types.gd")
const ANATOMY_CORE := preload("res://mods/unfplap/anatomy/core.gd")
const MARE := preload("res://mods/unfplap/anatomy/mare/node.gd")
const ANON := preload("res://mods/unfplap/anatomy/anon/node.gd")
const BODY := preload("res://mods/unfplap/body/body.gd")
const PLAYER_BODY := preload("res://mods/unfplap/body/player_body.gd")
const READINESS := preload("res://mods/unfplap/act/readiness/part.gd")
const CAMERA := preload("res://mods/unfplap/act/camera/camera.gd")
const ACT_INPUT := preload("res://mods/unfplap/act/input.gd")
const POSE_VIEW := preload("res://mods/unfplap/shared/pose_view.gd")
const ACT_COMMANDS := preload("res://mods/unfplap/shared/act_commands.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")
const CONSENT := preload("res://mods/unfplap/act/consent.gd")
const HUD := preload("res://mods/unfplap/hud/api.gd")
static var C := preload("res://mods/unfplap/config/api.gd").CFG

## The fake nodes this suite creates; the stage never owns or frees the real roster's nodes.
var _owned: Array[Node] = []
var _oral_default := false


func before() -> void:
	_oral_default = C.anatomy_oral
	C._set_value("anatomy_oral", true)


## Her live node as the stage sees it: every act verb is recorded, never built.
class FakeMare extends MARE:
	var begins := 0
	var ends := 0
	var thrusts: Array = []
	var params: Array = []
	var clears := 0
	var points: Array[Vector3] = []
	var axes: Array[Vector3] = []
	var winks: Array[int] = []
	var fluids: Array = []
	var reacts := 0
	var pose_frames: Array = []
	var point_now := Vector3(1.0, 2.0, 3.0)
	var axis_now := Vector3(0.0, 0.0, 1.0)

	func _init() -> void:
		pass

	func begin_act() -> void:
		begins += 1

	func end_act() -> void:
		ends += 1

	func thrust(opening: Opening, depth: float, penetration_m: float,
			shaft_radius: float) -> void:
		thrusts.append([opening, depth, penetration_m, shaft_radius])

	func set_penetration_params(pivot: Vector3, axis: Vector3, length: float,
			radii: PackedFloat32Array) -> void:
		params.append([pivot, axis, length, radii])

	func clear_penetration_params() -> void:
		clears += 1

	func opening_point() -> Vector3:
		return point_now

	func opening_axis() -> Vector3:
		return axis_now

	func wink(beats: int) -> void:
		winks.append(beats)

	func fluid_burst(point: Vector3, direction: Vector3) -> void:
		fluids.append([point, direction])

	func react() -> void:
		reacts += 1

	func set_pose_frame(family: String, bed_frame: Variant = null) -> void:
		pose_frames.append([family, bed_frame])


## His live node: the part's own reads and the aim/track/throb writes are recorded.
class FakeAnon extends ANON:
	var enters := 0
	var exits := 0
	var resets := 0
	var showing_now := true
	var root := Vector3(0.0, 0.0, 0.0)
	var tip := Vector3(0.0, 0.0, 0.2)
	var tip_now := Vector3(0.0, 0.0, 0.2)
	var radii := PackedFloat32Array([0.03, 0.03])
	var girth := 0.03
	var tracks: Array = []
	var aims: Array = []
	var beds: Array[bool] = []
	var throbs: Array[float] = []

	func _init() -> void:
		pass

	func enter_act() -> void:
		enters += 1

	func exit_act() -> void:
		exits += 1

	func reset_pelvis() -> void:
		resets += 1

	func showing() -> bool:
		return showing_now

	func root_now() -> Vector3:
		return root

	func tip_world() -> Vector3:
		return tip

	func tip_center() -> Vector3:
		return tip_now

	func shaft_radii() -> PackedFloat32Array:
		return radii

	func girth_at(_point: Vector3) -> float:
		return girth

	func track(target: Vector3, rear: Vector3, penetration_m: float, delta: float) -> void:
		tracks.append([target, rear, penetration_m, delta])

	func set_aim(normal: Vector3, opening: Vector3, pitch := 0.0) -> void:
		aims.append([normal, opening, pitch])

	func set_bed_pose(bed: bool) -> void:
		beds.append(bed)

	func set_throb(scale: float) -> void:
		throbs.append(scale)


## The anatomy locator the stage resolves through; returns the fixture's fakes.
class FakeCore extends ANATOMY_CORE:
	var mare_value: MARE = null
	var player_value: ANON = null

	func mare(_body: BODY) -> MARE:
		return mare_value

	func player(_player: PLAYER_BODY) -> ANON:
		return player_value


## The meter values the stage copies into its own frame record.
class Metered extends READINESS:
	var live_depth := 0.0
	var live_penetration := 0.0

	func _init() -> void:
		pass

	func depth() -> float:
		return live_depth

	func penetration_m() -> float:
		return live_penetration


## The pose part the anatomy command reaches: its live view id and the one request it records.
class FakePose extends POSE_TYPES.Pose:
	var handle := POSE_VIEW.new()
	var requests := 0
	var last_target := ""
	var last_consent := ""
	var reply := "ok"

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

	func view() -> POSE_VIEW:
		return handle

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

	func rebind_contacts(_view: POSE_VIEW) -> void:
		pass

	func family() -> String:
		return ""

	func pose_id() -> String:
		return ""

	func bind_ctx(_ctx: T.Context) -> void:
		pass

	func tail() -> POSE_TYPES.PoseTail:
		return null

	func act_body() -> POSE_TYPES.PoseActBody:
		return null

	func readiness() -> POSE_TYPES.PoseReadiness:
		return null

	func diagnostics() -> POSE_TYPES.PoseDiagnostics:
		return null

	func request_pose(target_id: String, consent := "") -> POSE_TYPES.PoseResult:
		requests += 1
		last_target = target_id
		last_consent = consent
		return POSE_TYPES.PoseResult.make(reply, "refused")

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
	_check_climax()
	_check_commands()
	_check_wink_cadence()
	_check_exit()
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
	check_approx(float(thrust[2]), 0.12, "the thrust carries the penetration")
	check_approx(float(thrust[3]), anon.girth, "the thrust carries his live girth")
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
	check_eq(anon.beds, [false], "a standing pose clears the bed pose")
	check_eq(anon.throbs, [1.0], "an active contact uses the configured throb")
	check(stage.opening().is_equal_approx(mare.point_now), "the opening reaches the owners")
	check(stage.hole_ready(), "the hole reads ready while the act may target it")
	check(stage.oral_ready(), "the mouth reads ready while the standing pose allows it")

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

	var bed := FakeMare.new()
	var bed_anon := FakeAnon.new()
	var bed_ctx := _context()
	var bed_stage := _stage(bed_ctx, bed, bed_anon)
	bed_stage.step(0.02, _view("bed", "bed"), "Progress", false)
	check_eq(bed_anon.beds, [true], "the bed frame asks for the bed part pose")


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
	check_eq(anon.beds.size(), 0, "the face contact writes no bed pose")
	check_eq(anon.throbs, [0.0], "the face contact silences the beat")
	check_eq(int((mare.thrusts[0] as Array)[0]), MARE.Opening.NONE,
		"the face contact relaxes the shell")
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
	(stage._anatomy as FakeCore).mare_value = resumed_mare
	(stage._anatomy as FakeCore).player_value = resumed_anon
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
	check(refused_hud.toasts.has("the pony is not into that"), "her oral refusal is shown")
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
	check(again_hud.toasts.has("the pony is not into that"), "her anal refusal is shown")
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


## The part never ends the nodes itself and drops the context only on the release route.
func _check_exit() -> void:
	var mare := FakeMare.new()
	var anon := FakeAnon.new()
	var ctx := _context()
	var stage := _stage(ctx, mare, anon)
	stage.exit(false)
	check_eq(mare.ends, 1, "the suspend exit ends her edge once")
	check_eq(anon.exits, 1, "the suspend exit ends his edge once")
	check_not_null(stage._ctx(), "the suspend exit keeps the act context")
	check(stage._climax_fired == false, "a fresh act has not climaxed")
	stage.enter("standing")
	stage.step(0.02, _view(), "Progress", true)
	stage.exit(false)
	check(stage._climax_fired, "the suspend exit keeps the per-act climax flag")
	stage.exit(true)
	check_null(stage._ctx(), "the release route drops the act context")
	check(not stage._climax_fired, "the release route clears the per-act climax flag")


## The act's state names and climax phase map onto the stage's own phase values.
func _check_phases() -> void:
	check_eq(STAGE.phase_of("Start"), STAGE.Phase.POSING_IN, "the entrance maps")
	check_eq(STAGE.phase_of("Progress"), STAGE.Phase.ACTIVE, "the live act maps")
	check_eq(STAGE.phase_of("Progress", true), STAGE.Phase.CLIMAX, "the climax maps")
	check_eq(STAGE.phase_of("Afterglow"), STAGE.Phase.AFTERGLOW, "the afterglow maps")
	check_eq(STAGE.phase_of("Finish(COMPLETED)"), STAGE.Phase.RESTORE, "the restore maps")
	check_eq(STAGE.phase_of("IDLE"), STAGE.Phase.POSING_IN, "an unknown name is the entrance")


func _context() -> T.Context:
	var ctx := T.Context.new()
	ctx.camera = CAMERA.new(null, null)
	ctx.readiness = Metered.new()
	ctx.input = ACT_INPUT.new()
	ctx.input.bind()
	var pose := FakePose.new()
	pose.handle.id = CATALOG.STANDING
	ctx.pose = pose
	ctx.consent = FakeConsent.new()
	return ctx


func _stage(ctx: T.Context, mare: MARE = null, anon: ANON = null) -> STAGE:
	var core := FakeCore.new()
	core.mare_value = mare
	core.player_value = anon
	_owned.append(core)
	if mare != null:
		_owned.append(mare)
	if anon != null:
		_owned.append(anon)
	var stage := STAGE.new()
	stage.bind(ctx)
	stage.bind_anatomy(core)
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
