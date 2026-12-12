# Mares

`mares` is the one roster over live mares and their act readiness, the lifecycle of the per-mare
nodes, and the permanent identity gate. It walks the world's live mare list once a second, spread
over physics ticks, so a full roster is never reconciled in one frame; a mare added by another mod
or spawned without a hook is still found. A provider id with no live body keeps no row.

## Readiness

`act_ready(id)` is the durable predicate: the identity gate (adult, participant, provider assertion)
and the relationship row (romance eligible and the love level meeting the Promiscuity floor).
`available_body(body)` is the transient half for the world-side initiators and the Act's stable
handle: awake and not held. The world gate is `world`'s;
"an act is live" is `act_lock`'s.

`all_act_ready()` returns the reused, read-only row array. `body(id)` resolves the live body for the
Act and for a body swap. Two live bodies can share a stable id while a provider stages a shape: the
identity handle the body component holds is the authority, and the roster does not answer with a
body the handle does not present.

The roster creates and removes `MareInitiator` for every act-ready mare, `Heat` for every live adult
mare and `Anatomy` for an anatomy target. The nodes are parented to the body and recreated after a
body swap. The mare anatomy node is the membership: the form pipeline presents a body only when the
roster has given it that node, and freeing the node withdraws her presentation. The same scan hands
every live adult mare to the audio service, which owns her outside-act pack smack; a young pony is
never handed over, and a vetoed act or anatomy target still is, because the smack itself belongs to
the game.

## A capability, not an identity read

Each consumer asks about its own target and receives a yes or no. It never inspects age, sex or the
provider's assertion itself, so the rules below can change without touching a caller. The three
targets are the act, the anatomy and the character list; each takes the participation flag that
belongs to it, and the character target takes none, so the Characters selector can always re-enable
a mare who opted out of acts or anatomy. A young player form blocks every act; the Act runs that
read in its own start checks.

The identity predicate decides adulthood and sex once and is private to this service. The id-only
form answers for a body that is not spawned yet, using the named shape's population identity. The
witness age is the only age-shaped answer the mod gives, and it exists for witness wording alone.

## Adults

An adult is an identified character who is neither a filly nor a colt, and never the player's own
pony. A stallion counts as an adult for witness wording, but he is not a mare, so he is never an act
or anatomy target.

A provider's `eligible` assertion is a tri-state override. True or false replaces the age flag, and
an absent assertion lets the identity decide. It changes age, not sex: an asserted stallion is still
no target. It belongs to the provider layer alone, so no player value can set it, and the same
assertion answers the durable readiness, which lets a provider pass that row for a pony the base
game never registered.

## Participation

The participation block is subtractive: true means "does not veto", never "grants", and a missing
key means the default true. Its acts flag gates the act target, and its anatomy flag gates the
anatomy target, with the tail following the same decision. The deprecated tail key is still
accepted, validated and returned for the frozen cross-mod shape, but no capability reads it.

The player's saved block is a sparse difference over the provider's layer. Reset to default clears
the player's participation and returns to the provider's default; it leaves a provider's assertion
alone, because that value was never the player's to clear.

## Consent

The stored consent block is resolved by `config`, from the consent defaults, a provider layer and
the player's differences. The gate does not read it: the live consent question and what each key means
belong to the Act consent part, which reads the block through `config`.

## Records

Nothing here is stored or saved. A live body's identity record is built on its first capability read
and is rebuilt only when its era moves: a new identity, a settings generation or a provider
revision. A capability read is therefore a lookup and a predicate, cheap enough for the discovery
loops that call it every frame. The shape identities used for a body that is not spawned belong to
one world and are cleared with it. A settings or provider edit asks the next scan to re-ask the
gate, so a veto or a new allowance takes effect on the next frame.

## Boundary

No file outside the service reads the pure identity rules; another system asks for a capability and
never duplicates one. The cross-mod surface is `docs/api.md`; the debug line reads the relationship
facts rather than a gate answer, and the service declares no debug action.
