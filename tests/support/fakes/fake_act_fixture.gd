extends RefCounted
## The Act fields a pose-only suite fills. It is not the Act: it holds the stable handles and the
## request values a pose host or a placement is built from, so a pose suite never constructs the
## node or the state machine.

const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const Types := preload("res://mods/unfplap/shared/types.gd")
const PoseView := preload("res://mods/unfplap/shared/pose_view.gd")


class Fixture extends RefCounted:
	var mare: Body = null
	var player: PlayerBody = null
	var camera: Variant = null
	var pose_view: PoseView = null
	var anatomy_stage: Variant = null
	var request: Types.ActStartRequest = Types.ActStartRequest.new()
	var mare_id := ""
	var metrics: Types.ActMetrics = Types.ActMetrics.new()
	var headset_view := false
	var viewport: Variant = null
	var pose: Variant = null
