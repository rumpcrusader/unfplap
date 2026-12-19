extends RefCounted
## The two base vocal internals the audio service needs but the base exposes no public API for:
## the director vocal node's per-id player cache (a stale freed entry makes the game's typed read
## fail after a body swap) and the head's voice player the Ponese mute turns down. The base has no
## public vocal-occupancy/clear-one or voice-player getter yet; this adapter is the one place that
## reads them.

const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")


## Drop this pony's freed cache slot before the next play; another pony's slot is never touched.
## Guarded against a changed or missing cache.
static func prune_freed(vocal: Node, id: String) -> void:
	if not is_instance_valid(vocal):
		return
	var key := PONY_ID.game_id(id)
	var players: Variant = vocal.get("_players")
	if not players is Dictionary:
		return
	if not (players as Dictionary).has(key):
		return
	# An untyped read of a freed object normalizes to null; the game's typed read is what errors.
	var cached: Variant = (players as Dictionary).get(key)
	if cached == null or not is_instance_valid(cached):
		(players as Dictionary).erase(key)


## The pony's own spatial voice player: her head's voice field, else the Voice child fallback.
static func voice_player(pony_node: Node3D) -> AudioStreamPlayer3D:
	if not is_instance_valid(pony_node):
		return null
	var head: Variant = pony_node.get("head")
	var voice: Variant = head.get("voice") if head != null else null
	if voice is AudioStreamPlayer3D:
		return voice
	var found: Variant = pony_node.find_child("Voice", true, false)
	return found as AudioStreamPlayer3D if found is AudioStreamPlayer3D else null
