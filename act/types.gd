@abstract
extends RefCounted
## Base types only. Must be imported as `const T = ...`.

const Types := preload("../shared/types.gd")
const Live := preload("../shared/act_live.gd")
const PoseView := preload("../shared/pose_view.gd")
const Host := preload("host.gd")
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
const AnatomyCore := preload("../anatomy/core.gd")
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
	## The live anatomy act handle: the start and a resume set it, the anatomy's own exit ends it.
	var anatomy_act: AnatomyCore.ActPresentation
	## The Act's anatomy part: it poses and steps the handle above and routes its commands.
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
	## The act's host boundary: one object the Act binds once for every part.
	var host: Host = Host.new()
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
	func present(dt: float, ctx: Context) -> void

	## Work that belongs to the fixed step. Null means stay.
	@abstract
	func update(dt: float, ctx: Context) -> State

	## Called on the state being left, before the next state enters.
	@abstract
	func exit(ctx: Context) -> void

	## The state re-asserts its own presentation after a successful body resume. A state without a
	## swap-specific presentation keeps the no-op.
	func resume_body(_ctx: Context) -> void:
		pass
