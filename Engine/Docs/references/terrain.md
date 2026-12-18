# References: the ground of a scene

How it is drawn to the horizon is in `terrain-lod.md`.

For `Engine/Source/Runtime/Landscape/`, `Engine/Source/Runtime/Renderer/frame/land.bend` and the ground in `Engine/Source/Runtime/Physics/walk.bend`
and `Engine/Source/Runtime/Play/follow.bend`. Read on 2026-12-15 and 2026-12-16: Jolt Physics at `7eeabd2`
(https://github.com/jrouwe/JoltPhysics/blob/7eeabd2c0e95f018d55d0c73f4a03027ff1b7949/) and Terrain3D
at `ea9067b` (https://github.com/TokisanGames/Terrain3D). Unreal's source and Gregory's *Game Engine
Architecture* were not read for this.

## One height a point

- Unity's Terrain is a height map with a collider made from the same map
  (https://docs.unity3d.com/6000.5/Documentation/Manual/terrain-colliders-introduction.html), and
  Unreal's Landscape is a grid of sections
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/creating-landscapes-in-unreal-engine).
- Terrain3D's `doc/docs/collision.md` says physics is not the only way to know where the ground is,
  "nor even the best or fastest way": when X and Z are known it recommends `get_height()`, and puts
  an enemy on the ground with the larger of its own height and the ground's. `walk.bend` does that.

## On the triangle that is drawn

- Jolt's `HeightFieldShape::ProjectOntoSurface` (`Jolt/Physics/Collision/Shape/HeightFieldShape.cpp`)
  finds the square a point is in, then which of its two triangles, and adds that triangle's two
  slopes. `height.bend` does the same. Jolt cuts a square from its first corner to its last; here it
  is cut along the other diagonal, because `Engine/Source/Runtime/Renderer/mesh.bend`'s plane is drawn so.

## The hills

- Gradient noise with the ease `t³(t(6t − 15) + 10)`: Ken Perlin, *Improving Noise* (2002).
- The corners' numbers are stirred by the last step of MurmurHash3 (Austin Appleby). It and the three
  primes are well-known constants written from memory, not read for this. What they must give, hills
  with no pattern that are the same on every machine, is whole-number arithmetic.

## Measured here (Mac M5, 2026-12-16)

- One square of ground, then of 67 x 67 numbers: 1.5 ms. A frame works out at most one.
- A new Terrain (256 m, 12 m, 128 m): from 0 to 9.9 m, 28.5° at the steepest, 7.3° on average.
- 60 seconds of walking over it: the feet are on the ground in every tick; the camera's vertical
  acceleration is 0.5 to 1.1 m/s² where the feet's is 3.1 to 8.6.
- In Play with a Terrain of 256 m and of 512 m: 16.6 ms between frames, the screen's own pace.

## What is different here, and why

- Unity, Unreal and Terrain3D keep a map of heights. Here nothing is kept: the height is a function
  of the World's seed and the place. A whole planet has no size on disk, two scenes that show the same
  place show the same hill, and a server can ask for a height without a picture. What people sculpt
  will be kept apart, over this.
- The GPU gets the shape of the hills, from 0 to 1, and not their heights, so a Terrain's height, side
  and place change without working anything out again.
