# Body change

The body-change service gives a presented body its typed form, moves a pony between bodies when a
provider supplies another shape, and turns a provider's observation into the one transition the
body component performs. The service owns the provider registry, the live-change index and the
change driver; the Body component owns the presented form, the apply path and the event fan-out. A
provider owns its pack, its forms and its own timing. The act's body session is a separate owner:
it takes the one suspend/resume an act performs around a body it is driving, and the service never
resumes an act.

## One identity, one form

A pony has one identity that outlives the body on screen. Memory, dialogue, preferences,
eligibility, act history and the summary follow that identity, so a nickname, a relationship or an
act never depends on which shape stands there. The presented body carries the form: the identity it
belongs to, an optional borrowed form id, a display name, the fit row the anatomy and the tail seat
use, and the rig that positions a winking body.

The own form carries no form id. Its name, fit and rig fall back through the identity's own data,
and the body's live scale rides with it. A body with no stored form reads its own form, built once
and kept; an unbound handle answers that own form. The form lives on the identity's stable Body
handle, not in a second service store.

## The apply path

One write applies a form to a body, and everything that must follow a form change hangs off it. The
Body handle writes the form's mirror keys and live scale onto the presented body, decides whether
the change is a retarget or a same-body refresh, and announces it. The service only asks for the
transition; it never keeps a parallel form or revision.

An impossible or non-finite scale is clamped to what the body can carry before any subscriber sees
it. The form is stored with a revision and only what actually changed is touched: a body taking its
first form binds, the same body with a new revision or changed values refreshes, and the same form
applied again does nothing.

A provider can learn a detail after the body is up: a prepared form may gain its tail root a few
frames later, the next prepare bumps the revision, and the refresh path takes the revised form
without a new body. The component arms one release on the body's own exit, so a body leaving the
tree gives its subscribers the lost event even when nobody asks it to; the handle keeps the form only
while its last holder keeps the handle.

## Providers

A provider is the typed source of forms. It registers with the service, claims the bodies it
handles, supplies the form for a new body, runs one change at a time and reports when its own
observed state moves. Registration refuses anything outside the contract, so the source list can be
trusted.

The base mechanism is push-only and never polls. A provider watches its own pack on its own timer or
signal and pushes what it sees; one that has no form for a body yet leaves the own form in place. A
pack an install does not have, or a feature a player switched off, registers no provider and the
mechanism stays inert for those bodies.

A future provider supplies a feature gate, its body claims, its change state, the typed form per
body and its observation. The offer policy, the installed character list and the tail hooks are
optional. The base mod never names a provider's characters, pack ids or mesh markers.

## The live change

A change is indexed by its provider and by both presented bodies, so the service's watchdog and the
provider's own read never depend on a scan. A provider runs one change at a time, and a second
provider cannot overwrite a change another one already holds for the same body: an idle change
never replaces an act's change.

A terminal change clears its provider's entry and both body entries. A body that leaves the tree
releases only the key that names it: the departing predecessor's entry disappears while its
successor keeps the change readable, and a successor that exits before it settles clears the change.
The provider keeps the finished change as a record the debug surface may read, and the in-progress
question stays separate from that record.

The service asks the identity handle to begin a transition when the provider reports a change,
commits the new body when the provider supplies it, and aborts on failure. The handle's events are
the only thing the act sees: it suspends its own presentation on `will_transform`, rebuilds on
`transformed`, refreshes on `form_revised`, and ends through its one exit on `transform_failed` or
`lost`. The service never reads the Act and never resumes it.

A body that never arrives is given up on after the watchdog: the old body stays presented and the
handle tells its subscribers the change failed. A change that lands while the act is already
returning is a failure the act's own exit handles; it never resumes a half-restored act.

## The shape offer and the reveal

A provider decides whether and when to offer, what the offer says and what a reveal does. The act's
shape conversation keeps the once-per-act gates and executes the generic effects; the provider
policy answers the question. A provider that wants none of it simply answers nothing.

The offer question is asked on live act time until the offer is made or the chance is spent, and a
no before the provider's own trigger spends nothing. A provider without a policy, or with an empty
offer line, never offers. The written offer becomes the act's one shape reaction.

A player line that names a form starts a player's change; a line that asks for her own body starts a
reveal. A completed player change applies the provider's offer-accepted effects; a completed own-form
ask applies the reveal effects once and gives the act its exceptional face beat. Heat and a cue land
only while the act itself is live; the memory kind and the peak become the reveal impression and the
peak. An AI-started change is neutral: it uses no player effects and leaves the player's pending
offer exactly where it was, so her own initiative neither spends nor restores it.

An unanswered offer ends with the act. A player-named change that fails before a new body arrives
puts the offer back, so the player can ask again in the same act.

## Subscribers

A system that must release or rebuild something on a body replacement connects to the identity
handle's opaque events. The anatomy node, the roster's per-body nodes and the act node are the
shipped subscribers; the component's own face, coat, tail, wing and physical views follow the
handle at use, and the LOD rebuild is the component's own apply step. A system that is absent or
driven by a switched-off pack does nothing, and the rest of the chain still runs.

Each subscriber reads the handle it was built from and adds no line to the entry. A subscriber
added later joins the handle's own event fan-out, and a body the Act is not driving is inert rather
than broken. The act's session is one subscriber: it applies the same-body refresh without a
suspend, the retarget with the one suspend, and waits for the roster's own scene nodes before the
resume.

## Failure and restore

The component answers an unbound handle for an invalid body, and a provider that prepares no form
leaves the presented body alone, so a failed swap is an unchanged body rather than a half-applied
one. The mechanism never ends an act: no force-stop, no exit and no resume of a suspended act
belongs here, and the old body and the offer behave as they did before the change failed.

## Diagnostics

With the debug switch on, one line records each transition with the identity, the form, the fit and
the rig, the scale and revision, and what the handle did. The act's own swap lines carry the
suspension, adoption, resume and failure phases, and the form never becomes a HUD row: the reveal
stays the player's discovery.
