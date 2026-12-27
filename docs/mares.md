# Mares

`mares` is the one roster over live mares and their act readiness, the lifecycle of the per-mare
nodes, the near-gated initiative behind her proactive offer, and the permanent identity gate. It
walks one live mare per physics tick and wraps the live list, so the whole roster is re-asked
continuously over a cycle rather than in one frame; a mare added by another mod or spawned without
a hook is still found. A provider id with no live body keeps no row.

## Readiness

`act_ready(id)` is the durable predicate: the identity gate (adult, participant, provider assertion)
and the relationship row (romance eligible, not friendship-only, and the love level meeting the
Promiscuity floor). `Body.available()` is the transient half for the world-side initiative and the
Act's stable handle: awake and not held. The world gate is `world`'s; "an act is live" is
`act_lock`'s.

The roster evaluates a mare for readiness and offers only while she is near Anon, within the debug
roster range. A far mare still keeps her body, Heat and any enabled Anatomy node, tail seat and
audio handoff; her relationship read and her published row wait until she comes near. The durable
`act_ready` read is not proximity-bound: it answers for any id the roster knows, so an Act that
already holds her handle can always re-check her.

`all_act_ready()` returns the reused, read-only row array. The roster holds the shared body handle
for every live id and asks `reconciled(handle)` whether a presented body has been through a scan;
the Act waits on that after a body swap instead of resolving a node. Two live bodies can share a
stable id while a provider stages a shape: the identity handle the body component holds is the
authority, and the roster does not answer with a body the handle does not present.

The roster creates and removes `Heat` for every live adult mare and `Anatomy` for an anatomy target
while the anatomy mode is on. It attaches them through the body handle and recreates them after a
body swap, and where both exist it wires the heat node's scheduled winks and resting openness to
the mare anatomy node. The mare anatomy node is the membership: the form pipeline presents a body
only when the roster has given it that node, and freeing the node withdraws her presentation. A
Never mode leaves her without an anatomy node, so turning the feature off also releases the
controller and its fitted parts. The same scan presents every live adult mare's tail seat to the
tails service and withdraws it when she stops being an adult, so the seat never depends on the
anatomy node. The scan also hands every live adult mare to the audio service, which owns her
outside-act pack smack; a young pony is never handed over, and a vetoed act or anatomy target still
is, because the smack itself belongs to the game.

## Initiative

The proactive offer path is the service's own, not a per-mare node. A near, act-ready mare gets one
initiative object; the scan visits it when the cursor reaches her, no faster than her own scan
interval. That visit reads the cuddle edge, the body's availability, the durable offer wait, the
quiet window and the dialogue's one reasoning lane before it forms an option list. The initiative
keeps her pacing, the walk and the ask; the dialogue service carries the reasoning and speaks the
ask. Only one route is live at a time: the service steps it every tick, and another mare's visit
starts nothing until it ends. Entering an act invalidates every open reasoning epoch and closes the
walking route; no offer is considered while the lock is held. A far mare, a lost readiness or a
lost body closes her initiative and releases any route, while her durable pacing row stays in the
mod state. The option list, the bed search, the walk and the ask are the initiative's own files
under `mares/initiative/`.

## A capability, not an identity read

Each consumer asks about its own target and receives a yes or no. It never inspects age, sex or the
provider's assertion itself, so the rules below can change without touching a caller. The three
targets are the act, the anatomy and the character list; each takes the participation flag that
belongs to it, and the character target takes none, so the Characters selector can always re-enable
a mare who opted out of acts or anatomy. A young player form blocks every act; the Act runs that
read in its own start checks.

The identity predicate decides adulthood and sex in one place and is private to this service. The id-only
form answers for a body that is not spawned yet, using the named shape's population identity. The
witness age is the only age-shaped answer the mod gives, and it exists for witness wording alone.

## Adults

An adult is an identified character who is neither a filly nor a colt, and never the player's own
pony; the player's own pony is the one presented by the live player form's rig, not a fixed node
name. A stallion counts as an adult for witness wording, but he is not a mare, so he is never an act
or anatomy target.

A provider's `eligible` assertion is a tri-state override. True or false replaces the age flag, and
an absent assertion lets the identity decide. It changes age, not sex: an asserted stallion is still
no target. It belongs to the provider layer alone, so no player value can set it, and the same
assertion answers the durable readiness, which lets a provider pass that row for a pony the base
game never registered.

## Participation

The participation block is subtractive: true means "does not veto", never "grants", and a missing
key means the default true. Its acts flag gates the act target, and its anatomy flag gates the
anatomy target. The tail follows adulthood alone, so neither participation flag withdraws it. The
deprecated tail key is still accepted, validated and returned for the frozen cross-mod shape, but no
capability reads it.

The player's saved block is a sparse difference over the provider's layer. Reset to default clears
the player's participation and returns to the provider's default; it leaves a provider's assertion
alone, because that value was never the player's to clear.

## Consent

The stored consent block is resolved by `config`, from the consent defaults, a provider layer and
the player's differences. The gate does not read it: the live consent question and what each key means
belong to the Act consent part, which reads the block through `config`.

## Reads and caching

Anything stored here is process memory, never a file. The gate reads a live body's identity facts
and the provider assertion and participation block once for a body and settings epoch. That epoch
also keeps her applied Heat and Anatomy nodes, her tail seat and her row, so a steady visit only
re-asks the cheap relationship row. A body or form change, a settings or provider edit, or a player
form change starts a new epoch; a veto or new allowance then takes effect as the scan reaches her,
within one roster cycle. A replacement body also withdraws the nodes the replaced body carried, so
Heat and Anatomy never outlive the body they were built for while a provider keeps it in the tree
but hidden. The Heat node reads the estrus setting itself, and the anatomy mode decides whether the
Anatomy node exists at all. Her love level is the game's bond ladder, re-read for every evaluated
mare; a far mare has no row to go stale. The shape identities used for a body that is not spawned
are cached for one world and cleared with it.

## Boundary

No file outside the service reads the pure identity rules; another system asks for a capability and
never duplicates one. The cross-mod surface is `docs/api.md`; the debug line reads the relationship
facts rather than a gate answer, and the service declares no debug action.
