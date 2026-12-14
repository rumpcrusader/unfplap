extends RefCounted
## The pose part's one fixed-step input. It is the act frame's pose group, shared so the act and
## the pose service can name the same record without either preloading the other's context.
##
## The act's Tick extends this record; the pose service reads only these fields.

const PoseView := preload("res://mods/unfplap/shared/pose_view.gd")

var dt := 0.0
var pose_view: PoseView = null
var pose_id := ""
var pose_family := ""
var pose_contact := "none"
var pose_path := ""
var pose_state := 0
var pose_weight := 0.0
