extends RefCounted
## Private typed records and pure caress math for the hands package.

const SELF := preload("res://mods/unfplap/act/hands/model.gd")

## A hand side; NONE is the smack hand's "no preference" sentinel.
enum Side { NONE, LEFT, RIGHT }

const CARESS_SPEED_RAD_S := 3.6
## A caress is one continuous action, not a per-frame sample: five seconds of contact count as
## one liked or disliked touch.
const CARESS_TOUCH_SECONDS := 5.0
const CARESS_ORAL_BLEND_S := 0.35
## The caress smooths its contact snap and clamps the palm normal; a smack writes zero for its
## exact strike, so the values live in the context rather than in the caress.
const CONTACT_SMOOTH_S := 24.0
const PALM_NORMAL_DEG_S := 120.0
## Per-preset caress-point offsets in metres, before the body scale reaches the oval radius only.
const CARESS_PROFILES := {
	"canon": {"up": 0.08, "back": 0.06, "out": 0.0},
	"mounting": {"up": 0.16, "back": 0.08, "out": 0.02},
	"same height": {"up": 0.18, "back": 0.09, "out": 0.03},
	"hoers": {"up": 0.20, "back": 0.10, "out": 0.04},
}


## One body preset's caress-point offsets in metres.
class CaressProfile extends RefCounted:
	var up := 0.0
	var back := 0.0
	var out := 0.0

	func _init(up_m := 0.0, back_m := 0.0, out_m := 0.0) -> void:
		up = up_m
		back = back_m
		out = out_m

	func scaled(scale: float) -> CaressProfile:
		return CaressProfile.new(up * scale, back * scale, out * scale)


## One caress tick's contact time and the number of five-second actions it completed.
class TouchStep extends RefCounted:
	var seconds := 0.0
	var events := 0

	func _init(left := 0.0, count := 0) -> void:
		seconds = left
		events = count


## The smack's presentation values; the defaults are the bed's own motion.
class SmackPresentation extends RefCounted:
	var raise_m := 0.30
	var pitch_deg := 12.0
	var height_m := -0.03
	var hind_m := 0.10
	var raise_speed := 2.0
	var return_speed := 6.0


## The missionary arm's world shoulder and bone lengths, empty when the body does not expose them.
class ReachInfo extends RefCounted:
	var valid := false
	var origin := Vector3.ZERO
	var upper := 0.0
	var lower := 0.0
	var hand := 0.0


## The values one caress hand needs for this tick.
class CaressContext extends RefCounted:
	var lean := 0.0
	var phase := 0.0
	var scale := 1.0
	var size := 1.0
	var oval := Vector2(0.01, 0.02)
	var hover := 0.0
	var profile: CaressProfile = null
	var reach: ReachInfo = null
	var delta := 0.016
	var contact_smooth := 0.0
	var normal_deg_s := 0.0
	var debug := false


## The resolved values a hull coat query needs; no settings are read downstream.
class CoatContext extends RefCounted:
	var contact_smooth := 0.0
	var normal_deg_s := 0.0
	var ignore: Array[String] = []
	var state_key := ""
	var delta := 0.016


## One ordered path contact, preferred first.
class Candidate extends RefCounted:
	var point := Vector3.INF
	var normal := Vector3.UP
	var oval_x := Vector3.RIGHT
	var oval_y := Vector3.UP
	var center := Vector3.ZERO
	var radius := 0.0
	var finger := Vector3.FORWARD
	var mode := "palm"
	var roll := 0.0
	var exact := false


## The per-hand smoothing state for one contact source.
class ContactState extends RefCounted:
	var point := Vector3.INF
	var normal := Vector3.UP
	var source := ""
	var switches := 0
	var offset := Vector3.ZERO
	var offset_valid := false
	var normal_valid := false


## The last precise contact the engine placed for one hand.
class DebugState extends RefCounted:
	var contact := Vector3.INF
	var normal := Vector3.UP


## One skinned anchor in world space.
class AnchorWorld extends RefCounted:
	var id := ""
	var position := Vector3.INF
	var center := Vector3.ZERO
	var radius := 0.0
	var normal := Vector3.UP
	var roll := 1.0


## One authored area point queued for the background fit.
class AnchorPoint extends RefCounted:
	var region := "torso"
	var position := Vector3.INF

	func _init(area_region := "torso", at := Vector3.INF) -> void:
		region = area_region
		position = at


## One analytic sample between skinned anchors.
class Sample extends RefCounted:
	var u := 0.0
	var point := Vector3.INF
	var center := Vector3.ZERO
	var radius := 0.0
	var normal := Vector3.UP
	var finger := Vector3.FORWARD
	var side := Vector3.RIGHT
	var roll := 1.0


## The shoulder bone's palm point and its outward hint.
class ShoulderPoint extends RefCounted:
	var palm := Vector3.INF
	var outward := Vector3.UP

	func _init(at := Vector3.INF, towards := Vector3.UP) -> void:
		palm = at
		outward = towards


## A resolved smack: hand, pose target and the frames the swing needs.
class SmackTarget extends RefCounted:
	var valid := false
	var side: SELF.Side = Side.NONE
	var index := 0
	var at := Vector3.INF
	var normal := Vector3.UP
	var from_frame := Transform3D.IDENTITY
	var target := Transform3D.IDENTITY
	var from_coat := false
	var standing := false
	var caressing := false
	var reaching := false


static func side_key(side: SELF.Side) -> String:
	if side == Side.LEFT:
		return "left"
	if side == Side.RIGHT:
		return "right"
	return ""


static func side_letter(side: SELF.Side) -> String:
	if side == Side.LEFT:
		return "L"
	if side == Side.RIGHT:
		return "R"
	return ""


static func side_index(side: SELF.Side) -> int:
	if side == Side.LEFT:
		return 0
	if side == Side.RIGHT:
		return 1
	return -1


## The hand side a per-hand array index stands for; the smack's sentinel is never an index.
static func side_at(index: int) -> SELF.Side:
	if index == 0:
		return Side.LEFT
	if index == 1:
		return Side.RIGHT
	return Side.NONE


static func side_other(side: SELF.Side) -> SELF.Side:
	if side == Side.LEFT:
		return Side.RIGHT
	if side == Side.RIGHT:
		return Side.LEFT
	return Side.NONE


## Per-size caress-point offsets. Unknown presets use the JRHNBR reference.
static func caress_profile_for(size_name: String) -> CaressProfile:
	var profile: Dictionary = CARESS_PROFILES.get(size_name, CARESS_PROFILES["mounting"])
	return CaressProfile.new(float(profile["up"]), float(profile["back"]),
		float(profile["out"]))


## Advance the oval phase only while that hand is moving.
static func caress_phase_step(phase: float, moving: bool, delta: float) -> float:
	if not moving:
		return phase
	return fmod(phase + CARESS_SPEED_RAD_S * delta, TAU)


## One caress tick: write the contact time left and the actions this tick completed into `out`, the
## caller's reused record, so a tick allocates nothing.
static func caress_touch_step(seconds: float, active: bool, delta: float,
		out: TouchStep) -> void:
	out.seconds = 0.0
	out.events = 0
	if not active:
		return
	out.seconds = maxf(0.0, seconds) + maxf(0.0, delta)
	while out.seconds >= CARESS_TOUCH_SECONDS:
		out.seconds -= CARESS_TOUCH_SECONDS
		out.events += 1


## Ease a live caress hand from its last contact to the new path target.
static func caress_oral_blend(from: Transform3D, target: Transform3D,
		elapsed: float) -> Transform3D:
	if elapsed <= 0.0:
		return from
	if elapsed >= CARESS_ORAL_BLEND_S:
		return target
	var t := smoothstep(0.0, 1.0, elapsed / CARESS_ORAL_BLEND_S)
	return from.interpolate_with(target, t)
