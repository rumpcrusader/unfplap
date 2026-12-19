extends "res://mods/unfplap/tests/support/suite.gd"
## The world facade's bound-handle contract: what each handle resolves to, and the
## zero it answers when the world, rig or node is missing or freed.
##   godot --headless --xr-mode off --path <project> --script res://mods/unfplap/tests/world/test_world_binding.gd

const WORLD := preload("res://mods/unfplap/world/api.gd")
const FIXTURE := preload("res://mods/unfplap/tests/support/fakes/fake_world_fixture.gd")
const PLAYER_VIEW := preload("res://world/player_view.gd")


class FakeForm extends Node:
	var rig: Variant = null
	var avatar: Variant = null


func run() -> void:
	_check_unbound()
	_check_binding()
	_check_game_player()
	_check_camera()
	_check_player_body()
	_check_desktop()
	_check_freed_handles()
	WORLD.unbind()
	check(WORLD.world_root() == null and WORLD.player_rig() == null,
		"unbind clears the bound handles")
	if failures == 0:
		print("WORLD_BINDING_PASS")
	finish()


## A bound handle freed without unbind answers the unbound values, not a dead node's.
func _check_freed_handles() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	WORLD.bind_world(game)
	WORLD.bind_player(player)
	game.free()
	player.free()
	check(WORLD.headset_view() == false, "a freed world is no headset")
	check(WORLD.game_player() == null, "a freed world has no game player")
	check(WORLD.mares().is_empty(), "a freed world has no mares")
	check(not WORLD.menu_panel_open(), "a freed world has no open panel")
	check(WORLD.camera() == null, "a freed rig has no camera")
	check(not WORLD.open_chat(), "a freed world opens no chat")
	WORLD.unbind()


func _check_unbound() -> void:
	WORLD.unbind()
	check(WORLD.world_root() == null and WORLD.player_rig() == null, "an unbound facade has no world")
	check(WORLD.camera() == null, "an unbound facade has no camera")
	check(WORLD.interactor() == null, "an unbound facade has no interactor")
	check(WORLD.player_body() == null, "an unbound facade has no player body")
	check(WORLD.mares().is_empty(), "an unbound facade has no mares")
	check(WORLD.bed_under(Vector3.ZERO) == null, "an unbound facade finds no bed")
	check(WORLD.real_bed(null) == null, "no node is no bed")
	check(WORLD.bed_for_cradle(null) == null, "no pony is no cradle bed")
	check(not WORLD.bed_occupied(null, null), "no bed is not occupied")
	check(not WORLD.player_beside_bed(null), "no player is not beside a bed")
	check(not WORLD.headset_view(), "no world is no headset")
	check(not WORLD.open_chat(), "no world opens no chat")
	check(not WORLD.ready(), "an unbound facade is not ready")
	check(WORLD.player_rig() == null, "an unbound facade has no rig")
	check(WORLD.world_root() == null, "an unbound facade has no world root")
	check(WORLD.presentation() == null, "an unbound facade has no presentation")
	check(WORLD.shape_ids().is_empty(), "an unbound facade has no shape catalogue")
	check(not WORLD.bond_level("rarity").found, "an unbound facade has no bond level")
	check(not WORLD.paused(), "an unbound facade is not paused")


func _check_binding() -> void:
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	var list: Array = [FIXTURE.FakeMare.new(), FIXTURE.FakeMare.new()]
	game.mares = list
	WORLD.bind_world(game)
	check(WORLD.world_root() == game, "bind_world stores the world root")
	check(not is_same(WORLD.mares(), list), "the facade answers with a copy, not the game array")
	check(WORLD.mares().size() == list.size(), "the copy holds every mare")
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	WORLD.bind_player(player)
	check(WORLD.player_rig() != null, "bind_player stores Anon's body")
	check(WORLD.player_rig() == player, "the facade hands back the bound rig")
	check(WORLD.ready(), "a bound world and rig are ready")
	root.remove_child(player)
	check(not WORLD.ready(), "a rig that left the tree is not ready")
	root.add_child(player)
	check(WORLD.ready(), "a rig back in the tree is ready")
	root.remove_child(game)
	check(not WORLD.ready(), "a world that left the tree is not ready")
	root.add_child(game)
	check(WORLD.ready(), "a world back in the tree is ready")
	WORLD.bind_world(null)
	check(WORLD.player_rig() != null, "a world bind keeps the player")
	check(WORLD.world_root() == null, "a null world bind clears the world")
	check(not WORLD.ready(), "a missing world is not ready")
	WORLD.bind_world(game)
	WORLD.bind_player(null)
	check(WORLD.world_root() == game and WORLD.player_rig() == null, "the player leaves on its own")
	for mare: Node in list:
		mare.free()
	player.free()
	game.queue_free()
	WORLD.unbind()


## The game's own player read stays defensive: a missing or renamed property is null, not a crash.
func _check_game_player() -> void:
	WORLD.unbind()
	check(WORLD.game_player() == null, "an unbound facade has no game player")
	var game := FIXTURE.FakeGame.new()
	root.add_child(game)
	WORLD.bind_world(game)
	check(WORLD.game_player() == null, "a game without a player read has no game player")
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	game.player = player
	check(WORLD.game_player() == player, "the game's player property is read defensively")
	var wrong := Node.new()
	root.add_child(wrong)
	game.player = wrong
	check(WORLD.game_player() == null, "a non-Node3D player reads as null")
	game.player = null
	player.queue_free()
	wrong.queue_free()
	game.queue_free()
	WORLD.unbind()


func _check_camera() -> void:
	var player := FIXTURE.FakePlayer.new()
	var direct := Camera3D.new()
	root.add_child(player)
	player.add_child(direct)
	player.camera = direct
	WORLD.bind_player(player)
	check(WORLD.camera() == direct, "Anon's own camera wins")

	# The desktop view's current camera is the fallback, and the old scene camera hook is not read.
	player.camera = null
	var holder := Node3D.new()
	root.add_child(holder)
	var desktop := Camera3D.new()
	holder.add_child(desktop)
	desktop.make_current()
	var game := FIXTURE.FakeGame.new()
	var old_hook := Camera3D.new()
	holder.add_child(old_hook)
	game.found_camera = old_hook
	root.add_child(game)
	WORLD.bind_world(game)
	check(WORLD.camera() == desktop, "no player camera reads the active player view camera")
	check(game.find_calls == 0, "the old scene camera search is never called")
	var other := Camera3D.new()
	holder.add_child(other)
	other.make_current()
	check(WORLD.camera() == other, "the player view camera is read live, not cached")
	desktop.make_current()

	# Embedded spectator/headset: the headset's SubViewport camera is the gameplay view even while
	# the root window shows another camera, unless the rig carries its own viewer camera.
	var xr_viewport := SubViewport.new()
	root.add_child(xr_viewport)
	var headset := Camera3D.new()
	xr_viewport.add_child(headset)
	headset.make_current()
	PLAYER_VIEW.xr_viewport = xr_viewport
	check(WORLD.camera() == headset, "an embedded XR viewport's camera is the player view")
	player.camera = direct
	check(WORLD.camera() == direct, "the rig's own viewer camera still wins over the XR viewport")
	player.camera = null
	PLAYER_VIEW.xr_viewport = null
	check(WORLD.camera() == desktop, "without the XR viewport the desktop camera returns")

	WORLD.bind_player(null)
	check(WORLD.camera() == null, "no player is no camera")
	PLAYER_VIEW.xr_viewport = null
	xr_viewport.free()
	holder.free()
	player.free()
	game.free()
	WORLD.unbind()


func _check_player_body() -> void:
	var player := FIXTURE.FakePlayer.new()
	root.add_child(player)
	WORLD.bind_player(player)
	check(WORLD.player_body() == player, "the rig is the body when it has no Body child")
	var body := Node3D.new()
	body.name = "Body"
	player.add_child(body)
	check(WORLD.player_body() == body, "the rig's Body child is the shown body")
	var avatar := Node3D.new()
	avatar.name = "AnonBody"
	player.add_child(avatar)
	var form := FakeForm.new()
	form.rig = player
	form.avatar = avatar
	form.add_to_group("player_pony_form")
	root.add_child(form)
	check(WORLD.player_body() == avatar, "the AnonPony avatar wins")
	form.rig = null
	check(WORLD.player_body() == body, "another rig's form does not hand over its avatar")
	form.remove_from_group("player_pony_form")
	root.remove_child(form)
	form.free()
	player.queue_free()
	WORLD.unbind()


func _check_desktop() -> void:
	var node := Node.new()
	root.add_child(node)
	node.add_to_group("desktop_interactions")
	var game := FIXTURE.FakeGame.new()
	WORLD.bind_world(game)
	check(WORLD.desktop() == node, "the desktop interactions node is found by group")
	WORLD.unbind()
	node.queue_free()
	game.free()
