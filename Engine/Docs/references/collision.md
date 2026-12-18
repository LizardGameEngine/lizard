# References: a character among solids

Read on 2026-12-15 for `Engine/Source/Runtime/Physics/` and `Engine/Source/Runtime/Animation/locomotion.bend`. Jolt Physics is
`7eeabd2` (https://github.com/jrouwe/JoltPhysics/blob/7eeabd2c0e95f018d55d0c73f4a03027ff1b7949/),
Godot is `7e4fde7` (https://github.com/godotengine/godot/blob/7e4fde73d6cc477c611580ec29a5c4256961b824/).
Unreal's source and Gregory's *Game Engine Architecture* were not read for this.

## A character is moved by rule, not by forces

- Unity's `CharacterController` (https://docs.unity3d.com/Manual/class-CharacterController.html),
  Jolt's `CharacterVirtual` and Godot's `CharacterBody3D` all keep the character out of the rigid
  bodies: code moves a capsule, and the solids only stop it. So does `Engine/Source/Runtime/Physics/walk.bend`.

## Jolt (`Jolt/Physics/Character/CharacterVirtual.h`, `.cpp`)

- `mWalkStairsStepUp` 0.4 m, `mStickToFloorStepDown` 0.5 m, `mMaxCollisionIterations` 5,
  `mCharacterPadding` 0.02 m; `mMaxSlopeAngle` is 50° (`CharacterBase.h`).
- `ExtendedUpdate`: move and slide; if it was on a floor and is not any more, `StickToFloor`; if it
  moved less than it wanted and a steep surface is in the way, `WalkStairs`.
- `WalkStairs`: up, forward, down, then checks that the floor found is not too steep. On the edge of
  a step the contact's normal is not the step's: it tests again 0.15 m farther
  (`mWalkStairsStepForwardTest`). Here a box's face is known, so the edge takes its most level face.

## Godot (`scene/3d/physics/character_body_3d.h`)

- `floor_max_angle` 45°, `floor_snap_length` 0.1 m, `max_slides` 6.

## What is different here, and why

- Jolt and Godot sweep the capsule along its way. Here it goes to where it wants and the solids push
  it out: at 1.3 m/s a tick is 2 cm, far less than the capsule's 0.24 m radius. A faster character
  (riding, running) needs the sweep.
- No padding: it exists to make sweeps hit less.
- In Jolt a step is climbed in one tick. Here the feet rise no faster than the character walks, so
  the camera that follows them never jolts (motion sickness: `Engine/Source/Runtime/Play/follow.bend`).
- A slide that ends farther than the move it came from is dropped: one solid pushed the capsule
  through another.
