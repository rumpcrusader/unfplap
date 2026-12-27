# World

The world service owns the bound world and player and the scene rules the mod shares. It is a Core
service with world lifetime: the entry binds it when the world and the player arrive and clears it
when the world closes. It answers where
and what — the world root, Anon's body, the reads derived from them and the typed views of the
base-game objects around them — and never whether: every gate, offer and act rule stays with its
caller.

## The bound pair

The service's ready answer means both the world root and Anon's body are bound and still in the
scene tree, and the world-only half serves a caller that must parent or hand off the scene root.
This is the mod's one "is there a world" read; a service never names the entry to ask it. The entry
is the only writer: it binds the world, binds the player body and unbinds on close. An unbound
service answers its absent values, which means "no world yet", not a rule.

## What it answers

It owns the reads a rule is built on: a copy of the world's live mare list; the place directory's
region for a point and the house interior that owns a node; the bed under a downward probe, the
real bed behind a mattress hit, the bed a cradle looks at, occupancy and Anon's seat beside a bed;
the pony Anon holds in his bridal carry and how far she has dozed off there; a house's bed
through its own builder; the shop's item scene and the population's shape catalogue;
the menu and panel gates and the headset test; her stable bond level with a found flag that is
false while the relationship runtime answers nothing. The camera read follows the player's own
viewer: the rig's direct camera while it is the viewer, else the active view's camera, so an
embedded spectator or headset viewport keeps the gameplay camera while the window draws another.
The service also registers the mod's stream catalogue with the game's bounded interaction-sound
mixer and plays its spatial events there. A handful of scene writes belong here because
they are shared scene rules: opening the chat past the act's controls lock, a body's velocity, and
the managed bed
or couch rest release that ends a rest without standing her. It never answers an
offer, a pose, an act start or a gate verdict, and it preloads no other service.

## Scene privacy

`is_private(target, cuddle)` is the one visibility read. It samples the live house and the other
mares around Anon, excludes the target from the other-mare count, and applies the offer or the
stricter cuddle rule. It answers a fact; the offer, the initiative and the Act decide what to do
with it.

## The pony record

The Act builds a stable body handle with `Body.for_id` and holds it on its own context. There is no
pony runtime: after a body change the Act asks the roster's `reconciled(handle)` before rebuilding,
the handle re-points through the act's body session when the change lands, and the context carries
the per-frame values. It is a value the Act fills, not a locator.

## Views

A view is a base-game object with its receiver already bound. The factory caches one handle per
bound node and clears the cache on every bind and unbind, so a swapped body never answers through
the old one. A view built on null still answers with typed empty values, so one held past her
removal cannot crash the caller. A view holds no service and no act state, writes nothing on
construction, and is a convenience surface for the scene reads it owns; a Feature consumer reaches
the base game through the facade, and a Core peer may read it directly.

## The rest family and the navigator

A bed view binds whichever rest-family node holds the row a member reads: the bed itself for the
bedding and the stock rest, the couch or rest it belongs to for the seats and guest entries, one of
its seats for the exit floor, and the seating system for a pony's seating phase. Each call passes
the other nodes it needs — the seat it asks about, the pony, the body stepping off — because they
are not the receiver. The managed rest release asks the seating system's public phase before it
takes a rest, and keeps the base calls that have no public release or finish-guest entry point in
isolated adapters.

A navigator view binds her navigator child, or the navigator itself when a caller recorded it, so
the ledger that took a lease at claim time keeps its reads and writes even after the pony read is
lost. The lease remains the property of whoever claimed it, and only that caller's operations pass
through here, with no claim, reassignment or release of its own.

## The other views

The director view is the one view bound to two nodes: the director itself and the bound world's
context, which answers the impressions and the journal. It carries the director's public
conversation surface — its transcript and reply signals, floor and participant state, authored-line
delivery and cancellation, and action commits — and keeps every polled field the base exposes no
public getter for behind the view, so callers never poll the director node themselves. Every
pony-keyed call translates the mod's stable ids to the game's spelling. The inventory view binds the inventory node,
while the store a slot row reads and the bar a visibility call asks about are passed. The menu view
binds the world root for the named panels. The sound view has no bound receiver: it passes an
owner's catalogue and spatial event playback to the game's bounded interaction-sound mixer. The
relationship view binds the relationship runtime; it
reads her stable bond state and her friendship-only choice for Feature callers and reports a
completed act through the runtime's own intimacy note, while the older record copy is kept for the
debug writer. The store-keyed members
take the store because the pony or the store is not the receiver. The
mods view binds the game's registry: its stable rows, declared versions and hook API number are
typed reads, and its save, input-claim and input-route calls are forwarded. The caller that decides
to save or claim owns that call. The affection view binds the scene's stock kisser, and passes the affection,
pose, Beat, cuddle and reach objects its other members write.

## Base-game access and failure

The world facade and its views read the base game where they use it, and keep the quiet answer: a
member that is gone or was renamed yields a typed zero instead of an error — a handle reads null, a
flag false, a measurement `NAN`, a point zero or infinite, a list empty; a clamp hands back its
input. A freed or mismatched argument takes the same answer. A typed copy or a typed view is the
only allocating answer; the per-frame reads copy nothing, and the few calls that rebuild or sense go
through the game's own allocation.

## Data and boundary

The service stores no saved data. It holds the bound handles and the view caches, all cleared on
every bind and on close, and it writes nothing to the settings file or the mod state. It declares
no setting, no control and no debug action. The debug tooling reads the scene through it like any
other consumer, and it never calls back into the entry.
