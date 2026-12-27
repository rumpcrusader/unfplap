# Act

One Act node runs one act. `act_lock` asks the entry's act factory for it from a start request; it
lives under the entry, and owns exactly one mare and the player. It holds her id and a stable body
handle, so a body change lets the body session release and rebuild its parts without restarting the
act.

## States

`Start` runs the last checks and the ordered start ledger: it resolves the bed, takes the scene
lease, runs the scene's own start setup, builds her pose and captures the bed scene the exit gives
back. A cradled mare is laid on the mattress in that setup, so the capture and the pose see her on
the bed the act will give back. The capture happens once that setup has moved the pair, so a bed act
restores them where the act began instead of mid stand-up. A failed check aborts; its first update
enters `Finish(ABORTED)`, which writes no history.

While the act is live her body carries the game's `affection_active` marker beside the act's own
`sex_active`, so the world treats her as in an affectionate scene: crowd detail, idle flicks, AI
actions, desktop cheek and nose gestures, and cuddle or bed invitations stand back. The stock kiss
removes that marker when it ends, so the act puts it back while it is live; `Finish` clears it.

A standing act has no bed to give back; its start stands Anon up from any bed or couch rest, then
writes the player's own placement instead. Anon lands on her centreline at the pose's gap with his
yaw and aim on her authored neck line, the footstool stack rises under him when the pose spends one,
and the camera's facing lock starts from that spot, so the shot holds her rather than drifting with
the yaw he arrived with. His eye line is
his own standing eye scaled by the act's per-size value, with a separate value for a presented royal
body; her rest eye and the form's entrance never move it, so a shorter or taller body changes his
spot and his aim but not his body scale. With the anatomy
presented, an alignment that asks his pelvis down lowers the act's eye line instead of grading his
torso, so the game's own stance takes the whole body and the camera down with it. The eye line and
the aim return in `Finish`; he keeps the facing the act ended on. An AnonPony or a headset act has
her placed in front of that rig instead, because she rides it. A placement that cannot solve leaves
the rig untouched: it never ends an act. A body change and a same-body form revision re-solve the
presented body's eye line, aim and view, but keep the start's rig spot and yaw, so the new form
drives the eye and camera instead of walking him forward. A form revision also clears the hands'
cached paths and game holds, so a same-scale mesh swap cannot keep the previous body's anchors under
a palm. A body transition before the start has placed him
leaves the start's own placement to run. Nothing gates a start on the game's idle presentation any
more; the act's own face entry already drops it.

Her standing frame is not frozen: the authored pose carries a small live layer of breath and a
slow spine weight shift, scaled by the pose's own ramp. The breath quickens and deepens as the
meter warms; the weight shift stays slight. The pelvis is never rotated, so it stays over the act
contact and the hooves and standing placement do not move. The glance runs a small turn up the
spine and into the neck; the chest takes only a small share, and her head's own gaze carries the
look past it. Every glance throws her head back toward Anon and lifts her chin, split across the
neck and head so no joint takes it all; a look-back takes the full lift and turns the chain much
farther, while a side glance takes its share. Her eyes and the game's attention focus on Anon for
the glance, and the bed pose holds that focus for the whole act. The missionary and cowgirl poses
wear the act's heart-eyed face while a spoken line still owns the expression; the face-sit keeps
the act's own smile. The glance first eases the neck and head back from the
standing curve, so the fresh throw-back and chin have room instead of clamping against the standing
pose's used range. The standing oral contact holds the layer still, so the oral anchor is not
dragged with it.

A bed act poses his own body on the bed and then shapes his rig to it, once: his pose is written
first, the eye it lands at and the authored start shot's facing become the rig's floor spot, yaw,
eye line and forced aim, and the game camera he already carries becomes the shot. The rig is frozen
for the act so its capsule cannot resolve against the bed it stands in, and the bed pose's own look
is what the forced pitch reproduces even while the entrance has her still standing beside the
mattress. The pose definition chooses the camera's base point: an act-body pose reads the live act
body's eye once it settles, and the missionary keeps the rig the placement shaped. An authored edge
holds the source base until the target cut. The authored start shot's origin is Anon's authored
eye, so the rest camera sits where the live camera would with the Anon model exactly at its
authored pose. The lean blends the pose's authored shot points and bases — start at rest, the
front shot on W, the back shot on S and the side shots on Q/E — so the view follows the authored
look path instead of holding the start aim, and the thrust bob dips it. The face-sit uses the
authored shots too, its face contact targets her anus instead of the vulva opening, and its
thrust pitches the camera slightly up and forward in a licking motion while his head and neck
follow the meter instead of his pelvis. Her head stays on the authored neck and neutral head
instead of aiming the gaze, and a kiss turns the camera past her anus, two centimetres deeper and
two higher. The face-sit winks once or twice at irregular three-to-five-second intervals. The
face-sit also carries a light side sway and sinks onto his mouth at depth; the Face-sit section's
Face-sit sit debug row controls that travel. The face-sit and the cowgirl take both W and S. Both
keep their side shots and side lean off. The scene snapshot gives his spot and hers back at the
exit; the view gives the camera's own local transform back, and the placement gives the eye line
and the aim back before it.

The internal cowgirl arrangement is a bed pose with its own file, authored asset and the shared
bed helper. Anon is anchored on the bed; her pelvis takes the standing alignment vector with the
opposite sign, so she meets his cock where the standing pose would have put his hips. The Cowgirl
debug Cock angle tilts his cock toward his head around its base, and the seat follows the angled
tip. The Cowgirl Anon pelvis lift debug setting raises his pelvis by a constant travel while the
pose holds; zero leaves him still. Only her front and hind hoof points stay planted: each
leg bends from the moving root so the hooves hold while the rest of her body rides, and the chest
takes half the pelvis travel. The pose's bed modifier adds the pelvis pitch and a spine-only rise.
It takes both W and S; the side lean and side shots are off. A kiss leans her torso toward his
mouth before the gaze lands her neck and head; the Cowgirl Kiss lean debug setting controls that
lean. The kiss key still takes a centered
kiss. It is reached by the debug pair edge from missionary, not by an offer. While the act is in a
bed pose, Z walks the internal cycle Missionary → Cowgirl → Face-sit → Missionary; the hold-X auto
layer keeps Z for its shape row while that layer is open. The anatomy placement trim follows the
pose's `contact.trims`: the lying missionary trim or the sitting placement the face-sit uses. The
bed fold colour stays on for the missionary and the cowgirl; the face-sit keeps the normal inner-fold
and clitoris colours. The face-sit and cowgirl use
the standing tail aside/up instead of the lying tail lay, so the tail clears the bed and the rump.

A pose change is isolated: the authored transition carries its channels and the live settings
group, and every runtime owner the target does not name — the camera lean and shot, the face
contact, the hands, the anatomy trim, the act-body profile, the modifiers and the pose-node overlay
— starts clean at the target cut. A fresh pose starts the same way. Each pose declares its own hand
path: the face-sit reads her own side instead of the missionary's crossed reach.

The cross-mod extension state adds three act-side controls without changing the state machine. A
live read returns the active opening, mouth contact, member points and depth bounds for a polled
consumer; it never emits events, so the act progress signal remains the only state surface. A
depth hold is one owner at a time: while held it drives the readiness penetration through the one
stroke path at a bounded rate, accepts a negative pull-out standoff, suppresses mouse depth input
and parks the automatic stroke without turning it off; releasing, owner exit or the act end resumes
from the parked phase. A transient climax-face request applies her climax look for a span without
entering the climax phase and yields to the real climax, a spoken line face or the act end. The
input shield also lets a game-router claim take a non-act key press before it swallows the key.

`Progress` is the live act. Its inner phase is active or climax; the climax is not a state. The
progress event reports the running state's own name (`Start`, `Progress`, `Afterglow` or
`Finish(reason)`); the stable public names live only at the API boundary.
Progress owns the readiness part, the input verbs, the running scene check, the scene lease, consent,
the camera, hands, the line channel and the integrations bridge, and calls the body presentation's
verbs. Its live frames plus the afterglow's are the ones the optional VR part runs in.

`Afterglow` is the held post-act. Only the player leaves it; a hold completes the act and a cancel
ends it early. It marks the act completed and holds the presentation and the close window. It does
not grade.

`Finish` is the one end sequence: grade the act once from its completion mark, commit the verdict,
start the pose exit and advance it until idle, release every part and both anatomy nodes, give the
bed scene back while the world still holds it, then set the Act done. An afterglow cancel stays a completed act.
`_exit_tree` releases the lock and is the abort path. A world already out of the tree makes that
exit an abort: nothing is graded or written and no aftercare starts. There is no second teardown.

A bed act that ended well hands the pair to the cuddle rejoin once the act is released, whichever
bed source it started from: Anon is seated and reclined where the scene restore put him, she steps
to clear floor beside the bed and the stock invite takes her back to the guest seat. A headset act,
an AnonPony act, a bad grade or her own stop never rejoins. When his restored spot or the floor is
out of the seat's reach the rejoin gives up quietly and the scene restore is the exit.

## Parts

The Act node owns the frame: one fixed step and one render pass, the state transitions and the one
teardown. Its parts are typed modules, not services. `pose` holds the authored pose session and the
render-time write. `camera` and `hands` are presentation. `readiness` is the meter: Progress owns
its scoring window, and the afterglow runs the ended meter down on the same meter. The
summary is a plain grader Finish calls; it is not a part. `input` is the raw input owner and holds
the act's verbs; the auto stroke reaches the meter through the same verb a player's stroke does. `consent`, `hold`, `stool`, `aftercare`, `shape_talk`, `integrations` and `vr` are per-act
modules; the pose service owns the placement and the per-pose scope. The body session is the Act's
body seam: it holds the stable body handles and
the ordered lifecycle, and the body's presentation — face, reactions, kiss, wings and the per-act
voice — sits behind its one typed handle. The Act node turns the handle's opaque events into the
one suspend, resume or refresh. The held afterglow presentation and the post-act aftercare are
separate parts; the aftercare beat node and the post-stop tail tuck outlive the Act. `hold` is the
scene lease: it takes the navigator and the player's controls, gives back what it took, and owns
the pre-act scene token the exit restores. A cradled mare is laid on the mattress by the start's
own setup, before that capture; the cuddle rejoin a good end hands over is a body child that
outlives the Act.

A part exposes the fixed-step and render entry points it needs — `tick` and `present` where it has
them, its own typed verbs otherwise — and none declares an engine frame callback.

An optional anatomy adapter drives the presented act's anatomy. Its stage resolves her node and his
at enter, re-asks the locator on a slow cadence while either is absent so a late replacement can
still join, and owns the act's phase, contact and target rules, the standing oral edge, the wink
cadence and the one climax; the nodes receive only purpose-neutral thrust, opening, aim, wink,
fluid, pose-frame and shape values, never the act. The stage composes the thrust
for the live opening, relaxes the shell with the none opening whenever nothing is thrust into it,
publishes the
shaft mask from his part, writes his throb and drops both nodes at the exit. Either node may be
absent, so the act runs unchanged with the anatomy off. His part rides his own hips in every pose,
because a bed act stands his own body on the mattress rather than a second one.

A caress reads the presented body's live scale for its authored areas and rejects a fitted sphere
that misses a remapped coat or has no local curvature, so a standing caress falls back to the
procedural flank instead of riding a wrong sphere. The standing pose's render write settles the
bones before the presentation parts read them, so a live breath, lean or glance moves every palm,
kiss and anatomy contact with the rendered body. The hands read the lean the camera is showing, so
a palm follows the body the frame draws rather than the input target. Hands is one part: the
caress, the shoulder reach and the smack settle every contested hand through the one claim record,
so no controller sits between the Act and a palm. One hand has one owner: a shoulder reach takes
its hand from a latched caress while it holds, and a lean that flips sides releases the old hand
before the other reaches, so neither stays pinned to a shoulder it no longer holds. The hands
clear both game hold targets on a fresh act, a form revision and the part exit, so a released hold
cannot survive into the restore or the next act.

A smack takes a free hand, or the hand the lean offers when both are free, and lands on the cheek
the pose presents: the standing smack follows the nearest point on her posed flank, the bed smack
the authored decal, and the per-mare smack radius scatters the impact around the chosen cheek. The
swing raises, strikes and recovers the hand around the contact. The impact is the one fan-out: it
marks the coat and swaps the pack's hand voice onto her flank player, and only then does it report
the touch to the meter and her reaction surfaces. A smack that cannot resolve a hand still marks
the cheek without the swing.

## Values and lifetime

The Act node owns the frame. `T.Act` is its own data: the request, the identity, the clock, the
phase words, this step's scene reads and the one verdict. `T.Parts` is the live handle record the
Act fills once and the states drive; a part receives its typed handles at construction or bind.
The fixed step gives the state both, and the render pass runs the pose write, then the camera, then
the state's own present, then the pose's one skeleton advance; the act holds that pass manual so
the later presentation writes land in it. A part takes the values it reads as arguments and returns
its own one-shot
result; another part's values are read through the owner's typed reads, never a shared record. The
hands package keeps its own step record for its caress, reach and smack controllers. The pose
service gets its own bounded host record, owned by `poses`, and never reads the Act's data.
Consumers outside the act read `shared/act_live.gd`, the snapshot the Act publishes at the render
boundary from the parts that own each value; nothing outside the act writes it and no part reads it
back.

The body step runs before the state update. The Act node queues the handle's
`will_transform`, `transformed`, `form_revised`, `transform_failed` and `lost` events and applies
them at that step: `will_transform` releases the old body, `transformed` rebuilds on the new one,
`form_revised` refreshes the same body, and a failure or loss ends the act through its one exit. A
vanished body ends the act; a new body from the roster keeps the state. The act's shape conversation
asks the body's shape gateway for the provider policy, the player line and the offer. The Act never
allocates a serial, never decides whether an act may start, never sees an offer record and never
names the body-change service.
