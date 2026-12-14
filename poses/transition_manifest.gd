extends RefCounted
## The transition manifest: one preload per edge file, in registry order.

const BED_FACESIT_TO_MISSIONARY := preload("res://mods/unfplap/poses/transitions/bed_facesit__missionary.gd")
const COWGIRL_TO_BED_FACESIT := preload("res://mods/unfplap/poses/transitions/cowgirl__bed_facesit.gd")
const COWGIRL_TO_MISSIONARY := preload("res://mods/unfplap/poses/transitions/cowgirl__missionary.gd")
const MISSIONARY_TO_BED_FACESIT := preload("res://mods/unfplap/poses/transitions/missionary__bed_facesit.gd")
const MISSIONARY_TO_COWGIRL := preload("res://mods/unfplap/poses/transitions/missionary__cowgirl.gd")
const STANDING_TO_STANDING_ORAL := preload("res://mods/unfplap/poses/transitions/standing__standing_oral.gd")
const STANDING_ORAL_TO_STANDING := preload("res://mods/unfplap/poses/transitions/standing_oral__standing.gd")

const CLASSES: Array = [BED_FACESIT_TO_MISSIONARY, COWGIRL_TO_BED_FACESIT, COWGIRL_TO_MISSIONARY, MISSIONARY_TO_BED_FACESIT, MISSIONARY_TO_COWGIRL, STANDING_TO_STANDING_ORAL, STANDING_ORAL_TO_STANDING]
