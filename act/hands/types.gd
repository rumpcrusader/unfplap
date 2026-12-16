@abstract
extends RefCounted
## The hand controllers' own step data. `Frame` is the one record Hands fills for its caress, reach
## and smack, and `Events` is the one-shot result the Act applies after the step. Neither is the
## act's frame: only the hands package reads the inputs, and the events leave as three values.

const Body := preload("../../body/body.gd")
const PlayerBody := preload("../../body/player_body.gd")


## One fixed step's inputs and the controllers' shared one-shot outputs.
class Frame extends RefCounted:
	var dt := 0.0
	## The player's verbs this step.
	var frozen := false
	var caress_left := false
	var caress_right := false
	var smack := false
	## The camera's verdict and the values the palm placement reads.
	var actionable := false
	var same_height_scale := 1.0
	var shot_lean := 0.0
	var size_scale := 1.0
	var lean_side := 0.0
	var lean_action_active := false
	var lean_action_side := 0.0
	## The live pose row the path provider selects on.
	var pose_family := ""
	var pose_contact := "none"
	var pose_path := ""
	## The stable handles the controllers write through.
	var body: Body = null
	var player: PlayerBody = null
	## The measured body scale, written by `Hands._sync`.
	var scale := 1.0
	## The shoulder reach the camera reads on its next step.
	var reach_active := false
	## The one-shot effects the Act applies: a caress credit, a landed smack and a started swing.
	var touch_kind := ""
	var impact := false
	var smack_started := false


## The one-shot effects of a step, returned by `Hands.tick`.
class Events extends RefCounted:
	var touch_kind := ""
	var impact := false
	var smack_started := false
