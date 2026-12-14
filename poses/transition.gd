extends RefCounted
## The base every authored pose edge implements. A transition file owns one document: its own
## source, target, requirements, clock and channels. The registry validates it; `pose_state.gd`
## runs the validated document.

## The authored document. An edge file returns its one dictionary; it adds no runtime state.
func document() -> Dictionary:
	return {}
