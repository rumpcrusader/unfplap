extends RefCounted
## The Act-owned record the pose service reads. It is the one boundary between the live Act and
## `poses/`: the service never preloads an act part, and the Act never hands out its context.
##
## The part fields are `Variant` on purpose. Naming the act part classes here would make the act
## parts and the pose types preload each other; the host is the one place where the service sees
## them as opaque shared references.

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
var body_session: Variant = null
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
