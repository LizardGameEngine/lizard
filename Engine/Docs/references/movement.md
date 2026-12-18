# References: which way a character walks

Read on 2026-12-16 for `Engine/Source/Runtime/Animation/locomotion.bend`.

- Godot's platformer demo, `3d/platformer/player/player.gd`
  (https://github.com/godotengine/godot-demo-projects/blob/master/3d/platformer/player/player.gd):
  the input goes through the camera's basis, flattened to the ground and normalized; the character's
  facing turns toward it; past 140° (`SHARP_TURN_THRESHOLD`) it slows down before it turns.
- Unreal's third person template: the direction comes from the control rotation's yaw (where the
  person looks), and Orient Rotation to Movement turns the character to where it goes
  (https://docs.unrealengine.com/4.27/InteractiveExperiences/HowTo/CharacterMovement). Known from the
  page and from forum answers; the template's own code and its rotation rate were not read.
- Unity's Starter Assets `ThirdPersonController`: the same, the input's angle plus the main camera's
  yaw, smoothed over 0.12 s (`RotationSmoothTime`). Read in a copy
  (https://gist.github.com/bzgeb/715653b15b143a243a7992c5f4d6c5b1), not in Unity's repository.

## Here

- The character walks only where it faces, and speeds up as it comes to face where it is asked to go
  (the cosine of what is left to turn). So its one clip always fits: before this, S moved it back with
  the steps of walking ahead, and the foot on the ground slid at 2.8 m/s instead of 0.2.
- Half a turn takes half a second. It is a value chosen here, to be tried by people.
- The camera does not turn with the character: its angle is only the person's
  (`Engine/Docs/references/camera.md`).
