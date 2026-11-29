# Mares

`mares` is the one roster over live mares and their act readiness, and the lifecycle of the
per-mare nodes. It scans the world's live mare list once per second; a mare added by another mod or
spawned without a hook is still found. A provider id with no live body keeps no row.

`act_ready(id)` is the durable predicate: identity through `eligibility` (adult, participant,
provider assertion) and the relationship row (romance eligible and the love level meeting the
Promiscuity floor). `available(pony)` is the transient half: awake and not held. The world gate is
`world`'s; "an act is live" is `act_lock`'s.

`all_act_ready()` returns the reused, read-only row array. `body(id)` resolves the live body for the
Act and for a body swap.

The roster creates and removes `MareInitiator` for every act-ready mare, `Heat` for every live adult
mare and `Anatomy` for an anatomy target. The nodes are parented to the body and recreated after a
body swap.
