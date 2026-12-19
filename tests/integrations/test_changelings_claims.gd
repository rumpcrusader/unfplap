extends "res://mods/unfplap/tests/support/suite.gd"
## The changelings provider must answer a body claim after the pack has freed the previous body.
## Passing that freed node into the typed identity check raises a script error, so the guards at
## the claim and actor seams are what keep a shape change from logging one on every swap.
##   godot --headless --xr-mode off --path <project> \
##     --script res://mods/unfplap/tests/integrations/test_changelings_claims.gd

const CHANGELINGS := preload("res://mods/unfplap/integrations/changelings.gd")


## A body with the one field the provider's identity reads.
class FakeBody extends Node3D:
	var identity: Dictionary = {"id": "chrysalis"}


func run() -> void:
	var source := CHANGELINGS.new()
	var old := _body()
	source._changing = true
	source._change_target = ""
	source._change_old = old
	old.free()
	var new_body := _body()
	check(not source.claims_body(new_body), "a freed previous body claims nothing")

	var old_live := _body()
	var new_live := _body()
	source._change_old = old_live
	check(source.claims_body(new_live), "a live previous body claims the same identity")
	source._act_pony = old_live
	old_live.free()
	check(not source._same_actor(new_live), "a freed act pony matches no actor")
	_drop(source)
	_drop(new_body)
	_drop(new_live)
	if failures == 0:
		print("INTEGRATIONS_CHANGELINGS_CLAIMS_PASS")
	finish()


func _body() -> FakeBody:
	var body := FakeBody.new()
	body.set_meta("geometry_variant", "changeling=twilight_sparkle")
	root.add_child(body)
	return body


func _drop(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node.is_inside_tree():
		node.get_parent().remove_child(node)
	node.free()
