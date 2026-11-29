extends RefCounted
## Pure cradle rules for an act offer. The caller gathers the carry facts (his carry, her sleep and
## her cradle doze); this file only applies the rule. The bridal carry is Anon's own hold, so a held
## pony is the source itself rather than a reason to refuse, and a pony already dozing off in his
## arms is not awake enough to be laid on a bed.

## The doze at which she is too far gone to be laid down. The carry's own asleep state sits above
## it, so one threshold covers both.
const DROWSE_MAX := 0.5


## Whether a carried pony may be laid on a bed for the cradle act.
static func ready(carried: bool, sleeping: bool, drowse: float) -> bool:
	return carried and not sleeping and drowse < DROWSE_MAX
