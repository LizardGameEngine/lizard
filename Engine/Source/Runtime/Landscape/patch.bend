# Patch: the ground is worked out and drawn in squares of 64 x 64 quads. A square of level 0 has a
# point every meter and is 64 m wide, 16 on a side of a World's cell (Engine/Source/Runtime/Core/place.bend); each
# level has its points twice as far apart and its squares twice as wide, so all have as many points.
# Unreal builds its landscapes of sections of 63 x 63 quads, and Terrain3D and CDLOD of one grid for
# every level too. Which level is drawn where is Engine/Source/Runtime/Landscape/lod.bend.
#
# A patch is numbered by its level and its place in the World, so the same square is worked out once
# wherever the Landscape that shows it goes. What is kept of it is the shape of its hills alone, from 0
# to 1 (height.bend's noise): the Landscape's height, side and place are put in while drawing, so
# changing them works nothing out again.
#
#   fill(hill, k, px, pz, at, buf)   the numbers of patch (px, pz) of level k, row by row along X, from
#                                    `at` on
#
# Every point of a level is a point of the level below it, on the same whole meter of the World, so
# both have the same number there.
#
# Two rows of points are added all around. A corner's slope is taken from the points beside it, and,
# where the square changes into the next level's, from those two away.
#
# Limits now:
# - A far point has the height of its own meter, not the mean of the ground around it: hills narrower
#   than the distance between two points are not seen there.

import Base
import ./height.bend as Hi

# Quads on a side.
def side() -> U32: 64

# The rows of points added at each end.
def ring() -> U32: 2

# The numbers on a side: 65 corners and the rows added.
def points() -> U32: 69

def count() -> U32: (points() * points() : U32)

# Meters from a point to the next one, on level k.
def spacing(+k: U32) -> U32:
  U32.shln(1, U32.to_nat(k))

# Meters on a side of a square of level k.
def wide(+k: U32) -> U32:
  (side() * spacing(k) : U32)

# The patch a meter is in.
def of_meter(+k: U32, +u: U32) -> U32:
  (u / wide(k) : U32)

# A patch's first meter.
def first(+k: U32, +p: U32) -> U32:
  (p * wide(k) : U32)

def Patch.go(n: Nat, +i: U32, +hill: U32, +s: U32, +u: U32, +v: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  match n:
    case 0n:
      buf
    case 1n+m:
      Patch.go(m, (i + 1 : U32), hill, s, u, v, at,
        Array.set(F32, buf, (at + i : U32), Hi.noise(hill, (u + (i % points()) * s : U32), (v + (i / points()) * s : U32))))

def fill(+hill: U32, +k: U32, +px: U32, +pz: U32, +at: U32, buf: Array<F32>) -> Array<F32>:
  +s = spacing(k)
  Patch.go(U32.to_nat(count()), 0, hill, s, (first(k, px) - ring() * s : U32), (first(k, pz) - ring() * s : U32), at, buf)
