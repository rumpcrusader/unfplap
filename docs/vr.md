# VR act

The optional room-scale VR standing act. Desktop paths never create it. It drives the same depth and
anatomy actions as the desktop controls; the fork's auto-speed and stroke-depth controls are
deliberately not imported.

## Ownership

The VR handle is per act: the Act builds it when a standing act begins in a headset with the anatomy
live, keeps it through the live act and the afterglow, and releases it when the restore begins or
the act ends. A desktop launch, a bed act or a missing rig returns no handle. It resolves the
player, the avatar, the headset camera and rig origin through the player handle's XR rig view, which
reads the live rig. Its controller is a scene adapter with typed callables, never the Act node, so
the Act binds the forward axis, the depth, the caress and the body it reads to it; a callback the
Act does not bind is a no-op and VR construction does not live in anatomy.

The forward axis is her own facing, flattened to the floor. The handle the Act holds for the anatomy
answers where her entrance is, not which way it faces, so the hip travel follows the body the pose
turns; that fallback is the axis, not a stand-in for a frame the anatomy does not publish.

## Controls

The right hand's primary click is the act key. Its face button toggles the anatomy hole, and the
left hand's face button emits the oral command while the anatomy gate is open. A real hand petting
her, read through the body's physical view, is the act's own caress event.

Depth is movement of the hips along the act's forward axis from the reference the tracker gave when
it first reported, not a button. The controller prefers a body tracker's hip joint and otherwise
accepts a positional tracker whose label names the waist or hip. With no tracking data it leaves the
depth alone and rebases, so a tracking gap does not jump the stroke when data returns.

The hip depth scores the act's meter through the same penetration verb the hand and the mouse reach,
but it presents nothing: the one impact fan-out belongs to the act's progress step, which reads the
input part, and the VR handle has no path into it. A hip-driven stroke therefore moves her meter and
the live reads taken from it, without raising the jiggle, the sound or the wing answer that a hand
stroke and a mouse stroke raise.

Anatomy actions stay additive and gated, and the buttons reach the same Act forwards as the
desktop keys; `docs/anatomy.md` owns that behaviour.

## Rules

- Only the standing pose is supported. The mare stays in place, so the act never needs Anon's ground
  position from the rig root, which stays at the spawn anchor.
- A headset session has no desktop pointer: the headset view stands in for a captured mouse in the
  start gate, the initiator refresh, refusal and the act key. A headset rig is a plain node with neither
  the desktop control lock nor the flight property, so the readiness read compares those against
  true instead of casting a missing property to a boolean.
- VR is behind the anatomy master. Desktop human Anon owns the free act camera.
- A form change in this act uses the same body transition with no new input-map key: the reveal ask and the
  named shape arrive through the game's own talk turn. There is no act-HUD form hint in any build,
  and Enable debug writes the state to the run log only. The flame covers the re-pose and the
  camera and view adjustment; the head-tracked view is not broken by the reopen.
