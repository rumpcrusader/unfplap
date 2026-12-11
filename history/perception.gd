extends RefCounted
## Scene adapter for the witness perception: the mares' senses, sleep, place and the age rule.

const WORLD := preload("res://mods/unfplap/world/api.gd")
const Body := preload("../body/body.gd")
const PlayerBody := preload("../body/player_body.gd")
const MARES := preload("res://mods/unfplap/mares/api.gd")
const PONY_ID := preload("res://mods/unfplap/shared/pony_id.gd")
const FACTS := preload("res://mods/unfplap/history/facts.gd")
const TEXT := preload("res://mods/unfplap/history/text.gd")


## Adult ponies perceiving the act right now, and the sense they used.
## Read-only, and young ponies are never included.
static func observers(game: Node, service: MARES, partner: Node3D) -> Array:
	var out: Array = []
	if game == null or service == null or not is_instance_valid(partner):
		return out
	if not partner.is_inside_tree():
		return out
	if PlayerBody.bound().is_young():
		return out
	var list: Variant = game.get("mares")
	if not list is Array:
		return out
	for node: Variant in list:
		if not is_instance_valid(node):
			continue
		var observer: Node3D = node as Node3D
		if observer == null or observer == partner or not observer.is_inside_tree():
			continue
		if bool(observer.get("sleeping")):
			continue
		if service.witness_age(observer) != MARES.Age.ADULT:
			continue
		var observer_id := _pony_id(observer)
		if observer_id.is_empty():
			continue
		var body := Body.of(observer)
		var seen := body.can_see(partner)
		var heard := false if seen else body.can_hear(partner)
		if not seen and not heard:
			continue
		var row := FACTS.Observer.new()
		row.id = observer_id
		row.node = observer
		row.sense = FACTS.Sense.SIGHT if seen else FACTS.Sense.SOUND
		row.indoors = WORLD.house_at(observer.global_position) != null
		out.append(row)
	return out


## One private event and perception per observer, for the debug log.
## A perception, never a conclusion; the game builds the memory she keeps.
static func witnesses(game: Node, service: MARES, partner_id: String,
		partner_name: String, serial: int, partner: Node3D) -> Array:
	var out: Array = []
	if game == null or service == null or not is_instance_valid(partner):
		return out
	if not partner.is_inside_tree():
		return out
	if PlayerBody.bound().is_young():
		return out
	var list: Variant = game.get("mares")
	if not list is Array:
		return out
	for node: Variant in list:
		if not is_instance_valid(node):
			continue
		var observer: Node3D = node as Node3D
		if observer == null or observer == partner or not observer.is_inside_tree():
			continue
		if bool(observer.get("sleeping")):
			continue
		var identity: Variant = observer.get("identity")
		if identity == null:
			continue
		var observer_id := _pony_id(observer)
		if observer_id.is_empty():
			continue
		var kind := service.witness_age(observer)
		if kind == MARES.Age.NONE:
			continue
		var young := kind == MARES.Age.YOUNG
		var body := Body.of(observer)
		var seen := body.can_see(partner)
		var heard := false
		if not seen:
			heard = body.can_hear(partner)
		if not seen and not heard:
			continue
		var indoors := WORLD.house_at(observer.global_position) != null
		var place := WORLD.place_at(observer.global_position)
		var sense := FACTS.Sense.SIGHT if seen else FACTS.Sense.SOUND
		var text := TEXT.witness_text(partner_name, young, indoors, serial, sense)
		var event_id := "witness_%s_%s_%d" % [observer_id, partner_id, serial]
		var ctx: Variant = game.get("world_context")
		if ctx is Node and is_instance_valid(ctx):
			ctx.record(TEXT.witness_kind(young), text, [observer_id], [partner_id, "player"],
				event_id, place)
			var impressions: Variant = ctx.get("impressions")
			if impressions is Node and is_instance_valid(impressions):
				impressions.commit(observer_id,
					TEXT.witness_impression(partner_name, young, indoors, sense),
					event_id + ":gain")
		var row := FACTS.Witness.new()
		row.id = observer_id
		row.young = young
		row.sense = sense
		row.indoors = indoors
		row.distance = observer.global_position.distance_to(partner.global_position)
		row.place = place
		row.text = text
		out.append(row)
	return out


static func _pony_id(observer: Node3D) -> String:
	return PONY_ID.from(str(observer.get_meta("relationship_id", "")), observer.get("identity"))
