@abstract
extends RefCounted
## Base types only. Must be imported as `const T = ...`.

const Types := preload("../shared/types.gd")
const Live := preload("../shared/act_live.gd")
const PoseView := preload("../shared/pose_view.gd")
const PoseTypes := preload("../poses/types.gd")
const Camera := preload("camera/camera.gd")
const Hands := preload("hands/hands.gd")
const ActInput := preload("input.gd")
const External := preload("external.gd")
const Consent := preload("consent.gd")
const Hold := preload("hold.gd")
const ActLock := preload("../act_lock/api.gd")
const Stool := preload("stool.gd")
const AfterglowPresentation := preload("afterglow_presentation.gd")
const Integrations := preload("integrations.gd")
const Mares := preload("../mares/api.gd")
const History := preload("../history/api.gd")
const Hud := preload("../hud/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const BodySession := preload("body/session.gd")
const Readiness := preload("readiness/part.gd")
const Dialogue := preload("../dialogue/api.gd")
const ShapeTalk := preload("shape_talk.gd")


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


## One act's own data, kept apart from its live handles so a state never owns the part graph.
## The states read and write these; nothing here is another part's live state.
class Act extends RefCounted:
	## The start request the lock minted.
	var request: Types.ActStartRequest = Types.ActStartRequest.new()
	## The player's stable handle: the rig, the visible body and his typed world views.
	var player: PlayerBody
	## The mare's stable presented-body handle; the roster re-points it after a body change.
	var mare: Body
	var mare_id := ""
	var metrics: Types.ActMetrics = Types.ActMetrics.new()
	## The Act's one private summary verdict, written by Finish.
	var verdict: Types.ActSummary
	var clock := 0.0
	## The body-swap overlay: the Act is suspended, not in another state.
	var suspended := false
	## The Act is done; the node frees itself. Finish is the only state that sets it.
	var done := false
	## True during Progress's climax phase. Progress writes it; the published snapshot and the
	## API's exported name derive from it.
	var climax := false
	## This step's scene values the meter and the anatomy read.
	var shaft_length := 0.0
	var heat := false

	## The mare's display name, or the neutral one when the body is gone.
	func display_name() -> String:
		return mare.display_name() if mare != null else "the pony"


## The live act's typed handles. The Act builds them once and the states drive them; a part reads
## another part only through the owner's typed reads.
class Parts extends RefCounted:
	var pose: PoseTypes.Pose
	## The live pose part's read model, the one object `pose.view()` returns for the act.
	var pose_view: PoseView
	var camera: Camera
	var hands: Hands
	var readiness: Readiness
	var input: ActInput
	var external: External
	var consent: Consent
	var hold: Hold
	var stool: Stool
	var afterglow: AfterglowPresentation
	var integrations: Integrations
	var body_session: BodySession
	var shape_talk: ShapeTalk
	var hud: Hud
	var dialogue: Dialogue
	var history: History
	var mares: Mares
	## The one live-act lock this Act was built with: the post-act helper reads it after the exit.
	var act_lock: ActLock
	## The published snapshot the services outside the act read.
	var live: Live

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
	func enter(act: Act, parts: Parts) -> void

	## Work that belongs to the render pass.
	@abstract
	func present(dt: float, act: Act, parts: Parts) -> void

	## Work that belongs to the fixed step. Null means stay.
	@abstract
	func update(dt: float, act: Act, parts: Parts) -> State

	## Called on the state being left, before the next state enters.
	@abstract
	func exit(act: Act, parts: Parts) -> void

	## The state re-asserts its own presentation after a successful body resume. A state without a
	## swap-specific presentation keeps the no-op.
	func resume_body(_act: Act, _parts: Parts) -> void:
		pass
