extends RefCounted
## Pure pose-option builder: the capability table plus plain placement facts produce the options an
## offer may choose from. It never reads a scene, service, setting, clock or file.
##
## An option is `(pose, source, bed)`; an empty list means no offer.

const POSE_SPECS := preload("res://mods/unfplap/poses/definitions.gd")
const CATALOG := preload("res://mods/unfplap/shared/pose_catalog.gd")

## The act source of a missionary option offered from a bed she is already on.
const SOURCE_ALREADY_LYING := "already_lying"
## The act source of a missionary option offered from the bed side.
const SOURCE_BED_SIDE := "bed_side"


## One available choice.
class Option:
	var pose := ""
	var source := ""
	var bed: Variant = null
	var cuddle := false


## The plain placement facts the caller gathers. One placement pass answers every option.
class Placement:
	## She is in an active cuddle and a bed is under her.
	var cuddle := false
	## The bed under her, when `cuddle` is true.
	var cuddle_bed: Variant = null
	## A free bed near Anon, ready to lead her to.
	var bed: Variant = null
	## The free stand spot in front of that bed; null when the bed has none.
	var bed_front: Variant = null
	## A free navigator, same region, within approach reach.
	var standing_free := false


## Build the available options in preference order: cuddle, bed, standing. A pose whose row or
## scene rejects the form, view or source is omitted.
static func build(form: String, view: String, placement: Placement) -> Array[Option]:
	var out: Array[Option] = []
	var source := SOURCE_ALREADY_LYING if form == "pony" else SOURCE_BED_SIDE
	if placement.cuddle and is_instance_valid(placement.cuddle_bed):
		var cuddle_option := _option(CATALOG.MISSIONARY, source, placement.cuddle_bed, form, view)
		if cuddle_option != null:
			cuddle_option.cuddle = true
			out.append(cuddle_option)
	if is_instance_valid(placement.bed) and placement.bed_front is Vector3 \
			and (placement.bed_front as Vector3).is_finite():
		var bed_option := _option(CATALOG.MISSIONARY, source, placement.bed, form, view)
		if bed_option != null:
			out.append(bed_option)
	if placement.standing_free:
		var standing_option := _option(CATALOG.STANDING, "", null, form, view)
		if standing_option != null:
			out.append(standing_option)
	return out


static func _option(pose: String, source: String, bed: Variant, form: String,
		view: String) -> Option:
	if not POSE_SPECS.is_public(pose) or not POSE_SPECS.is_offerable(pose):
		return null
	if str(POSE_SPECS.scene(pose).get("frame", "")).is_empty():
		return null
	if not POSE_SPECS.supports(pose, form, view):
		return null
	if not _source_allowed(pose, source):
		return null
	var out := Option.new()
	out.pose = pose
	out.source = source
	out.bed = bed
	return out


static func _source_allowed(pose: String, source: String) -> bool:
	var sources: Variant = POSE_SPECS.scene(pose).get("sources", [])
	if not sources is Array:
		return true
	var list := sources as Array
	return list.is_empty() or source in list
