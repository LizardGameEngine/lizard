# References: endless ground, fine near and coarse far

For `Engine/Source/Runtime/Landscape/lod.bend`, `Engine/Source/Runtime/Landscape/patch.bend`, `Engine/Source/Runtime/Renderer/frame/land.bend`, the
ground's programs in `Engine/Source/Runtime/Renderer/shader/builtin.bend` and the depths in `Engine/Source/Runtime/Engine/Scene/camera.bend`.
Read on 2026-12-16. Read as source: CDLOD at `ea8195b` (https://github.com/fstrugar/CDLOD) and its
paper (`cdlod_paper_latest.pdf` there), and Terrain3D at `ea9067b`
(https://github.com/TokisanGames/Terrain3D). Unreal and Unity were read in their documentation:
Unreal's source was not open to us. Gregory's *Game Engine Architecture* was not read for this.

## What Unreal and Unity do

- Unreal's Landscape is made of components, each of one or four sections of up to 255 x 255 quads, a
  section being a draw call, and recommends 1,024 components at most
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/landscape-technical-guide-in-unreal-engine).
- Its levels are geo-mipmaps whose heights are "interpolated in the vertex shader", so a level becomes
  the next with no jump (https://dev.epicgames.com/documentation/en-us/unreal-engine/landscape-overview).
- A larger world is streamed in cells around the player: 128 m cells and a range of 256 m by default,
  and far cells are drawn as merged stand-ins, whose range doubles at each level
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/world-partition-in-unreal-engine,
  https://dev.epicgames.com/documentation/en-us/unreal-engine/world-partition---hierarchical-level-of-detail-in-unreal-engine).
- With Nanite, skirts hide the seams between landscape components
  (https://dev.epicgames.com/documentation/en-us/unreal-engine/using-nanite-with-landscapes-in-unreal-engine).
- Unity picks levels by `heightmapPixelError`, the pixels a level may be wrong by, and stitches
  terrains side by side with `SetNeighbors`
  (https://docs.unity3d.com/ScriptReference/Terrain-heightmapPixelError.html,
  https://docs.unity3d.com/ScriptReference/Terrain.SetNeighbors.html).

## What was chosen: CDLOD

- Filip Strugar's *Continuous Distance-Dependent Level of Detail for Rendering Heightmaps*: a tree of
  squares, one grid mesh for all, each level reaching twice as far. Between two levels the vertices
  slide until the finer grid is the coarser one. It needs no seams, no skirts and no second mesh.
- Geometry clipmaps (Losasso and Hoppe; *GPU Gems 2*, chapter 2,
  https://developer.nvidia.com/gpugems/gpugems2/part-i-geometric-complexity/chapter-2-terrain-rendering-using-gpu-based-geometry)
  were the other candidate: fewer draws, but rings of several meshes that move with the eye and a
  strip to close the seams. Two things were taken from there: the places that wrap around, so a square
  is never searched for, and heights made from a function instead of stored.
- Like CDLOD, a square whose finer quarters are drawn by others draws what is left, by quarters.

## What is different here, and why

- There is no tree to walk. A level is at most 6 squares across, so its 8 x 8 places are looked at one
  by one, and a bit says whether a square is ready: 448 places, 0.1 ms a frame.
- The distance to a corner does not read its height: it uses the nearest height any hill can have. The
  same distance chooses the squares, so the rule that closes the seams is exact.
- The slope of a corner slides too. CDLOD keeps a finer picture of the slopes, and Unreal the slopes of
  the finest level; here a far square has no finer numbers, and light that jumps is seen before shape
  that jumps.
- A square that is not worked out yet is drawn by the one it is a quarter of.

## The depth buffer

- With the near plane at 5 cm and 24 bits, two depths are told apart only when they are z² / (0.05 x 2²⁴)
  meters away: 1.2 m at 1 km and 30 m at 5 km. So the far ground has the last 16th of the buffer, with
  planes of its own, at 320 m and 16,384 m: 0.3 m at 10 km. What is nearer loses a
  sixteenth of its precision. That Unreal and Unity use a reversed depth in 32-bit floats is written from memory.

## Measured here (Mac M5, 2026-12-16)

- The whole ground around a place is 224 squares, one worked out in each frame: about 4 s at 60 frames a
  second, the nearest first. Walking asks for one now and then.
- One square, 69 x 69 numbers: 1.7 ms. Choosing the squares and writing the frame's numbers: 0.1 ms.
- Beside a character: 74 draws and 410,000 triangles. The ground of 512 m that this replaces drew
  663,000, all of it, seen or not.
- The textures take 8 MB.
- With the sky painted pink, no pink point was found under the horizon in 11 views of a walk over hills
  60 m high. In Play: 60 frames a second at the origin, over a cell's border and 5 km away.
- Not measured: phones, Firefox and Safari.
