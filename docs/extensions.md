# Extensions

The cross-mod extension registry is the Core process service that holds the state another mod
leaves on unfplap outside the mare profile layer. The cross-mod API facade validates requests and
writes this registry; the act, the anatomy nodes and the settings-independent presentation read it
through the facade instead of reaching into one another.

## Records and lifetimes

Every record belongs to the owner Node that wrote it. Re-writing moves that owner's record in
place, later owner records win where they overlap, and a record leaves with its owner's tree exit.
The member layer and the mare anatomy overrides belong to their owner and survive a world close;
the live act's depth hold and climax-face request are act-scoped and clear when the act ends or
the world closes. The process exit drops every record and stops watching owners.

## What it carries

The registry carries one player-member layer per owner (visibility and throb), per-mare wink and
clench overrides with a revision the anatomy shape writer polls for, the one active depth hold,
and the one pending climax-face request an act consumes on its next live step. It owns no rules
about anatomy, acts or presentation beyond ownership and precedence; the systems that consume the
values keep their own behavior and boundaries.
