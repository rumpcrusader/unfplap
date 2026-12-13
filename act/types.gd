@abstract
extends RefCounted
## Base types only. Must be imported as `const T = ...`.

const Types := preload("../shared/types.gd")
const Live := preload("../shared/act_live.gd")
const PoseView := preload("../shared/pose_view.gd")
const PoseTypes := preload("pose/types.gd")
const Camera := preload("camera/camera.gd")
const Hands := preload("hands/hands.gd")
const ActInput := preload("input.gd")
const Consent := preload("consent.gd")
const Hold := preload("hold.gd")
const ActLock := preload("../act_lock/api.gd")
const Stool := preload("stool.gd")
const Placement := preload("pose/placement.gd")
const AfterglowPresentation := preload("afterglow_presentation.gd")
const Integrations := preload("integrations.gd")
const Mares := preload("../mares/api.gd")
const History := preload("../history/api.gd")
const Hud := preload("../hud/api.gd")
const AnatomyStage := preload("anatomy_stage.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const BodySession := preload("body/session.gd")
const Readiness := preload("readiness/part.gd")
const Dialogue := preload("../dialogue/api.gd")
const ShapeTalk := preload("shape_talk.gd")
const Vr := preload("vr.gd")


## One kiss request the state applies: start, stop, or nothing. The side comes from what the key
## asked for, not from the camera's eased value.
class KissIntent extends RefCounted:
	var start := false
	var stop := false
	var side := 0.0


## The automatic stroke, as the HUD and the input gate read it.
class AutoReadout extends RefCounted:
	## The player's intent: the machine is on and owns the stroke.
	var on := false
	## The intent the act could still honour, so the mouse stays off and the layer may open.
	var active := false
	var pace := 0.0
	var min_depth := 0.0
	var max_depth := 0.0
	var shape := ""
	var panel_open := false


## One act's fixed-step frame, reused every step so a step allocates nothing. Each field has
## exactly one writer: the Act writes the step header and the phase words, then every part writes
## its own group while the states run. The Act applies the hands' one-shot effects after the hands
## tick.
##
## Act: dt, clock, state, climax, afterglow, paused, headset, player_pony, actionable,
## physics_delta, body, player, heat, shaft_length.
## Input: input_*, frozen. Pose: pose_*. Readiness: meter_*. Camera: shot_*. Anatomy: anatomy_*.
## Hands: hand_*, and the reach latch every part reads between steps.
class Tick extends RefCounted:
	# The Act: one fixed step's time, the render delta, and the scene values every part reads.
	var dt := 0.0
	var render_dt := 0.0
	var clock := 0.0
	var state := ""
	var climax := false
	var afterglow := false
	var paused := false
	var headset := false
	var player_pony := false
	var actionable := false
	var physics_delta := 0.0
	var body: Body = null
	var player: PlayerBody = null
	var heat := false
	var shaft_length := 0.0

	# Input: this step's verbs. `begin` clears them, so a spent event never runs twice. `input_auto`
	# is the live read model the input part owns and rewrites in place, not an event, and `frozen`
	# is the auto layer's key freeze. `input_lean` is the raw lean keys as (side, forward).
	var input_stroke := 0.0
	var input_smack := false
	var input_hold := false
	var input_cancel := false
	var input_command := ""
	var input_look := Vector2.ZERO
	var input_lean := Vector2.ZERO
	var input_mouse_captured := false
	var input_caress_left := false
	var input_caress_right := false
	var input_caress_move_left := false
	var input_caress_move_right := false
	var input_kiss := KissIntent.new()
	var input_auto: AutoReadout = null
	var input_suspended := false
	var frozen := false

	# Pose: the live view's identity and its one per-step read. The view object itself belongs to
	# the pose part; this group never writes it.
	var pose_view: PoseView = null
	var pose_id := ""
	var pose_family := ""
	var pose_contact := "none"
	var pose_path := ""
	var pose_state := 0
	var pose_weight := 0.0

	# Readiness: the meter's live values and its two edges. The cue and stop edges stay set until
	# the meter's next tick rewrites them.
	var meter_depth := 0.0
	var meter_penetration := 0.0
	var meter_satisfaction := 0.0
	var meter_rate := 0.0
	var meter_climaxes := 0
	var meter_mood := ""
	var meter_cue := ""
	var meter_cue_changed := false
	var meter_stopped := false
	var meter_last_intensity := ""
	var meter_last_pattern := ""
	var meter_last_touch := ""
	var meter_last_talk := ""

	# Camera: the derived shot and the lean scales the pose, face and hands read.
	var shot := 0
	var shot_lean := 0.0
	var lean_side := 0.0
	var lean_view_side := 0.0
	var size_scale := 1.0
	var same_height_scale := 1.0
	var anon_height_scale := 1.0
	var palm_scale := 1.0
	var lean_action_active := false
	var lean_action_side := 0.0
	var lean_drop_m := 0.0
	var lean_distance_m := 0.0

	# Anatomy: the stage's entrance point and its two gates.
	var anatomy_opening := Vector3.ZERO
	var anatomy_hole_ready := false
	var anatomy_oral_ready := false

	# Hands: the measured body scale the palms read this frame, the one-shot effects the Act applies
	# after the hands tick, and the shoulder reach the hands still own for the camera's next step to
	# notice a smack took that hand.
	var hand_scale := 1.0
	var hand_touch_kind := ""
	var hand_impact := false
	var hand_smack_started := false
	var hand_reach_active := false


	## Begin one fixed step: the Act's header and every event field, rewritten in place. The part
	## groups keep their last written values until their owner ticks again.
	func begin(dt: float, clock: float, state_name: String) -> void:
		self.dt = dt
		render_dt = 0.0
		self.clock = clock
		state = state_name
		input_stroke = 0.0
		input_smack = false
		input_hold = false
		input_cancel = false
		input_command = ""
		input_look = Vector2.ZERO
		input_lean = Vector2.ZERO
		input_mouse_captured = false
		input_caress_left = false
		input_caress_right = false
		input_caress_move_left = false
		input_caress_move_right = false
		input_kiss.start = false
		input_kiss.stop = false
		input_kiss.side = 0.0
		input_suspended = false
		hand_touch_kind = ""
		hand_impact = false
		hand_smack_started = false


## The shared context the Act node fills and the states read. A collaborator only one state reads
## stays private to that state.
class Context extends RefCounted:
	var request: Types.ActStartRequest = Types.ActStartRequest.new()
	## The player's stable handle: the rig, the visible body and his typed world views.
	var player: PlayerBody
	## The mare's stable presented-body handle; the roster re-points it after a body change.
	var mare: Body
	## The act's body part: the one surface the states and the handover call for the body claims.
	var body_session: BodySession
	## The mare's stored character rows and the act's fixed step, the frame values the parts read.
	var profile: Dictionary = {}
	var physics_delta := 0.0
	## Whether the player wears a headset this frame, and the viewport the act presents in.
	var headset_view := false
	var viewport: Viewport = null
	var mare_id := ""
	var clock := 0.0
	## The body-swap overlay: the Act is suspended, not in another state.
	var suspended := false
	## The Act is done; the node frees itself. Finish is the only state that sets it.
	var done := false
	## True during Progress's climax phase. Progress writes it; the published snapshot and the
	## API's exported name derive from it.
	var climax := false

	var pose: PoseTypes.Pose
	## The live pose part's read model, the one object `pose.view()` returns for the act.
	var pose_view: PoseView
	var camera: Camera
	var hands: Hands
	var hud: Hud
	## The Act's anatomy part: it owns phase, contact, target, wink cadence and the node drives.
	var anatomy_stage: AnatomyStage
	var mares: Mares
	var history: History
	var dialogue: Dialogue
	var input: ActInput
	var readiness: Readiness
	var metrics: Types.ActMetrics = Types.ActMetrics.new()
	## Per-act parts the states drive. Each handle is the part's own type, so a call a part cannot
	## answer fails at the call site rather than at a string lookup.
	var consent: Consent
	var hold: Hold
	## The one live-act lock this Act was built with: the post-act helper reads it after the exit.
	var act_lock: ActLock
	var stool: Stool
	## The standing start's placement of the player rig, and the eye line it gives back.
	var placement: Placement
	## The held afterglow's presentation and close window.
	var afterglow: AfterglowPresentation
	var integrations: Integrations
	## The body-change part: the shape offer/reveal conversation. The body itself is the handle.
	var shape_talk: ShapeTalk
	## The optional room-scale module; null on desktop, in a bed act and without the anatomy.
	var vr: Vr
	## The published snapshot the services outside the act read.
	var live: Live
	## The Act's one private summary verdict.
	var verdict: Types.ActSummary

	## The mare's display name, or the neutral one when the body is gone.
	func display_name() -> String:
		return mare.display_name() if mare != null else "the pony"


	## The pose's own presentation flags. The Act sets them at each state entry; the pose reads
	## them instead of the Act's state.
	func set_pose_presentation(active: bool, afterglow: bool) -> void:
		if pose_view == null:
			return
		pose_view.active = active
		pose_view.afterglow = afterglow


## One act state. Concrete states keep their own private data and construct their successors.
@abstract
class State extends RefCounted:
	@abstract
	func name() -> String

	@abstract
	func enter(ctx: Context) -> void

	## Work that belongs to the render pass.
	@abstract
	func present(dt: float, ctx: Context, tick: Tick) -> void

	## Work that belongs to the fixed step. Null means stay.
	@abstract
	func update(dt: float, ctx: Context, tick: Tick) -> State

	## Called on the state being left, before the next state enters.
	@abstract
	func exit(ctx: Context) -> void

	## The state re-asserts its own presentation after a successful body resume. A state without a
	## swap-specific presentation keeps the no-op.
	func resume_body(_ctx: Context) -> void:
		pass
