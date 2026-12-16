extends RefCounted
## The pose service's host record: the live act fills it and the pose drivers read it, so the
## service never preloads an act file. It is the one boundary between the Act and `poses/`.
##
## The act-part fields are `Variant` because naming their classes here would make the two modules
## preload each other; the host is the one place where the service sees them as shared references.

const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const Dialogue := preload("res://mods/unfplap/dialogue/api.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PoseView := preload("res://mods/unfplap/shared/pose_view.gd")

## Her stable presented-body handle and the player's stable rig handle.
var body: Body = null
var player: PlayerBody = null
## The live act's own parts. They are shared references, not copies.
var camera: Variant = null
var anatomy_stage: Variant = null
var readiness: Variant = null
var input: Variant = null
var dialogue: Dialogue = null
var stool: Variant = null
## The start request's bed, source and identity values.
var request: Types.ActStartRequest = null
var mare_id := ""
var physics_delta := 0.0
## The published frame the presentation parts read.
var pose_view: PoseView = null
## The pose service's own runtime and placement. They are service views, never act state.
var pose: Variant = null
var placement: Variant = null
## The Act's pose-scope reset: the hands drop their holds and the kiss latch ends at a pose cut.
var pose_scope_reset := Callable()
## The Act's soft kiss for the oral turn's idle timer; the pose never names the audio.
var mouth_kiss := Callable()
