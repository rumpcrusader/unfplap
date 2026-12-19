# Debug

The debug service is the mod's one debug surface: the Debug blocks the settings page draws, the
hold-middle action wheel and Show data. A debug action is a one-off command, never a stored
preference. The service's action files run one body each, the executor composes them, and Show
data's rows are the ones the owning services expose, so another module carries only the `debug_*`
primitive an action needs. A function outside this service whose reason to exist is debug carries
the same prefix; a normal view action the tools use keeps its name.

The service is Core with process lifetime, so its Debug blocks work in the main menu as well as in
a world. Its host reads the game's player, world root, inventory, mods registry, world context and
impressions directly, while the sex-ready helper reads her bond store and writes its record through
the world's relationship view, because the game has no public write for that cheat, and commits her
mood directly; the scene rules it must not duplicate — bed/rest, the
navigator lease, camera, interactor and the menu gate — stay with `world`. It reads a live act
through `act_lock` and that act's typed `debug_*` commands; the old offer, initiation and negotiation
actions are gone.
A settings edit closes an open wheel when debug goes off, and both a world enter and a world close
drop an open wheel.

The debug tail hide is the service's own view: while its switch is on, the service collapses the
bone chains that draw every loaded pony's tail, so a hidden rig tail cannot show through a merged LOD
mesh. It changes only the bone poses: the seat and dock rows stay in place, though a dock skinned
to the hidden chain collapses with it, and a world close restores every chain.

The debug aim points are the service's own view too: two small unshaded spheres mark the live
opening and the player tip while their switch is on, resolved through the anatomy locator every
frame, and the Act publishes only the hole target so the anus marker reads orange instead of the
vulva's pink.

## The table

One entry describes one operation: its label and help, the action id the registry runs, the settings
tab and row it joins, whether the settings block draws it, its compact wheel label and, where the
label follows the aimed mare's phase, its second wording. Entries that share a row must stay
adjacent.

A wheel-only action is marked so the settings block skips it, which keeps the wheel as its only
trigger; such actions are desktop-only. A gate hides an action on every surface, the wheel
included, and a closed gate is a hidden button rather than a dead one. The wheel's pages are part of
the table as well, and the live act chooses between the act page and the mare page. A tab with no
panel action draws no action block, so General's Debug block and the World tab carry none.

A full label falls back to the entry's label, and so does the compact one. When an entry names a
phase and the target reports that phase, the entry's second wording replaces it, so one slot can
read Force or Clear without a second entry.

## The wheel

Nothing exists until someone holds the middle button with debug on, so a pack with debug off never
builds it. The middle press is one input claim: when the gate refuses, the claim answers false and
the press keeps its normal game route. The centre names the target and whether it was aimed or came
from the live act. Holding the middle button opens it and releasing on a slot runs that action; a
release in the centre just closes. A left click over a slot runs it, a right click or Escape
closes, and the game's developer keys close it and pass through. While open it consumes mouse
motion, mouse buttons and keys, so the act neither thrusts nor free-looks.

The wheel's open gate is one decision over the frame's facts: debug on, a desktop build, a live
world, an unpaused tree, the desktop view, a focused window, a captured cursor, no open menu, no
text focus and the left button up. A headless display, a pause, a free mouse or a typing caret each
close it on its own, and every caller reads that one decision rather than re-deriving it.

The wheel closes on a lost target, a dead gate, a changed act context, a world close, a settings
change that turns debug off, a pause, a lost focus, a mouse-mode change, a menu or a headset. It
leaves the tree running, never dims the view, holds no key of its own and changes no setting.

## Show data

Show data collects a stable, indented block for the aimed mare and the live Act: the evidence a
debug session needs, gathered in one place so a later overlay can render the same sections. The act
section exists only while she owns the live act, and the whole block prints as one log entry.

## The actions

The proactive ask is no longer a debug action; it belongs to the mare. Bed cuddle is the stock
bed invite, and its result goes to the log. Make sex-ready clears her busy state and writes the
game's bond record, raising her only as far as dating and leaving the romance tier untouched; a
missing bond store refuses before anything changes.

The deep stretch runs through the Idle Life pack only when that pack is active at its verified
version; an older, switched-off or unreadable pack leaves the entry unbound.

The remaining actions change the live game state through the service that owns it, or edit whichever
placement the placement editor selects, which shares the aimed-mare rule with every other action. The
pose reload sits on the act wheel and the footstool on the mare wheel; the face-sit toggle never
ends the act. The placement editor's print writes its selected row and every live tail seat to the
log; the surface gets one confirmation line. The standing act's glance action cycles the
over-the-shoulder look left, right and off; a bed act hides it. The form actions appear only on the
act wheel while a shape-changing source is active; they need a live act. Every action returns one
line for its surface while the detailed rows go to the log.

## The console

A Debug block button or a wheel slot is the only trigger for an action, which leaves the game's own
developer keys usable while the mod is loaded.

The console is the game's own: the developer flag gates it, a player build opens that flag by
pressing Settings > Updates several times, and an act's control lock keeps it shut while an act
runs.

## Logging and the perf panel

Enable debug controls logging and the detailed overlays, not the HUD. Every line, including the rows
of a multi-line block, carries the mod prefix and the source file's path below the mod root, so
interleaved game output cannot continue a mod line and a line names where it came from. One sink adds
both, no other module prints its own way, and every file logs through its own view of that sink; the
one shared gate is what Enable debug moves. Warnings and errors always print. Debug lines are the
compact record of an act and a body change, plus the debug actions' own reports; per-frame, per-stroke
and periodic telemetry is not kept in the build and is added only while a specific investigation needs
it. The cross-mod API relay logs each delivered `act_progress` and `act_result` payload under the
`api` tag, so the event stream a consumer receives can be read from the log.

**Perf output** is a separate pill and needs Enable debug too. None leaves the profiler off and
reading no clock. Log prints one window a second. Show draws the corner panel with the same rows,
every row coloured against its own target so a red cell is the place to look first. Both does both.
Every node the mod owns opens one chunk at each process, physics, input or skeleton-modification
callback it runs; helper work inside a callback stays in that callback's row, so the rows are the
disjoint callback roots and the total is the mod's whole cost. The per-mare rows aggregate and report
the live body count in the call column. A permanent first row gives the mod's whole cost in one line
and keeps the window's worst single call, and the caption carries the engine frame numbers and the
measured refresh rate once a second window exists. The panel ignores the mouse and never blocks
the act view or the wheel.

None, Log or a closed Enable debug keeps the panel hidden, and the next shown window redraws the
same rows.
