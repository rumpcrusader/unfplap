extends "res://mods/unfplap/shared/service.gd"
## The anatomy locator: one typed mare node per body and the one player-node lifecycle. It is
## stateless per mare and gate-free: a node exists only where the roster put one, and that
## existence is the membership. The roster gives a mare node only while the anatomy mode is on. It
## knows no act, pose, phase or target.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const EXT := preload("res://mods/unfplap/extensions/api.gd")
const Body := preload("res://mods/unfplap/body/body.gd")
const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")
const MareNode := preload("res://mods/unfplap/anatomy/mare/node.gd")
const AnonNode := preload("res://mods/unfplap/anatomy/anon/node.gd")

## The extension registry wired into the player node for outside-act member presentation.
var _extensions: EXT = null
## The one player node this service creates and frees; its part is owned by the node.
var _player_node: AnonNode = null
## The anatomy mode the player node was last refreshed for; see `player()`.
var _player_mode := ""


func _init(extensions: EXT = null) -> void:
	_extensions = extensions


# --------------------------------------------------------------------------- nodes

## The mare node attached to one body, typed; null when the anatomy is off or the node is absent.
func mare(body: Body) -> MareNode:
	if body == null:
		return null
	var found := body.find_attachment(MareNode.NODE_NAME) as MareNode
	return found if is_instance_valid(found) else null


## The live player node for one player body: the attachment on his body or rig, else the node this
## service created. Null when there is none; the node's own methods no-op without a part. A mode
## edited since the node was last asked refreshes it here, because the node has no lifecycle hook.
func player(player: PlayerBody) -> AnonNode:
	if player == null:
		return null
	var node: AnonNode = null
	if is_instance_valid(_player_node) and not _player_node.is_queued_for_deletion():
		node = _player_node
	else:
		var found := player.find_attachment(AnonNode.NODE_NAME) as AnonNode
		if is_instance_valid(found) and not found.is_queued_for_deletion():
			node = found
	if node == null:
		return null
	if _player_mode != C.anatomy_mode:
		_player_mode = C.anatomy_mode
		node.refresh()
	return node


# --------------------------------------------------------------------------- lifecycle

## A new world: the mare nodes arrive with their bodies, so the locator caches nothing.
func on_world(_host: Node) -> void:
	pass


func on_world_closed() -> void:
	_free_player_node()


## The player rig arrived: replace the one node under his body. The node's `_ready` builds the part.
func on_player(body: Node) -> void:
	_free_player_node()
	if not is_instance_valid(body):
		return
	var existing := body.get_node_or_null(AnonNode.NODE_NAME)
	if existing != null:
		existing.queue_free()
	_player_node = AnonNode.new(PlayerBody.bound(), _extensions)
	_player_node.name = AnonNode.NODE_NAME
	body.add_child(_player_node)
	_player_mode = C.anatomy_mode


func shutdown() -> void:
	_free_player_node()


func _free_player_node() -> void:
	if is_instance_valid(_player_node):
		_player_node.queue_free()
	_player_node = null
	_player_mode = ""
