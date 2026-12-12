extends RefCounted
## Suite-side per-block character writes through the config service's write funnel. The service
## itself stages a whole character; a suite that needs one block keeps that shape here.

static var C := preload("res://mods/unfplap/config/api.gd").CFG
const PROFILE := preload("res://mods/unfplap/config/profile.gd")


static func save_preferences(id: String, preferences: Dictionary) -> void:
	C._commit(PROFILE.save_preferences(id, preferences, C._draft()))


static func reset_preferences(id: String) -> void:
	C._commit(PROFILE.reset_preferences(id, C._draft()))


static func save_consent(id: String, values: Dictionary) -> void:
	C._commit(PROFILE.save_consent(id, values, C._draft()))


static func save_participation(id: String, values: Dictionary) -> void:
	C._commit(PROFILE.save_participation(id, values, C._draft()))


static func reset_participation(id: String) -> void:
	C._commit(PROFILE.reset_participation(id, C._draft()))
