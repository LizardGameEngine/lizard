# References: many characters

For `Engine/Source/Runtime/Animation/skin.bend`, `Engine/Source/Runtime/Animation/pose.bend` (turn_all), `Engine/Source/Runtime/Animation/hand.bend`,
`Engine/Source/Runtime/Animation/helpers.bend`, `Engine/Source/Runtime/Animation/lod.bend`, `Engine/Source/Runtime/Core/matrix3x4.bend`, `Engine/Source/Runtime/Physics/grid.bend`,
`Engine/Source/Runtime/Physics/solid.bend` (Solid.off) and the characters in `Engine/Source/Runtime/Renderer/` (`render.bend`, `frame/crowd.bend`). Worked on 2026-12-16 on a Mac M5, with other programs running: every
number here moves by a third or so from one run to the next.

## What was found

The plan (`Engine/Docs/render-plan.md`, R9) expected the cost to be in the matrices. Measured stage by stage, a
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
is being saved; every clip of the library stays inside (`Tests/anim/reach.bend`).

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

`Engine/Source/Runtime/Animation/lod.bend` has the rules and the levers, `Engine/Source/Runtime/Renderer/frame/crowd.bend` what each character does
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

These were the first levels; "In a crowd" below says what they are now.

Forty mannequins walking at one speed, against the pose of the moment. What is counted is the worst of the 171
bones of each character in each frame: the toes, as they meet the ground. In the half second in which a walk
begins it gets to 10 cm (12 on a hill), because the pose ahead was made for the speed of before. The picture
does not change pace more sharply than the exact pose does (45 mm in a frame squared, against 41). A clip with
a bone faster than 10 radians a second takes more poses.

Fewer bones far away (no fingers, no helper bones) was tried and left out: about a fifth of a pose, under 1 ms
of a frame with the camera close behind the character and the processor four times slower.

A pose also costs less now for everyone: the clip, the helper rules and the trunk each read the bones in one
walk. 459,648 numbers of 168 poses are equal to those of before, and the five test pictures are the same to
the pixel.

## Who is out of reach

Nearly all of a tick was the nearest point between neighbors, looked for also when they were clearly apart.
`Solid.off` (`Engine/Source/Runtime/Physics/solid.bend`) says first, from the box around the solid, that it is out of reach. A tick
of 100 people 1.1 m apart went from 2.3 to 0.7 ms, 0.5 m apart from 6.2 to 1.3, and of 300 from 8.6 to 2.4.
Random crowds end in the same places to the last digit: 72,000 ticks among boxes, balls and capsules.

## The frame after both

Frames a second in the exported game, 1440 x 900 at two pixels a point, everyone walking, on the M5 with other
programs running (load 11), one run after the other. In "before" and "now" everyone collides.

| Characters | Processor | Camera | Before | Now | Now, if only one collides |
| --- | --- | --- | --- | --- | --- |
| 100 | 4x slower | close | 7 to 10 | 67 to 70 | 69 to 71 |
| 300 | 4x slower | close | 2 | 18 to 24 | 29 to 35 |
| 100 | 4x slower | whole crowd | 6 | 14 to 18 | 25 to 37 |
| 300 | 4x slower | whole crowd | 1 to 2 | 5 to 6 | 6 to 9 |
| 300 | M5 | close | 41 to 50 | 120 | 120 |
| 300 | M5 | whole crowd | 10 to 16 | 92 to 118 | 57 to 100 |

"Close" was called "12 m" here at first, and it is not: it is the wheel turned by 840 from where Play starts,
the camera close behind the character, the crowd 1 to 7 m away and about 40 of the 100 in the picture. Those
rows also come from a busy machine, and from a tool that turned the wheel at a fixed time after the page opened:
when the game had not started yet the wheel did nothing, so a row may be of a camera closer than its name. "In a
crowd" below measures again, waiting for the game.

## In a crowd

On 2026-12-17, with the camera placed after the game had started: with the camera close behind (the wheel
turned by 840 from where Play starts) the crowd is 1 to 7 m away and about 40 of the 100 are in the picture;
by 2400, 10 to 21 m and about 82; by 2800, all 100 at 15 to 28 m. Out there the time went to poses: the 20
biggest took one in every frame even 25 m away, where they are small, and those up to 16 m took 30 a second.
Drawing was a small part of the processor's time, so a simpler mesh was not what was missing.

Read on 2026-12-17:

- Unreal, Animation Sharing plugin
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/animation-sharing-plugin-in-unreal-engine): for
  large crowds, a pose worked out once is given to every character in the same state, "a system where the
  difference between 100 characters and 1000 characters results in a minimum increase in performance cost".
- Unreal, `FAnimUpdateRateParameters`
  (https://dev.epicgames.com/documentation/unreal-engine/API/Runtime/Engine/FAnimUpdateRateParameters): frames
  skipped by thresholds of the mesh's size in the picture, the skipped frames mixed or held. Only a search's
  summary of this page was read.
- Unity, Animation Instancing (https://github.com/Unity-Technologies/Animation-Instancing, its README): the
  poses of a clip baked into a texture, so the GPU skins many characters in one draw; with levels of detail.
  Unity's blog post on it did not open.
- Bryan Dudash, "Animated Crowd Rendering", *GPU Gems 3*, chapter 2
  (https://developer.nvidia.com/gpugems/GPUGems3/gpugems3_ch02.html): every bone of every frame of every clip in
  a texture, characters drawn by instancing, levels at 20, 60 and 100 character radiuses; "about 34 frames/sec for
  9,547 characters".
- Gregory, *Game Engine Architecture* (2009), 11.5: the place in the World kept apart from the bones' matrices
  is what lets "a single animation [be] applied to multiple characters simultaneously", animation instancing for
  crowds; 10.1: levels of a mesh by its size in the picture.
- Bend: its latest changes (`../bend`, to 2026-12-16) are of windows, keys and devices; none is of speed.

Chosen: the same levels, with one more each way, and a pose in every frame only where it is seen. With no
more than 20 in the picture nothing changes. In a crowd only those of the 20 biggest that are within 10 m take
one in every frame; from 10 to 16 m a person takes 20 a second, and past 60 m 5. The worst bone at the near end
of each level is about two points of a picture 900 points high (`Engine/Source/Runtime/Animation/lod.bend` has the table); half of
the bones are wrong by under a third of a point. A quick clip far away keeps its own level at 30 a second.
Sharing poses between characters, and baking them for the GPU, are for crowds of hundreds and are not done.

Frames a second in the exported game, 1440 x 900 at two pixels a point, processor four times slower, everyone
walking and colliding, the machine fairly quiet (load 4 to 7), the median of three runs taken in turn:

| Camera | In the picture | The levels of before (`38f70ce`) | Now |
| --- | --- | --- | --- |
| close behind | about 40 | 59 | 61 |
| wheel 2400 | about 82, 10 to 21 m | 32 | 89 |
| wheel 2800 | all 100, 15 to 28 m | 44 | 110 |

With 300 it does not help: at wheel 2400, 6 and 7 frames a second with the processor four times slower, and 120
and 118 at the M5's speed. The code of `f7b8911` took 5 seconds a frame there, with the processor four times
slower: the rows above "Before" were measured another way and are not to be compared with these.

## Not done

- **Not measured on a phone**, a weak PC, nor in Firefox or Safari. "4x slower" slows the processor only.
- 300 in the picture with the processor four times slower: 7 frames a second. With far characters walking
  less often only while the machine falls behind (`Engine/Docs/references/authority.md`), 19. Sharing poses
  (Unreal's Animation Sharing, Unity's Animation Instancing) is what is left.
- Every character has all its bones and its whole mesh at any distance.
- The levers do not follow the machine: nothing measures the frame, as Unreal's budget does.
- The GPU gets only the poses that are new, but there is still a draw for each part of each skin.
