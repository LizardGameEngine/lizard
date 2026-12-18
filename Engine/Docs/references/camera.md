# References: the camera behind a character

Read on 2026-12-16 for `Engine/Source/Runtime/Play/follow.bend`. Cinemachine is `db5799b`
(https://github.com/Unity-Technologies/com.unity.cinemachine/blob/db5799b417f935c83f3035e8bf8e166579d58e06/),
read for its behavior and its numbers; no code is copied (its license is for Unity projects).
Godot is `7e4fde7`. Unreal's source and Gregory's *Game Engine Architecture* were not read for this.

## Unreal: the spring arm

`USpringArmComponent`
(https://dev.epicgames.com/documentation/en-us/unreal-engine/API/Runtime/Engine/USpringArmComponent):

- `bDoCollisionTest`, `ProbeSize`: a sphere goes from the character to the camera, and the arm gets
  shorter where it meets something.
- `bEnableCameraLag`, `CameraLagSpeed`, `CameraLagMaxDistance`: the camera comes after its target, at
  most that far behind. The page lists no value for one axis only, and gives no default values.

## Unity: Cinemachine (`Runtime/Components/CinemachineThirdPersonFollow.cs`, `Runtime/Core/Predictor.cs`)

- `Damping` is one time for each axis, (0.1, 0.5, 0.3) s by default: the vertical one is the slowest.
  A time is how long 99% of the way takes (`kNegligibleResidual` 0.01).
- Obstacles: a sphere cast of radius 0.2 m; `DampingIntoCollision` 0 s (it comes in at once),
  `DampingFromCollision` 0.5 s (it goes back smoothly).
- `CinemachineDeoccluder.cs` has `MinimumOcclusionTime` and `SmoothingTime`, so that a short
  occlusion or a row of them does not move the camera in and out. Both are 0 by default.

## Godot (`scene/3d/physics/spring_arm_3d.cpp`)

- `SpringArm3D` casts the camera's own near pyramid, or a shape, along the arm each physics tick and
  puts the camera where it stopped. It has no smoothing.

## Motion sickness

- Game Accessibility Guidelines, "Avoid (or provide option to disable) any difference between
  controller movement and camera movement"
  (https://gameaccessibilityguidelines.com/avoid-or-provide-option-to-disable-any-difference-between-controller-movement-and-camera-movement/).
- Xbox Accessibility Guideline 117
  (https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/117):
  avoid camera shake and bobbing, or let people turn them off.

## What is different here, and why

- Along the ground there is no lag at all, where Cinemachine has 0.1 and 0.3 s: the camera answers the
  person's command as it is given.
- The height has a slack before it answers, so small bumps do not move the camera. With reduce motion
  the slack is the highest step a character climbs.
- The smoothing is a critically damped spring and not Cinemachine's decay: a decay starts at full
  speed, which is a jolt at the foot of a step. On a 0.3 m step the camera's vertical speed changes
  at most at 6.3 m/s², and the feet's at 78.
- Going back takes 2 s and not 0.5 s, after 0.5 s with nothing in the way. These two, and the 5 cm
  slack, are comfort values chosen here, to be tried by people.
- The sphere is measured from the near plane (0.1 m), not chosen.
- The character is not faded when the camera is pushed into it.
