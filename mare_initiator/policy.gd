extends RefCounted
## Pure proactive pacing values: the scan cadence, the retry, the approach, the ask range and the
## heat share. No node, tree, clock, file, settings or game access; the callers supply plain
## values and keep every timer.

## Heat shortens the offer cooldown to this share of the usual wait.
const HEAT_COOLDOWN := 0.25
const SCAN_INTERVAL_S := 0.5
## The director's quiet window: a recent chat or a live exchange holds the scan back.
const QUIET_CHAT_GAP_S := 45.0
## The standing offer's reach: Anon must be within this distance. It is not the walk distance.
const STANDING_RANGE_M := 24.0
const APPROACH_GOAL_M := 2.0
const ARRIVE_RANGE_M := 2.8
const ARRIVE_WAIT_S := 2.0
const APPROACH_TIMEOUT_S := 35.0
const PLAYER_MOVE_CANCEL_M := 5.0
const RETRY_S := 30.0
## A bed invite only considers beds this close to Anon, so she can join without a long detour.
const BED_SEARCH_M := 7.0
## Walking to the bed front.
const BED_LEAD_TIMEOUT_S := 25.0
