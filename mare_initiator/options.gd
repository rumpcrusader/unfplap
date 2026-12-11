extends RefCounted
## Her placeable options: the placement facts the venue gathered, the pure option builder and the
## formation rows. The order is the live one: cuddle, bed, then standing.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const POSE_OPTIONS := preload("res://mods/unfplap/mare_initiator/pose_options.gd")
const VENUE := preload("venue.gd")
const PLACE := preload("place.gd")

var _venue: VENUE


func _init(venue: VENUE) -> void:
	_venue = venue


## Every option she may ask for now. A cuddle that already produced its ask offers nothing more
## until the cuddle ends, matching the one-ask-per-session rule.
func build(body: Body, pony: Node3D, cuddle_asked: bool) -> Array[POSE_OPTIONS.Option]:
	var out: Array[POSE_OPTIONS.Option] = []
	var placement := _venue.placement_for(pony)
	if placement.cuddle and cuddle_asked:
		return out
	var form := "pony" if PlayerBody.bound().is_pony() else "human"
	var view := "vr" if WORLD.headset_view() else "desktop"
	for option: POSE_OPTIONS.Option in POSE_OPTIONS.build(form, view, placement):
		if not PLACE.ok(body, pony, option):
			continue
		out.append(option)
	return out


## The option the reasoning named, by its row index. The index is the reply's own, so two options
## that share a pose (a cuddle and a bed invite) stay distinct.
static func find_index(options: Array[POSE_OPTIONS.Option],
		index: int) -> POSE_OPTIONS.Option:
	if index < 0 or index >= options.size():
		return null
	return options[index]


## The option a pose names, for a reply that carried only the pose.
static func find_pose(options: Array[POSE_OPTIONS.Option],
		pose: String) -> POSE_OPTIONS.Option:
	for option: POSE_OPTIONS.Option in options:
		if option.pose == pose:
			return option
	return null
