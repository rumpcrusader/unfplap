# Act audio

The act audio service is the one authority on what an act sounds like: the act cue catalogue, the
game's own breath and climax voice, and the policy that mutes her Ponese audio. It is a Feature
service with process lifetime. It registers its cue catalogue on the game's bounded
interaction-sound mixer and owns only the per-act handle every act module calls, the breath policy
and the outside-act flank smack.

## Playback and the handle

The game's bounded interaction-sound mixer owns the voices, cooldowns and world bus. The service
registers every foley cue, the breath samples and the squee once for the process; an act cue, a
breath beat and her climax are then spatial events on that mixer. The handle binds the body node,
the stable body handle, the stable id and the bed when the act opens, and every call without it is
a quiet no-op, which is how a suite constructs one. Ending the act restores her voice and resets the
breath cadence, leaving the registered catalogue for the next act. A world close resets the same
breath state; shutting the service down unsubscribes the settings channel and drops its streams.

The handle is per act: simultaneous acts would share the game mixer's bounded voice pool and need
no per-handle player.

## Strokes and the bed

The bottom of a stroke is the body slap, the bed or fabric layer and the inward slide. A plap tier
arrives from the stroke tracker; the slap needs both a tier and a real skin gap inside the contact
window, whose tiny tolerance only absorbs floating-point residue around full contact. The tracker
picks firm or rough from the bottom speed; a slow arrival that still reaches full depth gets a soft
tier, which plays the firm cue gently instead of staying silent.

The bound bed decides the surface: a bed-bound act gets the bed layer, a bed-less act gets none, and
only a couch, sofa or cloth surface adds the fabric layer. The pose view's impact profile is
deliberately left unread here, so a pose cannot invent a surface the act has not bound; the deferred
stroke event will carry the profile instead.

The caller asks whether this frame crosses outward and then plays the outward slide on that frame,
so an act that skips frames does not have to read the rump every frame. The depth pair travels with
the request because the tracker owns depth and an audio-side cursor would go stale across the
skipped calls.

## Her voice

Her generated line plays through the director's own vocal player while the director is idle, at
most once per cooldown; a stroke inside the cooldown stays silent. The `mute_ponese_audio` setting
keeps the text HUD and the generated line but silences only a voice that is effectively Ponese; a
generated character voice is left alone.

The mute setting is live without an act call: the service reads it and follows the settings change
notification itself, so an edit gives the saved volume back and applies the new policy to every open
handle. A body change rebinds the handle, which returns the old player's volume and applies the
policy to the new body's own player.

## Kiss, climax and breath

A kiss that lands without the mouth contact plays the pack cue at her snout; the oral turn's idle
timer uses the game's own soft kiss. Her climax is the game's squee at her snout, with no pack layer
of its own.

The rendered tick runs the vocal cooldown down and drives the breath from the act state and the live
thrust rate: posing in and restore are silent, the active act breathes, the climax peaks and the
afterglow fades. A body swap resets the breath clock and the resume restarts it under the new body.

## The game's vocal cache

The game caches one vocal player per pony id and parents it to her body. A body change frees that old
body and leaves a freed instance in the cache, and the game's typed read at play time fails before
its own validity guard. The service clears only the bound pony's id before the next play, guarded
against a changed or missing cache, so the game builds a fresh player under the presented body; it
never touches another pony's entry. The base game exposes no public vocal-occupancy/clear-one call or
pony voice-player getter yet; one isolated adapter holds both private reads and the upstream request
stays open.

## The outside-act smack

Outside an act, her flank smack plays the pack's hand variants on the game's own flank player: the
variants ride the native play call, so the decal, the blush, the jiggle and her reaction stay on
it, and only a body that carries that player is touched. The roster hands over every live adult
mare it finds, so the layer reaches a mare added by another mod and a mare seen while the switch is
off joins when it is turned on. A restore puts back exactly the stream, level and pitch the player
had, whether the switch went off, the world closed or an act took her.

An act takes the same player for its own per-impact variants through the body's flank view and
gives it back when it ends, so an act pony never carries both layers at once and a body swap
mid-act moves the exclusion with her. The audio service still chooses the cue; the body view only
installs and restores the player. The layer owns no per-frame work: it acts on the roster's handoff,
the switch and the act's start and end.

## Settings and packs

The service follows two settings: the Ponese mute for her voice inside an act and the pack smack
switch for her flank outside one. The base-game breath and climax are always on. The foley streams
belong to the external resource pack, so a checkout without the pack cannot run the act. The native
flank player is reached through its public sound field with a child-name fallback, isolated in the
smack layer until the base exposes a play-without-swapping hook.
