# Kiss

The act's kiss is a body action and no service. The input decision reads the kiss key and the
lean and leaves the Act one intent; the live state consumes it and calls the body session to start
or end the kiss. The body's kiss module owns what every other system reads: whether the stock kiss
is active, whether the act's kiss is shown and the latched side.
The camera owns the lean-in: its own amount, the forward
and sideways travel and the over-the-shoulder yaw. The body's face module owns the bed kiss's
expression layer. The
body's standing kiss module alone calls the game's own kiss and holds her forelegs so they cannot
slide under it. The kiss touch reaches her score, and the anatomy reacts, at the one call site that
starts it. The stock affection reports every kiss it begins to the game's bond store itself, so the
act does not report the kiss again.

## The decision

The kiss key held at a full lean asks for a kiss: the side lean in standing and the forward lean in
missionary. The leaned view is what asks, so releasing the lean key at full lean still counts. A side
press also pushes the forward target, so in missionary the side's own share keeps a sideways lean
out of the front kiss. A kiss starts once per hold, and a completed
kiss holds off the next one briefly. The side is latched from the requested lean, not the lagging
camera, so switching sides and pressing again cannot keep the old side.

The key is live in the act and its climax, and in neither afterglow: a held afterglow starts no
kiss. It is ignored while the oral turn is the contact, while the auto settings layer is open,
and outside the poses that allow a kiss. A refused stock kiss means no kiss and no touch scored;
there is no custom fallback. The kiss key never ends the act, and the act's kiss ends when the key
or the lean does, or when the game's own affection ends underneath it.

## Standing

Standing takes the game's kiss, so her face, mouth, deep kiss and soft audio are the stock ones. The
stock pose modifier is moved to the end of the skeleton so its IK layers on top of the act pose, and
the side is pinned to the complementary one so the heads interlock instead of colliding; the stock
side switch is held off. A release ends the game's affection and its stare afterglow.

The stock kiss bends her chest to reach him after the act's own upper-arm pin, so a last modifier
captures both hoof tips before the bend and solves the real foreleg chains back to them. A royal
presented body can sit taller than the stock pose's neck reach with the act's body pinned: an
act-owned reach then bows her front and finishes the neck and head reach after the stock pose,
while the same foreleg pin keeps the hooves. An ordinary body keeps the stock pose alone. The stock
rear and hoof kiss rows are zeroed for the run and put back after; the act-level Beat is held for
the whole kiss, so no unicorn sparkle reads as a spell. The game's kisser is inactive for the act's
length, so the act feeds it his live mouth and face itself. The target is his lips, not his eye:
the game's own mouth offset below the camera, moved by the presentation's extra mouth offsets. His
view keeps the standing lean angle at the kiss; only the kiss's own yaw and travel move him toward
her. Her lips come to his, so a taller form is met at his mouth instead of his eye.

## Bed

The bed has no stock kiss: it is authored standing and would lift her off the mattress and turn her
head across it. Her look instead slides from his eye to his mouth on the bed — never the game camera
on his standing rig — as the kiss amount rises, and the pose solves the gaze. The camera turns his eye
onto her lips with the same amount while the authored shot keeps framing the lean. In the cowgirl a
kiss reach moves his neck and head toward her mouth for the last distance; his hips and planted hands
stay on the pose. Her own chest leans in toward his mouth with the kiss, so the gap closes from both
sides. The mouth shapes and the kiss's smile follow the same amount. There is no stock
affection to end or restore.

## The lean and the sound

The kiss amount ramps in and out on its own curve; the forward drop and travel are distances the
camera eases with it, and the lateral offset crossfades from the lean's to the kiss's instead of
adding both, which would overshoot her neck. The side lean is latched for the whole kiss, release
included. The camera fades its kiss path from the act's own latch, so the path is already easing out
when the player lets go; the stock kiss's slower pose release follows it, with the side still held
and the player's own lean exactly where it was. The kiss's mouth sound repeats on its own interval for both poses, keyed on the kiss
being active rather than on the fade.

## Boundaries

The body's kiss module is the only place the kiss is visible to the rest of the act: `active()`,
`amount()`, `side()` and its shown answer, which is the player's latch. The stock kiss's own
running and easing state is its separate `active()` answer; the face, the input and the glance ask
both, so the stock pose keeps her head and expression through its release. The live state latches
the side, the camera eases the amount and the module reports the
stock kiss's own state. A world close puts the stock rows back even when the act never reached its
exit. The Act owns the state machine and the teardown, the camera the shot and the aim, the body the
expression and the act the trigger and the score.
