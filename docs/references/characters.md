# References: many characters

For `engine/anim/skin.bend`, `engine/anim/pose.bend` (turn_all), `engine/anim/hand.bend`,
`engine/anim/helpers.bend`, `engine/core/affine.bend`, `engine/physics/grid.bend` and the characters in
`engine/render/render.bend`. Worked on 2026-12-16 on a Mac M5, with other programs running: every
number here moves by a third or so from one run to the next.

## What was found

The plan (`docs/render-plan.md`, R9) expected the cost to be in the matrices. Measured stage by stage, a
mannequin of 171 bones took 12.2 ms a frame, of which 7.8 were the fingers: 28 bones were looked up by
name, and their rest pose worked out again, in every frame. The matrices were 0.2.

| What | Before | Now | Why |
| --- | --- | --- | --- |
| The fingers | 7.8 ms | 0.01 ms | found once for a skeleton |
| The helper bones (46) | 0.22 ms | 0.03 ms | turned in one walk of the pose, not 46 |
| The bones' matrices, into the frame | 0.24 ms | 0.02 ms | 12 numbers in one value, written in place |
| A clip of the library (53 tracks, 2 s), at its end | 0.8 ms | 0.05 ms | the keys after the one looked for are not worked out |
| Making a character | 185 ms | 5 to 10 ms | lookups stop at what they find |

The rows are measured one at a time and do not add up to the whole frame of before.

The poses are the same: 317,376 numbers (three speeds, five moments, two grips, flat and on a slope,
turned and scaled, and 14 clips of the library) differ by 0.000014 at most.

## A whole frame

| Characters | The picture's numbers, before | Now | A tick of Play, before | Now | Now, with a Collider each |
| --- | --- | --- | --- | --- | --- |
| 30 | 249 ms | 2.3 ms | 2.8 ms | 0.2 ms | 0.5 ms |
| 100 | not measured | 7 ms | 8.9 ms | 0.6 ms | 1.6 ms |
| 300 | not measured | | 43 ms | 1.6 ms | 4 to 5 ms |

A tick worked out the room a body takes from its 171 bones each time; it is kept now. With a Collider
on each of 300, a tick took 72 ms before the grid.

In the browser (Chromium, 1440 x 900 at two pixels a point), characters with a Collider, 1.1 m apart.
In the exported game with the whole crowd in view and everyone walking, 100 run at 120 frames a second
and 300 at 43 (about 55 standing); 30 ran at 5 before. With the camera close, so that few are in view,
300 run at 115 to 120. With the processor four times slower and the crowd in view: 30 at about 115,
100 at 27, 300 at 4. There the ticks of Play, not the picture, take most of the time: a slow frame
asks for up to 8 ticks, and most of a tick is the distance between neighbors (`Solid.pair_from`).
With the browser's processor made six times slower, about a phone's: 30 in the picture at 68 frames a
second and in Play at 91; 100 at 25 and 24. Its graphics were still the Mac's.

## Leaving out what is not seen

A ball around the character is tested against the sides of the camera's view, as Unreal and Unity test
the bounds of a skinned mesh. Its size is fixed, twice the character's height, because the pose is what
is being saved; every clip of the library stays inside (`tests/anim/reach.bend`).

## Who is near whom

Read on 2026-12-16:

- Jolt Physics, `Docs/Architecture.md` (https://github.com/jrouwe/JoltPhysics/blob/master/Docs/Architecture.md):
  "Our broad phase is a quad tree, which means each node has 4 children", of the boxes around the
  bodies, one for each layer.
- Scott Le Grand, "Broad-Phase Collision Detection with CUDA", *GPU Gems 3*, chapter 32
  (https://developer.nvidia.com/gpugems/gpugems3/part-v-physics-simulation/chapter-32-broad-phase-collision-detection-cuda):
  a uniform grid where "each cell contains a list of each object whose centroid is within that cell",
  with cells at least as large as the largest object. It says what is wrong with it too: unnecessary
  work where sizes differ much.

A grid was chosen: people are all about one size, and it is made from nothing in each tick, so there is
no tree to keep in step and a server makes the same one. What is larger than a square (a floor, a house)
is kept aside and always looked at, which answers the sizes. That the squares repeat every 64 m is ours.
A world with thousands of large things will need a tree, or layers, for them.

Gregory's *Game Engine Architecture*, and the source of Unreal and Unity, were not read for this.

## Not done

- **Not measured on a phone**, nor in Firefox or Safari.
- A far character has as many bones, and moves as often, as a near one. Unreal lowers both with distance
  (remembered, not read). It is what 100 characters on a phone need next.
- The GPU gets all the bones of everyone in every frame, and a draw for each part of each skin.
