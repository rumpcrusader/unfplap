@abstract
extends RefCounted
## Base types only; imported as `const BodyTypes := preload("types.gd")`.
## One stroke event's presentation values, reused per act so the impact fan-out allocates nothing.

const PoseTypes := preload("../pose/types.gd")
const Camera := preload("../camera/camera.gd")
const Hands := preload("../hands/hands.gd")
const AnatomyStage := preload("../anatomy_stage.gd")
const Hold := preload("../hold.gd")
const Stool := preload("../stool.gd")
const Placement := preload("../pose/placement.gd")
const Integrations := preload("../integrations.gd")
const Anatomy := preload("../../anatomy/api.gd")
const AudioService := preload("../../audio/api.gd")
const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")


class BodyImpact extends RefCounted:
	var jiggle := 0.0
	var visual := 0.0
	var tier := ""
	var strength := 0.0
	var gap := 0.0
	var end_depth := 0.0
	var impact_speed := 0.0
	var plap := false
	var quiet := false
	var contact := ""


## The typed handles one act's body lifecycle drives. The Act fills it after the body-bound parts
## exist and hands it to the session once; a handle left null is the part this act does not run, so
## the plan's nullable steps and the suite's partial fixtures need no placeholder. The session owns
## the two stable body handles among them, never a raw node.
class BodyBindings extends RefCounted:
	var pose: PoseTypes.Pose = null
	var camera: Camera = null
	var hands: Hands = null
	var anatomy_stage: AnatomyStage = null
	var hold: Hold = null
	var stool: Stool = null
	var placement: Placement = null
	var integrations: Integrations = null
	var anatomy: Anatomy = null
	var audio: AudioService.ActAudio = null
	var mare: Body = null
	var player: PlayerBody = null
	var mare_id := ""
	## The pose the act asked for; the prepare requests it and the camera enters on it.
	var pose_id := ""
	## The bed the voice opens on; null outside a bed act.
	var bed: Node3D = null
