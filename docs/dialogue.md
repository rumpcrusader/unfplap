# Conversation and dialogue

The dialogue service is the mod's one conversation surface. It owns the bridge to the game's
conversation director, the bounded model transport, and the act's own line channel: when a cue
becomes a spoken line, what the cue prompt carries, the reaction lines, the bystander line and the
idle scan. The act state, its pacing and the act face belong to their own systems.

It is a Feature service with process lifetime. It binds the live director when a world opens and
clears the binding when the world closes, so nothing of the old world survives; the model transport
and its client live for the whole process. The act binds its line channel for one act at a time and
publishes its stable body handle in the live snapshot; the channel reads speech and presentation
through that handle.

A **line** here is one spoken or generated dialogue line, not a source-code line.

## The director boundary

The service stops at the director. It forms no offer and starts no act: the systems that own an
offer read the conversation through two typed reads, the mare the game's own target names and the
next line the player said to her. That line belongs to that mare alone — another pony reads nothing
and takes nothing — and a line whose target is gone is dropped rather than waiting for a later
conversation.

## The conversation bridge

The quiet gate answers whether an automatic scan may begin now and, when it may not, gives a stable
reason name. It reads the game's own state rather than a mod setting: pause, menu and mouse state,
whether the player is free through the shared player-body busy read, whether the director is idle
and clear of an approach, a group exchange or a hearing, and finally the game's own background-AI
policy and its recent-chat window.

The watches read the player's side of a conversation. One answer watch waits for the target's next
spoken line and is cancelled by its scope. The line watch keeps the first new thing he says together
with the mare the director is talking to, until that mare's own read asks for it; an answer watch has
first claim while her own question is pending, so her answer never returns as his invitation. Both
wake from the director's public transcript signal and fall back to its player-text fields; a line
held on a firm authored floor counts only while that floor is held. The bridge and the line channel
reach the director through the world's director view: the public signals, floor and participant
reads, and authored-line surface stay there, and a polled field the base exposes no getter for is
never read from the director node itself.

The bridge also speaks the mod's authored lines: a greeting, a queued line with its own validity
rule, one situation record, and the start's voice-cache preparation. A line the bridge queues is
cancelled only through its key. Its held and delivered state, and its cancellation, come from the
director's authored-line surface through the world's director view, and a line already speaking may
finish where a boundary keeps it. During a live act it also publishes a live prompt-note provider
for the act's mare, so the game's own situation block names the current bed pose; the note is not a
stored event and disappears when the act ends.

## The model transport

The transport is the one bounded model call in the process. It owns the client, a short queue, the
single active request, the per-call deadline and the cancellation handles; it decides when a
background call may run and how long it may take, never what a call means.

A caller supplies its own definition: the instruction, the input and output bounds, the attempts and
the deadline. The definition is read when the call starts, so it must not change after the call is
handed over. The reply sink gets the raw text and the provider error once, and the caller owns the
parser. Nothing is registered centrally, so one caller cannot borrow another's instruction.

## When a cue may speak

A cue is event-driven, not a timer: it must change and stay changed, and a live touch or talk
override gets a shorter hold because its cue disappears with the override. Demand cues are paced with
a wider gap and guarded against the identical text repeating. The same text is not queued twice in a
row, but may return after another cue. The line channel owns the pacing values; the per-mare cue
gap is the profile's.

Only one line owns the shared utterance slot at a time. A cue asks whether the slot is free and
whether the director or the pony is already talking; a reaction bypasses the cue pacing but resets
the shared gap so a cue cannot follow immediately. A queued or generating row expires at its age; once
a line is audible it is left alone.

A cue queues only while she can speak. The pose's contact must not be a mouth contact, and the bed
face-sit's face contact is not one, so it queues and speaks normally. Entering oral ends the act's
own lines, stops her base-game voice and re-asserts the oral mouth shape; bystanders keep their own
turns. Every climax and afterglow boundary and every act end cancels queued and generating lines,
while a line already speaking may finish; the early-stop line is queued after that cancel.

## What the cue carries

The cue prompt's mandatory context is the moment, the state line, the relationship note and its
tone, one shared memory, the face hint, and the preference and recent-line blocks. A part whose slot
is empty is dropped whole; a direct slot renders empty and the rest of the line keeps its shape.

The relationship note is private context, and the tone is an instruction for how openly warm the
line may be, never a label she says aloud. Hurt overrides depth with a careful tone. A guarded line
is for an acquaintance with no romance and a friendly one for a friend; romance lets her warm
further, a first romantic encounter turns tender, and a marefriend is warm. The note also carries the
bond stage, whether it is a first time, and the current mood.

The face hint suggests one valid face tag at the start of the line and, when the moment genuinely
changes how she feels, a feeling tag after the spoken words. Voice emotion stays in the prompt text:
the act's default is a whisper, with calm, happiness, annoyance, surprise, sadness or fear by moment.
The act's own summary may still overwrite the stored mood when the act ends.

A pony a body-change source handles also gets a live body line naming her presented form and whether
it is her own. This line, not the history, tells the model her present shape; an old event may still
describe a previous one. A pony with no such source adds nothing.

One unused shared memory may ride with a cue, colour rather than script: a stored peak is preferred,
then the story journal, then older world events. Intimacy events and private notes are skipped. The
line-angle note adds one fresh angle and a "use something from today" hint, and the optional speech
interjections pace her words to the strokes.

## Reactions and bystanders

A reaction is a generated line with a validity rule the channel re-asks when it delivers, so a stale
line is dropped and a speaking one may finish. The act's reactions are an intentional early end, a
history refusal, the tolerance warning and stop, and the body-change offer once per act.

The bystander pass is always on. It picks one adult observer who can perceive the act, waits before
the first line, then repeats on a chance roll up to its cap; its validity rule checks the observer,
the act event and the live state, and the wording comes from an indoors or outdoors house lookup.

## Reasoning, speaking and asking

`reason` is the bounded decision call: a mare's proactive offer, the player's offer, or one of the
two answers to an offer. The caller supplies the mode, its id, the plain context facts and the
option list it formed; the service supplies the instruction, the payload shape, the parser and the
transport. The decision comes back typed as a proposal: whether she offers, the chosen pose, the
privacy and the line she says. While a call is in flight another call returns nothing, and the
finished decision is collected by the next call for that mode and id, so a late reply never starts a
route twice. A caller can ask `reason_open` for its scope first: a finished decision or a free call
opens it, and a call in flight closes it, so a scan that cannot be served forms no option list.

The ask line is worded here from the initiator's plain facts, in the shipped ask prompt: the place
opening, the free or indirect mode, the heat sentence and the history note. `line` speaks an
authored line as the pony; `ask` speaks the ask and arms the answer watch; `answer` reads and clears
the player's reply once.

## The idle history scan

The scan runs only while she is idle and the game is unpaused. A sincere apology repairs hurt, but
only from the pony currently in conversation with the player and only once per in-game day. A pending
complaint or reminder is spoken at a quiet moment when the player is near and the director is idle;
the first tier is a rare, vague hint with no list of wants. A queued line marks the row announced, so
the same act does not speak twice.

The stored row, its tiers and its wording belong to history. The scan only asks it what to say and
writes the repair back.

## Boundaries

The mood bands and the cue wording are one shared table the readiness part and the scheduler both
read; the act's faces belong to the face service, and the stored memory and its wording to
history. This service owns the conversation, the transport and the line channel; it never queues a
line for a busy mouth or repeats a cue the act already spoke.
