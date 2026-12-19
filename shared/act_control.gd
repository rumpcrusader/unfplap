extends RefCounted
## Pure bounds and key rules shared by the cross-mod facade, the act's hold path and the input
## shield. No scene read, no service, no settings: the values are fixed policy both sides agree on.

## The most the held tip may pull back behind her lips, in metres.
const STANDOFF_M := 0.025
## The fastest a held depth may move, in metres per second. A large target change becomes a
## stroke instead of a one-step teleport.
const HOLD_RATE_MPS := 0.45
## Keys the act's shield owns even while the game's mod input router has a claim on them.
const ACT_HOSTILE_KEYS := [
	KEY_Q, KEY_W, KEY_E, KEY_A, KEY_S, KEY_D, KEY_Z, KEY_X, KEY_F,
	KEY_V, KEY_N, KEY_G, KEY_H, KEY_C, KEY_T, KEY_SPACE,
]


## True when the event is a key the act itself uses or passes, so a third-party claim must not
## take it through the router.
static func protected_key(key: InputEventKey) -> bool:
	if key == null:
		return false
	if key.physical_keycode in ACT_HOSTILE_KEYS:
		return true
	if key.is_action("stand_up") or key.is_action("move_jump"):
		return true
	return false
