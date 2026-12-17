# References: many characters

For `engine/anim/skin.bend`, `engine/anim/pose.bend` (turn_all), `engine/anim/hand.bend`,
`engine/anim/helpers.bend`, `engine/anim/lod.bend`, `engine/core/affine.bend`, `engine/physics/grid.bend`,
`engine/physics/solid.bend` (Solid.off) and the characters in `engine/render/` (`render.bend`, `frame/crowd.bend`). Worked on 2026-12-16 on a Mac M5, with other programs running: every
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

## Fewer poses for who is far

`engine/anim/lod.bend` has the rules and the levers, `engine/render/frame/crowd.bend` what each character does
in a frame. Everything above this section was measured before it.

Read on 2026-12-16:

- Unreal, Animation Budget Allocator
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-budget-allocator-in-unreal-engine):
  a fixed time for animation (1 ms unless told otherwise), characters ranked, the first ones posed more often,
  and a mix between two poses for the others. Its Skeletal Mesh LODs
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/skeletal-mesh-lods-in-unreal-engine) take bones
  out by level. The sizes at which it skips frames were looked for and not found.
- Unity, LOD Group (https://docs.unity3d.com/Manual/class-LODGroup.html) and its page on animation performance
  (https://docs.unity3d.com/Manual/MecanimPeformanceandOptimization.html): levels of a mesh by its size in the
  picture, and no animation out of the picture. Posing far ones less often is left to who makes the game.
- O3DE, `SimpleLODComponent.cpp`
  (https://github.com/o3de/o3de/blob/development/Gems/EMotionFX/Code/Source/Integration/Components/SimpleLODComponent.cpp):
  distances of 10, 20, 30 m, each with its bones and its poses a second.
- Gregory, *Game Engine Architecture* (2009): levels by size in the picture, only for the mesh.

Chosen: Unreal's ranking with fixed rates, and not a budget, so a scene looks the same on every run. The pose
is worked out ahead and the GPU mixes the last two, so in a steady walk nothing is shown late, and a new pose
never jumps.

| Level | Poses a second | Half are wrong by at most | The worst |
| --- | --- | --- | --- |
| The 20 biggest in the picture | every frame | 0 | 0 |
| A person up to 16 m | 30 | 1 mm | 18 mm |
| 16 to 22 m | 15 | 5 mm | 41 mm |
| Farther | 10 | 12 mm | 62 mm |

Forty mannequins walking at one speed, against the pose of the moment. What is counted is the worst of the 171
bones of each character in each frame: the toes, as they meet the ground. In the half second in which a walk
begins it gets to 10 cm (12 on a hill), because the pose ahead was made for the speed of before. The picture
does not change pace more sharply than the exact pose does (45 mm in a frame squared, against 41). A clip with
a bone faster than 10 radians a second takes more poses.

Fewer bones far away (no fingers, no helper bones) was tried and left out: about a fifth of a pose, under 1 ms
of a frame at 12 m with the processor four times slower.

A pose also costs less now for everyone: the clip, the helper rules and the trunk each read the bones in one
walk. 459,648 numbers of 168 poses are equal to those of before, and the five test pictures are the same to
the pixel.

## Who is out of reach

Nearly all of a tick was the nearest point between neighbors, looked for also when they were clearly apart.
`Solid.off` (`engine/physics/solid.bend`) says first, from the box around the solid, that it is out of reach. A tick
of 100 people 1.1 m apart went from 2.3 to 0.7 ms, 0.5 m apart from 6.2 to 1.3, and of 300 from 8.6 to 2.4.
Random crowds end in the same places to the last digit: 72,000 ticks among boxes, balls and capsules.

## The frame after both

Frames a second in the exported game, 1440 x 900 at two pixels a point, everyone walking, on the M5 with other
programs running (load 11), one run after the other. In "before" and "now" everyone collides.

| Characters | Processor | Camera | Before | Now | Now, if only one collides |
| --- | --- | --- | --- | --- | --- |
| 100 | 4x slower | 12 m | 7 to 10 | 67 to 70 | 69 to 71 |
| 300 | 4x slower | 12 m | 2 | 18 to 24 | 29 to 35 |
| 100 | 4x slower | whole crowd | 6 | 14 to 18 | 25 to 37 |
| 300 | 4x slower | whole crowd | 1 to 2 | 5 to 6 | 6 to 9 |
| 300 | M5 | 12 m | 41 to 50 | 120 | 120 |
| 300 | M5 | whole crowd | 10 to 16 | 92 to 118 | 57 to 100 |

**From 12 m about 45 of the 100 are in the picture**; the others walk and collide out of it. With all 100 in the
picture the processor four times slower does not reach 60. With the machine quieter (load 4) that row was 32.

## Not done

- **Not measured on a phone**, a weak PC, nor in Firefox or Safari. "4x slower" slows the processor only.
- All in the picture at once, far away, still costs too much: a person 10 pixels high takes 10 poses a second and
  has all its bones and its whole mesh.
- The levers do not follow the machine: nothing measures the frame, as Unreal's budget does.
- The GPU gets only the poses that are new, but there is still a draw for each part of each skin.
