extends "res://mods/unfplap/act/hands/paths/missionary.gd"
## Face-sit caress path: the missionary anchor chain read on the other half of her body. The seat
## turns her away from his head, so each hand stays on its own side instead of crossing.

func target_side(hand_side: MODEL.Side) -> MODEL.Side:
	return MODEL.side_other(hand_side)
