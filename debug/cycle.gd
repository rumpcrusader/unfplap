extends RefCounted
## The estrus debug controls: one session-only phase override and the phase read the wheel label
## follows. The override is the shared cycle's, never saved.

const WORLD := preload("../world/api.gd")
const CYCLE := preload("../shared/cycle.gd")
const HOST := preload("host.gd")


## Toggle one phase on the aimed mare; a mare already in it returns to the automatic cycle.
static func toggle(host: HOST, phase_name: String) -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return "Player not ready."
	var aimed := host.aimed_mare()
	if not aimed.message.is_empty():
		return aimed.message
	var phase := phase_name
	var heat := host.heat_node(aimed.pony)
	if heat != null and heat.phase() == phase_name:
		phase = CYCLE.NORMAL
	CYCLE.debug_set_override(host.pony_id(aimed.pony), phase)
	var verb := "cleared" if phase == CYCLE.NORMAL else "forced"
	return "%s %s for %s." % [phase_name.capitalize(), verb, str(aimed.pony.name)]


## The aimed mare's effective estrus phase, or "" when there is no target.
static func phase(host: HOST) -> String:
	if not is_instance_valid(WORLD.player_rig()):
		return ""
	var aimed := host.aimed_mare()
	if not aimed.message.is_empty():
		return ""
	var heat := host.heat_node(aimed.pony)
	return heat.phase() if heat != null else ""
