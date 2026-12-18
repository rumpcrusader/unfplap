extends RefCounted
## Debug-only pony preparation shared by the wheel's Bed cuddle and Sex ready actions. `upright`
## and `idle` clear a saved test actor's leftover tilt and navigator lease before a stock path
## runs; `idle` also requests the standing pose. `clear_busy` ends a live stock cuddle and drops
## the act metas. Nothing here is game state of its own except the metas it clears and the bond
## record the sex-ready path writes.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
static var L := preload("res://mods/unfplap/shared/log.gd").L("debug/pony")

## The bond stages the sex-ready write never lowers: an engaged or married mare keeps her stage.
const KEPT_STAGES := ["dating", "engaged", "married"]
## The lab's qualification floors. A stored value above a floor is kept.
const FAMILIARITY_FLOOR := 80.0
const TRUST_FLOOR := 40.0
const TOGETHER_FLOOR_S := 3600.0


## The mare's relationship id: the runtime's meta first, her identity's id otherwise.
static func id(pony: Node) -> String:
	if not is_instance_valid(pony):
		return ""
	return PONY_ID.from(str(pony.get_meta("relationship_id", "")), pony.get("identity"))


## A saved test-world actor can carry a non-yaw transform from an old throw or cuddle. Reset the
## tilt while keeping the facing yaw, or support recovery fights the tilted collider every tick.
static func upright(pony: Node3D) -> void:
	if not is_instance_valid(pony):
		return
	var transform := pony.global_transform
	var euler := transform.basis.get_euler()
	if absf(euler.x) < 0.01 and absf(euler.z) < 0.01:
		return
	var scale := transform.basis.get_scale()
	transform.basis = Basis(Vector3.UP, euler.y) * Basis.from_scale(scale)
	pony.global_transform = transform
	if pony.get("velocity") != null:
		pony.set("velocity", Vector3.ZERO)
	pony.reset_physics_interpolation()


static func idle(pony: Node3D) -> String:
	var notes := PackedStringArray()
	var lease := WORLD.navigator(pony)
	lease.stay()
	if not lease.owner().is_empty():
		notes.append("owner " + lease.owner())
		lease.set_owner("")
	lease.set_wander(false)
	if not lease.reserved().is_empty():
		notes.append("reserved " + lease.reserved())
		lease.set_reserved("")
	if pony.has_meta("active_follow"):
		pony.remove_meta("active_follow")
	var body := Body.of(pony)
	if pony.get("motion_paused") == true:
		body.set_motion_paused(false)
	if body.posture() != "stand" and pony.has_method("request_posture"):
		body.request_posture("stand")
		notes.append("stand requested")
	upright(pony)
	return "none" if notes.is_empty() else ", ".join(notes)


## End a live stock cuddle and drop the act metas. `in_act` is the lock's answer: the act owns the
## flag while it runs, so a mid-act clear never drops `sex_active`.
static func clear_busy(pony: Node3D, in_act := false) -> String:
	var notes := PackedStringArray()
	var session: Node = pony.get_node_or_null("CuddleSession")
	var blend := 0.0
	if session != null and session.get("blend") != null:
		blend = float(session.get("blend"))
	if session != null and (bool(session.get("enabled")) or blend > 0.0):
		session.call("end", true)
		notes.append("cuddle ended")
	for meta: String in ["couch_cuddle", "cuddle_active", "sex_aftercare"]:
		if pony.has_meta(meta):
			pony.remove_meta(meta)
			notes.append("cleared " + meta)
	if not in_act and pony.has_meta("sex_active"):
		pony.remove_meta("sex_active")
		notes.append("cleared sex_active")
	return "none" if notes.is_empty() else ", ".join(notes)


## Clear her busy state and write the bond record that opens the act gate, refusing before any
## change when the record cannot save. The romance tier is never touched.
static func sex_ready(host: Object, pony: Node3D) -> String:
	if not is_instance_valid(host) or not is_instance_valid(pony):
		return "No adult mare under the crosshair."
	var refusal := _record_refusal(pony)
	if not refusal.is_empty():
		var refused_rows: Array[String] = ["record=refused: " + refusal]
		return _report(pony, refused_rows)
	var pony_id := id(pony)
	var rows: Array[String] = []
	rows.append("idle=" + idle(pony))
	rows.append("cleared=" + clear_busy(pony, _in_act(host)))
	rows.append_array(_write_record(pony, pony_id))
	rows.append("mood=" + _neutral_mood(host, pony, pony_id))
	rows.append("romance=untouched")
	return _report(pony, rows)


## Whether the lock holds a live act; a host that cannot answer reads false.
static func _in_act(host: Object) -> bool:
	if not is_instance_valid(host):
		return false
	if host.has_method("debug_act_live"):
		return bool(host.call("debug_act_live"))
	if host.has_method("owner"):
		var owner: Variant = host.call("owner")
		if is_instance_valid(owner) and owner.has_method("debug_act_live"):
			return bool(owner.call("debug_act_live"))
	return false


## The reason the game's bond record cannot be written, or "" when it can.
static func _record_refusal(pony: Node3D) -> String:
	if not is_instance_valid(pony):
		return "no pony"
	var bonds := _bonds(pony)
	if bonds == null:
		return "no bonds"
	if not bonds.has_method("record_for"):
		return "no record_for"
	if not bonds.has_method("_save"):
		return "no _save"
	return ""


## The pony's relationship runtime's bonds store, or null when she has none.
static func _bonds(pony: Node3D) -> Object:
	if not is_instance_valid(pony) or not pony.has_meta("relationship_runtime"):
		return null
	var runtime: Variant = pony.get_meta("relationship_runtime")
	if not is_instance_valid(runtime):
		return null
	var bonds: Variant = runtime.get("bonds")
	return bonds as Object if is_instance_valid(bonds) else null


## Write the game's own bond record. The row is the save field the relationship runtime reads;
## this is a debug cheat. The caller has already proved the store can take it. A dating, engaged
## or married mare keeps her stage; anyone else is raised to dating.
static func _write_record(pony: Node3D, id: String) -> Array[String]:
	var out: Array[String] = []
	var bonds := _bonds(pony)
	if not is_instance_valid(bonds):
		return ["record=refused: no bonds"]
	var key := PONY_ID.game_id(id)
	var row: Variant = bonds.call("record_for", key)
	if not row is Dictionary:
		return ["record=refused: no row"]
	var record: Dictionary = row
	var before := str(record.get("stage", "acquaintance"))
	if before in KEPT_STAGES:
		out.append("record=stage %s (kept)" % before)
	else:
		record["stage"] = "dating"
		out.append("record=stage %s -> dating" % before)
	record["familiarity"] = maxf(float(record.get("familiarity", 0.0)), FAMILIARITY_FLOOR)
	record["trust"] = maxf(float(record.get("trust", 0.0)), TRUST_FLOOR)
	record["together_s"] = maxf(float(record.get("together_s", 0.0)), TOGETHER_FLOOR_S)
	record["plan"] = {}
	record["offer"] = {}
	var cooldowns: Variant = record.get("cooldowns", {})
	if cooldowns is Dictionary:
		(cooldowns as Dictionary).erase("boundary")
		(cooldowns as Dictionary).erase("dating")
		record["cooldowns"] = cooldowns
	else:
		record["cooldowns"] = {}
	bonds.call("_save", key, record)
	if bonds.has_method("mark_met"):
		bonds.call("mark_met", key)
	return out


## The game's impressions write one neutral mood and report the mood before and after.
static func _neutral_mood(host: Object, pony: Node3D, id: String) -> String:
	if not is_instance_valid(pony):
		return "no pony"
	if not is_instance_valid(host):
		return "no game"
	if not host.has_method("game_root") or not is_instance_valid(host.call("game_root")):
		return "no game"
	if not host.has_method("impressions"):
		return "no impressions"
	var store: Variant = host.call("impressions")
	if not store is Node or not is_instance_valid(store):
		return "no impressions"
	var impressions := store as Node
	if not impressions.has_method("profile") or not impressions.has_method("commit"):
		return "no impressions"
	var key := PONY_ID.game_id(id)
	var before := _mood(impressions, key)
	if before.is_empty():
		before = "neutral"
	impressions.call("commit", key, {"mood": "neutral"},
		"unfplap-debug-mood:%s:%d" % [id, Time.get_ticks_usec()])
	var after := _mood(impressions, key)
	if after.is_empty():
		after = "neutral"
	return "%s -> %s" % [before, after]


## One pony's committed mood; empty when the store has no profile.
static func _mood(store: Node, id: String) -> String:
	var profile: Variant = store.call("profile", id)
	if not profile is Dictionary:
		return ""
	return str((profile as Dictionary).get("mood", "neutral"))


## Print the detail block and return the one-line wheel toast.
static func _report(pony: Node3D, rows: Array[String]) -> String:
	var refused := not rows.is_empty() and rows[0].begins_with("record=refused:")
	var title := "SEX READY %s" % str(pony.name)
	L.block(title, rows)
	return "Sex ready refused for %s." % str(pony.name) if refused \
		else "Sex ready for %s." % str(pony.name)
