# References: feet on the ground and the trunk on a slope

Read on 2026-12-16 for `Engine/Source/Runtime/Animation/feet.bend`, `Engine/Source/Runtime/Animation/lean.bend`, `Engine/Source/Runtime/Animation/ik.bend` and the steep ground of
`Engine/Source/Runtime/Physics/walk.bend`. ozz-animation is `744eb9d`
(https://github.com/guillaumeblanc/ozz-animation/blob/744eb9d99f606eda849acb0b1204f7a3dc20bca1/samples/foot_ik/sample_foot_ik.cc),
Jolt Physics is `7eeabd2`
(https://github.com/jrouwe/JoltPhysics/blob/7eeabd2c0e95f018d55d0c73f4a03027ff1b7949/Jolt/Physics/Character/CharacterVirtual.cpp).
Unreal's source and Gregory's *Game Engine Architecture* were not read for this.

## ozz-animation, the foot IK sample

- The order: the character's height on the floor; a ray down from 0.5 m over each ankle; each ankle's
  target; the hips down so the lowest foot reaches its target; two-bone IK for each leg; the ankle
  turned so its up is the floor's normal.
- An ankle's target is the foot's height measured along the floor's normal, kept on the vertical line
  of the ankle: on a slope it is the rest height divided by the normal's Y. `Feet.height` is that.
- `soften` 0.97: a leg near its full length is slowed down, so the knee does not snap.

## Unreal

- The Foot Placement node's pelvis settings
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/python-api/class/FootPlacementPelvisSettings):
  `heel_lift_ratio`, "how much we prefer lifting the heel before dropping the hips"; `max_offset`;
  stiffness and damping, because the node smooths the pelvis over time.
- The character movement's walkable floor angle is about 45 degrees; over it a character cannot climb,
  or loses its footing and slides down
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/walkable-slope-in-unreal-engine).

## Unity

- The manual names planting the feet on an uneven surface as a use of its IK, and gives the script a
  callback to set each foot's goal and the body's height
  (https://docs.unity3d.com/2021.1/Documentation/Manual/InverseKinematics.html). Read through a search's
  summary, not the page.

## Jolt

- `CancelVelocityTowardsSteepSlopes`: the slope's normal without its vertical part is a wall for the
  move: what goes against it is taken away, the rest stays. `Walk.along` is that.

## Measured here (Mac M5, 2026-12-16, the standard character at 1.3 m/s)

- The hips following each step, on a slope of 28 degrees: 4 to 16 cm down, twice a second. As low as
  the whole walk asks: still, as long as the slope is the same.
- With the heel rising first, over a new Terrain's hills (up to 28 degrees) they come down 2 to 5 cm.
- The toes are within 0.6 to 2.3 cm of where they are on a flat floor, and never in the ground.
- The feet cost 0.1 ms for a picture of a character, where the old rule cost 2.1.

## What is different here, and why

- Unreal remembers where the pelvis and the feet were and springs them to their places. Here nothing
  is remembered: the pose is a function of the walk's moment and the ground. Two machines that know
  the same place and time draw the same feet.
- The old two-bone rule turned a knee that was already bent the wrong way, so a foot missed its place
  by up to 4.5 cm. Only a straight arm was tested.

## The trunk on a slope

What the engines do:

- Unreal's Slope Warping places the feet on the floor's normal and pulls the pelvis down. Its page
  says nothing of the spine (https://dev.epicgames.com/documentation/en-us/unreal-engine/pose-warping-in-unreal-engine).
  Its Game Animation Sample got slope animations for 5.8
  (https://www.unrealengine.com/tech-blog/download-the-latest-game-animation-sample-project-now-updated-for-ue-5-8),
  known here through a search's summary: the page could not be read, and the project was not opened.
- Final IK, a package sold for Unity, bends the spine by a rule: `spineBend`, "the amount of spine
  bending towards upward slopes", only when the character faces the slope
  (http://www.root-motion.com/finalikdox/html/page9.html).
- ALS-Community, an open locomotion system for Unreal, at `d044fcd`
  (https://github.com/dyanikoglu/ALS-Community): its C++ leans the body with the acceleration, not with
  the slope, and shares a turn of the spine equally between the bones.

What people do: A. H. Dewolf, Y. Ivanenko, K. E. Zelik, F. Lacquaniti, P. A. Willems, "Kinematic
patterns while walking on a slope at different speeds", J Appl Physiol, 2018
(https://doi.org/10.1152/japplphysiol.01020.2017), figure 4B. The values were read off the chart, at
1.39 m/s, so they are good to about half a degree for the trunk and one for the thigh. The trunk there
is the line from the hip joint to where the chin meets the neck, its mean over a stride.

| slope, degrees | -9 | -6 | -3 | 0 | 3 | 6 | 9 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| people's trunk, degrees ahead | -0.4 | -1.1 | 0.2 | 3.4 | 6.7 | 8.2 | 10.8 |
| `Lean.trunk` | 0.0 | 0.0 | 1.0 | 3.4 | 5.8 | 8.2 | 10.6 |
| people's thigh, degrees it swings | 33 | 36 | 38 | 41 | 47 | 56 | 62 |
| the standard character's, with its feet on the ground | 31 | 34 | 37 | 46 | 50 | 54 | 56 |

- The thigh needs no rule of its own: the foot's new height already swings it. The two last rows were
  measured on the mannequin at places of a Terrain with each slope.
- At 2.22 m/s the trunk leans 8 degrees on flat ground and 19.5 up 9 degrees: the ceiling of 20.
- No measurement over 9 degrees was found that could be read.
- Over a new Terrain's hills the trunk turns at 10 degrees a second at most, and changes its way about
  once in two seconds.
