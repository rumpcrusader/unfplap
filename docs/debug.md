# Debug

The debug service is the mod's one debug surface: the Debug blocks the settings page draws, the
hold-middle action wheel, Show data and the skeleton overlay. A debug action is a one-off command,
never a stored preference. The service runs the action bodies itself, so no other module carries a
debug operation, a Show data row or a wheel page.

The service lives for the whole load, so its Debug blocks work in the main menu as well as in a
world. A settings edit closes an open wheel when debug goes off and resyncs the overlay, and both a
world enter and a world close drop an open wheel.

## The table

One entry describes one operation: its label and help, the method that runs it, the settings tab and
row it joins, whether the settings block draws it, its compact wheel label and, where the label
follows the aimed mare's phase, its second wording. Entries that share a row must stay adjacent.

A wheel-only action is marked so the settings block skips it, which keeps the wheel as its only
trigger; such actions are desktop-only. A runtime gate hides an action on every surface, the wheel
included, and a closed gate is a hidden button rather than a dead one. The wheel's pages are part of
the table as well, and the live act chooses between the act page and the mare page.

A full label falls back to the entry's label, and so does the compact one. When an entry names a
phase and the target reports that phase, the entry's second wording replaces it, so one slot can
read Force or Clear without a second entry.

## The wheel

Nothing exists until someone holds the middle button with debug on, so a pack with debug off never
builds it. The centre names the target and whether it was aimed or came from the live act. Holding
the middle button opens it and releasing on a slot runs that action; a release in the centre just
closes. A left click over a slot runs it, a right click or Escape closes, and the game's developer
keys close it and pass through. While open it consumes mouse motion, mouse buttons and keys, so the
act neither thrusts nor free-looks.

The wheel's open gate is one decision over the frame's facts: debug on, a desktop build, a live
world, an unpaused tree, the desktop view, a focused window, a captured cursor, no open menu, no
text focus and the left button up. A headless display, a pause, a free mouse or a typing caret each
close it on its own, and every caller reads that one decision rather than re-deriving it.

The wheel closes on a lost target, a dead gate, a changed act context, a world close, a settings
change that turns debug off, a pause, a lost focus, a mouse-mode change, a menu or a headset. It
leaves the tree running, never dims the view, holds no key of its own and changes no setting.

## Show data and the skeleton

Show data collects a stable, indented block for the aimed mare and her runtime: the live evidence a
debug session needs, gathered in one place so a later overlay can render the same sections. The act
section exists only while she owns the live act, and the whole block prints as one log entry.

The skeleton overlay follows its own persisted switch and exists only while debug is also on. It
draws the nearby loaded ponies' body, face and hair skeletons and updates at a fixed rate over a
bounded range. Clicking a joint prints its details; the click arrives through the one mod input
path, never a global hotkey. The switch itself belongs to the anatomy settings.

## The actions

Triggering an offer forces the proactive ask for the aimed mare: it skips the quiet, cooldown and
reasoning checks but keeps eligibility, the pose list and the free-bed gates. Bed cuddle is the stock
bed invite, and its result goes to the log. Make sex-ready clears her busy state and writes the
game's bond record, raising her only as far as dating and leaving the romance tier untouched; a
missing bond store refuses before anything changes.

The remaining actions change the live game state through the service that owns it, or edit whichever
placement the placement editor selects, which shares the aimed-mare rule with every other action. The
pose actions reload the authored base or toggle an internal variant and never end the act. A hull
rebuild asks the garment pack to rebuild its depth field and is inert without the pack. Every action
returns one line for its surface while the detailed rows go to the log.

## No hotkeys, and the console

The table declares no global hotkey. A Debug block button or a wheel slot is the only trigger, which
leaves the game's own developer keys usable while the mod is loaded; a declared hotkey remains
possible for an action that genuinely has to fire while the world is unpaused.

The console is the game's own: the developer flag gates it, a player build opens that flag by
pressing Settings > Updates several times, and an act's control lock keeps it shut while an act
runs.

## Logging and the perf panel

Enable debug controls logging and the detailed overlays, not the HUD. Every line, including the rows
of a multi-line block, carries the mod's prefix; one sink adds it, so no other module prints its own
way.

Print perf logs is a separate switch and needs Enable debug too. With both on, the profiler prints
one window a second and the corner panel shows the same tree as it printed, every row coloured
against its own target so a red cell is the place to look first. A permanent first row gives the
mod's whole cost in one line and keeps the window's worst single call, and the caption carries the
engine frame numbers and the measured refresh rate once a second window exists. The panel ignores
the mouse and never blocks the act view or the wheel.

Either switch off hides the panel, and the next window redraws the same node.
